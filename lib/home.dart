import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'logo.dart';
import 'model.dart';
import 'selection.dart';

class Home extends StatefulWidget {
  const Home({required this.onNavigate, super.key});
  final ValueChanged<int> onNavigate;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  late final Timer timer;
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  Future<void> custom(FocusStore store) async {
    var value = store.config.minutes;
    final minutes = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Custom duration'),
          content: TextFormField(
            initialValue: '$value',
            keyboardType: TextInputType.number,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Minutes',
              helperText: '1 to 1,440 minutes',
            ),
            onChanged: (v) => update(() => value = int.tryParse(v) ?? 0),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: value > 0 && value <= 1440
                  ? () => Navigator.pop(ctx, value)
                  : null,
              child: const Text('Set duration'),
            ),
          ],
        ),
      ),
    );
    if (minutes != null) {
      store.config.minutes = minutes;
      store.save();
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<FocusStore>();
    final c = store.config;
    final now = DateTime.now();
    final session = store.fullSession(now);
    final until = store.paused ? store.pauseEnd : session?.end ?? c.until;
    final left = ((until - now.millisecondsSinceEpoch) / 1000).ceil();
    final active = left > 0;
    final finish = active
        ? DateTime.fromMillisecondsSinceEpoch(until)
        : now.add(Duration(minutes: c.minutes));
    final dark = Theme.of(context).brightness == Brightness.dark;
    final running = <String>[];
    DateTime? next;
    String? nextName;
    var message = c.message;
    for (final s in c.schedules) {
      for (final w in s.windows(now)) {
        if (!w.from.isAfter(now)) {
          running.add('${s.name} · until ${timeOf(w.to)}');
          if (s.message.isNotEmpty) message = s.message;
        } else if (next == null || w.from.isBefore(next)) {
          next = w.from;
          nextName = s.name;
        }
      }
    }
    if (store.detox) {
      running.add(
        'Morning detox · until ${timeOf(DateTime.fromMillisecondsSinceEpoch(store.morningEnd))}',
      );
    }
    final subtitle = store.paused
        ? 'Daily pause'
        : session != null
        ? 'Full phone'
        : active
        ? 'Focus session'
        : 'Quick block';
    final state = !store.connected
        ? 'Blocking is off'
        : store.paused
        ? 'On pause'
        : active || running.isNotEmpty
        ? 'Focusing'
        : 'Ready';
    final day = MaterialLocalizations.of(context).formatShortDate(now);
    final header = Row(
      children: [
        const LockInLogo(36),
        const SizedBox(width: 8),
        const Text(
          'LockIn',
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w700,
            letterSpacing: -.8,
          ),
        ),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: GestureDetector(
              onTap: store.connected ? null : store.permissions,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.white12,
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.circle,
                      size: 7,
                      color: store.connected ? _mint : const Color(0xffffb89d),
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(state, style: const TextStyle(fontSize: 13)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
    final controls = _Glass(
      child: store.paused
          ? Column(
              children: [
                const _SessionInfo(
                  icon: Icons.pause_circle_outline_rounded,
                  title: 'Daily pause',
                  details:
                      'Ending early uses today’s pause. Daily limits stay active.',
                ),
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  onPressed: store.resumeFocus,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('End pause now'),
                ),
              ],
            )
          : session != null
          ? Column(
              children: [
                const Text(
                  'Available apps',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17),
                ),
                const SizedBox(height: 6),
                AllowedGrid(session.apps),
              ],
            )
          : active
          ? Column(
              children: [
                _SessionInfo(
                  icon: Icons.lock_outline_rounded,
                  title: c.summary,
                  details: 'Your apps unlock automatically when focus ends.',
                ),
                const SizedBox(height: 18),
                LinearProgressIndicator(
                  value: (1 - left / (c.minutes * 60)).clamp(0, 1),
                  color: _mint,
                  backgroundColor: Colors.white24,
                  borderRadius: BorderRadius.circular(4),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(timeOf(finish.subtract(Duration(minutes: c.minutes)))),
                    Text(timeOf(finish)),
                  ],
                ),
              ],
            )
          : _Setup(store: store, custom: () => custom(store)),
    );
    Widget body(bool small) => Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        if (!store.connected)
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: store.permissions,
            icon: const Icon(Icons.accessibility_new_rounded),
            label: const Text('Enable LockIn in Accessibility'),
          ),
        Padding(
          padding: EdgeInsets.symmetric(vertical: small ? 16 : 28),
          child: Column(
            children: [
              Text(
                '${weekdays[now.weekday - 1]} · $day'.toUpperCase(),
                style: const TextStyle(
                  fontSize: 12,
                  letterSpacing: 2.1,
                  fontWeight: FontWeight.w500,
                  color: _mint,
                ),
              ),
              const SizedBox(height: 8),
              FittedBox(
                child: Text(
                  remaining(active ? left : c.minutes * 60),
                  style: const TextStyle(
                    fontSize: 84,
                    height: 1.15,
                    letterSpacing: -3.8,
                    fontWeight: FontWeight.w300,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '$subtitle  ·  ${store.paused ? "Resumes" : "Ends"} at ${timeOf(finish)}${finish.day != now.day ? " tomorrow" : ""}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: _mint,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(16, small ? 4 : 10, 16, small ? 16 : 28),
          child: Column(
            children: [
              const Icon(Icons.spa_outlined, color: _mint, size: 24),
              const SizedBox(height: 9),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 19,
                  height: 1.38,
                  letterSpacing: -.2,
                ),
              ),
            ],
          ),
        ),
        if (!store.paused)
          for (final title in running)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _mint),
              ),
            ),
        controls,
        if (next != null && session == null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              'Next · $nextName · ${weekdays[next.weekday - 1]} ${timeOf(next)}',
              textAlign: TextAlign.center,
            ),
          ),
        Padding(
          padding: EdgeInsets.only(top: small ? 12 : 22),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              if (store.fullLocked) ...[
                _Shortcut(
                  Icons.phone_rounded,
                  'Phone',
                  () => store.open('@phone'),
                ),
                _Shortcut(
                  Icons.settings_outlined,
                  'Settings',
                  () => widget.onNavigate(3),
                ),
                _Shortcut(
                  Icons.bar_chart_rounded,
                  'Statistics',
                  () => widget.onNavigate(2),
                ),
              ] else ...[
                _Shortcut(
                  Icons.calendar_month_outlined,
                  'Schedules',
                  () => widget.onNavigate(1),
                ),
                _Shortcut(
                  Icons.bar_chart_rounded,
                  'Statistics',
                  () => widget.onNavigate(2),
                ),
                _Shortcut(
                  Icons.settings_outlined,
                  'Settings',
                  () => widget.onNavigate(3),
                ),
              ],
            ],
          ),
        ),
      ],
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: dark
            ? const Color(0xff091d18)
            : const Color(0xff093c32),
      ),
      child: Scaffold(
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: dark
                  ? const [
                      Color(0xff102f28),
                      Color(0xff143d34),
                      Color(0xff0a211c),
                    ]
                  : const [
                      Color(0xff155544),
                      Color(0xff237660),
                      Color(0xff0d493c),
                    ],
            ),
          ),
          child: CustomPaint(
            painter: const _Hills(),
            child: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 540),
                  child: DefaultTextStyle(
                    style: const TextStyle(
                      fontFamily: 'Roboto',
                      fontSize: 14,
                      color: Colors.white,
                    ),
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final small = box.maxHeight < 740;
                        return SingleChildScrollView(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: box.maxHeight,
                            ),
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                20,
                                small ? 8 : 16,
                                20,
                                12,
                              ),
                              child: body(small),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _mint = Color(0xffc7f5d9);
