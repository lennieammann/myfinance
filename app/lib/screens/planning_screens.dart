import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../format.dart';
import '../models.dart';
import '../state.dart';
import '../widgets.dart';
import 'overview_tab.dart' show monthNames;
import 'payslip_screen.dart';

// ---------------- Fälligkeitskalender ----------------

class _DueItem {
  final String title;
  final String subtitle;
  final int amount;
  final IconData icon;
  _DueItem(this.title, this.subtitle, this.amount, this.icon);
}

/// Jahresrechnungen und nicht-monatliche Daueraufträge der nächsten 12 Monate.
class CalendarScreen extends StatelessWidget {
  const CalendarScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final theme = Theme.of(context);
        final now = DateTime.now();
        final months = [for (var i = 0; i < 12; i++) DateTime(now.year, now.month + i)];
        final items = <String, List<_DueItem>>{};
        String key(DateTime d) => '${d.year}-${d.month}';

        for (final r in app.reserves.where((r) => r.active && r.dueMonth > 0)) {
          for (final m in months) {
            if (m.month == r.dueMonth) {
              items.putIfAbsent(key(m), () => []).add(_DueItem(r.name, 'Rückstellung · ${app.account(r.accountId)?.label ?? ''}', r.amountYear, Icons.savings_outlined));
            }
          }
        }
        for (final r in app.recurring.where((r) => r.active && r.interval != 'monthly')) {
          var d = r.nextDate;
          final step = r.interval == 'yearly' ? 12 : 3;
          while (d.isBefore(months.last.add(const Duration(days: 31)))) {
            final k = key(d);
            if (months.any((m) => key(m) == k)) {
              items.putIfAbsent(k, () => []).add(_DueItem(r.name, '${intervalLabel(r.interval)} am ${d.day}.${d.month}.', r.amount, Icons.repeat));
            }
            d = DateTime(d.year, d.month + step, d.day);
          }
        }

        return Scaffold(
          appBar: AppBar(title: const Text('Fälligkeitskalender')),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  const Text('Jahresrechnungen aus den Rückstellungen und nicht-monatliche Daueraufträge der nächsten 12 Monate.'),
                  for (final m in months) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 20, bottom: 4),
                      child: Row(children: [
                        Expanded(child: Text('${monthNames[m.month - 1]} ${m.year}', style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.primary))),
                        Money((items[key(m)] ?? []).fold<int>(0, (s, i) => s + i.amount), style: theme.textTheme.titleMedium),
                      ]),
                    ),
                    if ((items[key(m)] ?? []).isEmpty) Text('Nichts fällig', style: theme.textTheme.bodySmall),
                    for (final i in items[key(m)] ?? <_DueItem>[])
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(i.icon),
                        title: Text(i.title),
                        subtitle: Text(i.subtitle),
                        trailing: Money(i.amount),
                      ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ---------------- Lohntag-Assistent ----------------

class PaydayScreen extends StatefulWidget {
  const PaydayScreen({super.key});
  @override
  State<PaydayScreen> createState() => _PaydayScreenState();
}

class _PaydayScreenState extends State<PaydayScreen> {
  final _salary = TextEditingController();
  bool _busy = false;
  final Set<String> _checked = {};

  Account? get _main {
    for (final a in app.activeAccounts) {
      if (a.ownerId == app.userId && a.name.startsWith('Hauptkonto')) return a;
    }
    return null;
  }

