import 'package:flutter/material.dart';

import '../models.dart';
import '../state.dart';
import '../widgets.dart';

const _monthNames = ['Januar', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember'];

/// Monatsübersicht: Einnahmen, Ausgaben, Sparen und Ausgaben nach Kategorie.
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

  bool _inScope(Txn t) {
    if (t.date.year != _month.year || t.date.month != _month.month) return false;
    if (!_onlyMine) return true;
    final a = app.account(t.accountId);
    return a != null && (a.ownerId == app.userId || a.ownerName == 'Gemeinsam');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final txns = app.txns.where(_inScope).toList();

    var income = 0;
    var expense = 0;
    var saving = 0;
    final byGroup = <String, int>{};
    for (final t in txns) {
      final cat = app.category(t.categoryId);
      if (t.kind == 'income') {
        income += t.amount;
      } else if (t.kind == 'expense') {
        if (cat?.kind == 'saving') {
          saving += t.amount;
        } else {
          expense += t.amount;
        }
        final parent = cat == null ? null : app.category(cat.parentId);
        final key = parent?.label ?? cat?.label ?? 'Ohne Kategorie';
        byGroup[key] = (byGroup[key] ?? 0) + t.amount;
      } else if (t.kind == 'transfer' && cat?.kind == 'saving') {
        saving += t.amount;
      }
    }
    final groups = byGroup.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final maxGroup = groups.isEmpty ? 1 : groups.first.value;
    final rest = income - expense - saving;
    final rate = income > 0 ? ((income - expense) / income * 100).round() : null;

    // Fällige Daueraufträge in diesem Monat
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
                child: Text('${_monthNames[_month.month - 1]} ${_month.year}',
                    textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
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
              _Stat('Einnahmen', income, Colors.green.shade700),
              _Stat('Ausgaben', expense, theme.colorScheme.error),
              _Stat('Gespart', saving, theme.colorScheme.primary),
              _Stat('Übrig', rest, rest < 0 ? theme.colorScheme.error : theme.colorScheme.onSurface),
            ],
          ),
          if (rate != null) ...[
            const SizedBox(height: 8),
            Text(app.discreet ? 'Sparquote: •••' : 'Sparquote: $rate %', style: theme.textTheme.bodyMedium),
          ],
          const SizedBox(height: 24),
          Text('Ausgaben nach Kategorie', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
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
