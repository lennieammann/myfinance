import 'package:flutter/material.dart';

import '../models.dart';
import '../state.dart';
import '../widgets.dart';

/// Kategorien anlegen, umbenennen und ausblenden.
class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  static const _kinds = {'expense': 'Ausgaben', 'income': 'Einnahmen', 'saving': 'Sparen', 'deduction': 'Lohnabzüge'};

  /// Nächste freie Nummer, z. B. «13.5» unter «13» oder «15» als neue Gruppe.
  String _nextCode(Kategorie? parent) {
    if (parent == null) {
      var max = 0;
      for (final c in app.categories.where((c) => c.parentId.isEmpty)) {
        max = [max, int.tryParse(c.code) ?? 0].reduce((a, b) => a > b ? a : b);
      }
      return '${max + 1}';
    }
    var max = 0;
    for (final c in app.categories.where((c) => c.parentId == parent.id)) {
      final sub = int.tryParse(c.code.split('.').last) ?? 0;
      if (sub > max) max = sub;
    }
    return '${parent.code}.${max + 1}';
  }

  Future<void> _edit(BuildContext context, {Kategorie? cat, Kategorie? parent}) async {
    final name = TextEditingController(text: cat?.name ?? '');
    var kind = cat?.kind ?? parent?.kind ?? 'expense';
    var archived = cat?.archived ?? false;
    final isGroup = cat == null ? parent == null : cat.parentId.isEmpty;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(cat != null ? 'Kategorie bearbeiten' : (isGroup ? 'Neue Gruppe' : 'Neue Kategorie in «${parent!.name}»')),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'Name', border: OutlineInputBorder())),
            if (isGroup && cat == null) ...[
              const SizedBox(height: 12),
              PickerField(
                label: 'Art',
                value: _kinds[kind],
                icon: Icons.swap_vert,
                onTap: () async {
                  final v = await pickFrom<String>(ctx, 'Art', [for (final e in _kinds.entries) PickOption(e.key, e.value)], selected: kind);
                  if (v != null) setLocal(() => kind = v);
                },
              ),
            ],
            if (cat != null)
              SwitchListTile(
                value: archived,
                onChanged: (v) => setLocal(() => archived = v),
                title: const Text('Ausblenden'),
                subtitle: const Text('Bei neuen Buchungen nicht mehr anbieten. Bestehende Buchungen bleiben.'),
                contentPadding: EdgeInsets.zero,
              ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Speichern')),
          ],
        ),
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    try {
      if (cat != null) {
        await app.saveCategory(cat.id, {'name': name.text.trim(), 'archived': archived});
      } else {
        final maxSort = app.categories.fold<int>(0, (m, c) => c.sort > m ? c.sort : m);
        await app.saveCategory(null, {
          'code': _nextCode(parent),
          'name': name.text.trim(),
          'kind': kind,
          'parent': parent?.id ?? '',
          'cost_type': 'variable',
          'sort': maxSort + 1,
        });
      }
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final theme = Theme.of(context);
        final groups = app.categories.where((c) => c.parentId.isEmpty).toList();
        return Scaffold(
          appBar: AppBar(title: const Text('Kategorien')),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.only(bottom: 96),
                children: [
                  for (final g in groups) ...[
                    ListTile(
                      title: Text(g.label, style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary)),
                      subtitle: Text(_kinds[g.kind] ?? ''),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(icon: const Icon(Icons.add), tooltip: 'Kategorie hinzufügen', onPressed: () => _edit(context, parent: g)),
                        IconButton(icon: const Icon(Icons.edit_outlined), tooltip: 'Umbenennen', onPressed: () => _edit(context, cat: g)),
                      ]),
                    ),
                    for (final c in app.categories.where((c) => c.parentId == g.id))
                      ListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.only(left: 32, right: 16),
                        title: Text(c.label, style: c.archived ? TextStyle(color: theme.disabledColor) : null),
                        subtitle: c.archived ? const Text('ausgeblendet') : null,
                        trailing: const Icon(Icons.edit_outlined, size: 18),
                        onTap: () => _edit(context, cat: c),
                      ),
                    const Divider(),
                  ],
                ],
              ),
            ),
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _edit(context),
            icon: const Icon(Icons.create_new_folder_outlined),
            label: const Text('Neue Gruppe'),
          ),
        );
      },
    );
  }
}