  Kategorie? get _salaryCat {
    for (final c in app.categories) {
      if (c.code == '1.1') return c;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    // Letzten Lohn als Vorschlag
    for (final t in app.txns) {
      if (t.kind == 'income' && t.categoryId == _salaryCat?.id) {
        _salary.text = rappenToInput(t.amount);
        break;
      }
    }
  }

  bool _salaryBookedThisMonth() {
    final now = DateTime.now();
    return app.txns.any((t) => t.kind == 'income' && t.categoryId == _salaryCat?.id && t.date.year == now.year && t.date.month == now.month);
  }

  Future<void> _bookSalary() async {
    final amount = parseRappen(_salary.text);
    final main = _main;
    if (amount == null || amount <= 0 || main == null) {
      showError(context, 'Bitte Lohnbetrag eingeben (und ein Hauptkonto muss vorhanden sein).');
      return;
    }
    setState(() => _busy = true);
    try {
      await app.saveTxn(
        kind: 'income',
        date: pbDate(dateOnly(DateTime.now())),
        amount: amount,
        accountId: main.id,
        categoryId: _salaryCat?.id ?? '',
        payee: 'Lohn',
      );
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
        final main = _main;
        final now = DateTime.now();
        final das = app.recurring.where((r) => r.active && r.accountId == main?.id && r.kind != 'income').toList();
        bool bookedThisMonth(Recurring r) =>
            app.txns.any((t) => t.recurringId == r.id && t.date.year == now.year && t.date.month == now.month);
        final total = das.fold<int>(0, (s, r) => s + r.monthly);
        final balance = main == null ? 0 : (app.balances[main.id] ?? 0);
        final pendingSum = das.where((r) => !bookedThisMonth(r) && r.interval == 'monthly').fold<int>(0, (s, r) => s + r.amount);

        return Scaffold(
          appBar: AppBar(title: const Text('Lohntag')),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text('1. Lohn erfassen', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  if (_salaryBookedThisMonth())
                    const ListTile(leading: Icon(Icons.check_circle, color: Colors.green), title: Text('Lohn für diesen Monat ist erfasst.'))
                  else
                    Row(children: [
                      Expanded(
                        child: TextField(
                          controller: _salary,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r"[0-9.,'’]"))],
                          decoration: InputDecoration(
                            labelText: 'Nettolohn auf ${main?.name ?? 'Hauptkonto'}',
                            prefixText: 'CHF  ',
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      FilledButton(onPressed: _busy ? null : _bookSalary, child: const Text('Erfassen')),
                    ]),
                  if (!_salaryBookedThisMonth())
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PayslipScreen())),
                        icon: const Icon(Icons.receipt_long_outlined),
                        label: const Text('Oder Lohnabrechnung (PDF) hochladen'),
                      ),
                    ),
                  const SizedBox(height: 24),
                  Text('2. Daueraufträge prüfen', style: theme.textTheme.titleMedium),
                  const Text('Hake ab, was du im E-Banking als ausgeführt siehst. Die App bucht aktive Daueraufträge automatisch am Fälligkeitstag.'),
                  if (das.isEmpty)
                    const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Noch keine Daueraufträge vom Hauptkonto erfasst.')),
                  for (final r in das)
                    CheckboxListTile(
                      value: _checked.contains(r.id) || bookedThisMonth(r),
                      onChanged: bookedThisMonth(r) ? null : (v) => setState(() => v == true ? _checked.add(r.id) : _checked.remove(r.id)),
                      title: Text(r.name),
                      subtitle: Text(bookedThisMonth(r)
                          ? 'in der App gebucht'
                          : '${intervalLabel(r.interval)} · nächste am ${dayLabel(r.nextDate)}'),
                      secondary: Money(r.amount),
                      contentPadding: EdgeInsets.zero,
                    ),
                  const Divider(height: 32),
                  Text('3. Kontrolle Hauptkonto', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Row(children: [const Expanded(child: Text('Saldo jetzt')), Money(balance)]),
                  Row(children: [const Expanded(child: Text('Noch offene Daueraufträge diesen Monat')), Money(-pendingSum)]),
                  Row(children: [
                    const Expanded(child: Text('Saldo nach allen Daueraufträgen')),
                    Money(balance - pendingSum,
                        style: theme.textTheme.titleMedium, color: balance - pendingSum < 0 ? theme.colorScheme.error : Colors.green.shade700),
                  ]),
                  const SizedBox(height: 8),
                  Text(app.discreet ? '' : 'Daueraufträge vom Hauptkonto total: ${chf(total)} pro Monat', style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
