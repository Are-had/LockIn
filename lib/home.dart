import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'logo.dart';
import 'model.dart';
import 'selection.dart';

class Home extends StatefulWidget {
  const Home({super.key});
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
    final theme = Theme.of(context);
    final color = theme.colorScheme;
    final running = <String>[];
    DateTime? next;
    String? nextName;
    for (final s in c.schedules) {
      for (final w in s.windows(now)) {
        if (!w.from.isAfter(now)) {
          running.add('${s.name} · until ${timeOf(w.to)}');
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
    final inFocus = active || running.isNotEmpty;
    final status = !store.connected
        ? 'Offline'
        : store.paused
        ? 'On pause'
        : inFocus
        ? 'Focusing'
        : 'Ready';
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        Row(
          children: [
            const LockInLogo(36),
            const SizedBox(width: 8),
            Text(
              'LockIn',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -1,
              ),
            ),
            const Spacer(),
            DecoratedBox(
              decoration: BoxDecoration(
                color: color.secondaryContainer,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 7,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.circle,
                      size: 8,
                      color: store.connected ? color.primary : color.error,
                    ),
                    const SizedBox(width: 7),
                    Text(status, style: theme.textTheme.labelLarge),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (session != null)
          Center(child: Text('Full phone', style: theme.textTheme.titleLarge)),
        if (session == null && !store.paused)
          for (final title in running)
            Card(
              child: ListTile(
                leading: const Icon(Icons.event_available_rounded),
                title: Text(title),
              ),
            ),
        Center(
          child: SizedBox.square(
            dimension: math.min(232, MediaQuery.sizeOf(context).width - 64),
            child: CustomPaint(
              painter: Dial(
                color.primary,
                color.secondaryContainer,
                store.paused
                    ? (left / 1800).clamp(0, 1)
                    : active && c.running
                    ? (left / (c.minutes * 60)).clamp(0, 1)
                    : 1,
              ),
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      active ? Icons.lock_outline_rounded : Icons.spa_outlined,
                      color: color.primary,
                      size: 27,
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      child: Text(
                        remaining(active ? left : c.minutes * 60),
                        style: TextStyle(
                          color: color.onSurface,
                          fontSize: 46,
                          letterSpacing: -1.5,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      child: Text(
                        active
                            ? '${store.paused ? "Pause until" : "Ends at"} ${timeOf(DateTime.fromMillisecondsSinceEpoch(until))}'
                            : 'Quick block',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: color.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        if (store.paused) ...[
          const Card(
            child: ListTile(
              leading: Icon(Icons.pause_circle_outline),
              title: Text('Daily pause'),
              subtitle: Text(
                'Current time slots keep running. Daily limits still apply.',
              ),
            ),
          ),
        ] else if (session != null) ...[
          Text('Available apps', style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          AllowedGrid(session.apps),
          const SizedBox(height: 22),
          Text(
            c.message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge,
          ),
        ] else if (active) ...[
          Card(
            child: ListTile(
              leading: const Icon(Icons.hourglass_top_rounded),
              title: Text(c.full ? 'Full phone' : 'Block apps'),
              subtitle: Text(c.summary),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Text(
              c.message,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
          ),
        ] else ...[
          ModePicker(c, store.save),
          const SizedBox(height: 18),
          Text('Duration', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Wrap(
            spacing: 7,
            runSpacing: 0,
            children: [
              for (final m in durations)
                ChoiceChip(
                  label: Text(lengthLabel(m)),
                  selected: c.minutes == m,
                  showCheckmark: false,
                  onSelected: (_) {
                    c.minutes = m;
                    store.save();
                  },
                ),
              ChoiceChip(
                label: Text(
                  durations.contains(c.minutes)
                      ? 'Custom'
                      : lengthLabel(c.minutes),
                ),
                showCheckmark: false,
                avatar: const Icon(Icons.tune_rounded, size: 17),
                selected: !durations.contains(c.minutes),
                onSelected: (_) => custom(store),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: c.valid ? store.start : null,
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(store.connected ? 'Start focus' : 'Enable blocking'),
          ),
        ],
        if (next != null && session == null)
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: Row(
              children: [
                Icon(Icons.schedule_rounded, size: 18, color: color.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Next · $nextName · ${weekdays[next.weekday - 1]} ${timeOf(next)}',
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class Dial extends CustomPainter {
  Dial(this.color, this.track, this.progress);
  final Color color, track;
  final double progress;
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 6;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawCircle(center, radius, pen);
    pen.color = color;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      pen,
    );
    pen.strokeWidth = 1.6;
    pen.color = color.withValues(alpha: .36);
    for (var i = 0; i < 60; i++) {
      final angle = math.pi * 2 * i / 60;
      final ray = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(
        center + ray * (radius - 12),
        center + ray * (radius - (i % 5 == 0 ? 19 : 15)),
        pen,
      );
    }
  }

  @override
  bool shouldRepaint(Dial old) =>
      old.progress != progress || old.color != color || old.track != track;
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
        InstalledApp({'name': 'Phone', 'id': '@phone'}),
        for (final data in snapshot.data ?? <Map>[])
          if (widget.allowed.contains(data['id'])) InstalledApp(data),
      ];
      return Column(
        children: [
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 142,
              mainAxisExtent: 110,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            itemCount: list.length,
            itemBuilder: (context, index) {
              final app = list[index];
              return Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => store.open(app.id),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (app.icon != null)
                        Image.memory(app.icon!, width: 42, height: 42)
                      else
                        Icon(
                          index == 0 ? Icons.phone_rounded : Icons.apps_rounded,
                          size: 36,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          app.name,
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
          TextButton.icon(
            icon: const Icon(Icons.settings_outlined),
            label: const Text('Android settings'),
            onPressed: () => store.open('@settings'),
          ),
        ],
      );
    },
  );
}
