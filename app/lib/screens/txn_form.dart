import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../calc.dart';
import '../format.dart';
import '../models.dart';
import '../scan_picker.dart';
import '../state.dart';
import '../widgets.dart';
import 'invoices_screen.dart';

class _SplitRow {
  String categoryId = '';
  final amount = TextEditingController();
}

class TxnForm extends StatefulWidget {
  final Txn? txn;
  final String? presetAccountId;
  const TxnForm({super.key, this.txn, this.presetAccountId});
  @override
  State<TxnForm> createState() => _TxnFormState();
}

class _TxnFormState extends State<TxnForm> {
  late String _kind;
  late DateTime _date;
  late String _accountId;
  late String _toAccountId;
  late String _categoryId;
  late bool _private;
  late String _shareMode;
  final _amount = TextEditingController();
  final _payee = TextEditingController();
  final _note = TextEditingController();
  bool _busy = false;
  bool _split = false;
  bool _autoCategory = false; // Kategorie wurde aus dem Händler übernommen
  List<String> _payeeSuggestions = [];
  final List<_SplitRow> _rows = [_SplitRow(), _SplitRow()];
  Uint8List? _receiptBytes;
  String _receiptName = 'beleg.jpg';

  bool get _editing => widget.txn != null;

  @override
  void initState() {
    super.initState();
    final t = widget.txn;
    _kind = t?.kind ?? 'expense';
    _date = t?.date ?? dateOnly(DateTime.now());
    _accountId = t?.accountId ?? widget.presetAccountId ?? _defaultAccount();
    _toAccountId = t?.toAccountId ?? '';
    _categoryId = t?.categoryId ?? '';
    _private = t?.isPrivate ?? false;
    _shareMode = t?.shareMode ?? '';
    if (t != null) {
      _amount.text = rappenToInput(t.amount);
      _payee.text = t.payee;
      _note.text = t.note;
    }
  }

  String _defaultAccount() {
    final last = app.lastAccountId;
    if (app.account(last) != null) return last;
    for (final a in app.activeAccounts) {
      if (a.ownerId == app.userId && a.name.startsWith('Konsum')) return a.id;
    }
    return app.activeAccounts.isEmpty ? '' : app.activeAccounts.first.id;
  }

  void _applyTemplate(Template t) {
    setState(() {
      _kind = t.kind;
      if (t.amount > 0) _amount.text = rappenToInput(t.amount);
      if (t.accountId.isNotEmpty) _accountId = t.accountId;
      _toAccountId = t.toAccountId;
      _categoryId = t.categoryId;
      _payee.text = t.payee;
      _private = t.isPrivate;
    });
  }

