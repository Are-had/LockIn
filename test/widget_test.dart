import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockin/logo.dart';
import 'package:lockin/main.dart';
import 'package:lockin/model.dart';
import 'package:lockin/selection.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('Full phone can add a protected clock shortcut', (tester) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'apps');
      expect(call.arguments, true);
      return [
        {'name': 'Horloge', 'id': 'clock', 'protected': true},
      ];
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(const MaterialApp(home: AppPicker(true, {})));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Horloge'));
    await tester.pumpAndSettle();
    expect(find.text('Done  (1)'), findsOneWidget);
  });

  testWidgets('Settings shortcut stays read-only without strict mode', (
    tester,
  ) async {
    final config = Config()
      ..welcomed = true
      ..full = true
      ..strict = false
      ..until = DateTime.now().millisecondsSinceEpoch + 600000;
    final store = FocusStore(config)..connected = true;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'focusPage') return '@settings';
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      ChangeNotifierProvider.value(value: store, child: const LockIn()),
    );
    await tester.pumpAndSettle();
    expect(store.protect, isTrue);
    expect(find.text('Settings locked during Full phone'), findsOneWidget);
    expect(find.text('Take a 30-minute pause'), findsOneWidget);
    expect(find.text('Schedules'), findsNothing);
    expect(find.byType(Switch), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  test('Quick block persists independent lists and exact expiration', () {
    final config = Config()
      ..blocked.add('video')
      ..allowed.add('maps')
      ..full = true
      ..until = 10001
      ..theme = ThemeMode.dark
      ..schedules.add(Schedule()..name = 'Sleep');
    final restored = Config(jsonDecode(jsonEncode(config)));
    expect(restored.selected, {'maps'});
    restored.full = false;
    expect(restored.selected, {'video'});
    expect(restored.theme, ThemeMode.dark);
    expect(restored.schedules.single.name, 'Sleep');
    expect(restored.secondsLeft(DateTime.fromMillisecondsSinceEpoch(10000)), 1);
    expect(restored.secondsLeft(DateTime.fromMillisecondsSinceEpoch(10001)), 0);
  });

  test('Sunday overnight belongs to Sunday and ends exclusively', () {
    final s = Schedule()
      ..start = 1320
      ..end = 420
      ..days = {7};
    final monday = DateTime(2026, 1, 5, 6);
    expect(s.windows(monday).first.from, DateTime(2026, 1, 4, 22));
    expect(
      s.windows(monday.add(const Duration(hours: 1))).first.from,
      DateTime(2026, 1, 11, 22),
    );
    s.enabled = false;
    expect(s.windows(monday), isEmpty);
  });

  testWidgets(
    'Onboarding, app selection, start, wait for expiry and save schedule',
    (tester) async {
      tester.view.physicalSize = const Size(390, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var saved = '{}';
      var enabled = false;
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'state':
            return <String, dynamic>{};
          case 'connected':
            return enabled;
          case 'save':
            saved = call.arguments;
            return null;
          case 'apps':
            return [
              {'name': 'Video', 'id': 'sample.video'},
            ];
          case 'load':
            return saved;
          default:
            throw StateError(call.method);
        }
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final store = await FocusStore.load();
      await tester.pumpWidget(
        ChangeNotifierProvider.value(value: store, child: const LockIn()),
      );
      Future<void> tap(String label) async {
        await tester.pumpAndSettle();
        final finder = find.text(label);
        if (finder.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            finder,
            150,
            scrollable: find.byType(Scrollable).first,
            maxScrolls: 10,
          );
        }
        expect(finder, findsOneWidget, reason: label);
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      expect(find.byType(LockInLogo), findsOneWidget);
      await tap('Set up later');
      expect(find.byType(LockInLogo), findsOneWidget);
      expect(find.text('Blocking is off'), findsOneWidget);
      enabled = true;
      await store.checkService();
      await tester.pumpAndSettle();
      await tap('Apps to block');
      await tap('Video');
      await tap('Done  (1)');
      await tap('15m');
      await tap('Start focus');
      expect(Config(jsonDecode(saved)).running, isTrue);
      expect(find.text('End focus'), findsNothing);
      await tap('Settings');
      expect(find.text('Reset app data'), findsNothing);
      store.config.until = DateTime.now().millisecondsSinceEpoch - 1;
      await store.save();
      await tap('Home');
      expect(find.text('Start focus'), findsOneWidget);
      await tap('Schedules');
      await tap('New schedule');
      await tester.enterText(find.byType(TextFormField).first, 'Read');
      await tap('Save schedule');
      expect(Config(jsonDecode(saved)).schedules.single.name, 'Read');
      await tap('Settings');
      await tap('Dark');
      expect(Config(jsonDecode(saved)).theme, ThemeMode.dark);
      await tester.pumpWidget(const SizedBox());
    },
  );

  test(
    'Full phone respects all rules and suspends the list during a pause',
    () {
      final now = DateTime(2026, 1, 5, 10);
      final config = Config()
        ..full = true
        ..allowed = {'maps', 'chat', 'video'}
        ..until = now.add(const Duration(hours: 2)).millisecondsSinceEpoch
        ..schedules.add(Schedule()..blocked = {'chat'});
      final store = FocusStore(config)
        ..morningEnd = config.until
        ..morningSelection = {'video'};
      expect(store.fullSession(now)?.apps, {'maps'});
      store.pauseEnd = now
          .add(const Duration(minutes: 30))
          .millisecondsSinceEpoch;
      expect(store.fullSession(now), isNull);
      expect(store.fullSession(now.add(const Duration(minutes: 30)))?.apps, {
        'maps',
      });
      expect(store.fullSession(now.add(const Duration(hours: 2))), isNull);
    },
  );

  test('V1 data upgrades with strict mode and no optional restrictions', () {
    final c = Config({
      'minutes': 45,
      'blocked': ['video'],
    });
    expect(c.strict, isTrue);
    expect(c.morning, isFalse);
    expect(c.blocked, {'video'});
    c.limits = {'video': 30};
    c.intentional = {'news'};
    c.morningApps = {'news'};
    final restored = Config(jsonDecode(jsonEncode(c)));
    expect(restored.limits, {'video': 30});
    expect(restored.intentional, {'news'});
    expect(restored.morningApps, {'news'});
  });

  testWidgets(
    'Full phone opens only effective exceptions and a confirmed strict pause lasts once',
    (tester) async {
      tester.view.physicalSize = const Size(420, 930);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final config = Config()
        ..welcomed = true
        ..full = true
        ..allowed = {'maps'}
        ..until = DateTime.now()
            .add(const Duration(hours: 1))
            .millisecondsSinceEpoch;
      final store = FocusStore(config)..connected = true;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var opened = '';
      var pauses = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'focusPage':
            return null;
          case 'resumeFocus':
            return {'pauseUsed': true, 'pauseEnd': 0};
          case 'available':
            return [
              {'id': 'maps', 'name': 'Maps'},
              {'id': 'video', 'name': 'Video'},
            ];
          case 'open':
            opened = call.arguments;
            return null;
          case 'beginPause':
            return null;
          case 'connected':
            return true;
          case 'state':
          case 'pause':
            if (call.method == 'pause') pauses++;
            return {
              'pauseUsed': pauses > 0,
              'pauseEnd': pauses == 0
                  ? 0
                  : DateTime.now().millisecondsSinceEpoch + 1800000,
            };
          default:
            throw StateError(call.method);
        }
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(
        ChangeNotifierProvider.value(value: store, child: const LockIn()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Video'), findsNothing);
      expect(find.text('Phone'), findsOneWidget);
      await tester.tap(find.text('Maps'));
      await tester.pumpAndSettle();
      expect(opened, 'maps');
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Schedules'), findsNothing);
      expect(find.text('Settings locked during Full phone'), findsOneWidget);
      expect(find.text('Appearance'), findsNothing);
      await tester.tap(find.text('Take a 30-minute pause'));
      await tester.pumpAndSettle();
      expect(find.text('Pause for 30 min'), findsNothing);
      await tester.pump(const Duration(seconds: 60));
      await tester.tap(find.text('Pause for 30 min'));
      await tester.pumpAndSettle();
      expect(pauses, 1);
      expect(store.canPause, isFalse);
      expect(store.config.running, isTrue);
      expect(find.text('Take a 30-minute pause'), findsNothing);
      expect(store.fullLocked, isTrue);
      await tester.tap(find.text('End pause now'));
      await tester.pumpAndSettle();
      expect(store.paused, isFalse);
      expect(store.canPause, isFalse);
      expect(store.fullSession(DateTime.now())?.apps, {'maps'});
      expect(find.text('Daily pause used'), findsOneWidget);
      expect(pauses, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Compact phone can switch modes and still reach every shortcut', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final config = Config()
      ..welcomed = true
      ..theme = ThemeMode.dark;
    final store = FocusStore(config)..connected = true;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      ChangeNotifierProvider.value(value: store, child: const LockIn()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Full phone'));
    await tester.pumpAndSettle();
    expect(config.full, isTrue);
    expect(find.text('Allowed apps'), findsOneWidget);
    expect(find.text('00:30:00'), findsOneWidget);
    for (final item in ['Start focus', 'Schedules', 'Statistics', 'Settings']) {
      final target = find.text(item);
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      expect(target.hitTestable(), findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox());
  });
}