const _forest = Color(0xff103f34);

class _Glass extends StatelessWidget {
  const _Glass({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0x24ffffff),
      border: Border.all(color: Colors.white24),
      borderRadius: BorderRadius.circular(26),
    ),
    child: Padding(padding: const EdgeInsets.all(16), child: child),
  );
}

class _SessionInfo extends StatelessWidget {
  const _SessionInfo({
    required this.icon,
    required this.title,
    required this.details,
  });
  final IconData icon;
  final String title, details;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Icon(icon, size: 30, color: _mint),
      const SizedBox(height: 10),
      Text(
        title,
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 6),
      Text(
        details,
        textAlign: TextAlign.center,
        style: const TextStyle(color: _mint, height: 1.4),
      ),
    ],
  );
}

class _Shortcut extends StatelessWidget {
  const _Shortcut(this.icon, this.title, this.onTap);
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: const Color(0xffedf9ef),
              foregroundColor: _forest,
              child: Icon(icon),
            ),
            const SizedBox(height: 7),
            FittedBox(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Setup extends StatelessWidget {
  const _Setup({required this.store, required this.custom});
  final FocusStore store;
  final VoidCallback custom;

  @override
  Widget build(BuildContext context) {
    final c = store.config;
    Widget mode(bool full) {
      final selected = c.full == full;
      return Expanded(
        child: Semantics(
          selected: selected,
          button: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              c.full = full;
              store.save();
            },
            child: Container(
              alignment: Alignment.center,
              height: 44,
              decoration: BoxDecoration(
                color: selected ? _mint : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: FittedBox(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      full
                          ? Icons.phonelink_lock_rounded
                          : Icons.grid_view_rounded,
                      size: 17,
                      color: selected ? _forest : Colors.white,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      full ? 'Full phone' : 'Block apps',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: selected ? _forest : Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    Future<void> select() async {
      final result = await Navigator.push<Set<String>>(
        context,
        MaterialPageRoute(builder: (_) => AppPicker(c.full, c.selected)),
      );
      if (result == null || !context.mounted || c.running) return;
      if (c.full) {
        c.allowed = result;
      } else {
        c.blocked = result;
      }
      store.save();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: const Color(0x4403261f),
            borderRadius: BorderRadius.circular(19),
          ),
          child: Row(children: [mode(false), mode(true)]),
        ),
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            minimumSize: const Size(0, 56),
          ),
          onPressed: select,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  c.full ? 'Allowed apps' : 'Apps to block',
                  style: const TextStyle(fontSize: 15),
                ),
              ),
              Text(
                c.selected.isEmpty
                    ? (c.full ? 'Essentials only' : 'None selected')
                    : '${c.selected.length} selected',
                style: const TextStyle(color: _mint),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right_rounded, size: 19),
            ],
          ),
        ),
        const Divider(color: Colors.white24, height: 1),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final minutes in [...durations, 0])
              Expanded(
                child: Semantics(
                  button: true,
                  selected:
                      minutes == c.minutes ||
                      (minutes == 0 && !durations.contains(c.minutes)),
                  label: minutes == 0 ? 'Custom duration' : '$minutes minutes',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: minutes == 0
                        ? custom
                        : () {
                            c.minutes = minutes;
                            store.save();
                          },
                    child: SizedBox(
                      height: 48,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            color:
                                minutes == c.minutes ||
                                    (minutes == 0 &&
                                        !durations.contains(c.minutes))
                                ? Colors.white24
                                : Colors.transparent,
                          ),
                          child: minutes == 0
                              ? const Icon(
                                  Icons.tune_rounded,
                                  size: 19,
                                  color: _mint,
                                )
                              : FittedBox(
                                  child: Text(
                                    lengthLabel(minutes),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xfff4fff5),
            foregroundColor: _forest,
          ),
          onPressed: !store.connected
              ? store.permissions
              : c.valid
              ? store.start
              : select,
          icon: Icon(
            c.valid ? Icons.lock_outline_rounded : Icons.add_rounded,
            size: 20,
          ),
          label: Text(
            !store.connected
                ? 'Enable blocking'
                : c.valid
                ? 'Start focus'
                : 'Choose apps',
          ),
        ),
      ],
    );
  }
}