  Future<void> _saveAsTemplate() async {
    final name = TextEditingController(text: _payee.text.isNotEmpty ? _payee.text : (app.category(_categoryId)?.name ?? ''));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Als Vorlage speichern'),
        content: TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'Name der Vorlage')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Speichern')),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    try {
      await app.saveTemplate({
        'name': name.text.trim(),
        'kind': _kind,
        'amount': parseRappen(_amount.text) ?? 0,
        'account': _accountId,
        'to_account': _kind == 'transfer' ? _toAccountId : '',
        'category': _categoryId,
        'payee': _payee.text.trim(),
        'private': _private,
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Vorlage gespeichert.')));
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _manageTemplates() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => ListenableBuilder(
        listenable: app,
        builder: (ctx, _) => ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Vorlagen verwalten')),
            if (app.templates.isEmpty) const ListTile(title: Text('Noch keine Vorlagen.')),
            for (final t in app.templates)
              ListTile(
                title: Text(t.name),
                trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => app.deleteTemplate(t.id)),
              ),
          ],
        ),
      ),
    );
  }

  List<PickOption<String>> _accountOptions() => accountOptions();

  Future<void> _pickAccount({required bool target}) async {
    final v = await pickFrom<String>(context, target ? 'Auf Konto' : 'Konto', _accountOptions(), selected: target ? _toAccountId : _accountId);
    if (v == null) return;
    setState(() {
      if (target) {
        _toAccountId = v;
      } else {
        _accountId = v;
      }
    });
  }

  Future<String?> _chooseCategory(String selected) {
    final options = <PickOption<String>>[
      if (_kind == 'transfer') const PickOption('', 'Keine Kategorie'),
      for (final c in app.recentCategories(_kind)) PickOption(c.id, c.label, group: 'Zuletzt verwendet'),
      for (final c in app.categoriesFor(_kind)) PickOption(c.id, c.label, group: app.category(c.parentId)?.label),
    ];
    return pickFrom<String>(context, 'Kategorie', options, selected: selected);
  }

  Future<void> _pickCategory() async {
    final v = await _chooseCategory(_categoryId);
    if (v != null) {
      setState(() {
        _categoryId = v;
        _autoCategory = false;
      });
    }
  }

  void _onPayeeChanged(String value) {
    setState(() {
      _payeeSuggestions = _editing ? [] : app.payeeSuggestions(value);
      if (_kind == 'transfer' || _split) return;
      if (_categoryId.isEmpty || _autoCategory) {
        final c = app.categoryForPayee(value, _kind);
        if (c != null) {
          _categoryId = c;
          _autoCategory = true;
        }
      }
    });
  }

  void _usePayee(String name) {
    _payee.text = name;
    _payee.selection = TextSelection.collapsed(offset: name.length);
    _onPayeeChanged(name);
    setState(() => _payeeSuggestions = []);
  }

  Future<void> _pickShareMode() async {
    final v = await pickFrom<String>(context, 'Geteilte Ausgabe', const [
      PickOption('', 'Nicht geteilt'),
      PickOption('half', '50/50 teilen'),
      PickOption('income', 'Nach Einkommen teilen'),
    ], selected: _shareMode);
    if (v != null) setState(() => _shareMode = v);
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (d != null) setState(() => _date = dateOnly(d));
  }

  /// Quittung fotografieren und Felder automatisch ausfüllen.
  Future<void> _scan() async {
    final file = await pickScanFile(context);
    if (file == null) return;
    setState(() => _busy = true);
    try {
      final (docId, p) = await app.scanDocument(file.$1, file.$2);
      if (p['kind'] == 'invoice') {
        await app.loadAll();
        final doc = app.documents.where((d) => d.id == docId).firstOrNull;
        if (doc != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Das ist eine Rechnung – sie wurde unter «Offene Rechnungen» abgelegt.')));
          await Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => InvoiceDetail(doc: doc), fullscreenDialog: true));
        }
        return;
      }
      // Quittung: Werte übernehmen, Foto als Beleg anhängen, Zwischendatei löschen
      await app.deleteDocument(docId, reload: false);
      final amount = p['amount'] is num ? (p['amount'] as num).round() : 0;
      final merchant = (p['merchant'] ?? '').toString();
      final date = (p['date'] ?? '').toString();
      setState(() {
        _kind = 'expense';
        _split = false;
        if (amount > 0) _amount.text = rappenToInput(amount);
        if (date.length == 10) _date = parsePbDate(date);
        if (merchant.isNotEmpty) _payee.text = merchant;
        final c = app.categoryForPayee(merchant, 'expense');
        if (c != null) {
          _categoryId = c;
          _autoCategory = true;
        }
        _receiptBytes = Uint8List.fromList(file.$1);
        _receiptName = file.$2;
      });
      if (mounted) {
        showError(context, amount > 0
            ? 'Quittung gelesen – bitte Betrag, Datum und Kategorie kurz prüfen.'
            : 'Betrag konnte nicht gelesen werden – bitte von Hand ergänzen.');
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickReceipt() async {
    ImageSource source = ImageSource.gallery;
    if (!kIsWeb) {
      final s = await pickFrom<ImageSource>(context, 'Beleg', const [
        PickOption(ImageSource.camera, 'Foto aufnehmen'),
        PickOption(ImageSource.gallery, 'Aus Galerie wählen'),
      ]);
      if (s == null) return;
      source = s;
    }
    try {
      final file = await ImagePicker().pickImage(source: source, maxWidth: 2000, imageQuality: 80);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      setState(() {
        _receiptBytes = bytes;
        _receiptName = file.name.isEmpty ? 'beleg.jpg' : file.name;
      });
    } catch (e) {
      if (mounted) showError(context, 'Foto konnte nicht geladen werden: $e');
    }
  }

  void _showReceipt() {
    final t = widget.txn;
    if (t == null || t.receipt.isEmpty) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: InteractiveViewer(child: Image.network(app.receiptUrl(t), fit: BoxFit.contain)),
      ),
    );
  }

  /// Prüft auf Tippfehler: Betrag weit über dem Üblichen dieser Kategorie.
  Future<bool> _confirmOutlier(int amount, String categoryId) async {
    if (_kind != 'expense' || categoryId.isEmpty) return true;
    final typical = typicalAmount(categoryId);
    if (typical == null || amount < 5000 || amount < typical * 4) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Betrag prüfen'),
        content: Text('${chf(amount)} ist deutlich mehr als üblich für diese Kategorie (meist um ${chf(typical)}). Stimmt der Betrag?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Korrigieren')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Stimmt so')),
        ],
      ),
    );
    return ok == true;
  }

  String? _budgetWarning(List<String> categoryIds) {
    final now = DateTime(_date.year, _date.month);
    for (final s in budgetStatus(now.year, now.month)) {
      final c = app.category(s.budget.categoryId);
      if (c == null) continue;
      final touches = categoryIds.any((id) => id == c.id || app.category(id)?.parentId == c.id);
      if (!touches) continue;
      if (s.ratio >= 1) return 'Budget «${c.name}» ist überschritten.';
      if (s.ratio >= 0.8) return 'Budget «${c.name}» ist zu ${(s.ratio * 100).round()} % verbraucht.';
    }
    return null;
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    String? problem;
    final splitParts = <(String, int)>[];
    int? amount;
    if (_split) {
      for (final r in _rows) {
        final a = parseRappen(r.amount.text);
        if (a == null && r.categoryId.isEmpty) continue;
        if (a == null || a <= 0 || r.categoryId.isEmpty) {
          problem = 'Jede Zeile braucht Kategorie und Betrag.';
          break;
        }
        splitParts.add((r.categoryId, a));
      }
      if (problem == null && splitParts.length < 2) problem = 'Für eine Aufteilung braucht es mindestens zwei Zeilen.';
    } else {
      amount = parseRappen(_amount.text);
      if (amount == null || amount <= 0) {
        problem = 'Bitte einen Betrag grösser als 0 eingeben.';
      } else if (_kind != 'transfer' && _categoryId.isEmpty) {
        problem = 'Bitte eine Kategorie wählen.';
      }
    }
    if (problem == null && _accountId.isEmpty) problem = 'Bitte ein Konto wählen.';
    if (problem == null && _kind == 'transfer' && (_toAccountId.isEmpty || _toAccountId == _accountId)) {
      problem = 'Bitte ein anderes Zielkonto wählen.';
    }
    if (problem != null) {
      showError(context, problem);
      return;
    }
    if (!_split && !await _confirmOutlier(amount!, _categoryId)) return;

    setState(() => _busy = true);
    try {
      var online = true;
      if (_split) {
        final group = app.newGroupId();
        for (var i = 0; i < splitParts.length; i++) {
          final ok = await app.saveTxn(
            kind: _kind,
            date: pbDate(_date),
            amount: splitParts[i].$2,
            accountId: _accountId,
            categoryId: splitParts[i].$1,
            payee: _payee.text,
            note: _note.text,
            isPrivate: _private,
            shareMode: _kind == 'expense' ? _shareMode : '',
            groupId: group,
            receiptBytes: i == 0 ? _receiptBytes : null,
            receiptName: _receiptName,
            reload: i == splitParts.length - 1,
          );
          online = online && ok;
        }
      } else {
        online = await app.saveTxn(
          id: widget.txn?.id,
          kind: _kind,
          date: pbDate(_date),
          amount: amount!,
          accountId: _accountId,
          toAccountId: _toAccountId,
          categoryId: _categoryId,
          payee: _payee.text,
          note: _note.text,
          isPrivate: _private,
          shareMode: _kind == 'expense' ? _shareMode : (widget.txn?.shareMode == 'settle' ? 'settle' : ''),
          groupId: widget.txn?.groupId ?? '',
          receiptBytes: _receiptBytes,
          receiptName: _receiptName,
        );
      }
      if (!online) {
        messenger.showSnackBar(const SnackBar(content: Text('Offline gespeichert – wird übertragen, sobald wieder Internet da ist.')));
      } else if (_kind == 'expense') {
        final warning = _budgetWarning(_split ? splitParts.map((p) => p.$1).toList() : [_categoryId]);
        if (warning != null) messenger.showSnackBar(SnackBar(content: Text(warning)));
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final t = widget.txn!;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await app.deleteTxn(t.id);
      if (mounted) Navigator.of(context).pop(true);
      messenger.showSnackBar(SnackBar(
        content: const Text('Buchung gelöscht.'),
        duration: const Duration(seconds: 6),
        action: SnackBarAction(label: 'Rückgängig', onPressed: () => app.restoreTxn(t)),
      ));
    } catch (e) {
      if (mounted) showError(context, e);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final account = app.account(_accountId);
    final toAccount = app.account(_toAccountId);
    final category = app.category(_categoryId);
    final kindColor = switch (_kind) {
      'income' => Colors.green.shade700,
      'transfer' => theme.colorScheme.primary,
      _ => theme.colorScheme.error,
    };
    final splitTotal = _rows.fold<int>(0, (s, r) => s + (parseRappen(r.amount.text) ?? 0));
    final shareLabel = switch (_shareMode) { 'half' => '50/50 teilen', 'income' => 'Nach Einkommen teilen', _ => 'Nicht geteilt' };

    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Buchung bearbeiten' : 'Neue Buchung'),
        actions: [
          if (_editing) IconButton(onPressed: _busy ? null : _delete, icon: const Icon(Icons.delete_outline), tooltip: 'Löschen'),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'template') _saveAsTemplate();
              if (v == 'manage') _manageTemplates();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'template', child: Text('Als Vorlage speichern')),
              PopupMenuItem(value: 'manage', child: Text('Vorlagen verwalten')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (!_editing && app.templates.isNotEmpty) ...[
                  SizedBox(
                    height: 40,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final t in app.templates)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ActionChip(avatar: const Icon(Icons.bolt, size: 18), label: Text(t.name), onPressed: () => _applyTemplate(t)),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (!_editing) ...[
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _scan,
                    icon: _busy
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.document_scanner_outlined),
                    label: const Text('Quittung oder Rechnung scannen'),
                  ),
                  const SizedBox(height: 12),
                ],
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'expense', label: Text('Ausgabe'), icon: Icon(Icons.north_east)),
                    ButtonSegment(value: 'income', label: Text('Einnahme'), icon: Icon(Icons.south_west)),
                    ButtonSegment(value: 'transfer', label: Text('Umbuchung'), icon: Icon(Icons.swap_horiz)),
                  ],
                  selected: {_kind},
                  onSelectionChanged: (s) => setState(() {
                    _kind = s.first;
                    if (_kind == 'transfer') _split = false;
                    final c = app.category(_categoryId);
                    if (c != null && !app.categoriesFor(_kind).contains(c)) _categoryId = '';
                  }),
                ),
                const SizedBox(height: 24),
                Text('CHF', textAlign: TextAlign.center, style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                if (!_split)
                  TextField(
                    controller: _amount,
                    autofocus: !_editing,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r"[0-9.,'’]"))],
                    textAlign: TextAlign.center,
                    style: theme.textTheme.displaySmall?.copyWith(color: kindColor),
                    decoration: const InputDecoration(hintText: '0.00', border: InputBorder.none),
                  )
                else
                  Center(child: Money(splitTotal, style: theme.textTheme.displaySmall, color: kindColor)),
                const SizedBox(height: 16),
                TextField(
                  controller: _payee,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: _onPayeeChanged,
                  decoration: InputDecoration(
                    labelText: _kind == 'income' ? 'Von (z. B. Swissport)' : 'Händler / Empfänger',
                    prefixIcon: const Icon(Icons.storefront_outlined),
                    border: const OutlineInputBorder(),
                  ),
                ),
                if (_payeeSuggestions.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final p in _payeeSuggestions) ActionChip(label: Text(p), onPressed: () => _usePayee(p)),
                    ]),
                  ),
                if (_autoCategory)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('Kategorie aus früheren Buchungen bei diesem Händler übernommen.', style: theme.textTheme.bodySmall),
                  ),
                const SizedBox(height: 16),
                PickerField(
                  label: _kind == 'transfer' ? 'Von Konto' : 'Konto',
                  value: account?.label,
                  icon: Icons.account_balance_outlined,
                  onTap: () => _pickAccount(target: false),
                ),
                if (_kind == 'transfer') ...[
                  const SizedBox(height: 12),
                  PickerField(label: 'Auf Konto', value: toAccount?.label, icon: Icons.login, onTap: () => _pickAccount(target: true)),
                ],
                const SizedBox(height: 12),
                if (!_split)
                  PickerField(
                    label: _kind == 'transfer' ? 'Kategorie (optional)' : 'Kategorie',
                    value: category?.label,
                    icon: Icons.category_outlined,
                    onTap: _pickCategory,
                  )
                else ...[
                  for (final r in _rows)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(children: [
                        Expanded(
                          flex: 3,
                          child: PickerField(
                            label: 'Kategorie',
                            value: app.category(r.categoryId)?.label,
                            icon: Icons.category_outlined,
                            onTap: () async {
                              final v = await _chooseCategory(r.categoryId);
                              if (v != null) setState(() => r.categoryId = v);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: r.amount,
                            onChanged: (_) => setState(() {}),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r"[0-9.,'’]"))],
                            decoration: const InputDecoration(labelText: 'Betrag', border: OutlineInputBorder()),
                          ),
                        ),
                      ]),
                    ),
                  TextButton.icon(
                    onPressed: () => setState(() => _rows.add(_SplitRow())),
                    icon: const Icon(Icons.add),
                    label: const Text('Zeile hinzufügen'),
                  ),
                ],
                if (_kind != 'transfer' && !_editing)
                  SwitchListTile(
                    value: _split,
                    onChanged: (v) => setState(() => _split = v),
                    secondary: const Icon(Icons.call_split),
                    title: const Text('Auf mehrere Kategorien aufteilen'),
                    contentPadding: EdgeInsets.zero,
                  ),
                const SizedBox(height: 12),
                PickerField(label: 'Datum', value: longDayLabel(_date), icon: Icons.event_outlined, onTap: _pickDate),
                const SizedBox(height: 12),
                const SizedBox(height: 12),
                TextField(
                  controller: _note,
                  textCapitalization: TextCapitalization.sentences,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Notiz', prefixIcon: Icon(Icons.notes), border: OutlineInputBorder()),
                ),
                if (_kind == 'expense' && app.people.length > 1) ...[
                  const SizedBox(height: 12),
                  PickerField(label: 'Geteilte Ausgabe', value: shareLabel, icon: Icons.people_outline, onTap: _pickShareMode),
                ],
                const SizedBox(height: 8),
                SwitchListTile(
                  value: _private,
                  onChanged: (v) => setState(() => _private = v),
                  secondary: Icon(_private ? Icons.lock : Icons.lock_open_outlined),
                  title: const Text('Privat'),
                  subtitle: const Text('Nur für dich sichtbar'),
                  contentPadding: EdgeInsets.zero,
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.receipt_outlined),
                  title: Text(_receiptBytes != null
                      ? 'Neuer Beleg ausgewählt'
                      : (widget.txn?.receipt.isNotEmpty == true ? 'Beleg vorhanden – antippen zum Ansehen' : 'Beleg hinzufügen')),
                  trailing: IconButton(icon: const Icon(Icons.add_a_photo_outlined), onPressed: _pickReceipt, tooltip: 'Beleg'),
                  onTap: widget.txn?.receipt.isNotEmpty == true && _receiptBytes == null ? _showReceipt : _pickReceipt,
                ),
                if (_receiptBytes != null)
                  ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.memory(_receiptBytes!, height: 160, fit: BoxFit.cover)),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _busy ? null : _save,
                  icon: const Icon(Icons.check),
                  label: const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Speichern')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
