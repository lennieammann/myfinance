import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../format.dart';
import '../models.dart';
import '../state.dart';
import '../widgets.dart';

/// Liste aller Daueraufträge.
class RecurringScreen extends StatelessWidget {
  const RecurringScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final theme = Theme.of(context);
        final active = app.recurring.where((r) => r.active).toList();
        final inactive = app.recurring.where((r) => !r.active).toList();
        final monthlyOut = active.where((r) => r.kind != 'income').fold<int>(0, (s, r) => s + r.monthly);

        Widget tile(Recurring r) {
          final from = app.account(r.accountId);
          final to = app.account(r.toAccountId);
          final where = r.kind == 'transfer' ? '${from?.name ?? '?'} → ${to?.name ?? '?'}' : (from?.label ?? '');
          return ListTile(
            leading: CircleAvatar(child: Icon(kindIcon(r.kind), size: 20)),
            title: Row(children: [
              Flexible(child: Text(r.name, overflow: TextOverflow.ellipsis)),
              if (r.isPrivate) const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.lock, size: 14)),
            ]),
            subtitle: Text('$where\n${intervalLabel(r.interval)} · nächste am ${dayLabel(r.nextDate)}'),
            isThreeLine: true,
            trailing: Money(r.amount),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => RecurringForm(item: r), fullscreenDialog: true),
            ),
          );
        }

        return Scaffold(
          appBar: AppBar(title: const Text('Daueraufträge')),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: ListView(
                padding: const EdgeInsets.only(bottom: 96),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(children: [
                      Expanded(child: Text('Pro Monat (Ausgänge und Umbuchungen)', style: theme.textTheme.bodyMedium)),
                      Money(monthlyOut, style: theme.textTheme.titleMedium),
                    ]),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Text('Aktive Daueraufträge werden jeden Morgen um 04:15 Uhr automatisch gebucht.'),
                  ),
                  if (app.recurring.isEmpty)
                    const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('Noch keine Daueraufträge.'))),
                  if (active.isNotEmpty) ...[
                    const _Header('Aktiv'),
                    for (final r in active) tile(r),
                  ],
                  if (inactive.isNotEmpty) ...[
                    const _Header('Pausiert / beendet'),
                    for (final r in inactive) tile(r),
                  ],
                ],
              ),
            ),
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const RecurringForm(), fullscreenDialog: true),
            ),
            icon: const Icon(Icons.add),
            label: const Text('Dauerauftrag'),
          ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  final String text;
  const _Header(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(text, style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Theme.of(context).colorScheme.primary)),
      );
}

/// Dauerauftrag erfassen oder bearbeiten.
class RecurringForm extends StatefulWidget {
  final Recurring? item;
  const RecurringForm({super.key, this.item});
  @override
  State<RecurringForm> createState() => _RecurringFormState();
}

class _RecurringFormState extends State<RecurringForm> {
  final _name = TextEditingController();
  final _amount = TextEditingController();
  final _payee = TextEditingController();
  late String _kind;
  late String _accountId;
  late String _toAccountId;
  late String _categoryId;
  late String _interval;
  late String _payment;
  late DateTime _next;
  DateTime? _end;
  late bool _active;
  late bool _private;
  bool _busy = false;

  static const _payments = ['DA', 'eBill', 'LSV', 'Karte', 'TWINT'];

  @override
  void initState() {
    super.initState();
    final r = widget.item;
    _kind = r?.kind ?? 'transfer';
    _accountId = r?.accountId ?? '';
    _toAccountId = r?.toAccountId ?? '';
    _categoryId = r?.categoryId ?? '';
    _interval = r?.interval ?? 'monthly';
    _payment = r?.paymentMethod ?? 'DA';
    _next = r?.nextDate ?? DateTime(2027, 1, 25);
    _end = r?.endDate;
    _active = r?.active ?? true;
    _private = r?.isPrivate ?? false;
    if (r != null) {
      _name.text = r.name;
      _amount.text = rappenToInput(r.amount);
      _payee.text = r.payee;
    } else {
      for (final a in app.activeAccounts) {
        if (a.ownerId == app.userId && a.name.startsWith('Hauptkonto')) _accountId = a.id;
      }
    }
  }

  List<PickOption<String>> _accountOptions() => [
        for (final a in app.activeAccounts)
          PickOption(a.id, a.name, subtitle: a.bank, group: a.ownerName.isEmpty ? 'Weitere' : a.ownerName),
      ];

  Future<void> _pickAccount(bool target) async {
    final v = await pickFrom<String>(context, target ? 'Auf Konto' : 'Von Konto', _accountOptions(),
        selected: target ? _toAccountId : _accountId);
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
    final options = <PickOption<String>>[
      if (_kind == 'transfer') const PickOption('', 'Keine Kategorie'),
      for (final c in app.categoriesFor(_kind)) PickOption(c.id, c.label, group: app.category(c.parentId)?.label),
    ];
    final v = await pickFrom<String>(context, 'Kategorie', options, selected: _categoryId);
    if (v != null) setState(() => _categoryId = v);
  }

