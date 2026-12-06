import 'dart:async';

import 'package:flutter/material.dart';

import '../format.dart';
import '../models.dart';
import '../state.dart';
import '../widgets.dart';
import 'account_screen.dart';
import 'overview_tab.dart';
import 'budgets_screen.dart';
import 'planning_screens.dart';
import 'recurring_screen.dart';
import 'reserves_screen.dart';
import 'shared_screen.dart';
import 'payslip_screen.dart';
import 'stats_screen.dart';
import 'tutorial_screen.dart';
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
    // Einführung beim ersten Öffnen
    if (app.prefs.getBool('tutorialSeen') != true) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) TutorialScreen.open(context);
      });
    }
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
        // ignore: prefer_const_constructors
        2 => TxnSearchTab(),
        // ignore: prefer_const_constructors
        _ => SettingsTab(),
      };
      return Scaffold(
        appBar: AppBar(
          title: Text(titles[_tab]),
          actions: [
            IconButton(
              onPressed: () => TutorialScreen.open(context),
              icon: const Icon(Icons.help_outline),
              tooltip: 'Tutorial',
            ),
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
          // ignore: prefer_const_constructors
          QuickTools(),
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
          leading: const Icon(Icons.school_outlined),
          title: const Text('Tutorial'),
          subtitle: const Text('Einführung in alle Funktionen'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => TutorialScreen.open(context),
        ),
        ListTile(
          leading: const Icon(Icons.receipt_long_outlined),
          title: const Text('Lohnabrechnung hochladen'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PayslipScreen())),
        ),
        ListTile(
          leading: const Icon(Icons.people_outline),
          title: const Text('Gemeinsam'),
          subtitle: const Text('Ilenia, Aufteilung, Ausgleich'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SharedScreen())),
        ),
        ListTile(
          leading: const Icon(Icons.bar_chart),
          title: const Text('Statistiken und Export'),
          subtitle: const Text('Excel, PowerPoint, PDF, CSV'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StatsScreen())),
        ),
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
          child: Text('myFinance 0.4 · Etappen 1–4', textAlign: TextAlign.center),
        ),
      ],
    );
  }
}


// ---------------- Schnellzugriff ----------------

class QuickTools extends StatelessWidget {
  const QuickTools({super.key});

