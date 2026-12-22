import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'logo.dart';
import 'model.dart';
import 'selection.dart';

const explanation =
    'LockIn uses Android Accessibility to detect which app opens, cover blocked apps and take you Home when you tap the button. It does not retrieve screen contents or log keystrokes.';
const privacy =
    'Your choices stay on this phone. No accounts, ads or internet access. You can turn the service off at any time.';

class Welcome extends StatelessWidget {
  const Welcome({super.key});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final store = context.watch<FocusStore>();
    void done() {
      store.config.welcomed = true;
      store.save();
    }

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(28),
              children: [
                const Align(
                  alignment: Alignment.centerLeft,
                  child: LockInLogo(76),
                ),
                const SizedBox(height: 30),
                Text(
                  'Welcome to LockIn',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Make room for focus. Choose a few apps to pause or keep only the essentials.',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 24),
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      '$explanation\n\n$privacy',
                      style: TextStyle(height: 1.55),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'In Accessibility, select LockIn and turn on Use LockIn. Then come back here.',
                ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: store.connected ? done : store.permissions,
                  child: Text(
                    store.connected ? 'Get started' : 'Open Accessibility',
                  ),
                ),
                if (!store.connected)
                  TextButton(
                    onPressed: done,
                    child: const Text('Set up later'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class Settings extends StatelessWidget {
  const Settings({super.key});
  Future<void> reminder(BuildContext context, FocusStore store) async {
    var text = store.config.message;
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Focus reminder'),
        content: TextFormField(
          initialValue: text,
          maxLines: 4,
          maxLength: 180,
          onChanged: (v) => text = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, defaultMessage),
            child: const Text('Default'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (value != null) {
      store.config.message = value.isEmpty ? defaultMessage : value;
      store.save();
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<FocusStore>();
    final c = store.config;
    final theme = Theme.of(context);
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(2, 24, 0, 10),
      child: Text(text, style: theme.textTheme.titleMedium),
    );
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Settings', style: theme.textTheme.headlineMedium),
        heading('Android permission'),
        Card(
          child: ListTile(
            leading: Icon(
              store.connected
                  ? Icons.verified_outlined
                  : Icons.warning_amber_rounded,
            ),
            title: const Text('Accessibility service'),
            subtitle: Text(
              store.connected ? 'Connected' : 'Off · tap to enable',
            ),
            trailing: const Icon(Icons.open_in_new_rounded),
            onTap: store.permissions,
          ),
        ),
        const SizedBox(height: 10),
        const Text(explanation),
        heading('Appearance'),
        SegmentedButton<ThemeMode>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: ThemeMode.system, label: Text('System')),
            ButtonSegment(value: ThemeMode.light, label: Text('Light')),
            ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
          ],
          selected: {c.theme},
          onSelectionChanged: (v) {
            c.theme = v.first;
            store.save();
          },
        ),
        heading('Focus preferences'),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.format_quote_rounded),
                title: const Text('Focus reminder'),
                subtitle: Text(c.message),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => reminder(context, store),
              ),
              const Divider(height: 1, indent: 16, endIndent: 16),
              ListTile(
                leading: const Icon(Icons.check_circle_outline),
                title: const Text('Full phone exceptions'),
                subtitle: Text(
                  c.running && c.full
                      ? 'End focus to change this list'
                      : 'Quick block · ${c.allowed.length} allowed',
                ),
                trailing: const Icon(Icons.chevron_right),
                enabled: !c.running || !c.full,
                onTap: () async {
                  final result = await Navigator.push<Set<String>>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AppPicker(true, c.allowed),
                    ),
                  );
                  if (result != null) {
                    c.allowed = result;
                    store.save();
                  }
                },
              ),
            ],
          ),
        ),
        heading('About LockIn · 1.0.1'),
        const Text(privacy),
        const SizedBox(height: 12),
        TextButton(
          onPressed: () async {
            if (!await confirm(
              context,
              'Reset LockIn?',
              'Reset',
              'End focus and delete all schedules, selections and preferences. Android permissions stay unchanged.',
            )) {
              return;
            }
            final clean = Config();
            c
              ..minutes = clean.minutes
              ..until = 0
              ..theme = clean.theme
              ..message = clean.message
              ..welcomed = false
              ..full = false
              ..blocked.clear()
              ..allowed.clear()
              ..schedules.clear();
            store.save();
          },
          child: Text(
            'Reset app data',
            style: TextStyle(color: theme.colorScheme.error),
          ),
        ),
      ],
    );
  }
}