  Future<void> _pickInterval() async {
    final v = await pickFrom<String>(context, 'Rhythmus', const [
      PickOption('monthly', 'monatlich'),
      PickOption('quarterly', 'vierteljährlich'),
      PickOption('yearly', 'jährlich'),
    ], selected: _interval);
    if (v != null) setState(() => _interval = v);
  }

  Future<void> _pickPayment() async {
    final v = await pickFrom<String>(context, 'Zahlungsweg', [for (final p in _payments) PickOption(p, p)], selected: _payment);
    if (v != null) setState(() => _payment = v);
  }

  Future<void> _pickDate(bool end) async {
    final d = await showDatePicker(
      context: context,
      initialDate: end ? (_end ?? _next) : _next,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (d == null) return;
    setState(() {
      if (end) {
        _end = dateOnly(d);
      } else {
        _next = dateOnly(d);
      }
    });
  }

  Future<void> _save() async {
    final amount = parseRappen(_amount.text);
    String? problem;
    if (_name.text.trim().isEmpty) {
      problem = 'Bitte einen Namen eingeben.';
    } else if (amount == null || amount <= 0) {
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
      await app.saveRecurring(widget.item?.id, {
        'name': _name.text.trim(),
        'kind': _kind,
        'amount': amount,
        'account': _accountId,
        'to_account': _kind == 'transfer' ? _toAccountId : '',
        'category': _categoryId,
        'payee': _payee.text.trim(),
        'interval': _interval,
        'next_date': pbDate(_next),
        'end_date': _end == null ? '' : pbDate(_end!),
        'payment_method': _payment,
        'active': _active,
        'private': _private,
      });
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
        title: const Text('Dauerauftrag löschen?'),
        content: const Text('Bereits gebuchte Zahlungen bleiben erhalten.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Löschen')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await app.deleteRecurring(widget.item!.id);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.item == null ? 'Neuer Dauerauftrag' : 'Dauerauftrag'),
        actions: [
          if (widget.item != null) IconButton(onPressed: _delete, icon: const Icon(Icons.delete_outline), tooltip: 'Löschen'),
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
                    ButtonSegment(value: 'expense', label: Text('Ausgabe')),
                    ButtonSegment(value: 'income', label: Text('Einnahme')),
                    ButtonSegment(value: 'transfer', label: Text('Umbuchung')),
                  ],
                  selected: {_kind},
                  onSelectionChanged: (s) => setState(() {
                    _kind = s.first;
                    final c = app.category(_categoryId);
                    if (c != null && !app.categoriesFor(_kind).contains(c)) _categoryId = '';
                  }),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Bezeichnung (z. B. DA RS Rechnungen)', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r"[0-9.,'’]"))],
                  decoration: const InputDecoration(labelText: 'Betrag', prefixText: 'CHF  ', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                PickerField(
                  label: _kind == 'transfer' ? 'Von Konto' : 'Konto',
                  value: app.account(_accountId)?.label,
                  icon: Icons.account_balance_outlined,
                  onTap: () => _pickAccount(false),
                ),
                if (_kind == 'transfer') ...[
                  const SizedBox(height: 12),
                  PickerField(label: 'Auf Konto', value: app.account(_toAccountId)?.label, icon: Icons.login, onTap: () => _pickAccount(true)),
                ],
                const SizedBox(height: 12),
                PickerField(
                  label: _kind == 'transfer' ? 'Kategorie (optional)' : 'Kategorie',
                  value: app.category(_categoryId)?.label,
                  icon: Icons.category_outlined,
                  onTap: _pickCategory,
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: PickerField(label: 'Rhythmus', value: intervalLabel(_interval), icon: Icons.repeat, onTap: _pickInterval)),
                  const SizedBox(width: 12),
                  Expanded(child: PickerField(label: 'Zahlungsweg', value: _payment, icon: Icons.payments_outlined, onTap: _pickPayment)),
                ]),
                const SizedBox(height: 12),
                PickerField(label: 'Nächste Ausführung', value: dayLabel(_next), icon: Icons.event_outlined, onTap: () => _pickDate(false)),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: PickerField(
                      label: 'Enddatum (optional)',
                      value: _end == null ? '' : dayLabel(_end!),
                      icon: Icons.event_busy_outlined,
                      onTap: () => _pickDate(true),
                    ),
                  ),
                  if (_end != null) IconButton(onPressed: () => setState(() => _end = null), icon: const Icon(Icons.clear)),
                ]),
                const SizedBox(height: 12),
                TextField(
                  controller: _payee,
                  decoration: const InputDecoration(labelText: 'Empfänger (optional)', border: OutlineInputBorder()),
                ),
                SwitchListTile(
                  value: _active,
                  onChanged: (v) => setState(() => _active = v),
                  title: const Text('Aktiv'),
                  subtitle: const Text('Wird automatisch gebucht'),
                  contentPadding: EdgeInsets.zero,
                ),
                SwitchListTile(
                  value: _private,
                  onChanged: (v) => setState(() => _private = v),
                  title: const Text('Privat'),
                  subtitle: const Text('Nur für dich sichtbar'),
                  contentPadding: EdgeInsets.zero,
                ),
                const SizedBox(height: 8),
                Text(
                  'Ein Datum in der Vergangenheit wird beim nächsten Lauf nachgebucht.',
                  style: theme.textTheme.bodySmall,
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
