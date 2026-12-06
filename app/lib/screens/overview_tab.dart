import 'package:flutter/material.dart';

import '../calc.dart';
import '../format.dart';
import '../models.dart';
import '../state.dart';
import '../widgets.dart';
import 'budgets_screen.dart';
import 'invoices_screen.dart';
import 'recurring_screen.dart';
import 'reserves_screen.dart';
import 'shared_screen.dart';
import 'stats_screen.dart';

const monthNames = ['Januar', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember'];

/// Monatsübersicht: Einnahmen, Ausgaben, Sparen, Budgets und Ausgaben nach Kategorie.
class OverviewTab extends StatefulWidget {
  const OverviewTab({super.key});
  @override
  State<OverviewTab> createState() => _OverviewTabState();
}

class _OverviewTabState extends State<OverviewTab> {
  late DateTime _month;
  bool _onlyMine = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
  }

  void _shift(int delta) => setState(() => _month = DateTime(_month.year, _month.month + delta));

  bool _inScope(Txn t) => inMonth(t, _month.year, _month.month) && (!_onlyMine || isMine(t));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final txns = app.txns.where(_inScope).toList();
    final totals = totalsFor(txns);
    final groups = expensesByGroup(txns);
    final maxGroup = groups.isEmpty ? 1 : groups.first.value;
    final budgets = budgetStatus(_month.year, _month.month);
    final budgetLeft = budgets.fold<int>(0, (s, b) => s + b.left);
    final split = incomeSplit(txns);
    final upcoming = app.recurring
        .where((r) => r.active && r.nextDate.year == _month.year && r.nextDate.month == _month.month)
        .toList();

    return RefreshIndicator(
      onRefresh: app.loadAll,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          if (app.prefs.getBool('checklistHidden') != true) _StartChecklist(onHide: () async {
            await app.prefs.setBool('checklistHidden', true);
            setState(() {});
          }),
          if (app.openInvoices.isNotEmpty) Builder(builder: (context) {
            final open = app.openInvoices;
            final next = open.first;
            final today = dateOnly(DateTime.now());
            final overdue = open.where((d) => d.dueDate != null && d.dueDate!.isBefore(today)).length;
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              color: overdue > 0 ? theme.colorScheme.errorContainer : null,
              child: ListTile(
                leading: Icon(overdue > 0 ? Icons.priority_high : Icons.description_outlined),
                title: Text('${open.length} offene Rechnung${open.length == 1 ? '' : 'en'}${overdue > 0 ? ', $overdue überfällig' : ''}'),
                subtitle: Text(next.dueDate == null ? next.creditor : 'nächste: ${next.creditor}, fällig ${dayLabel(next.dueDate!)}'),
                trailing: Money(open.fold<int>(0, (s, d) => s + d.amount)),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const InvoicesScreen())),
              ),
            );
          }),
          Row(
            children: [
              IconButton(onPressed: () => _shift(-1), icon: const Icon(Icons.chevron_left)),
              Expanded(
                child: Text('${monthNames[_month.month - 1]} ${_month.year}', textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
              ),
              IconButton(onPressed: () => _shift(1), icon: const Icon(Icons.chevron_right)),
            ],
          ),
          Center(
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Haushalt')),
                ButtonSegment(value: true, label: Text('Meine')),
              ],
              selected: {_onlyMine},
              onSelectionChanged: (s) => setState(() => _onlyMine = s.first),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _Stat('Einnahmen', totals.income, Colors.green.shade700),
              _Stat('Ausgaben', totals.expense, theme.colorScheme.error),
              _Stat('Gespart', totals.saving, theme.colorScheme.primary),
              _Stat('Übrig', totals.rest, totals.rest < 0 ? theme.colorScheme.error : theme.colorScheme.onSurface),
            ],
          ),
          if (totals.savingRate != null) ...[
            const SizedBox(height: 8),
            Text(app.discreet ? 'Sparquote: •••' : 'Sparquote: ${totals.savingRate} %', style: theme.textTheme.bodyMedium),
          ],
          if (split.extra > 0) ...[
            const SizedBox(height: 16),
            Card(
              color: theme.colorScheme.secondaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    const Icon(Icons.auto_awesome, size: 18),
                    const SizedBox(width: 6),
                    Expanded(child: Text('Extra-Einnahmen', style: theme.textTheme.titleSmall)),
                    Money(split.extra, style: theme.textTheme.titleSmall),
                  ]),
                  const SizedBox(height: 4),
                  Text(
                    app.discreet
                        ? 'Zulagen, De-Icing, Bonus, 13. Lohn'
                        : split.extraByCategory.entries.map((e) => '${e.key} ${chf(e.value)}').join(' · '),
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  Text('Tipp: Extras gar nicht erst ins Budget einplanen, sondern direkt sparen – z. B. aufs Sparkonto oder in die Säule 3a.',
                      style: theme.textTheme.bodySmall),
                ]),
              ),
            ),
          ],
          const SizedBox(height: 24),
          Row(children: [
            Expanded(child: Text('Budgets', style: theme.textTheme.titleMedium)),
            TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BudgetsScreen())),
              child: Text(budgets.isEmpty ? 'Einrichten' : 'Alle'),
            ),
          ]),
          if (budgets.isNotEmpty) ...[
            Row(children: [
              const Expanded(child: Text('Noch verfügbar')),
              Money(budgetLeft, style: theme.textTheme.titleMedium, color: budgetLeft < 0 ? theme.colorScheme.error : null),
            ]),
            for (final b in budgets.take(5))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    if (b.ratio >= 0.8)
                      Padding(padding: const EdgeInsets.only(right: 4), child: Icon(Icons.warning_amber, size: 16, color: budgetColor(context, b.ratio))),
                    Expanded(child: Text(app.category(b.budget.categoryId)?.label ?? '?', overflow: TextOverflow.ellipsis)),
                    Text('${(b.ratio * 100).round()} %  ', style: theme.textTheme.bodySmall),
                    Money(b.spent, color: budgetColor(context, b.ratio)),
                    const Text(' / '),
                    Money(b.budget.amount),
                  ]),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(value: b.ratio.clamp(0.0, 1.0).toDouble(), minHeight: 8, color: budgetColor(context, b.ratio)),
                  ),
                ]),
              ),
          ] else
            const Text('Lege Monatsbudgets fest, dann siehst du hier, wie viel noch übrig ist.'),
          const SizedBox(height: 24),
          Row(children: [
            Expanded(child: Text('Ausgaben nach Kategorie', style: theme.textTheme.titleMedium)),
            TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StatsScreen())),
              child: const Text('Statistiken'),
            ),
          ]),
          if (groups.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Text('Keine Ausgaben in diesem Monat.')),
          for (final g in groups)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Expanded(child: Text(g.key, overflow: TextOverflow.ellipsis)),
                    Money(g.value),
                  ]),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(value: g.value / maxGroup, minHeight: 8),
                  ),
                ],
              ),
            ),
          if (upcoming.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text('Noch fällige Daueraufträge', style: theme.textTheme.titleMedium),
            for (final r in upcoming)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.repeat),
                title: Text(r.name),
                subtitle: Text('am ${r.nextDate.day}.${r.nextDate.month}.'),
                trailing: Money(r.amount),
              ),
          ],
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  const _Stat(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 170,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: theme.textTheme.labelLarge),
              const SizedBox(height: 4),
              Money(value, style: theme.textTheme.titleLarge, color: color),
            ],
          ),
        ),
      ),
    );
  }
}


