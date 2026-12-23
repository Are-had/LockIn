import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const defaultMessage = 'Remember why you started.';
const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const durations = [15, 30, 45, 60, 120, 180];

String two(int n) => n.toString().padLeft(2, '0');
String clock(int minute) => '${two(minute ~/ 60)}:${two(minute % 60)}';
String timeOf(DateTime date) => clock(date.hour * 60 + date.minute);
String remaining(int seconds) =>
    '${two(seconds ~/ 3600)}:${two(seconds ~/ 60 % 60)}:${two(seconds % 60)}';
String lengthLabel(int minutes) =>
    minutes % 60 == 0 ? '${minutes ~/ 60}h' : '${minutes}m';

class InstalledApp {
  InstalledApp(Map data)
    : id = data['id'],
      name = data['name'],
      protected = data['protected'] ?? false,
      icon = data['icon'];
  final bool protected;
  final String id, name;
  final Uint8List? icon;
}

class Choice {
  Choice([Map data = const {}])
    : full = data['full'] ?? false,
      allowed = Set<String>.from(data['allowed'] ?? []),
      blocked = Set<String>.from(data['blocked'] ?? []);
  bool full;
  Set<String> allowed, blocked;
  Set<String> get selected => full ? allowed : blocked;
  bool get valid => full || blocked.isNotEmpty;
  String get summary =>
      '${selected.length} ${selected.length == 1 ? "app" : "apps"} ${full ? "allowed" : "blocked"}';
  Map<String, dynamic> toJson() => {
    'full': full,
    'allowed': allowed.toList(),
    'blocked': blocked.toList(),
  };
}

class Schedule extends Choice {
  Schedule([super.data])
    : name = data['name'] ?? '',
      message = data['message'] ?? '',
      days = Set<int>.from(data['days'] ?? [1, 2, 3, 4, 5]),
      start = data['start'] ?? 540,
      end = data['end'] ?? 720,
      enabled = data['enabled'] ?? true;

  String name, message;
  Set<int> days;
  int start, end;
  bool enabled;

  bool active(DateTime now) => windows(now).any((w) => !w.from.isAfter(now));

  String get repeat => days.length == 7
      ? 'Every day'
      : days.length == 5 && !days.contains(6) && !days.contains(7)
      ? 'Weekdays'
      : (days.toList()..sort()).map((d) => weekdays[d - 1]).join(' · ');
  String get hours =>
      '${clock(start)} – ${clock(end)}${end < start ? " (+1 day)" : ""}';

  Iterable<({DateTime from, DateTime to})> windows(DateTime now) sync* {
    if (!enabled || start == end) return;
    for (var i = -1; i <= 7; i++) {
      final day = DateTime(now.year, now.month, now.day + i);
      if (!days.contains(day.weekday)) continue;
      final from = DateTime(
        day.year,
        day.month,
        day.day,
        start ~/ 60,
        start % 60,
      );
      final to = DateTime(
        day.year,
        day.month,
        day.day + (end < start ? 1 : 0),
        end ~/ 60,
        end % 60,
      );
      if (to.isAfter(now) && to.isAfter(from)) yield (from: from, to: to);
    }
  }

  @override
  Map<String, dynamic> toJson() => {
    ...super.toJson(),
    'name': name,
    'message': message,
    'days': days.toList(),
    'start': start,
    'end': end,
    'enabled': enabled,
  };
}

class Config extends Choice {
  Config([super.data])
    : limits = Map<String, int>.from(data['limits'] ?? {}),
      intentional = Set<String>.from(data['intentional'] ?? []),
      morningApps = Set<String>.from(data['morningApps'] ?? []),
      morning = data['morning'] ?? false,
      from = data['from'] ?? 360,
      to = data['to'] ?? 600,
      morningMinutes = data['morningMinutes'] ?? 60,
      strict = data['strict'] ?? true,
      minutes = data['minutes'] ?? 30,
      until = data['until'] ?? 0,
      theme = ThemeMode.values.byName(data['theme'] ?? 'system'),
      welcomed = data['welcomed'] ?? false,
      message = data['message'] ?? defaultMessage,
      schedules = [for (final item in data['schedules'] ?? []) Schedule(item)];
  Map<String, int> limits;
  Set<String> intentional, morningApps;
  bool morning, strict;
  int from, to, morningMinutes;
  int minutes, until;
  bool welcomed;
  String message;
  ThemeMode theme;
  List<Schedule> schedules;

  int secondsLeft(DateTime now) =>
      ((until - now.millisecondsSinceEpoch) / 1000).ceil();
  bool get running => secondsLeft(DateTime.now()) > 0;
  @override
  Map<String, dynamic> toJson() => {
    ...super.toJson(),
    'limits': limits,
    'intentional': intentional.toList(),
    'morningApps': morningApps.toList(),
    'morning': morning,
    'from': from,
    'to': to,
    'morningMinutes': morningMinutes,
    'strict': strict,
    'minutes': minutes,
    'until': until,
    'theme': theme.name,
    'welcomed': welcomed,
    'message': message,
    'schedules': schedules,
  };
}

