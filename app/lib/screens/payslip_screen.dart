import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../format.dart';
import '../models.dart';
import '../state.dart';
import '../widgets.dart';

class _Item {
  final String label;
  final int amount;
  final String section;
  final bool known;
  String categoryId;
  _Item(this.label, this.amount, this.section, this.known, this.categoryId);
}

/// Lohnabrechnung (PDF) hochladen, Positionen prüfen und als Buchungen erfassen.
class PayslipScreen extends StatefulWidget {
  const PayslipScreen({super.key});
  @override
  State<PayslipScreen> createState() => _PayslipScreenState();
}

class _PayslipScreenState extends State<PayslipScreen> {
  bool _busy = false;
  String? _payslipId;
  String _period = '';
  bool _checkOk = false;
  int _gross = 0;
  int _payout = 0;
  DateTime _date = dateOnly(DateTime.now());
  String _accountId = '';
  List<_Item> _items = [];

  @override
  void initState() {
    super.initState();
    for (final a in app.activeAccounts) {
      if (a.ownerId == app.userId && a.name.startsWith('Hauptkonto')) _accountId = a.id;
    }
  }

  Future<void> _upload() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['pdf'], withData: true);
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    final bytes = file.bytes;
    if (bytes == null) {
      if (mounted) showError(context, 'Die Datei konnte nicht gelesen werden.');
      return;
    }
    setState(() => _busy = true);
    try {
      final (id, p) = await app.uploadPayslip(bytes, file.name);
      final items = <_Item>[];
      for (final raw in (p['items'] as List? ?? const [])) {
        final m = raw as Map;
        items.add(_Item(
          (m['label'] ?? '').toString(),
          ((m['amount'] ?? 0) as num).round(),
          (m['section'] ?? '').toString(),
          m['known'] == true,
          (m['category'] ?? '').toString(),
        ));
      }
      final dateStr = (p['date'] ?? '').toString();
      setState(() {
        _payslipId = id;
        _items = items;
        _period = (p['period'] ?? '').toString();
        _checkOk = p['check_ok'] == true;
        _gross = ((p['gross'] ?? 0) as num).round();
        _payout = ((p['payout'] ?? 0) as num).round();
        if (dateStr.length == 10) _date = parsePbDate(dateStr);
      });
      if (items.isEmpty && mounted) {
        showError(context, 'In dieser Datei wurden keine Lohnpositionen gefunden. Ist es eine Swissport-Lohnabrechnung?');
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickCategory(_Item item) async {
    final kinds = item.amount >= 0 ? {'income'} : {'expense', 'deduction'};
    final options = [
      for (final c in app.categories.where((c) => c.parentId.isNotEmpty && !c.archived && kinds.contains(c.kind)))
        PickOption(c.id, c.label, group: app.category(c.parentId)?.label),
    ];
    final v = await pickFrom<String>(context, item.label, options, selected: item.categoryId);
    if (v != null) setState(() => item.categoryId = v);
  }

  Future<void> _book() async {
    if (_items.any((i) => i.categoryId.isEmpty)) {
      showError(context, 'Bitte jeder Position eine Kategorie zuordnen.');
      return;
    }
    if (_accountId.isEmpty) {
      showError(context, 'Bitte das Konto wählen, auf das der Lohn ausbezahlt wurde.');
      return;
    }
    setState(() => _busy = true);
    try {
      await app.bookPayslip(
        payslipId: _payslipId!,
        items: [for (final i in _items) (i.label, i.amount, i.categoryId)],
        accountId: _accountId,
        date: _date,
        period: _period,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Lohn ${_periodLabel()} erfasst.')));
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _periodLabel() {
    if (_period.length != 7) return '';
    const names = ['Januar', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember'];
    final m = int.tryParse(_period.substring(5)) ?? 1;
    return '${names[m - 1]} ${_period.substring(0, 4)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sections = {'gross': 'Bruttolohn', 'deduction': 'Sozialabzüge', 'other': 'Weitere Bezüge und Abzüge'};
    final total = _items.fold<int>(0, (s, i) => s + i.amount);
    final booked = app.payslips.where((p) => (p['group_id'] ?? '').toString().isNotEmpty).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Lohnabrechnung')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              if (_payslipId == null) ...[
                const Text(
                  'Lade deine Swissport-Lohnabrechnung als PDF hoch. myFinance liest Grundlohn, Zulagen, De-Icing und Abzüge aus '
                  'und schlägt die Buchungen vor. Das PDF bleibt auf deinem Server und ist nur für dich sichtbar.',
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _busy ? null : _upload,
                  icon: _busy
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.upload_file),
                  label: const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('PDF auswählen')),
                ),
                if (booked.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Text('Bereits erfasst', style: theme.textTheme.titleMedium),
                  for (final p in booked)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.check_circle_outline),
                      title: Text((p['period'] ?? '').toString()),
                    ),
                ],
              ] else ...[
                Text('Lohn ${_periodLabel()}', style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Row(children: [
                  Icon(_checkOk ? Icons.verified_outlined : Icons.warning_amber, color: _checkOk ? Colors.green.shade700 : Colors.orange.shade700, size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(_checkOk
                        ? 'Alle Positionen erkannt, Summe stimmt mit der Auszahlung überein.'
                        : 'Achtung: Die Summe stimmt nicht mit der Auszahlung überein. Bitte die Positionen prüfen.'),
                  ),
                ]),
                const SizedBox(height: 16),
                for (final sec in sections.entries) ...[
                  if (_items.any((i) => i.section == sec.key)) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 12, bottom: 4),
                      child: Text(sec.value, style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary)),
                    ),
                    for (final i in _items.where((i) => i.section == sec.key))
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Row(children: [
                          Flexible(child: Text(i.label)),
                          if (!i.known)
                            Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: Text('neu', style: theme.textTheme.labelSmall?.copyWith(color: Colors.orange.shade800)),
                            ),
                        ]),
                        subtitle: Text(app.category(i.categoryId)?.label ?? 'Kategorie wählen'),
                        trailing: Money(i.amount, sign: true, color: i.amount < 0 ? theme.colorScheme.error : Colors.green.shade700),
                        onTap: () => _pickCategory(i),
                      ),
                  ],
                ],
                const Divider(height: 24),
                Row(children: [const Expanded(child: Text('Brutto')), Money(_gross)]),
                Row(children: [
                  Expanded(child: Text('Auszahlung', style: theme.textTheme.titleMedium)),
                  Money(total, style: theme.textTheme.titleMedium),
                ]),
                if (total != _payout)
                  Text(app.discreet ? '' : 'Laut PDF: ${chf(_payout)}', style: TextStyle(color: theme.colorScheme.error)),
                const SizedBox(height: 16),
                PickerField(
                  label: 'Ausbezahlt auf',
                  value: app.account(_accountId)?.label,
                  icon: Icons.account_balance_outlined,
                  onTap: () async {
                    final v = await pickFrom<String>(context, 'Konto', [
                      for (final Account a in app.activeAccounts) PickOption(a.id, a.name, group: a.ownerName),
                    ], selected: _accountId);
                    if (v != null) setState(() => _accountId = v);
                  },
                ),
                const SizedBox(height: 12),
                PickerField(
                  label: 'Buchungsdatum',
                  value: dayLabel(_date),
                  icon: Icons.event_outlined,
                  onTap: () async {
                    final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime(2100));
                    if (d != null) setState(() => _date = dateOnly(d));
                  },
                ),
                const SizedBox(height: 8),
                Text('Tipp: Antippen einer Position ändert ihre Kategorie. myFinance merkt sich deine Wahl für die nächsten Abrechnungen.',
                    style: theme.textTheme.bodySmall),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _busy ? null : _book,
                  icon: const Icon(Icons.check),
                  label: Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text('${_items.length} Positionen buchen')),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