  @override
  Widget build(BuildContext context) {
    void open(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
    final activeRec = app.recurring.where((r) => r.active).length;
    final tools = <(IconData, String, String, Widget)>[
      (Icons.repeat, 'Daueraufträge', '$activeRec aktiv', const RecurringScreen()),
      (Icons.savings_outlined, 'Rückstellungen', app.reserves.isEmpty ? 'einrichten' : '${app.reserves.length} Posten', const ReservesScreen()),
      (Icons.event_note_outlined, 'Fälligkeiten', 'nächste 12 Monate', const CalendarScreen()),
      (Icons.receipt_long_outlined, 'Lohnabrechnung', 'PDF hochladen', const PayslipScreen()),
      (Icons.payments_outlined, 'Lohntag', 'Lohn und DAs prüfen', const PaydayScreen()),
      (Icons.donut_large_outlined, 'Budgets', app.budgets.isEmpty ? 'einrichten' : '${app.budgets.length} Budgets', const BudgetsScreen()),
      (Icons.people_outline, 'Gemeinsam', 'Ausgleich', const SharedScreen()),
    ];
    return SizedBox(
      height: 96,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        children: [
          for (final t in tools)
            SizedBox(
              width: 150,
              child: Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => open(t.$4),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(t.$1, size: 20),
                      const SizedBox(height: 4),
                      Text(t.$2, style: Theme.of(context).textTheme.labelLarge, overflow: TextOverflow.ellipsis),
                      Text(t.$3, style: Theme.of(context).textTheme.bodySmall, overflow: TextOverflow.ellipsis),
                    ]),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------- Buchungen mit Suche und Filter ----------------

class TxnSearchTab extends StatefulWidget {
  const TxnSearchTab({super.key});
  @override
  State<TxnSearchTab> createState() => _TxnSearchTabState();
}

class _TxnSearchTabState extends State<TxnSearchTab> {
  final _query = TextEditingController();
  String _kind = '';
  String _accountId = '';
  String _categoryId = '';
  DateTime? _month;

  bool get _filtered => _kind.isNotEmpty || _accountId.isNotEmpty || _categoryId.isNotEmpty || _month != null || _query.text.isNotEmpty;

  bool _match(Txn t) {
    if (_kind.isNotEmpty && t.kind != _kind) return false;
    if (_accountId.isNotEmpty && t.accountId != _accountId && t.toAccountId != _accountId) return false;
    if (_categoryId.isNotEmpty && t.categoryId != _categoryId && app.category(t.categoryId)?.parentId != _categoryId) return false;
    if (_month != null && (t.date.year != _month!.year || t.date.month != _month!.month)) return false;
    final q = _query.text.trim().toLowerCase();
    if (q.isEmpty) return true;
    final hay = [t.payee, t.note, app.category(t.categoryId)?.label ?? '', app.account(t.accountId)?.name ?? ''].join(' ').toLowerCase();
    if (hay.contains(q)) return true;
    final asAmount = parseRappen(q);
    return asAmount != null && asAmount == t.amount;
  }

  Future<void> _pickAccount() async {
    final v = await pickFrom<String>(context, 'Konto', [
      const PickOption('', 'Alle Konten'),
      for (final a in app.activeAccounts) PickOption(a.id, a.name, group: a.ownerName),
    ], selected: _accountId);
    if (v != null) setState(() => _accountId = v);
  }

  Future<void> _pickCategory() async {
    final v = await pickFrom<String>(context, 'Kategorie', [
      const PickOption('', 'Alle Kategorien'),
      for (final c in app.categories.where((c) => !c.archived)) PickOption(c.id, c.label, subtitle: c.parentId.isEmpty ? 'ganze Gruppe' : null),
    ], selected: _categoryId);
    if (v != null) setState(() => _categoryId = v);
  }

  Future<void> _pickMonth() async {
    final now = DateTime.now();
    final months = [for (var i = -24; i <= 2; i++) DateTime(now.year, now.month + i)].reversed.toList();
    final v = await pickFrom<int>(context, 'Monat', [
      const PickOption(0, 'Alle Monate'),
      for (var i = 0; i < months.length; i++) PickOption(i + 1, '${monthNamesLong[months[i].month - 1]} ${months[i].year}'),
    ]);
    if (v != null) setState(() => _month = v == 0 ? null : months[v - 1]);
  }

  @override
  Widget build(BuildContext context) {
    final list = app.txns.where(_match).toList();
    final sum = list.fold<int>(0, (s, t) => s + (t.kind == 'income' ? t.amount : (t.kind == 'expense' ? -t.amount : 0)));
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: TextField(
          controller: _query,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'Suchen (Händler, Notiz, Betrag …)',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _query.text.isEmpty ? null : IconButton(icon: const Icon(Icons.clear), onPressed: () => setState(_query.clear)),
            border: const OutlineInputBorder(),
            isDense: true,
          ),
        ),
      ),
      SizedBox(
        height: 48,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          children: [
            for (final k in const [('', 'Alle'), ('expense', 'Ausgaben'), ('income', 'Einnahmen'), ('transfer', 'Umbuchungen')])
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(label: Text(k.$2), selected: _kind == k.$1, onSelected: (_) => setState(() => _kind = k.$1)),
              ),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: FilterChip(
                label: Text(_accountId.isEmpty ? 'Konto' : (app.account(_accountId)?.name ?? 'Konto')),
                selected: _accountId.isNotEmpty,
                onSelected: (_) => _pickAccount(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: FilterChip(
                label: Text(_categoryId.isEmpty ? 'Kategorie' : (app.category(_categoryId)?.name ?? 'Kategorie')),
                selected: _categoryId.isNotEmpty,
                onSelected: (_) => _pickCategory(),
              ),
            ),
            FilterChip(
              label: Text(_month == null ? 'Monat' : '${monthNamesLong[_month!.month - 1]} ${_month!.year}'),
              selected: _month != null,
              onSelected: (_) => _pickMonth(),
            ),
          ],
        ),
      ),
      if (_filtered)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(children: [
            Expanded(child: Text('${list.length} Buchungen')),
            Money(sum, sign: true),
          ]),
        ),
      Expanded(child: TxnList(txns: list)),
    ]);
  }
}

const monthNamesLong = ['Januar', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember'];