const channel = MethodChannel('lockin/native');
final notices = GlobalKey<ScaffoldMessengerState>();
void inform(String text) {
  notices.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

class FocusStore extends ChangeNotifier {
  FocusStore(this.config);
  Config config;
  bool usageAccess = false, pauseUsed = false;
  int pauseEnd = 0, morningEnd = 0;
  Set<String> morningSelection = {};
  bool get paused => pauseEnd > DateTime.now().millisecondsSinceEpoch;
  bool get detox => morningEnd > DateTime.now().millisecondsSinceEpoch;
  bool get active =>
      config.running ||
      detox ||
      config.schedules.any((s) => s.active(DateTime.now()));
  bool get locked => active || paused;
  bool get canPause => active && !paused && !pauseUsed;
  bool get fullLocked {
    final now = DateTime.now();
    return (config.running && config.full) ||
        config.schedules.any((s) => s.full && s.active(now));
  }

  bool get protect => fullLocked || (locked && config.strict);

  ({Set<String> apps, int end})? fullSession(DateTime now) {
    final ms = now.millisecondsSinceEpoch;
    if (pauseEnd > ms) return null;
    final rules = <Choice>[];
    var end = 0;
    if (config.until > ms) {
      rules.add(config);
      if (config.full) end = config.until;
    }
    for (final s in config.schedules) {
      for (final w in s.windows(now)) {
        if (w.from.isAfter(now)) break;
        rules.add(s);
        if (s.full && w.to.millisecondsSinceEpoch > end) {
          end = w.to.millisecondsSinceEpoch;
        }
      }
    }
    if (end == 0) return null;
    final apps = {...rules.firstWhere((r) => r.full).allowed};
    for (final r in rules) {
      if (r.full) {
        apps.retainAll(r.allowed);
      } else {
        apps.removeAll(r.blocked);
      }
    }
    if (morningEnd > ms) apps.removeAll(morningSelection);
    return (apps: apps, end: end);
  }

  void readState(Map state) {
    usageAccess = state['access'] ?? false;
    pauseEnd = state['pauseEnd'] ?? 0;
    pauseUsed = state['pauseUsed'] ?? false;
    morningEnd = state['morningEnd'] ?? 0;
    morningSelection = Set<String>.from(state['morningSelection'] ?? []);
    notifyListeners();
  }

  Future<void> pause() async {
    try {
      readState((await channel.invokeMapMethod('pause'))!);
    } on PlatformException {
      inform('Pause unavailable. Check your session and try again.');
    }
  }

  Future<void> resumeFocus() async {
    if (!paused) return;
    try {
      readState((await channel.invokeMapMethod('resumeFocus'))!);
    } on PlatformException {
      inform('Could not resume focus. Try again.');
    }
  }

  Future<void> reset() async {
    if (locked) return;
    try {
      await channel.invokeMethod('reset');
      config = Config();
      await checkService();
    } on PlatformException {
      inform('Reset unavailable during focus.');
    }
  }

  Future<void> usageSettings() async {
    try {
      await channel.invokeMethod('usageSettings');
    } on PlatformException {
      inform('Open Android Settings → Usage access.');
    }
  }

  Future<void> open(String id) async {
    try {
      await channel.invokeMethod('open', id);
    } on PlatformException {
      inform('This app is currently unavailable.');
    }
  }

  bool connected = false;
  static Future<FocusStore> load() async {
    final raw = await channel.invokeMethod<String>('load');
    final store = FocusStore(Config(jsonDecode(raw ?? '{}')));
    await store.checkService();
    return store;
  }

  Future<void> checkService() async {
    final status = await channel.invokeMethod<bool>('connected') ?? false;
    connected = status;
    readState(await channel.invokeMapMethod('state') ?? {});
  }

  Future<void> permissions() async {
    try {
      await channel.invokeMethod<void>('permissions');
    } on PlatformException {
      inform('Open Android Settings → Accessibility → LockIn.');
    }
  }

  Future<void> save() async {
    notifyListeners();
    try {
      await channel.invokeMethod<void>('save', jsonEncode(config));
    } on PlatformException catch (error) {
      if (error.code == 'locked') {
        config = Config(
          jsonDecode((await channel.invokeMethod<String>('load'))!),
        );
        notifyListeners();
        inform('Settings are locked during Full phone.');
        return;
      }
      inform('Changes could not be saved. Check device storage and try again.');
    }
  }

  Future<void> start() async {
    await checkService();
    if (!connected) return permissions();
    if (!config.valid || config.running || paused) return;
    config.until = DateTime.now()
        .add(Duration(minutes: config.minutes))
        .millisecondsSinceEpoch;
    await save();
  }
}
