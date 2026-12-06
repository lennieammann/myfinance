import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../format.dart';
import '../models.dart';
import '../state.dart';
import '../widgets.dart';
import 'overview_tab.dart' show monthNames;

/// Rückstellungen: Soll-Bestand (angespart bis heute) gegenüber Ist-Saldo pro Konto.
class ReservesScreen extends StatelessWidget {
  const ReservesScreen({super.key});

  Future<void> _seed(BuildContext context) async {
    try {
      final n = await app.seedReserves();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$n Rückstellungen übernommen.')));
      }
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final theme = Theme.of(context);
        final today = DateTime.now();
        final byAccount = <String, List<Reserve>>{};
        for (final r in app.reserves.where((r) => r.active)) {
          byAccount.putIfAbsent(r.accountId, () => []).add(r);
        }
        return Scaffold(
          appBar: AppBar(title: const Text('Rückstellungen')),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  const Text(
                    'Soll = was heute für die kommenden Jahresrechnungen angespart sein müsste (wie in deiner Master-Datei). '
                    'Ist = aktueller Saldo des Kontos.',
                  ),
                  if (app.reserves.isEmpty) ...[
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: () => _seed(context),
                      icon: const Icon(Icons.download),
                      label: const Text('Aus der Master-Datei übernehmen'),
                    ),
                  ],
                  for (final entry in byAccount.entries) ...[
                    Builder(builder: (context) {
                      final account = app.account(entry.key);
                      final soll = entry.value.fold<int>(0, (s, r) => s + r.soll(today));
                      final ist = app.balances[entry.key] ?? 0;
                      final gap = ist - soll;
                      final color = gap >= 0 ? Colors.green.shade700 : (gap > -soll * 0.1 ? Colors.orange.shade700 : theme.colorScheme.error);
                      return Card(
                        margin: const EdgeInsets.only(top: 16),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Text(account?.label ?? '?', style: theme.textTheme.titleMedium),
                            const SizedBox(height: 8),
                            Row(children: [const Expanded(child: Text('Soll')), Money(soll)]),
                            Row(children: [const Expanded(child: Text('Ist')), Money(ist)]),
                            Row(children: [
                              Icon(gap >= 0 ? Icons.check_circle_outline : Icons.warning_amber, size: 18, color: color),
                              const SizedBox(width: 4),
                              Expanded(child: Text(gap >= 0 ? 'Überdeckung' : 'Fehlbetrag', style: TextStyle(color: color))),
                              Money(gap, sign: true, color: color, style: theme.textTheme.titleMedium),
                            ]),
                            const Divider(),
                            for (final r in entry.value)
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(r.name),
                                subtitle: Text(r.dueMonth > 0
                                    ? '${app.discreet ? '' : '${chf(r.amountYear)} jährlich · '}fällig im ${monthNames[r.dueMonth - 1]}'
                                    : '${app.discreet ? '' : '${chf(r.monthly)} pro Monat · '}Reserve${r.target > 0 && !app.discreet ? ', Ziel ${chf(r.target)}' : ''}'),
                                trailing: Money(r.soll(today)),
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute(builder: (_) => ReserveForm(item: r), fullscreenDialog: true),
                                ),
                              ),
                          ]),
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ReserveForm(), fullscreenDialog: true)),
            icon: const Icon(Icons.add),
            label: const Text('Rückstellung'),
          ),
        );
      },
    );
  }
}

class ReserveForm extends StatefulWidget {
  final Reserve? item;
  const ReserveForm({super.key, this.item});
  @override
  State<ReserveForm> createState() => _ReserveFormState();
}

class _ReserveFormState extends State<ReserveForm> {
  final _name = TextEditingController();
  final _amount = TextEditingController();
  final _target = TextEditingController();
  late String _accountId;
  late int _due;

  @override
  void initState() {
    super.initState();
    final r = widget.item;
    _accountId = r?.accountId ?? '';
    _due = r?.dueMonth ?? 1;
    if (r != null) {
      _name.text = r.name;
      _amount.text = rappenToInput(r.amountYear);
      if (r.target > 0) _target.text = rappenToInput(r.target);
    }
  }

  Future<void> _save() async {
    final amount = parseRappen(_amount.text);
    if (_name.text.trim().isEmpty || amount == null || _accountId.isEmpty) {
      showError(context, 'Bitte Name, Jahresbetrag und Konto angeben.');
      return;
    }
    try {
      await app.saveReserve(widget.item?.id, {
        'name': _name.text.trim(),
        'account': _accountId,
        'amount_year': amount,
        'due_month': _due,
        'target': parseRappen(_target.text) ?? 0,
        'active': true,
      });
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.item == null ? 'Neue Rückstellung' : 'Rückstellung'),
        actions: [
          if (widget.item != null)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                await app.deleteReserve(widget.item!.id);
                if (context.mounted) Navigator.pop(context);
              },
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'Bezeichnung', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r"[0-9.,'’]"))],
              decoration: const InputDecoration(labelText: 'Betrag pro Jahr', prefixText: 'CHF  ', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            PickerField(
              label: 'Konto',
              value: app.account(_accountId)?.label,
              icon: Icons.account_balance_outlined,
              onTap: () async {
                final v = await pickFrom<String>(context, 'Konto', [
                  for (final a in app.activeAccounts) PickOption(a.id, a.name, group: a.ownerName),
                ], selected: _accountId);
                if (v != null) setState(() => _accountId = v);
              },
            ),
            const SizedBox(height: 12),
            PickerField(
              label: 'Fällig im',
              value: _due == 0 ? 'Keine Fälligkeit (Reserve)' : monthNames[_due - 1],
              icon: Icons.event_outlined,
              onTap: () async {
                final v = await pickFrom<int>(context, 'Fällig im', [
                  const PickOption(0, 'Keine Fälligkeit (Reserve)'),
                  for (var m = 1; m <= 12; m++) PickOption(m, monthNames[m - 1]),
                ], selected: _due);
                if (v != null) setState(() => _due = v);
              },
            ),
            if (_due == 0) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _target,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Zielbestand (optional)', prefixText: 'CHF  ', border: OutlineInputBorder()),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check), label: const Text('Speichern')),
          ]),
        ),
      ),
    );
  }
}
