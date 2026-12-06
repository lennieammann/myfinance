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

/// Auswahlliste als Bottom-Sheet (für Konten und Kategorien).
Future<T?> pickFrom<T>(BuildContext context, String title, List<PickOption<T>> options, {T? selected}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) {
      final children = <Widget>[];
      String? lastGroup;
      for (final o in options) {
        if (o.group != null && o.group != lastGroup) {
          lastGroup = o.group;
          children.add(Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(o.group!, style: Theme.of(ctx).textTheme.labelLarge?.copyWith(color: Theme.of(ctx).colorScheme.primary)),
          ));
        }
        children.add(ListTile(
          title: Text(o.title),
          subtitle: o.subtitle == null || o.subtitle!.isEmpty ? null : Text(o.subtitle!),
          trailing: o.value == selected ? Icon(Icons.check, color: Theme.of(ctx).colorScheme.primary) : null,
          onTap: () => Navigator.of(ctx).pop(o.value),
        ));
      }
      return SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.75,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(title, style: Theme.of(ctx).textTheme.titleLarge),
            ),
            Expanded(child: ListView(children: children)),
          ],
        ),
      );
    },
  );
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
