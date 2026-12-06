import 'dart:async';

import 'package:flutter/material.dart';

import '../format.dart';
import '../models.dart';
import '../state.dart';
import '../widgets.dart';
import 'account_screen.dart';
import 'overview_tab.dart';
import 'budgets_screen.dart';
import 'categories_screen.dart';
import 'planning_screens.dart';
import 'recurring_screen.dart';
import 'reserves_screen.dart';
import 'shared_screen.dart';
import 'invoices_screen.dart';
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
    const titles = ['Übersicht', 'Konten', 'Buchungen', 'Planen', 'Einstellungen'];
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
        3 => PlanTab(),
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
        floatingActionButton: _tab >= 3
            ? null
            : FloatingActionButton.extended(onPressed: _newTxn, icon: const Icon(Icons.add), label: const Text('Buchung')),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.insights_outlined), selectedIcon: Icon(Icons.insights), label: 'Übersicht'),
            NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet), label: 'Konten'),
            NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Buchungen'),
            NavigationDestination(icon: Icon(Icons.event_note_outlined), selectedIcon: Icon(Icons.event_note), label: 'Planen'),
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
          Card(
            margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Expanded(child: Text('Total aller Konten (CHF)', style: theme.textTheme.titleMedium)),
                Money(
                  app.activeAccounts.where((a) => a.currency == 'CHF').fold<int>(0, (s, a) => s + (app.balances[a.id] ?? 0)),
                  style: theme.textTheme.titleLarge,
                ),
              ]),
            ),
          ),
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
    final shownGroups = <String>{};
    for (final t in txns) {
      if (t.groupId.isNotEmpty && shownGroups.contains(t.groupId)) continue;
      if (lastDay == null || t.date != lastDay) {
        lastDay = t.date;
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(longDayLabel(t.date), style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary)),
        ));
      }
      if (t.groupId.isNotEmpty) {
        final parts = txns.where((x) => x.groupId == t.groupId).toList();
        if (parts.length > 1) {
          shownGroups.add(t.groupId);
          children.add(_GroupTile(parts: parts, accountId: accountId));
          continue;
        }
      }
      children.add(_TxnTile(t: t, accountId: accountId));
    }
    return RefreshIndicator(
      onRefresh: app.loadAll,
      child: ListView(padding: const EdgeInsets.only(bottom: 96), children: children),
    );
  }
}

/// Zusammengehörende Buchungen (Lohnabrechnung, Aufteilung) als eine Zeile.
class _GroupTile extends StatelessWidget {
  final List<Txn> parts;
  final String? accountId;
  const _GroupTile({required this.parts, this.accountId});

