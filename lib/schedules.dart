import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'model.dart';
import 'selection.dart';

class Schedules extends StatelessWidget {
  const Schedules({super.key});
  @override
  Widget build(BuildContext context) {
    final store = context.watch<FocusStore>();
    final items = store.config.schedules;
    void edit([Schedule? original]) {
      if (original?.active(DateTime.now()) == true) {
        inform('This schedule can be edited after it ends.');
        return;
      }
      final draft = Schedule(original?.toJson() ?? store.config.toJson());
      draft.message = original?.message ?? '';
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ScheduleEditor(original, draft)),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Schedules', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 8),
        const Text('Repeat focus periods on the days you choose.'),
        const SizedBox(height: 24),
        if (items.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 48, horizontal: 20),
              child: Column(
                children: [
                  Icon(Icons.calendar_month_rounded, size: 48),
                  SizedBox(height: 18),
                  Text(
                    'No schedules yet',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Try a weekday study session or an overnight break.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
                title: Text(
                  item.name,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                subtitle: Text(
                  '${item.hours}\n${item.repeat}\n${item.full ? "Full phone · " : ""}${item.summary}',
                ),
                trailing: Switch(
                  value: item.enabled,
                  onChanged: item.active(DateTime.now())
                      ? null
                      : (v) {
                          item.enabled = v;
                          store.save();
                        },
                ),
                onTap: () => edit(item),
              ),
            ),
          ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: () => edit(),
          icon: const Icon(Icons.add),
          label: const Text('New schedule'),
        ),
      ],
    );
  }
}

class ScheduleEditor extends StatefulWidget {
  const ScheduleEditor(this.original, this.draft, {super.key});
  final Schedule? original;
  final Schedule draft;
  @override
  State<ScheduleEditor> createState() => _ScheduleEditorState();
}

class _ScheduleEditorState extends State<ScheduleEditor> {
  Schedule get s => widget.draft;
  String? error;

  Widget timeButton(bool start) {
    final minute = start ? s.start : s.end;
    return Expanded(
      child: OutlinedButton(
        onPressed: () async {
          final chosen = await showTimePicker(
            context: context,
            initialTime: TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
          );
          if (chosen == null || !mounted) return;
          final value = chosen.hour * 60 + chosen.minute;
          setState(() {
            if (start) {
              s.start = value;
            } else {
              s.end = value;
            }
          });
        },
        child: Text('${start ? "Start" : "End"}  ${clock(minute)}'),
      ),
    );
  }

  void save() {
    if (widget.original?.active(DateTime.now()) == true) {
      setState(() => error = 'This schedule is already running.');
      return;
    }
    s.name = s.name.trim();
    s.message = s.message.trim();
    final issue = s.name.isEmpty
        ? 'Give your schedule a name.'
        : s.days.isEmpty
        ? 'Choose at least one day.'
        : s.start == s.end
        ? 'Choose different start and end times.'
        : !s.valid
        ? 'Choose at least one app to block.'
        : null;
    if (issue != null) {
      setState(() => error = issue);
      return;
    }
    final store = context.read<FocusStore>();
    final items = store.config.schedules;
    if (widget.original == null) {
      items.add(s);
    } else {
      items[items.indexOf(widget.original!)] = s;
    }
    store.save();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.original == null ? 'New schedule' : 'Edit schedule'),
      actions: [
        if (widget.original != null)
          IconButton(
            tooltip: 'Delete schedule',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (!await confirm(
                    context,
                    'Delete schedule?',
                    'Delete',
                    'This removes the recurring rule immediately.',
                  ) ||
                  !context.mounted) {
                return;
              }
              final store = context.read<FocusStore>();
              if (widget.original?.active(DateTime.now()) == true) {
                inform('This schedule is already running.');
                return;
              }
              store.config.schedules.remove(widget.original);
              store.save();
              Navigator.pop(context);
            },
          ),
      ],
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextFormField(
            initialValue: s.name,
            maxLength: 40,
            decoration: const InputDecoration(
              labelText: 'Schedule name',
              hintText: 'Deep work',
            ),
            onChanged: (v) => s.name = v,
          ),
          Row(
            children: [
              timeButton(true),
              const SizedBox(width: 8),
              timeButton(false),
            ],
          ),
          if (s.end < s.start) const Text('Ends the following day.'),
          const SizedBox(height: 18),
          Text('Start days', style: Theme.of(context).textTheme.titleMedium),
          Wrap(
            spacing: 6,
            children: [
              for (var d = 1; d <= 7; d++)
                FilterChip(
                  showCheckmark: false,
                  label: Text(weekdays[d - 1]),
                  selected: s.days.contains(d),
                  onSelected: (on) => setState(() {
                    if (on) {
                      s.days.add(d);
                    } else {
                      s.days.remove(d);
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: 18),
          ModePicker(s, () => setState(() {})),
          const SizedBox(height: 20),
          TextFormField(
            initialValue: s.message,
            maxLength: 180,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Reminder (optional)',
              hintText: 'Use default reminder',
            ),
            onChanged: (v) => s.message = v,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Enabled'),
            value: s.enabled,
            onChanged: (v) => setState(() => s.enabled = v),
          ),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 12),
          FilledButton(onPressed: save, child: const Text('Save schedule')),
        ],
      ),
    ),
  );
}
