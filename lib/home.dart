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
    final left = c.secondsLeft(now);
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
    final inFocus = active || running.isNotEmpty;
    final status = !store.connected
        ? 'Offline'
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
                active ? (left / (c.minutes * 60)).clamp(0, 1) : 1,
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
                            ? 'Ends at ${timeOf(DateTime.fromMillisecondsSinceEpoch(c.until))}'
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
        if (active) ...[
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
          OutlinedButton(
            onPressed: () async {
              if (await confirm(
                context,
                'End focus early?',
                'End focus',
                'Your recurring schedules will stay enabled.',
              )) {
                c.until = 0;
                store.save();
              }
            },
            child: const Text('End focus'),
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
        if (next != null)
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
