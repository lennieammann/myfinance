import 'package:flutter/material.dart';

import '../calc.dart';
import '../export/exporters.dart';
import '../export/save_file.dart';
import '../format.dart';
import '../state.dart';
import '../widgets.dart';

/// Statistiken: Monatsverlauf, Vorjahresvergleich, Top-Händler, Export.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  int _year = DateTime.now().year;
  bool _onlyMine = false;
  bool _busy = false;

  Future<void> _export(String format, {int? month}) async {
    setState(() => _busy = true);
    try {
      final r = Report(_year, month: month, onlyMine: _onlyMine);
      switch (format) {
        case 'xlsx':
          await saveBytes(buildXlsx(r), '${r.fileStem}.xlsx', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
        case 'csv':
          await saveBytes(buildCsv(r), '${r.fileStem}.csv', 'text/csv');
        case 'pdf':
          await saveBytes(await buildPdf(r), '${r.fileStem}.pdf', 'application/pdf');
        case 'pptx':
          await saveBytes(await buildPptx(r), '${r.fileStem}.pptx', 'application/vnd.openxmlformats-officedocument.presentationml.presentation');
      }
    } catch (e) {
      if (mounted) showError(context, 'Export fehlgeschlagen: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportDialog() async {
    int? month;
    var format = 'xlsx';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Exportieren'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PickerField(
              label: 'Zeitraum',
              value: month == null ? 'Ganzes Jahr $_year' : '${monthLong[month! - 1]} $_year',
              icon: Icons.date_range,
              onTap: () async {
                final v = await pickFrom<int>(ctx, 'Zeitraum', [
                  PickOption(0, 'Ganzes Jahr $_year'),
                  for (var m = 1; m <= 12; m++) PickOption(m, '${monthLong[m - 1]} $_year'),
                ], selected: month ?? 0);
                if (v != null) setLocal(() => month = v == 0 ? null : v);
              },
            ),
            const SizedBox(height: 12),
            for (final f in const [
              ('xlsx', 'Excel', 'Übersicht, Monate, alle Buchungen, Konten'),
              ('pptx', 'PowerPoint', 'Rückblick mit Kennzahlen und Diagrammen'),
              ('pdf', 'PDF', 'Bericht zum Ausdrucken'),
              ('csv', 'CSV', 'Alle Buchungen als Tabelle'),
            ])
              ListTile(
                leading: Icon(format == f.$1 ? Icons.radio_button_checked : Icons.radio_button_unchecked),
                onTap: () => setLocal(() => format = f.$1),
                title: Text(f.$2),
                subtitle: Text(f.$3),
                contentPadding: EdgeInsets.zero,
              ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Exportieren')),
          ],
        ),
      ),
    );
    if (ok == true) await _export(format, month: month);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = Report(_year, onlyMine: _onlyMine);
    final prev = Report(_year - 1, onlyMine: _onlyMine);
    final maxV = r.months.fold<int>(1, (m, t) => [m, t.income, t.expense + t.saving].reduce((a, b) => a > b ? a : b));

    // Vorjahresvergleich pro Oberkategorie (bis zum gleichen Monat)
    final now = DateTime.now();
    final untilMonth = _year == now.year ? now.month : 12;
    bool ytd(int y, DateTime d) => d.year == y && d.month <= untilMonth;
    final cur = {for (final g in expensesByGroup(app.txns.where((t) => ytd(_year, t.date) && (!_onlyMine || isMine(t))))) g.key: g.value};
    final old = {for (final g in expensesByGroup(app.txns.where((t) => ytd(_year - 1, t.date) && (!_onlyMine || isMine(t))))) g.key: g.value};
    final keys = {...cur.keys, ...old.keys}.toList()..sort((a, b) => (cur[b] ?? 0).compareTo(cur[a] ?? 0));

    // Top-Händler
    final payees = <String, int>{};
    for (final t in r.txns) {
      if (t.kind == 'expense' && t.payee.isNotEmpty) payees[t.payee] = (payees[t.payee] ?? 0) + t.amount;
    }
    final topPayees = payees.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Statistiken'),
        actions: [
          IconButton(onPressed: _busy ? null : _exportDialog, icon: const Icon(Icons.ios_share), tooltip: 'Exportieren'),
        ],
        bottom: _busy ? const PreferredSize(preferredSize: Size.fromHeight(2), child: LinearProgressIndicator(minHeight: 2)) : null,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Row(children: [
                IconButton(onPressed: () => setState(() => _year--), icon: const Icon(Icons.chevron_left)),
                Expanded(child: Text('$_year', textAlign: TextAlign.center, style: theme.textTheme.titleLarge)),
                IconButton(onPressed: () => setState(() => _year++), icon: const Icon(Icons.chevron_right)),
              ]),
              Center(
                child: SegmentedButton<bool>(
                  segments: const [ButtonSegment(value: false, label: Text('Haushalt')), ButtonSegment(value: true, label: Text('Meine'))],
                  selected: {_onlyMine},
                  onSelectionChanged: (s) => setState(() => _onlyMine = s.first),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(spacing: 12, runSpacing: 12, children: [
                _Kpi('Einnahmen', r.totals.income, prev.totals.income),
                _Kpi('Ausgaben', r.totals.expense, prev.totals.expense, lowerIsBetter: true),
                _Kpi('Gespart', r.totals.saving, prev.totals.saving),
              ]),
              if (r.totals.savingRate != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(app.discreet ? 'Sparquote •••' : 'Sparquote ${r.totals.savingRate} %'
                      '${prev.totals.savingRate != null ? ' (Vorjahr ${prev.totals.savingRate} %)' : ''}'),
                ),
              const SizedBox(height: 24),
              Text('Monatsverlauf', style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Row(children: [
                _Legend(color: Colors.green.shade600, label: 'Einnahmen'),
                const SizedBox(width: 16),
                _Legend(color: theme.colorScheme.error, label: 'Ausgaben'),
                const SizedBox(width: 16),
                _Legend(color: theme.colorScheme.primary, label: 'Gespart'),
              ]),
              const SizedBox(height: 8),
              SizedBox(
                height: 200,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < 12; i++)
                      Expanded(
                        child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                          Row(crossAxisAlignment: CrossAxisAlignment.end, mainAxisAlignment: MainAxisAlignment.center, children: [
                            _Bar(height: 170 * r.months[i].income / maxV, color: Colors.green.shade600),
                            const SizedBox(width: 2),
                            Column(mainAxisSize: MainAxisSize.min, children: [
                              _Bar(height: 170 * r.months[i].saving / maxV, color: theme.colorScheme.primary),
                              _Bar(height: 170 * r.months[i].expense / maxV, color: theme.colorScheme.error),
                            ]),
                          ]),
                          const SizedBox(height: 4),
                          Text(monthShort[i], style: theme.textTheme.labelSmall),
                        ]),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text('Vorjahresvergleich (Jan–${monthShort[untilMonth - 1]})', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Table(
                columnWidths: const {0: FlexColumnWidth(3), 1: FlexColumnWidth(2), 2: FlexColumnWidth(2), 3: FlexColumnWidth(2)},
                children: [
                  TableRow(children: [
                    const Text('Kategorie', style: TextStyle(fontWeight: FontWeight.bold)),
                    Text('${_year - 1}', textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.bold)),
                    Text('$_year', textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.bold)),
                    const Text('Differenz', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold)),
                  ]),
                  for (final k in keys)
                    TableRow(children: [
                      Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(k, overflow: TextOverflow.ellipsis)),
                      Align(alignment: Alignment.centerRight, child: Money(old[k] ?? 0)),
                      Align(alignment: Alignment.centerRight, child: Money(cur[k] ?? 0)),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Money((cur[k] ?? 0) - (old[k] ?? 0),
                            sign: true, color: (cur[k] ?? 0) > (old[k] ?? 0) ? theme.colorScheme.error : Colors.green.shade700),
                      ),
                    ]),
                ],
              ),
              if (keys.isEmpty) const Text('Noch keine Daten.'),
              const SizedBox(height: 24),
              Text('Wo das meiste Geld hingeht', style: theme.textTheme.titleMedium),
              for (final p in topPayees.take(10))
                ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text(p.key), trailing: Money(p.value)),
              if (topPayees.isEmpty) const Text('Erfasse Händler bei deinen Ausgaben, dann erscheinen sie hier.'),
              const SizedBox(height: 24),
              FilledButton.tonalIcon(
                onPressed: _busy ? null : () => _export('pptx'),
                icon: const Icon(Icons.slideshow),
                label: Text('Jahresrückblick $_year als PowerPoint'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _busy ? null : _exportDialog,
                icon: const Icon(Icons.ios_share),
                label: const Text('Weitere Exporte (Excel, PDF, CSV)'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Kpi extends StatelessWidget {
  final String label;
  final int value;
  final int previous;
  final bool lowerIsBetter;
  const _Kpi(this.label, this.value, this.previous, {this.lowerIsBetter = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final diff = value - previous;
    final good = lowerIsBetter ? diff <= 0 : diff >= 0;
    return SizedBox(
      width: 200,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: theme.textTheme.labelLarge),
            Money(value, style: theme.textTheme.titleLarge),
            if (previous > 0)
              Text(
                app.discreet ? 'zum Vorjahr' : '${diff >= 0 ? '+' : '−'}${chf(diff.abs())} zum Vorjahr',
                style: theme.textTheme.bodySmall?.copyWith(color: good ? Colors.green.shade700 : theme.colorScheme.error),
              ),
          ]),
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  final double height;
  final Color color;
  const _Bar({required this.height, required this.color});
  @override
  Widget build(BuildContext context) => Container(
        width: 9,
        height: height.isNaN ? 0 : height,
        decoration: BoxDecoration(color: color, borderRadius: const BorderRadius.vertical(top: Radius.circular(2))),
      );
}

class _Legend extends StatelessWidget {
  final Color color;
  final String label;
  const _Legend({required this.color, required this.label});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, color: color),
        const SizedBox(width: 4),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ]);
}
