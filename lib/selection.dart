import 'package:flutter/material.dart';
import 'model.dart';

class ModePicker extends StatelessWidget {
  const ModePicker(this.choice, this.changed, {super.key});
  final Choice choice;
  final VoidCallback changed;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SegmentedButton<bool>(
        segments: const [
          ButtonSegment(
            value: false,
            icon: Icon(Icons.grid_view_rounded),
            label: Text('Block apps'),
          ),
          ButtonSegment(
            value: true,
            icon: Icon(Icons.phonelink_lock_rounded),
            label: Text('Full phone'),
          ),
        ],
        showSelectedIcon: false,
        selected: {choice.full},
        onSelectionChanged: (v) {
          choice.full = v.first;
          changed();
        },
      ),
      const SizedBox(height: 12),
      Card(
        child: ListTile(
          leading: Icon(
            choice.full ? Icons.check_circle_outline : Icons.block_rounded,
          ),
          title: Text(choice.full ? 'Allowed apps' : 'Apps to block'),
          subtitle: Text(
            choice.selected.isEmpty
                ? (choice.full ? 'Essentials only' : 'Choose your distractions')
                : '${choice.selected.length} selected',
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () async {
            final result = await Navigator.push<Set<String>>(
              context,
              MaterialPageRoute(
                builder: (_) => AppPicker(choice.full, choice.selected),
              ),
            );
            if (result != null && context.mounted) {
              if (choice.full) {
                choice.allowed = result;
              } else {
                choice.blocked = result;
              }
              changed();
            }
          },
        ),
      ),
      if (choice.full)
        const Padding(
          padding: EdgeInsets.only(top: 10),
          child: Text(
            'Home shows your allowed apps during focus. Calls and Android settings remain available.',
          ),
        ),
    ],
  );
}

class AppPicker extends StatefulWidget {
  const AppPicker(this.full, this.initial, {this.title, super.key});
  final String? title;
  final bool full;
  final Set<String> initial;
  @override
  State<AppPicker> createState() => _AppPickerState();
}

class _AppPickerState extends State<AppPicker> {
  late final selected = {...widget.initial};
  String query = '';
  late Future<List<InstalledApp>> apps = load();

  Future<List<InstalledApp>> load() async {
    final raw = await channel.invokeListMethod<Map>('apps', widget.full) ?? [];
    final list = raw.map(InstalledApp.new).toList();
    selected.retainAll(list.map((a) => a.id));
    return list;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.title ?? (widget.full ? 'Allowed apps' : 'Apps to block'),
      ),
    ),
    body: SafeArea(
      child: FutureBuilder<List<InstalledApp>>(
        future: apps,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: TextButton(
                onPressed: () => setState(() {
                  apps = load();
                }),
                child: const Text('Could not load apps. Retry'),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final all = snapshot.requireData;
          final visible = all
              .where(
                (a) =>
                    a.name.toLowerCase().contains(query) ||
                    a.id.contains(query),
              )
              .toList();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Search apps',
                  ),
                  onChanged: (v) => setState(() {
                    query = v.toLowerCase().trim();
                  }),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    TextButton(
                      onPressed: () =>
                          setState(() => selected.addAll(all.map((a) => a.id))),
                      child: const Text('Select all'),
                    ),
                    TextButton(
                      onPressed: () => setState(selected.clear),
                      child: const Text('Clear all'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: visible.isEmpty
                    ? const Center(child: Text('No eligible apps found'))
                    : ListView.builder(
                        itemCount: visible.length,
                        itemBuilder: (context, i) {
                          final app = visible[i];
                          return CheckboxListTile(
                            secondary: app.icon == null
                                ? const Icon(Icons.apps)
                                : Image.memory(
                                    app.icon!,
                                    width: 38,
                                    height: 38,
                                  ),
                            title: Text(app.name),
                            subtitle: app.protected
                                ? const Text('Always available · add shortcut')
                                : null,
                            value: selected.contains(app.id),
                            onChanged: (v) => setState(() {
                              if (v == true) {
                                selected.add(app.id);
                              } else {
                                selected.remove(app.id);
                              }
                            }),
                          );
                        },
                      ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context, selected),
                    child: Text('Done  (${selected.length})'),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String action,
  String explanation,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(explanation),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
