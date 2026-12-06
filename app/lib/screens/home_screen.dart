import 'dart:async';

import 'package:flutter/material.dart';

import '../format.dart';
import '../models.dart';
import '../state.dart';
import '../widgets.dart';
import 'account_screen.dart';
import 'overview_tab.dart';
import 'recurring_screen.dart';
import 'txn_form.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  Timer? _syncTimer;

  @override
  void initState() {
    super.initState();
    // Offline erfasste Buchungen regelmässig übertragen
    _syncTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if ((app.pending.isNotEmpty || app.offline) && !app.loading) app.loadAll();
    });
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    super.dispose();
  }

  Future<void> _newTxn() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TxnForm(), fullscreenDialog: true));
  }

  @override
  Widget build(BuildContext context) {
    const titles = ['Übersicht', 'Konten', 'Buchungen', 'Einstellungen'];
    return ListenableBuilder(listenable: app, builder: (context, _) {
      final theme = Theme.of(context);
      final Widget page = switch (_tab) {
        // ignore: prefer_const_constructors
        0 => OverviewTab(),
        // ignore: prefer_const_constructors
        1 => AccountsTab(),
        2 => TxnList(txns: app.txns),
        // ignore: prefer_const_constructors
        _ => SettingsTab(),
      };
      return Scaffold(
        appBar: AppBar(
          title: Text(titles[_tab]),
          actions: [
            IconButton(
              onPressed: app.toggleDiscreet,
              icon: Icon(app.discreet ? Icons.visibility_off : Icons.visibility),
              tooltip: 'Diskret-Modus',
            ),
            IconButton(
              onPressed: app.loading ? null : app.loadAll,
              icon: const Icon(Icons.refresh),
              tooltip: 'Aktualisieren',
            ),
          ],
          bottom: app.loading
              ? const PreferredSize(preferredSize: Size.fromHeight(2), child: LinearProgressIndicator(minHeight: 2))
              : null,
        ),
        body: Column(
          children: [
            if (app.offline || app.pending.isNotEmpty)
              Material(
                color: theme.colorScheme.tertiaryContainer,
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.cloud_off),
                  title: Text(app.offline ? 'Offline – Daten vom letzten Abgleich' : 'Wird übertragen …'),
                  subtitle: app.pending.isEmpty ? null : Text('${app.pending.length} Buchung(en) warten auf Übertragung'),
                ),
              ),
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 820), child: page),
              ),
            ),
          ],
        ),
        floatingActionButton: _tab == 3
            ? null
            : FloatingActionButton.extended(onPressed: _newTxn, icon: const Icon(Icons.add), label: const Text('Buchung')),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.insights_outlined), selectedIcon: Icon(Icons.insights), label: 'Übersicht'),
            NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet), label: 'Konten'),
            NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Buchungen'),
            NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Einstellungen'),
          ],
        ),
      );
    });
  }
}

// ---------------- Konten ----------------

class AccountsTab extends StatelessWidget {
  const AccountsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final groups = <String, List<Account>>{};
    for (final a in app.activeAccounts) {
      groups.putIfAbsent(a.ownerName.isEmpty ? 'Weitere' : a.ownerName, () => []).add(a);
    }
    final order = groups.keys.toList()
      ..sort((x, y) {
        int rank(String k) => k == 'Gemeinsam' ? 0 : (k == app.userName ? 1 : 2);
        return rank(x).compareTo(rank(y));
      });

    if (app.error != null && app.accounts.isEmpty) {
      return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(app.error!)));
    }

    return RefreshIndicator(
      onRefresh: app.loadAll,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          for (final g in order) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
              child: Row(
                children: [
                  Expanded(child: Text(g, style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.primary))),
                  Money(
                    groups[g]!.where((a) => a.currency == 'CHF').fold<int>(0, (s, a) => s + (app.balances[a.id] ?? 0)),
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
            ),
            for (final a in groups[g]!)
              ListTile(
                leading: CircleAvatar(child: Icon(_accountIcon(a.type), size: 20)),
                title: Row(children: [
                  Flexible(child: Text(a.name, overflow: TextOverflow.ellipsis)),
                  if (a.isPrivate) const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.lock, size: 14)),
                ]),
                subtitle: Text([a.bank, accountTypeLabel(a.type)].where((s) => s.isNotEmpty).join(' · ')),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Money(app.balances[a.id] ?? 0, color: (app.balances[a.id] ?? 0) < 0 ? theme.colorScheme.error : null),
                    if (a.currency != 'CHF') Text(a.currency, style: theme.textTheme.bodySmall),
                  ],
                ),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AccountScreen(accountId: a.id))),
              ),
          ],
        ],
      ),
    );
  }

  IconData _accountIcon(String type) => switch (type) {
        'credit_card' => Icons.credit_card,
        'savings' => Icons.savings_outlined,
        'pillar3a' => Icons.elderly_outlined,
        'depot' => Icons.show_chart,
        'crypto' => Icons.currency_bitcoin,
        'cash' => Icons.payments_outlined,
        _ => Icons.account_balance_outlined,
      };
}

