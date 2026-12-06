import 'format.dart';

String _s(Map<String, dynamic> j, String k) => (j[k] ?? '').toString();
int _i(Map<String, dynamic> j, String k) => (j[k] is num) ? (j[k] as num).round() : 0;
bool _b(Map<String, dynamic> j, String k) => j[k] == true;

class Account {
  final String id;
  final String name;
  final String type;
  final String purpose;
  final String bank;
  final String ownerId;
  final String ownerName;
  final String currency;
  final int openingBalance;
  final DateTime openingDate;
  final bool isPrivate;
  final bool archived;
  final int sort;

  Account.fromJson(Map<String, dynamic> j)
      : id = _s(j, 'id'),
        name = _s(j, 'name'),
        type = _s(j, 'type'),
        purpose = _s(j, 'purpose'),
        bank = _s(j, 'bank'),
        ownerId = _s(j, 'owner'),
        ownerName = _s(j, 'owner_name'),
        currency = _s(j, 'currency').isEmpty ? 'CHF' : _s(j, 'currency'),
        openingBalance = _i(j, 'opening_balance'),
        openingDate = parsePbDate(_s(j, 'opening_date')),
        isPrivate = _b(j, 'private'),
        archived = _b(j, 'archived'),
        sort = _i(j, 'sort');

  String get label => ownerName.isEmpty ? name : '$name · $ownerName';
}

class Kategorie {
  final String id;
  final String code;
  final String name;
  final String kind; // expense, income, saving
  final String parentId;
  final int sort;
  final bool archived;

  Kategorie.fromJson(Map<String, dynamic> j)
      : id = _s(j, 'id'),
        code = _s(j, 'code'),
        name = _s(j, 'name'),
        kind = _s(j, 'kind'),
        parentId = _s(j, 'parent'),
        sort = _i(j, 'sort'),
        archived = _b(j, 'archived');

  String get label => code.isEmpty ? name : '$code  $name';
}

class Txn {
  final String id;
  final String kind; // expense, income, transfer
  final DateTime date;
  final int amount; // Rappen, positiv
  final String accountId;
  final String toAccountId;
  final String categoryId;
  final String payee;
  final String note;
  final bool isPrivate;
  final String createdBy;
  final String recurringId;

  Txn.fromJson(Map<String, dynamic> j)
      : id = _s(j, 'id'),
        kind = _s(j, 'kind'),
        date = parsePbDate(_s(j, 'date')),
        amount = _i(j, 'amount'),
        accountId = _s(j, 'account'),
        toAccountId = _s(j, 'to_account'),
        categoryId = _s(j, 'category'),
        payee = _s(j, 'payee'),
        note = _s(j, 'note'),
        isPrivate = _b(j, 'private'),
        createdBy = _s(j, 'created_by'),
        recurringId = _s(j, 'recurring');

  /// Wirkung auf ein bestimmtes Konto (positiv = Zufluss).
  int effectOn(String account) {
    if (kind == 'income' && accountId == account) return amount;
    if (kind == 'expense' && accountId == account) return -amount;
    if (kind == 'transfer') {
      if (accountId == account) return -amount;
      if (toAccountId == account) return amount;
    }
    return 0;
  }
}

class Recurring {
  final String id;
  final String name;
  final String kind;
  final int amount;
  final String accountId;
  final String toAccountId;
  final String categoryId;
  final String payee;
  final String note;
  final String interval; // monthly, quarterly, yearly
  final DateTime nextDate;
  final DateTime? endDate;
  final String paymentMethod;
  final bool active;
  final bool isPrivate;
  final String createdBy;

  Recurring.fromJson(Map<String, dynamic> j)
      : id = _s(j, 'id'),
        name = _s(j, 'name'),
        kind = _s(j, 'kind'),
        amount = _i(j, 'amount'),
        accountId = _s(j, 'account'),
        toAccountId = _s(j, 'to_account'),
        categoryId = _s(j, 'category'),
        payee = _s(j, 'payee'),
        note = _s(j, 'note'),
        interval = _s(j, 'interval'),
        nextDate = parsePbDate(_s(j, 'next_date')),
        endDate = _s(j, 'end_date').isEmpty ? null : parsePbDate(_s(j, 'end_date')),
        paymentMethod = _s(j, 'payment_method'),
        active = _b(j, 'active'),
        isPrivate = _b(j, 'private'),
        createdBy = _s(j, 'created_by');

  /// Hochgerechnet auf einen Monat (Rappen).
  int get monthly => switch (interval) {
        'yearly' => (amount / 12).round(),
        'quarterly' => (amount / 3).round(),
        _ => amount,
      };
}

String intervalLabel(String i) => switch (i) {
      'yearly' => 'jährlich',
      'quarterly' => 'vierteljährlich',
      _ => 'monatlich',
    };
