import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../format.dart';
import '../models.dart';
import '../scan_picker.dart';
import '../state.dart';
import '../widgets.dart';

/// Offene und bezahlte Rechnungen. Neue Rechnungen per Foto oder PDF erfassen.
class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key});
  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  bool _busy = false;

  Future<void> _add() async {
    final file = await pickScanFile(context);
    if (file == null) return;
    setState(() => _busy = true);
    try {
      final (id, parsed) = await app.scanDocument(file.$1, file.$2);
      if (parsed['kind'] != 'invoice') {
        // Keine Rechnung erkannt: trotzdem als Rechnung führen, Angaben von Hand ergänzen
        await app.updateDocument(id, {
          'kind': 'invoice',
          'status': 'open',
          'creditor': (parsed['merchant'] ?? '').toString(),
          'amount': parsed['amount'] ?? 0,
        }, reload: false);
      }
      await app.loadAll();
      final doc = app.documents.where((d) => d.id == id).firstOrNull;
      if (doc != null && mounted) {
        if (parsed['kind'] != 'invoice') {
          showError(context, 'Kein QR-Code gefunden. Bitte Betrag und Empfänger prüfen.');
        }
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => InvoiceDetail(doc: doc), fullscreenDialog: true));
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final theme = Theme.of(context);
        final open = app.openInvoices;
        final paid = app.documents.where((d) => d.kind == 'invoice' && d.status == 'paid').toList()
          ..sort((a, b) => b.created.compareTo(a.created));
        final total = open.fold<int>(0, (s, d) => s + d.amount);
        final today = dateOnly(DateTime.now());

        Widget tile(Document d) {
          final overdue = d.status == 'open' && d.dueDate != null && d.dueDate!.isBefore(today);
          final soon = d.status == 'open' && d.dueDate != null && !overdue && d.dueDate!.difference(today).inDays <= 7;
          return ListTile(
            leading: CircleAvatar(
              child: Icon(d.status == 'paid' ? Icons.check : (overdue ? Icons.priority_high : Icons.description_outlined), size: 20),
            ),
            title: Text(d.creditor.isEmpty ? 'Unbekannter Empfänger' : d.creditor),
            subtitle: Text(
              d.status == 'paid'
                  ? 'bezahlt'
                  : (d.dueDate == null ? 'ohne Fälligkeit' : '${overdue ? 'überfällig seit' : 'fällig am'} ${dayLabel(d.dueDate!)}'),
              style: TextStyle(color: overdue ? theme.colorScheme.error : (soon ? Colors.orange.shade800 : null)),
            ),
            trailing: Money(d.amount),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => InvoiceDetail(doc: d), fullscreenDialog: true)),
          );
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('Rechnungen'),
            bottom: _busy ? const PreferredSize(preferredSize: Size.fromHeight(2), child: LinearProgressIndicator(minHeight: 2)) : null,
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: ListView(
                padding: const EdgeInsets.only(bottom: 96),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(children: [
                      Expanded(child: Text('Offen: ${open.length}', style: theme.textTheme.titleMedium)),
                      Money(total, style: theme.textTheme.titleMedium),
                    ]),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Text('Fotografiere eine Rechnung oder lade das PDF hoch. Bei QR-Rechnungen werden Betrag, Empfänger und Referenz '
                        'exakt übernommen. Bezahlen tust du wie gewohnt im E-Banking – danach hier auf «Bezahlt» tippen.'),
                  ),
                  if (open.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Keine offenen Rechnungen.'))),
                  for (final d in open) tile(d),
                  if (paid.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
                      child: Text('Bezahlt', style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary)),
                    ),
                    for (final d in paid.take(30)) tile(d),
                  ],
                ],
              ),
            ),
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: _busy ? null : _add,
            icon: const Icon(Icons.document_scanner_outlined),
            label: const Text('Rechnung erfassen'),
          ),
        );
      },
    );
  }
}

class InvoiceDetail extends StatefulWidget {
  final Document doc;
  const InvoiceDetail({super.key, required this.doc});
  @override
  State<InvoiceDetail> createState() => _InvoiceDetailState();
}

class _InvoiceDetailState extends State<InvoiceDetail> {
  final _creditor = TextEditingController();
  final _amount = TextEditingController();
  late String _categoryId;
  late String _accountId;
  DateTime? _due;
  bool _busy = false;
  String? _imageUrl;

  Document get d => widget.doc;

  @override
  void initState() {
    super.initState();
    _creditor.text = d.creditor;
    _amount.text = d.amount > 0 ? rappenToInput(d.amount) : '';
    _due = d.dueDate ?? DateTime.now().add(const Duration(days: 30));
    _categoryId = d.categoryId.isNotEmpty ? d.categoryId : (app.categoryForPayee(d.creditor, 'expense') ?? '');
    final last = app.prefs.getString('lastInvoiceAccount') ?? '';
    _accountId = d.accountId.isNotEmpty ? d.accountId : (app.account(last) != null ? last : '');
    if (!d.isPdf) {
      app.documentUrl(d).then((u) {
        if (mounted) setState(() => _imageUrl = u);
      }).catchError((_) {});
    }
  }