// ---------------- Buchungsliste ----------------

class TxnList extends StatelessWidget {
  final List<Txn> txns;
  final String? accountId; // wenn gesetzt: Beträge aus Sicht dieses Kontos
  const TxnList({super.key, required this.txns, this.accountId});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (txns.isEmpty) {
      return RefreshIndicator(
        onRefresh: app.loadAll,
        child: ListView(children: const [
          SizedBox(height: 120),
          Center(child: Text('Noch keine Buchungen.')),
        ]),
      );
    }
    final children = <Widget>[];
    DateTime? lastDay;
    for (final t in txns) {
      if (lastDay == null || t.date != lastDay) {
        lastDay = t.date;
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(longDayLabel(t.date), style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary)),
        ));
      }
      children.add(_TxnTile(t: t, accountId: accountId));
    }
    return RefreshIndicator(
      onRefresh: app.loadAll,
      child: ListView(padding: const EdgeInsets.only(bottom: 96), children: children),
    );
  }
}

class _TxnTile extends StatelessWidget {
  final Txn t;
  final String? accountId;
  const _TxnTile({required this.t, this.accountId});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cat = app.category(t.categoryId);
    final from = app.account(t.accountId);
    final to = app.account(t.toAccountId);

    final int value;
    if (accountId != null) {
      value = t.effectOn(accountId!);
    } else {
      value = t.kind == 'income' ? t.amount : (t.kind == 'expense' ? -t.amount : t.amount);
    }
    final color = t.kind == 'transfer'
        ? theme.colorScheme.onSurfaceVariant
        : (value > 0 ? Colors.green.shade700 : theme.colorScheme.error);

    final title = t.payee.isNotEmpty
        ? t.payee
        : (t.kind == 'transfer' ? 'Umbuchung' : (cat?.name ?? 'Ohne Kategorie'));
    final subtitleParts = <String>[
      if (t.kind == 'transfer') '${from?.name ?? '?'} → ${to?.name ?? '?'}' else from?.label ?? '',
      if (cat != null && t.payee.isNotEmpty) cat.name,
      if (t.note.isNotEmpty) t.note,
    ];

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: theme.colorScheme.surfaceContainerHighest,
        child: Icon(kindIcon(t.kind), color: color, size: 20),
      ),
      title: Row(children: [
        Flexible(child: Text(title, overflow: TextOverflow.ellipsis)),
        if (t.isPrivate) const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.lock, size: 14)),
        if (t.recurringId.isNotEmpty) const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.repeat, size: 14)),
      ]),
      subtitle: Text(subtitleParts.where((s) => s.isNotEmpty).join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Money(value, sign: t.kind != 'transfer' || accountId != null, color: color),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => TxnForm(txn: t), fullscreenDialog: true)),
    );
  }
}

// ---------------- Einstellungen ----------------

class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        ListTile(
          leading: const Icon(Icons.person_outline),
          title: Text(app.userName.isEmpty ? 'Angemeldet' : app.userName),
          subtitle: Text(app.userEmail),
        ),
        ListTile(
          leading: const Icon(Icons.home_outlined),
          title: Text((app.household?['name'] ?? '').toString()),
          subtitle: const Text('Haushalt'),
        ),
        ListTile(leading: const Icon(Icons.dns_outlined), title: Text(app.server), subtitle: const Text('Server')),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.repeat),
          title: const Text('Daueraufträge'),
          subtitle: Text('${app.recurring.where((r) => r.active).length} aktiv'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RecurringScreen())),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.visibility_off_outlined),
          title: const Text('Diskret-Modus'),
          subtitle: const Text('Alle Beträge ausblenden'),
          value: app.discreet,
          onChanged: (_) => app.toggleDiscreet(),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.logout),
          title: const Text('Abmelden'),
          onTap: app.logout,
        ),
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('myFinance 0.2 · Etappe 1', textAlign: TextAlign.center),
        ),
      ],
    );
  }
}
