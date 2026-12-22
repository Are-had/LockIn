import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'habits.dart';
import 'model.dart';
import 'selection.dart';

String durationText(int ms) {
  if (ms > 0 && ms < 60000) return '<1m';
  final minutes = ms ~/ 60000;
  return minutes < 60 ? '${minutes}m' : '${minutes ~/ 60}h ${minutes % 60}m';
}

class Statistics extends StatefulWidget {
  const Statistics({super.key});
  @override
  State<Statistics> createState() => _StatisticsState();
}

class _StatisticsState extends State<Statistics> with WidgetsBindingObserver {
  Future<Map> report() => channel.invokeMapMethod('report').then((r) => r!);
  late Future<Map> data = report();
  bool frequency = false;
  bool focus = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) reload();
  }

  Future<void> reload() async {
    setState(() => data = report());
    await data;
  }

  Future<void> editLimit(String id, String name) async {
    final store = context.read<FocusStore>();
    if (store.protect) return;
    final value = await minutesDialog(
      context,
      'Daily limit · $name',
      store.config.limits[id] ?? 30,
    );
    if (value != null && !store.protect) {
      store.config.limits[id] = value;
      await store.save();
      if (mounted) reload();
    }
  }

  Future<void> addLimits() async {
    final store = context.read<FocusStore>();
    final c = store.config;
    final apps = await Navigator.push<Set<String>>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            AppPicker(false, c.limits.keys.toSet(), title: 'Daily limits'),
      ),
    );
    if (apps == null || !mounted || store.protect) return;
    final added = apps.difference(c.limits.keys.toSet());
    if (added.isNotEmpty) {
      final value = await minutesDialog(context, 'Limit for each new app', 30);
      if (value == null || store.protect) return;
      for (final id in added) {
        c.limits[id] = value;
      }
    }
    c.limits.removeWhere((key, _) => !apps.contains(key));
    await store.save();
    if (mounted) reload();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<FocusStore>();
    final limits = store.config.limits;
    final theme = Theme.of(context);
    final color = theme.colorScheme;
    Widget title(String text) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 10),
      child: Text(text, style: theme.textTheme.titleLarge),
    );
    Widget metric(String label, String value) => Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(label),
              ],
            ),
          ),
        ),
      ),
    );
    return FutureBuilder<Map>(
      future: data,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: reload,
              child: const Text('Retry statistics'),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final days = List<Map>.from(snapshot.requireData['days']);
        final access = snapshot.requireData['access'] == true;
        final today = days.last;
        final apps = List<Map>.from(today['apps']);
        final names = Map.from(snapshot.requireData['names'] ?? {});
        final used = {for (final app in apps) app['id']: app['ms'] as int};
        if (frequency) {
          apps.sort((a, b) => (b['opens'] as int).compareTo(a['opens']));
        }
        final field = focus || !access ? 'focus' : 'screen';
        final peak = days.map((d) => d[field] as int).fold<int>(1, math.max);
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Statistics',
                      style: theme.textTheme.headlineMedium,
                    ),
                  ),
                  IconButton(
                    onPressed: reload,
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Refresh',
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (!access)
                Card(
                  child: ListTile(
                    title: const Text('Enable usage access'),
                    subtitle: const Text(
                      'Unlock screen time and daily limits. Your data stays on this phone.',
                    ),
                    onTap: store.usageSettings,
                    trailing: const Icon(Icons.open_in_new),
                  ),
                ),
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        field == 'screen'
                            ? 'Screen time today'
                            : 'Focus time today',
                      ),
                      Text(
                        durationText(today[field]),
                        style: theme.textTheme.displaySmall?.copyWith(
                          color: color.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (final day in days)
                            Expanded(
                              child: Column(
                                children: [
                                  FittedBox(
                                    child: Text(
                                      durationText(day[field]),
                                      style: theme.textTheme.labelSmall,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Container(
                                    width: 20,
                                    height: 4 + 88 * (day[field] as int) / peak,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(8),
                                      color: day == today
                                          ? color.primary
                                          : color.secondaryContainer,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    weekdays[(day['day'] as int) - 1],
                                    style: theme.textTheme.labelSmall,
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      if (access) ...[
                        const SizedBox(height: 14),
                        SegmentedButton<bool>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(value: false, label: Text('Screen')),
                            ButtonSegment(value: true, label: Text('Focus')),
                          ],
                          selected: {focus},
                          onSelectionChanged: (v) =>
                              setState(() => focus = v.first),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  metric('Focus time', durationText(today['focus'])),
                  metric('Completed', '${today['completed']}'),
                ],
              ),
              Row(
                children: [
                  metric('Unlocks', '${today['unlocks']}'),
                  metric('Blocked attempts', '${today['attempts']}'),
                ],
              ),
              title('Daily limits'),
              if (limits.isNotEmpty)
                Card(
                  child: Column(
                    children: [
                      for (final entry in limits.entries)
                        ListTile(
                          title: Text(names[entry.key] ?? entry.key),
                          subtitle: Text(
                            access
                                ? '${durationText(math.max(0, entry.value * 60000 - (used[entry.key] ?? 0)))} left of ${lengthLabel(entry.value)}'
                                : 'Usage access required',
                          ),
                          trailing: const Icon(Icons.edit_outlined),
                          enabled: !store.protect && access,
                          onTap: () => editLimit(
                            entry.key,
                            names[entry.key] ?? entry.key,
                          ),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.timer_outlined),
                onPressed: store.protect
                    ? null
                    : access
                    ? addLimits
                    : store.usageSettings,
                label: Text(
                  store.protect
                      ? 'Locked during focus'
                      : access
                      ? 'Choose apps and limits'
                      : 'Open usage access',
                ),
              ),
              if (access) ...[
                title('Apps today'),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  selected: {frequency},
                  segments: const [
                    ButtonSegment(value: false, label: Text('Time')),
                    ButtonSegment(value: true, label: Text('Opens')),
                  ],
                  onSelectionChanged: (v) =>
                      setState(() => frequency = v.first),
                ),
                const SizedBox(height: 12),
                if (apps.isEmpty) const Text('No recorded app use yet.'),
                for (final app in apps)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(app['name']),
                    subtitle: LinearProgressIndicator(
                      value:
                          (app[frequency ? 'opens' : 'ms'] as int) /
                          math.max(
                            1,
                            apps.first[frequency ? 'opens' : 'ms'] as int,
                          ),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    trailing: Text(
                      frequency ? '${app['opens']}' : durationText(app['ms']),
                    ),
                  ),
                const Text(
                  'Estimates from Android foreground events. Some days may have incomplete history.',
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