  Future<void> _openFile() async {
    try {
      final url = await app.documentUrl(d);
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) showError(context, 'Datei konnte nicht geöffnet werden.');
    }
  }

  Future<void> _save({bool pay = false}) async {
    final amount = parseRappen(_amount.text);
    if (amount == null || amount <= 0) {
      showError(context, 'Bitte den Betrag angeben.');
      return;
    }
    if (pay && (_categoryId.isEmpty || _accountId.isEmpty)) {
      showError(context, 'Bitte Kategorie und das Konto wählen, von dem du bezahlt hast.');
      return;
    }
    setState(() => _busy = true);
    try {
      await app.updateDocument(d.id, {
        'creditor': _creditor.text.trim(),
        'amount': amount,
        'category': _categoryId,
        'account': _accountId,
        'due_date': _due == null ? '' : pbDate(_due!),
      }, reload: !pay);
      if (pay) {
        await app.payInvoice(
          Document.fromJson({
            'id': d.id,
            'creditor': _creditor.text.trim(),
            'message': d.message,
            'reference': d.reference,
            'private': d.isPrivate,
          }),
          amount: amount,
          accountId: _accountId,
          categoryId: _categoryId,
          date: dateOnly(DateTime.now()),
        );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rechnung löschen?'),
        content: const Text('Die Rechnung und die Datei werden gelöscht. Eine bereits gebuchte Zahlung bleibt erhalten.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Löschen')),
        ],
      ),
    );
    if (ok != true) return;
    await app.deleteDocument(d.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final paid = d.status == 'paid';
    return Scaffold(
      appBar: AppBar(
        title: Text(paid ? 'Rechnung (bezahlt)' : 'Rechnung'),
        actions: [IconButton(onPressed: _delete, icon: const Icon(Icons.delete_outline), tooltip: 'Löschen')],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            if (_imageUrl != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: GestureDetector(
                  onTap: _openFile,
                  child: Image.network(_imageUrl!, height: 220, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                ),
              ),
            if (d.isPdf)
              OutlinedButton.icon(onPressed: _openFile, icon: const Icon(Icons.picture_as_pdf_outlined), label: const Text('PDF öffnen')),
            const SizedBox(height: 16),
            TextField(controller: _creditor, decoration: const InputDecoration(labelText: 'Empfänger', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r"[0-9.,'’]"))],
              decoration: const InputDecoration(labelText: 'Betrag', prefixText: 'CHF  ', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            PickerField(
              label: 'Fällig am',
              value: _due == null ? '' : dayLabel(_due!),
              icon: Icons.event_outlined,
              onTap: () async {
                final v = await showDatePicker(context: context, initialDate: _due ?? DateTime.now(), firstDate: DateTime(2020), lastDate: DateTime(2100));
                if (v != null) setState(() => _due = dateOnly(v));
              },
            ),
            const SizedBox(height: 12),
            PickerField(
              label: 'Kategorie',
              value: app.category(_categoryId)?.label,
              icon: Icons.category_outlined,
              onTap: () async {
                final v = await pickFrom<String>(context, 'Kategorie', [
                  for (final c in app.recentCategories('expense')) PickOption(c.id, c.label, group: 'Zuletzt verwendet'),
                  for (final c in app.categoriesFor('expense')) PickOption(c.id, c.label, group: app.category(c.parentId)?.label),
                ], selected: _categoryId);
                if (v != null) setState(() => _categoryId = v);
              },
            ),
            const SizedBox(height: 12),
            PickerField(
              label: 'Bezahlt von Konto',
              value: app.account(_accountId)?.label,
              icon: Icons.account_balance_outlined,
              onTap: () async {
                final v = await pickFrom<String>(context, 'Konto', accountOptions(), selected: _accountId);
                if (v != null) setState(() => _accountId = v);
              },
            ),
            if (d.reference.isNotEmpty || d.iban.isNotEmpty || d.message.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Zahlungsangaben', style: theme.textTheme.titleSmall),
              if (d.iban.isNotEmpty) SelectableText('IBAN: ${d.iban}'),
              if (d.reference.isNotEmpty) SelectableText('Referenz: ${d.reference}'),
              if (d.message.isNotEmpty) Text('Mitteilung: ${d.message}'),
            ],
            const SizedBox(height: 24),
            if (!paid) ...[
              FilledButton.icon(
                onPressed: _busy ? null : () => _save(pay: true),
                icon: const Icon(Icons.check),
                label: const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Bezahlt – Ausgabe buchen')),
              ),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: _busy ? null : () => _save(), child: const Text('Speichern (noch offen)')),
            ] else
              const Text('Diese Rechnung ist bezahlt und als Ausgabe gebucht.'),
          ]),
        ),
      ),
    );
  }
}
