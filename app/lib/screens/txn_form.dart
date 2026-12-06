import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../format.dart';
import '../models.dart';
import '../state.dart';
import '../widgets.dart';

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
  final _amount = TextEditingController();
  final _payee = TextEditingController();
  final _note = TextEditingController();
  bool _busy = false;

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

  List<PickOption<String>> _accountOptions() => [
        for (final a in app.activeAccounts)
          PickOption(a.id, a.name, subtitle: a.bank, group: a.ownerName.isEmpty ? 'Weitere' : a.ownerName),
      ];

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

  Future<void> _pickCategory() async {
    final cats = app.categoriesFor(_kind);
    final options = <PickOption<String>>[
      if (_kind == 'transfer') const PickOption('', 'Keine Kategorie'),
      for (final c in cats) PickOption(c.id, c.label, group: app.category(c.parentId)?.label),
    ];
    final v = await pickFrom<String>(context, 'Kategorie', options, selected: _categoryId);
    if (v != null) setState(() => _categoryId = v);
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => _date = dateOnly(d));
  }

  Future<void> _save() async {
    final amount = parseRappen(_amount.text);
    String? problem;
    if (amount == null || amount <= 0) {
      problem = 'Bitte einen Betrag grösser als 0 eingeben.';
    } else if (_accountId.isEmpty) {
      problem = 'Bitte ein Konto wählen.';
    } else if (_kind == 'transfer' && (_toAccountId.isEmpty || _toAccountId == _accountId)) {
      problem = 'Bitte ein anderes Zielkonto wählen.';
    } else if (_kind != 'transfer' && _categoryId.isEmpty) {
      problem = 'Bitte eine Kategorie wählen.';
    }
    if (problem != null) {
      showError(context, problem);
      return;
    }
    setState(() => _busy = true);
    try {
      final messenger = ScaffoldMessenger.of(context);
      final online = await app.saveTxn(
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
      );
      if (!online) {
        messenger.showSnackBar(const SnackBar(content: Text('Offline gespeichert – wird übertragen, sobald wieder Internet da ist.')));
      }
      if (mounted) Navigator.of(context).pop(true);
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
        title: const Text('Buchung löschen?'),
        content: const Text('Die Buchung wird endgültig gelöscht.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Löschen')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await app.deleteTxn(widget.txn!.id);
      if (mounted) Navigator.of(context).pop(true);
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

    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Buchung bearbeiten' : 'Neue Buchung'),
        actions: [
          if (_editing) IconButton(onPressed: _busy ? null : _delete, icon: const Icon(Icons.delete_outline), tooltip: 'Löschen'),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'expense', label: Text('Ausgabe'), icon: Icon(Icons.north_east)),
                    ButtonSegment(value: 'income', label: Text('Einnahme'), icon: Icon(Icons.south_west)),
                    ButtonSegment(value: 'transfer', label: Text('Umbuchung'), icon: Icon(Icons.swap_horiz)),
                  ],
                  selected: {_kind},
                  onSelectionChanged: (s) => setState(() {
                    _kind = s.first;
                    final c = app.category(_categoryId);
                    if (c != null && !app.categoriesFor(_kind).contains(c)) _categoryId = '';
                  }),
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _amount,
                  autofocus: !_editing,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r"[0-9.,'’]"))],
                  textAlign: TextAlign.center,
                  style: theme.textTheme.displaySmall?.copyWith(color: kindColor),
                  decoration: const InputDecoration(hintText: '0.00', prefixText: 'CHF  ', border: InputBorder.none),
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
                PickerField(
                  label: _kind == 'transfer' ? 'Kategorie (optional)' : 'Kategorie',
                  value: category?.label,
                  icon: Icons.category_outlined,
                  onTap: _pickCategory,
                ),
                const SizedBox(height: 12),
                PickerField(label: 'Datum', value: longDayLabel(_date), icon: Icons.event_outlined, onTap: _pickDate),
                const SizedBox(height: 12),
                TextField(
                  controller: _payee,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: _kind == 'income' ? 'Von (z. B. Swissport)' : 'Händler / Empfänger',
                    prefixIcon: const Icon(Icons.storefront_outlined),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _note,
                  textCapitalization: TextCapitalization.sentences,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Notiz', prefixIcon: Icon(Icons.notes), border: OutlineInputBorder()),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  value: _private,
                  onChanged: (v) => setState(() => _private = v),
                  secondary: Icon(_private ? Icons.lock : Icons.lock_open_outlined),
                  title: const Text('Privat'),
                  subtitle: const Text('Nur für dich sichtbar'),
                  contentPadding: EdgeInsets.zero,
                ),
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
