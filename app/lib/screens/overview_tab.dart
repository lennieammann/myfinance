import 'package:flutter/material.dart';

import '../calc.dart';
import '../format.dart';
import '../models.dart';
import '../state.dart';
import '../widgets.dart';
import 'budgets_screen.dart';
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
                    Expanded(child: Text(app.category(b.budget.categoryId)?.label ?? '?', overflow: TextOverflow.ellipsis)),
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
