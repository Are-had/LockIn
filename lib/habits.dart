import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'model.dart';
import 'selection.dart';

class PauseTile extends StatelessWidget {
  const PauseTile({super.key});
  @override
  Widget build(BuildContext context) {
    final store = context.watch<FocusStore>();
    if (!store.locked) return const SizedBox.shrink();
    if (store.paused) {
      return Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Card(
          child: ListTile(
            leading: const Icon(Icons.play_circle_outline_rounded),
            title: const Text('End pause now'),
            subtitle: Text(
              'Pause ends at ${timeOf(DateTime.fromMillisecondsSinceEpoch(store.pauseEnd))}. Unused time is lost.',
            ),
            onTap: store.resumeFocus,
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Card(
        child: ListTile(
          leading: const Icon(Icons.pause_circle_outline_rounded),
          title: Text(
            store.pauseUsed ? 'Daily pause used' : 'Take a 30-minute pause',
          ),
          subtitle: const Text('Once per day. Daily limits stay active.'),
          trailing: store.canPause ? const Icon(Icons.chevron_right) : null,
          onTap: !store.canPause
              ? null
              : () async {
                  await channel.invokeMethod('beginPause');
                  if (!context.mounted) return;
                  final accept = await showDialog<bool>(
                    context: context,
                    builder: (_) => PauseDialog(store.config.strict),
                  );
                  if (accept == true && store.canPause) await store.pause();
                },
        ),
      ),
    );
  }
}

class PauseDialog extends StatefulWidget {
  const PauseDialog(this.strict, {super.key});
  final bool strict;
  @override
  State<PauseDialog> createState() => _PauseDialogState();
}

class _PauseDialogState extends State<PauseDialog> {
  late int left = widget.strict ? 60 : 0;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    if (left > 0) {
      timer = Timer.periodic(const Duration(seconds: 1), (t) {
        setState(() => left--);
        if (left == 0) t.cancel();
      });
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Use today’s only pause?'),
    content: const Text(
      'Focus timers keep running. Sessions, schedules and morning detox resume after 30 minutes if still active. Ending early uses today’s pause. Daily limits stay in place.',
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Keep focusing'),
      ),
      FilledButton(
        onPressed: left > 0 ? null : () => Navigator.pop(context, true),
        child: Text(left > 0 ? 'Wait ${left}s' : 'Pause for 30 min'),
      ),
    ],
  );
}

Future<int?> minutesDialog(
  BuildContext context,
  String title,
  int value, {
  int maximum = 1440,
}) => showDialog<int>(
  context: context,
  builder: (ctx) => StatefulBuilder(
    builder: (_, refresh) => AlertDialog(
      title: Text(title),
      content: TextFormField(
        initialValue: '$value',
        autofocus: true,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: 'Minutes',
          helperText: '1 to $maximum minutes',
        ),
        onChanged: (v) => refresh(() => value = int.tryParse(v) ?? 0),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: value > 0 && value <= maximum
              ? () => Navigator.pop(ctx, value)
              : null,
          child: const Text('Save'),
        ),
      ],
    ),
  ),
);

class Habits extends StatelessWidget {
  const Habits({super.key});
  @override
  Widget build(BuildContext context) {
    final store = context.watch<FocusStore>();
    final c = store.config;
    Future<void> choose(bool morning) async {
      final apps = await Navigator.push<Set<String>>(
        context,
        MaterialPageRoute(
          builder: (_) => AppPicker(
            false,
            morning ? c.morningApps : c.intentional,
            title: morning ? 'Morning detox' : 'Intentional opening',
          ),
        ),
      );
      if (apps == null || store.protect) return;
      if (morning) {
        c.morningApps = apps;
        c.morning = apps.isNotEmpty;
      } else {
        c.intentional = apps;
      }
      store.save();
    }

    Future<void> changeTime(bool start) async {
      final minutes = start ? c.from : c.to;
      final pick = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
      );
      if (pick == null || store.protect) return;
      final value = pick.hour * 60 + pick.minute;
      if (start ? value >= c.to : value <= c.from) {
        inform('Choose a start before the end of the morning window.');
        return;
      }
      if (start) {
        c.from = value;
      } else {
        c.to = value;
      }
      store.save();
    }

    return Card(
      child: Column(
        children: [
          SwitchListTile(
            title: const Text('Strict mode'),
            subtitle: const Text(
              'Wait 60 seconds before the daily pause. Lock focus preferences during sessions.',
            ),
            value: c.strict,
            onChanged: store.locked
                ? null
                : (v) {
                    c.strict = v;
                    store.save();
                  },
          ),
          const Divider(height: 1),
          ListTile(
            title: const Text('Intentional opening'),
            subtitle: Text(
              '${c.intentional.length} selected · choose a reason and wait 10 seconds',
            ),
            enabled: !store.protect,
            trailing: const Icon(Icons.chevron_right),
            onTap: () => choose(false),
          ),
          const Divider(height: 1),
          SwitchListTile(
            title: const Text('Morning detox'),
            subtitle: const Text(
              'Start on the first unlock in your morning window.',
            ),
            value: c.morning,
            onChanged: store.protect
                ? null
                : (v) {
                    if (v && c.morningApps.isEmpty) {
                      choose(true);
                      return;
                    }
                    c.morning = v;
                    store.save();
                  },
          ),
          if (c.morning) ...[
            ListTile(
              title: Text('${c.morningApps.length} apps to block'),
              trailing: const Icon(Icons.chevron_right),
              enabled: !store.protect,
              onTap: () => choose(true),
            ),
            Wrap(
              children: [
                TextButton(
                  onPressed: store.protect ? null : () => changeTime(true),
                  child: Text('From ${clock(c.from)}'),
                ),
                TextButton(
                  onPressed: store.protect ? null : () => changeTime(false),
                  child: Text('To ${clock(c.to)}'),
                ),
                TextButton(
                  onPressed: store.protect
                      ? null
                      : () async {
                          final v = await minutesDialog(
                            context,
                            'Detox duration',
                            c.morningMinutes,
                            maximum: 720,
                          );
                          if (v != null && !store.protect) {
                            c.morningMinutes = v;
                            store.save();
                          }
                        },
                  child: Text('For ${lengthLabel(c.morningMinutes)}'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