  int _value(Txn t) => accountId != null ? t.effectOn(accountId!) : (t.kind == 'income' ? t.amount : -t.amount);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final first = parts.first;
    final sum = parts.fold<int>(0, (s, t) => s + _value(t));
    final color = sum >= 0 ? Colors.green.shade700 : theme.colorScheme.error;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: theme.colorScheme.surfaceContainerHighest,
        child: Icon(Icons.layers_outlined, color: color, size: 20),
      ),
      title: Text(first.payee.isNotEmpty ? first.payee : 'Aufgeteilte Buchung', overflow: TextOverflow.ellipsis),
      subtitle: Text('${parts.length} Positionen · ${app.account(first.accountId)?.label ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Money(sum, sign: true, color: color),
      onTap: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (ctx) => SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.7,
          child: ListView(children: [
            ListTile(
              title: Text(first.payee.isNotEmpty ? first.payee : 'Aufgeteilte Buchung', style: theme.textTheme.titleLarge),
              subtitle: Text(dayLabel(first.date)),
              trailing: Money(sum, sign: true, color: color, style: theme.textTheme.titleMedium),
            ),
            const Divider(),
            for (final t in parts) _TxnTile(t: t, accountId: accountId),
          ]),
        ),
      ),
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

  Future<void> _changePassword(BuildContext context) async {
    final oldPw = TextEditingController();
    final newPw = TextEditingController();
    final newPw2 = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Passwort ändern'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: oldPw, obscureText: true, decoration: const InputDecoration(labelText: 'Bisheriges Passwort', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(controller: newPw, obscureText: true, decoration: const InputDecoration(labelText: 'Neues Passwort (mind. 10 Zeichen)', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(controller: newPw2, obscureText: true, decoration: const InputDecoration(labelText: 'Neues Passwort wiederholen', border: OutlineInputBorder())),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Ändern')),
        ],
      ),
    );
    if (ok != true) return;
    if (newPw.text.length < 10 || newPw.text != newPw2.text) {
      if (context.mounted) showError(context, 'Das neue Passwort muss mindestens 10 Zeichen haben und zweimal gleich eingegeben werden.');
      return;
    }
    try {
      await app.changePassword(oldPw.text, newPw.text);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Passwort geändert.')));
    } catch (e) {
      if (context.mounted) showError(context, 'Passwort konnte nicht geändert werden. Stimmt das bisherige Passwort?');
    }
  }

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
        ListTile(
          leading: const Icon(Icons.key_outlined),
          title: const Text('Passwort ändern'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _changePassword(context),
        ),
        const Divider(),
        SwitchListTile(
          secondary: const Icon(Icons.visibility_off_outlined),
          title: const Text('Diskret-Modus'),
          subtitle: const Text('Alle Beträge ausblenden'),
          value: app.discreet,
          onChanged: (_) => app.toggleDiscreet(),
        ),
        ListTile(
          leading: const Icon(Icons.category_outlined),
          title: const Text('Kategorien verwalten'),
          subtitle: const Text('Anlegen, umbenennen, ausblenden'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CategoriesScreen())),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.tag),
          title: const Text('Kategorie-Nummern anzeigen'),
          subtitle: const Text('z. B. «5.4 Treibstoff Arbeitsweg» wie in der Master-Datei'),
          value: app.showCodes,
          onChanged: (_) => app.toggleShowCodes(),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.school_outlined),
          title: const Text('Tutorial'),
          subtitle: const Text('Einführung in alle Funktionen'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => TutorialScreen.open(context),
        ),
        ListTile(leading: const Icon(Icons.dns_outlined), title: Text(app.server), subtitle: const Text('Server')),
        ListTile(
          leading: const Icon(Icons.logout),
          title: const Text('Abmelden'),
          onTap: app.logout,
        ),
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('myFinance 0.6.2', textAlign: TextAlign.center),
        ),
      ],
    );
  }
}

// ---------------- Planen ----------------

class PlanTab extends StatelessWidget {
  const PlanTab({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    void open(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
    final activeRec = app.recurring.where((r) => r.active).length;
    final sections = <(String, List<(IconData, String, String, Widget)>)>[
      ('Monatlich', [
        (Icons.description_outlined, 'Rechnungen', app.openInvoices.isEmpty ? 'Foto oder PDF erfassen' : '${app.openInvoices.length} offen', const InvoicesScreen()),
        (Icons.payments_outlined, 'Lohntag', 'Lohn erfassen, Daueraufträge prüfen', const PaydayScreen()),
        (Icons.receipt_long_outlined, 'Lohnabrechnung', 'PDF hochladen und buchen', const PayslipScreen()),
        (Icons.donut_large_outlined, 'Budgets', app.budgets.isEmpty ? 'Noch keine – jetzt einrichten' : '${app.budgets.length} Budgets', const BudgetsScreen()),
      ]),
      ('Fixkosten und Vorsorge', [
        (Icons.repeat, 'Daueraufträge', '$activeRec aktiv', const RecurringScreen()),
        (Icons.savings_outlined, 'Rückstellungen', app.reserves.isEmpty ? 'Noch keine – jetzt übernehmen' : '${app.reserves.length} Posten, Soll und Ist', const ReservesScreen()),
        (Icons.event_note_outlined, 'Fälligkeitskalender', 'Jahresrechnungen der nächsten 12 Monate', const CalendarScreen()),
      ]),
      ('Gemeinsam und Auswertung', [
        (Icons.people_outline, 'Gemeinsam', 'Einkommen, Aufteilung, Ausgleich', const SharedScreen()),
        (Icons.bar_chart, 'Statistiken und Export', 'Jahresverlauf, Vorjahr, Excel, PowerPoint', const StatsScreen()),
      ]),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
      children: [
        for (final sec in sections) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
            child: Text(sec.$1, style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary)),
          ),
          for (final t in sec.$2)
            Card(
              child: ListTile(
                leading: CircleAvatar(child: Icon(t.$1, size: 20)),
                title: Text(t.$2),
                subtitle: Text(t.$3),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => open(t.$4),
              ),
            ),
        ],
      ],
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
    final v = await pickFrom<String>(context, 'Konto', accountOptions(emptyLabel: 'Alle Konten'), selected: _accountId);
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