class _Hills extends CustomPainter {
  const _Hills();
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final far = Path()
      ..moveTo(0, h * .4)
      ..cubicTo(w * .37, h * .44, w * .38, h * .61, w, h * .385)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    final near = Path()
      ..moveTo(0, h * .52)
      ..cubicTo(w * .33, h * .55, w * .68, h * .38, w, h * .48)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(far, Paint()..color = const Color(0x22052c25));
    canvas.drawPath(near, Paint()..color = const Color(0x30072622));
  }

  @override
  bool shouldRepaint(_Hills oldDelegate) => false;
}

class AllowedGrid extends StatefulWidget {
  const AllowedGrid(this.allowed, {super.key});
  final Set<String> allowed;
  @override
  State<AllowedGrid> createState() => _AllowedGridState();
}

class _AllowedGridState extends State<AllowedGrid> with WidgetsBindingObserver {
  late Future<List<Map>?> apps;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    apps = channel.invokeListMethod<Map>('available');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didUpdateWidget(AllowedGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.allowed.length != widget.allowed.length ||
        !oldWidget.allowed.containsAll(widget.allowed)) {
      apps = channel.invokeListMethod<Map>('available');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() => apps = channel.invokeListMethod<Map>('available'));
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: apps,
    builder: (context, snapshot) {
      final store = context.read<FocusStore>();
      final list = <InstalledApp>[
        for (final data in snapshot.data ?? <Map>[])
          if (widget.allowed.contains(data['id'])) InstalledApp(data),
      ];
      return Column(
        children: [
          if (list.isEmpty)
            const Text('Calls are available below.')
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 114,
                mainAxisExtent: 92,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
              ),
              itemCount: list.length,
              itemBuilder: (context, index) {
                final app = list[index];
                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => store.open(app.id),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (app.icon != null)
                          Image.memory(app.icon!, width: 42, height: 42)
                        else
                          Icon(Icons.apps_rounded, size: 36, color: _mint),
                        const SizedBox(height: 6),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            app.name,
                            style: const TextStyle(color: Colors.white),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          if (snapshot.hasError) const Text('Could not load additional apps.'),
        ],
      );
    },
  );
}
