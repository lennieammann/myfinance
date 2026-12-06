import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../format.dart';
import '../models.dart';
import '../state.dart';
import '../widgets.dart';
import 'home_screen.dart';
import 'txn_form.dart';

class AccountScreen extends StatelessWidget {
  final String accountId;
  const AccountScreen({super.key, required this.accountId});

  Future<void> _editOpening(BuildContext context, Account a) async {
    final ctrl = TextEditingController(text: rappenToInput(a.openingBalance));
    var date = a.openingDate;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Startsaldo'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r"[0-9.,'’-]"))],
                decoration: InputDecoration(labelText: 'Saldo', prefixText: '${a.currency}  ', border: const OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              PickerField(
                label: 'Stichtag',
                value: dayLabel(date),
                icon: Icons.event_outlined,
                onTap: () async {
                  final d = await showDatePicker(context: ctx, initialDate: date, firstDate: DateTime(2020), lastDate: DateTime(2100));
                  if (d != null) setLocal(() => date = dateOnly(d));
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Speichern')),
          ],
        ),
      ),
    );
    if (result != true) return;
    final value = parseRappen(ctrl.text);
    if (value == null) {
      if (context.mounted) showError(context, 'Ungültiger Betrag.');
      return;
    }
    try {
      await app.updateAccount(a.id, {'opening_balance': value, 'opening_date': pbDate(date)});
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _togglePrivate(BuildContext context, Account a) async {
    try {
      await app.updateAccount(a.id, {'private': !a.isPrivate});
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
        final a = app.account(accountId);
        if (a == null) {
          return Scaffold(appBar: AppBar(), body: const Center(child: Text('Konto nicht gefunden.')));
        }
        final txns = app.txns.where((t) => t.accountId == a.id || t.toAccountId == a.id).toList();
        final balance = app.balances[a.id] ?? 0;
        final canPrivate = a.ownerId == app.userId;

        return Scaffold(
          appBar: AppBar(
            title: Text(a.name),
            actions: [
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'opening') _editOpening(context, a);
                  if (v == 'private') _togglePrivate(context, a);
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'opening', child: Text('Startsaldo bearbeiten')),
                  if (canPrivate) PopupMenuItem(value: 'private', child: Text(a.isPrivate ? 'Für alle sichtbar machen' : 'Auf «Privat» stellen')),
                ],
              ),
            ],
          ),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: theme.colorScheme.surfaceContainerHighest,
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text([a.ownerName, a.bank, accountTypeLabel(a.type)].where((s) => s.isNotEmpty).join(' · '),
                        style: theme.textTheme.bodyMedium),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Money(balance, style: theme.textTheme.headlineMedium, color: balance < 0 ? theme.colorScheme.error : null),
                        const SizedBox(width: 8),
                        Text(a.currency, style: theme.textTheme.titleMedium),
                        if (a.isPrivate) const Padding(padding: EdgeInsets.only(left: 8), child: Icon(Icons.lock, size: 18)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    InkWell(
                      onTap: () => _editOpening(context, a),
                      child: Text(
                        app.discreet
                            ? 'Startsaldo per ${dayLabel(a.openingDate)}'
                            : 'Startsaldo ${chf(a.openingBalance)} per ${dayLabel(a.openingDate)} · ändern',
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.primary),
                      ),
                    ),
                    if (a.purpose.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(a.purpose, style: theme.textTheme.bodySmall),
                    ],
                  ],
                ),
              ),
              Expanded(child: TxnList(txns: txns, accountId: a.id)),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => TxnForm(presetAccountId: a.id), fullscreenDialog: true),
            ),
            icon: const Icon(Icons.add),
            label: const Text('Buchung'),
          ),
        );
      },
    );
  }
}
