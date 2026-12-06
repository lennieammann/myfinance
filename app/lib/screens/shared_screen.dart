import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../calc.dart';
import '../format.dart';
import '../state.dart';
import '../widgets.dart';

/// Gemeinsam: Mitglieder, Aufteilungsschlüssel, Ausgleich «wer schuldet wem».
class SharedScreen extends StatelessWidget {
  const SharedScreen({super.key});

  Future<void> _addMember(BuildContext context) async {
    final email = TextEditingController();
    final name = TextEditingController(text: app.people.firstWhere((p) => p != app.userName, orElse: () => ''));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Person hinzufügen'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Lege die Person zuerst im Admin-Dashboard unter «users» an. Danach hier ihre E-Mail eintragen.'),
          const SizedBox(height: 12),
          TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'E-Mail', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Name (wie bei den Konten)', border: OutlineInputBorder())),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Hinzufügen')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final n = await app.addMember(email.text, name.text);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Hinzugefügt. $n Konten zugeordnet.')));
      }
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _editShares(BuildContext context) async {
    final people = app.people;
    final current = app.shares;
    final ctrls = {for (final p in people) p: TextEditingController(text: (current[p] ?? 100 / people.length).toStringAsFixed(1))};
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Aufteilung nach Einkommen'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Anteil in Prozent, z. B. gemäss Nettolohn. Wird bei «nach Einkommen» geteilten Ausgaben verwendet.'),
          const SizedBox(height: 12),
          for (final p in people)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextField(
                controller: ctrls[p],
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                decoration: InputDecoration(labelText: p, suffixText: '%', border: const OutlineInputBorder()),
              ),
            ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Speichern')),
        ],
      ),
    );
    if (ok != true) return;
    final s = <String, double>{};
    for (final p in people) {
      s[p] = double.tryParse(ctrls[p]!.text.replaceAll(',', '.')) ?? 0;
    }
    try {
      await app.saveShares(s);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _settle(BuildContext context, String debtor, String creditor, int amount) async {
    String? from;
    String? to;
    for (final a in app.activeAccounts) {
      if (from == null && a.ownerName == debtor && a.type == 'giro') from = a.id;
      if (to == null && a.ownerName == creditor && a.type == 'giro') to = a.id;
    }
    if (from == null || to == null) {
      showError(context, 'Kein passendes Konto gefunden.');
      return;
    }
    final String fromId = from;
    final String toId = to;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ausgleich erfassen'),
        content: Text('$debtor überweist ${chf(amount)} an $creditor.\n\n'
            'Von: ${app.account(fromId)?.name}\nAuf: ${app.account(toId)?.name}\n\n'
            'Die Zahlung im E-Banking machst du selbst; hier wird sie nur erfasst.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Erfassen')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await app.saveTxn(
        kind: 'transfer',
        date: pbDate(dateOnly(DateTime.now())),
        amount: amount,
        accountId: fromId,
        toAccountId: toId,
        payee: 'Ausgleich',
        shareMode: 'settle',
      );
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
        final people = app.people;
        final net = settlement();
        final members = ((app.household?['members'] as List?) ?? const []).length;
        // Bei zwei Personen: einfache Aussage «A schuldet B»
        String? debtor;
        String? creditor;
        var amount = 0;
        if (people.length == 2) {
          final a = people[0], b = people[1];
          if ((net[a] ?? 0) < 0) {
            debtor = a;
            creditor = b;
            amount = -(net[a] ?? 0);
          } else if ((net[b] ?? 0) < 0) {
            debtor = b;
            creditor = a;
            amount = -(net[b] ?? 0);
          }
        }
        final shared = app.txns.where((t) => t.shareMode.isNotEmpty).take(30).toList();

        return Scaffold(
          appBar: AppBar(title: const Text('Gemeinsam')),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Text('Ausgleich', style: theme.textTheme.titleMedium),
                        const SizedBox(height: 8),
                        if (debtor == null || amount == 0)
                          const Text('Alles ausgeglichen.')
                        else ...[
                          Text('$debtor schuldet $creditor', style: theme.textTheme.bodyLarge),
                          Money(amount, style: theme.textTheme.headlineSmall),
                          const SizedBox(height: 8),
                          FilledButton.tonal(
                            onPressed: () => _settle(context, debtor!, creditor!, amount),
                            child: const Text('Ausgleich erfassen'),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Text('Berücksichtigt alle als «geteilt» markierten Ausgaben. Private Buchungen der anderen Person sind nicht enthalten.',
                            style: theme.textTheme.bodySmall),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 8),
                  ListTile(
                    leading: const Icon(Icons.pie_chart_outline),
                    title: const Text('Aufteilung nach Einkommen'),
                    subtitle: Text(people.map((p) => '$p ${(app.shares[p] ?? 0).toStringAsFixed(1)} %').join(' · ')),
                    trailing: const Icon(Icons.edit_outlined),
                    onTap: () => _editShares(context),
                  ),
                  ListTile(
                    leading: const Icon(Icons.group_add_outlined),
                    title: const Text('Person hinzufügen'),
                    subtitle: Text('$members Mitglied${members == 1 ? '' : 'er'} im Haushalt'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _addMember(context),
                  ),
                  const Divider(),
                  Text('Zuletzt geteilt', style: theme.textTheme.titleMedium),
                  if (shared.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text('Markiere beim Erfassen einer Ausgabe «Geteilte Ausgabe», dann erscheint sie hier.'),
                    ),
                  for (final t in shared)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(t.payee.isNotEmpty ? t.payee : (app.category(t.categoryId)?.name ?? '')),
                      subtitle: Text('${dayLabel(t.date)} · bezahlt von ${app.account(t.accountId)?.ownerName ?? '?'} · '
                          '${switch (t.shareMode) { 'half' => '50/50', 'income' => 'nach Einkommen', _ => 'Ausgleich' }}'),
                      trailing: Money(t.amount),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