/// Start-Checkliste bis alles für den 1. Januar eingerichtet ist.
class _StartChecklist extends StatelessWidget {
  final VoidCallback onHide;
  const _StartChecklist({required this.onHide});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final own = app.accounts.where((a) => a.ownerId == app.userId || a.ownerName == 'Gemeinsam');
    final members = ((app.household?['members'] as List?) ?? const []).length;
    final items = <(bool, String, String, Widget?)>[
      (own.where((a) => a.openingBalance != 0).length >= 2, 'Startsalden eintragen', 'Tab Konten → Konto antippen → ⋮ → Startsaldo', null),
      ((app.profiles[app.userName]?['net'] ?? 0) > 0, 'Einkommen erfassen', 'Nettolohn und Anzahl Löhne', const SharedScreen()),
      (app.recurring.isNotEmpty, 'Daueraufträge erfassen', 'z. B. Hauptkonto → RS Rechnungen', const RecurringScreen()),
      (app.reserves.isNotEmpty, 'Rückstellungen übernehmen', 'Ein Tipp übernimmt alle Posten aus der Master-Datei', const ReservesScreen()),
      (app.budgets.isNotEmpty, 'Budgets festlegen', 'z. B. Lebensmittel, Restaurants, Freizeit', const BudgetsScreen()),
      (members > 1, 'Ilenia hinzufügen', 'Gemeinsam → Person hinzufügen', const SharedScreen()),
    ];
    final done = items.where((i) => i.$1).length;
    if (done == items.length) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('Startklar für den 1. Januar ($done/${items.length})', style: theme.textTheme.titleMedium)),
            TextButton(onPressed: onHide, child: const Text('Ausblenden')),
          ]),
          const SizedBox(height: 4),
          ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: done / items.length, minHeight: 6)),
          const SizedBox(height: 4),
          for (final i in items)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(i.$1 ? Icons.check_circle : Icons.radio_button_unchecked, color: i.$1 ? Colors.green.shade700 : theme.colorScheme.outline),
              title: Text(i.$2, style: i.$1 ? const TextStyle(decoration: TextDecoration.lineThrough) : null),
              subtitle: i.$1 ? null : Text(i.$3),
              trailing: i.$4 == null || i.$1 ? null : const Icon(Icons.chevron_right),
              onTap: i.$4 == null || i.$1 ? null : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => i.$4!)),
            ),
        ]),
      ),
    );
  }
}
