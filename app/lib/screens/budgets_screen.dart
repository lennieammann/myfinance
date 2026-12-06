import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../calc.dart';
import '../format.dart';
import '../models.dart';
import '../state.dart';
import '../widgets.dart';

Color budgetColor(BuildContext context, double ratio) {
  final cs = Theme.of(context).colorScheme;
  if (ratio >= 1) return cs.error;
  if (ratio >= 0.8) return Colors.orange.shade700;
  return cs.primary;
}

class BudgetsScreen extends StatelessWidget {
  const BudgetsScreen({super.key});

  Future<void> _edit(BuildContext context, {Budget? budget}) async {
    var categoryId = budget?.categoryId ?? '';
    final ctrl = TextEditingController(text: budget == null ? '' : rappenToInput(budget.amount));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(budget == null ? 'Neues Budget' : 'Budget ändern'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            PickerField(
              label: 'Kategorie',
              value: app.category(categoryId)?.label,
              icon: Icons.category_outlined,
              onTap: budget != null
                  ? () {}
                  : () async {
                      final options = [
                        for (final c in app.categories.where((c) => c.kind == 'expense' && !c.archived))
                          PickOption(c.id, c.label, subtitle: c.parentId.isEmpty ? 'ganze Gruppe' : null),
                      ];
                      final v = await pickFrom<String>(ctx, 'Kategorie', options, selected: categoryId);
                      if (v != null) setLocal(() => categoryId = v);
                    },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r"[0-9.,'’]"))],
              decoration: const InputDecoration(labelText: 'Betrag pro Monat', prefixText: 'CHF  ', border: OutlineInputBorder()),
            ),
          ]),
          actions: [
            if (budget != null)
              TextButton(
                onPressed: () async {
                  Navigator.pop(ctx, false);
                  await app.deleteBudget(budget.id);
                },
                child: const Text('Löschen'),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Speichern')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final amount = parseRappen(ctrl.text);
    if (categoryId.isEmpty || amount == null || amount <= 0) {
      if (context.mounted) showError(context, 'Bitte Kategorie und Betrag angeben.');
      return;
    }
    try {
      await app.saveBudget(budget?.id, categoryId, amount);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final now = DateTime.now();
        final status = budgetStatus(now.year, now.month);
        final total = status.fold<int>(0, (s, b) => s + b.budget.amount);
        final spent = status.fold<int>(0, (s, b) => s + b.spent);
        final theme = Theme.of(context);
        return Scaffold(
          appBar: AppBar(title: const Text('Budgets')),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  Text('Diesen Monat', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Row(children: [
                    const Expanded(child: Text('Verbraucht / Budget total')),
                    Money(spent),
                    const Text('  /  '),
                    Money(total),
                  ]),
                  const SizedBox(height: 4),
                  Row(children: [
                    const Expanded(child: Text('Noch verfügbar')),
                    Money(total - spent, style: theme.textTheme.titleMedium, color: total - spent < 0 ? theme.colorScheme.error : null),
                  ]),
                  const Divider(height: 32),
                  if (status.isEmpty) const Text('Noch keine Budgets. Lege für deine wichtigsten Kategorien ein Monatsbudget fest.'),
                  for (final s in status)
                    InkWell(
                      onTap: () => _edit(context, budget: s.budget),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Row(children: [
                            if (s.ratio >= 0.8)
                              Padding(padding: const EdgeInsets.only(right: 4), child: Icon(Icons.warning_amber, size: 18, color: budgetColor(context, s.ratio))),
                            Expanded(child: Text(app.category(s.budget.categoryId)?.label ?? '?')),
                            Text('${(s.ratio * 100).round()} %  ', style: theme.textTheme.bodySmall),
                            Money(s.spent, color: budgetColor(context, s.ratio)),
                            const Text(' / '),
                            Money(s.budget.amount),
                          ]),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: s.ratio.clamp(0.0, 1.0).toDouble(),
                              minHeight: 8,
                              color: budgetColor(context, s.ratio),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            app.discreet
                                ? ''
                                : (s.left >= 0 ? 'noch ${chf(s.left)} übrig' : '${chf(-s.left)} überschritten'),
                            style: theme.textTheme.bodySmall,
                          ),
                        ]),
                      ),
                    ),
                ],
              ),
            ),
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _edit(context),
            icon: const Icon(Icons.add),
            label: const Text('Budget'),
          ),
        );
      },
    );
  }
}
