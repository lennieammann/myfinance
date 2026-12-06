import 'package:flutter/material.dart';

import 'format.dart';
import 'state.dart';

/// Betrag in CHF, respektiert den Diskret-Modus.
class Money extends StatelessWidget {
  final int rappen;
  final bool sign;
  final TextStyle? style;
  final Color? color;
  const Money(this.rappen, {super.key, this.sign = false, this.style, this.color});

  @override
  Widget build(BuildContext context) {
    final text = app.discreet ? '•••••' : chf(rappen, sign: sign);
    return Text(
      text,
      style: (style ?? Theme.of(context).textTheme.bodyLarge)?.copyWith(
        color: color,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

class PickOption<T> {
  final T value;
  final String title;
  final String? subtitle;
  final String? group;
  const PickOption(this.value, this.title, {this.subtitle, this.group});
}

/// Auswahlliste als Bottom-Sheet (für Konten und Kategorien), ab 10 Einträgen mit Suchfeld.
Future<T?> pickFrom<T>(BuildContext context, String title, List<PickOption<T>> options, {T? selected}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _PickSheet<T>(title: title, options: options, selected: selected),
  );
}

class _PickSheet<T> extends StatefulWidget {
  final String title;
  final List<PickOption<T>> options;
  final T? selected;
  const _PickSheet({super.key, required this.title, required this.options, this.selected});
  @override
  State<_PickSheet<T>> createState() => _PickSheetState<T>();
}

class _PickSheetState<T> extends State<_PickSheet<T>> {
  final _query = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final q = _query.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.options
        : widget.options
            .where((o) => '${o.title} ${o.subtitle ?? ''} ${o.group ?? ''}'.toLowerCase().contains(q))
            // Bei einer Suche keine Doppelten aus «Zuletzt verwendet»
            .where((o) => o.group != 'Zuletzt verwendet')
            .toList();
    final children = <Widget>[];
    String? lastGroup;
    for (final o in filtered) {
      if (o.group != null && o.group != lastGroup) {
        lastGroup = o.group;
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(o.group!, style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary)),
        ));
      }
      children.add(ListTile(
        title: Text(o.title),
        subtitle: o.subtitle == null || o.subtitle!.isEmpty ? null : Text(o.subtitle!),
        trailing: o.value == widget.selected ? Icon(Icons.check, color: theme.colorScheme.primary) : null,
        onTap: () => Navigator.of(context).pop(o.value),
      ));
    }
    if (children.isEmpty) children.add(const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Nichts gefunden.'))));
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(widget.title, style: theme.textTheme.titleLarge),
            ),
            if (widget.options.length >= 10)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  controller: _query,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(hintText: 'Suchen …', prefixIcon: Icon(Icons.search), border: OutlineInputBorder(), isDense: true),
                ),
              ),
            Expanded(child: ListView(children: children)),
          ],
        ),
      ),
    );
  }
}

/// Kontoauswahl: eigene und gemeinsame Konten zuerst, die der anderen Person danach.
List<PickOption<String>> accountOptions({String? emptyLabel}) {
  final mine = <PickOption<String>>[];
  final shared = <PickOption<String>>[];
  final others = <PickOption<String>>[];
  for (final a in app.activeAccounts) {
    if (a.ownerName == 'Gemeinsam') {
      shared.add(PickOption(a.id, a.name, subtitle: a.bank, group: 'Gemeinsam'));
    } else if (a.ownerId == app.userId) {
      mine.add(PickOption(a.id, a.name, subtitle: a.bank, group: 'Meine Konten'));
    } else {
      others.add(PickOption(a.id, a.name, subtitle: a.bank, group: a.ownerName.isEmpty ? 'Weitere' : a.ownerName));
    }
  }
  return [if (emptyLabel != null) PickOption('', emptyLabel), ...mine, ...shared, ...others];
}

/// Feld, das wie ein Formularfeld aussieht und beim Antippen eine Auswahl öffnet.
class PickerField extends StatelessWidget {
  final String label;
  final String? value;
  final IconData icon;
  final VoidCallback onTap;
  const PickerField({super.key, required this.label, required this.value, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          suffixIcon: const Icon(Icons.expand_more),
          border: const OutlineInputBorder(),
        ),
        isEmpty: value == null || value!.isEmpty,
        child: Text(value ?? '', overflow: TextOverflow.ellipsis),
      ),
    );
  }
}

void showError(BuildContext context, Object e) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
}

IconData kindIcon(String kind) => switch (kind) {
      'income' => Icons.south_west,
      'transfer' => Icons.swap_horiz,
      _ => Icons.north_east,
    };

String accountTypeLabel(String t) => switch (t) {
      'giro' => 'Privatkonto',
      'savings' => 'Sparkonto',
      'credit_card' => 'Kreditkarte',
      'cash' => 'Bargeld',
      'pillar3a' => 'Säule 3a',
      'depot' => 'Depot',
      'crypto' => 'Krypto',
      'loan' => 'Kredit',
      _ => 'Konto',
    };
