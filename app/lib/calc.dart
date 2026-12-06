// Auswertungen: Monatswerte, Kategorien, Ausgleich zwischen Personen.

import 'models.dart';
import 'state.dart';

class MonthTotals {
  int income = 0;
  int expense = 0; // ohne Sparen
  int saving = 0;
  int get rest => income - expense - saving;
  int? get savingRate => income > 0 ? ((income - expense) / income * 100).round() : null;
}

bool inMonth(Txn t, int year, int month) => t.date.year == year && t.date.month == month;

/// Gehört die Buchung zu «Meine» (eigene und gemeinsame Konten)?
bool isMine(Txn t) {
  final a = app.account(t.accountId);
  return a != null && (a.ownerId == app.userId || a.ownerName == 'Gemeinsam');
}

MonthTotals totalsFor(Iterable<Txn> txns) {
  final m = MonthTotals();
  for (final t in txns) {
    final cat = app.category(t.categoryId);
    if (t.kind == 'income') {
      m.income += t.amount;
    } else if (t.kind == 'expense' && cat?.kind == 'deduction') {
      m.income -= t.amount; // Lohnabzüge: Einnahmen zählen netto
    } else if (t.kind == 'expense') {
      if (cat?.kind == 'saving') {
        m.saving += t.amount;
      } else {
        m.expense += t.amount;
      }
    } else if (t.kind == 'transfer' && cat?.kind == 'saving') {
      m.saving += t.amount;
    }
  }
  return m;
}

/// Ausgaben pro Oberkategorie (Label -> Rappen), absteigend sortiert.
List<MapEntry<String, int>> expensesByGroup(Iterable<Txn> txns) {
  final by = <String, int>{};
  for (final t in txns) {
    if (t.kind != 'expense') continue;
    final cat = app.category(t.categoryId);
    if (cat?.kind == 'deduction') continue;
    final parent = cat == null ? null : app.category(cat.parentId);
    final key = parent?.label ?? cat?.label ?? 'Ohne Kategorie';
    by[key] = (by[key] ?? 0) + t.amount;
  }
  return by.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
}

/// Ausgaben einer Kategorie (inkl. Unterkategorien) in einem Monat.
int spentInCategory(String categoryId, int year, int month, {String ownerName = ''}) {
  var sum = 0;
  for (final t in app.txns) {
    if (t.kind != 'expense' || !inMonth(t, year, month)) continue;
    final c = app.category(t.categoryId);
    if (c == null) continue;
    if (c.id != categoryId && c.parentId != categoryId) continue;
    if (ownerName.isNotEmpty && app.account(t.accountId)?.ownerName != ownerName) continue;
    sum += t.amount;
  }
  return sum;
}

class BudgetStatus {
  final Budget budget;
  final int spent;
  BudgetStatus(this.budget, this.spent);
  double get ratio => budget.amount == 0 ? 0 : spent / budget.amount;
  int get left => budget.amount - spent;
}

List<BudgetStatus> budgetStatus(int year, int month) => [
      for (final b in app.budgets) BudgetStatus(b, spentInCategory(b.categoryId, year, month, ownerName: b.ownerName)),
    ]..sort((a, b) => b.ratio.compareTo(a.ratio));

/// Anteil einer Person an einer geteilten Ausgabe.
double shareOf(String person, String mode) {
  final people = app.people;
  if (people.isEmpty) return 0;
  if (mode == 'half') return 1 / people.length;
  final s = app.shares;
  final total = people.fold<double>(0, (sum, p) => sum + (s[p] ?? 0));
  if (total <= 0) return 1 / people.length;
  return (s[person] ?? 0) / total;
}

/// Saldo pro Person aus geteilten Ausgaben und Ausgleichszahlungen.
/// Positiv = bekommt Geld, negativ = schuldet Geld.
Map<String, int> settlement() {
  final people = app.people;
  final net = {for (final p in people) p: 0.0};
  for (final t in app.txns) {
    if (t.shareMode.isEmpty) continue;
    final payer = app.account(t.accountId)?.ownerName ?? '';
    if (!net.containsKey(payer)) continue;
    if (t.shareMode == 'settle' && t.kind == 'transfer') {
      final receiver = app.account(t.toAccountId)?.ownerName ?? '';
      if (!net.containsKey(receiver) || receiver == payer) continue;
      net[payer] = net[payer]! + t.amount;
      net[receiver] = net[receiver]! - t.amount;
    } else if (t.kind == 'expense') {
      for (final p in people) {
        if (p == payer) continue;
        final part = t.amount * shareOf(p, t.shareMode);
        net[p] = net[p]! - part;
        net[payer] = net[payer]! + part;
      }
    }
  }
  return {for (final e in net.entries) e.key: e.value.round()};
}

/// Median der letzten Ausgaben einer Kategorie (für den Ausreisser-Hinweis).
int? typicalAmount(String categoryId) {
  final amounts = app.txns.where((t) => t.kind == 'expense' && t.categoryId == categoryId).take(20).map((t) => t.amount).toList();
  if (amounts.length < 5) return null;
  amounts.sort();
  return amounts[amounts.length ~/ 2];
}

/// Regulärer Lohn (1.1) und Extra-Einnahmen (Zulagen, Bonus, De-Icing, 13. Lohn), brutto.
class IncomeSplit {
  int base = 0;
  int extra = 0;
  final Map<String, int> extraByCategory = {};
}

IncomeSplit incomeSplit(Iterable<Txn> txns) {
  final r = IncomeSplit();
  for (final t in txns) {
    if (t.kind != 'income') continue;
    final c = app.category(t.categoryId);
    if (c == null) continue;
    if (c.code == '1.1') {
      r.base += t.amount;
    } else if (const ['1.2', '1.3', '1.4', '1.5'].contains(c.code)) {
      r.extra += t.amount;
      r.extraByCategory[c.name] = (r.extraByCategory[c.name] ?? 0) + t.amount;
    }
  }
  return r;
}
