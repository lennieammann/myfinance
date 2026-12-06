import 'format.dart';
import 'state.dart';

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

  String get label => (code.isEmpty || !app.showCodes) ? name : '$code  $name';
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
  final String groupId;
  final String shareMode; // '', income, half, settle
  final String receipt;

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
        recurringId = _s(j, 'recurring'),
        groupId = _s(j, 'group_id'),
        shareMode = _s(j, 'share_mode'),
        receipt = _s(j, 'receipt');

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

class Budget {
  final String id;
  final String categoryId;
  final int amount; // Rappen pro Monat
  final String ownerName;

  Budget.fromJson(Map<String, dynamic> j)
      : id = _s(j, 'id'),
        categoryId = _s(j, 'category'),
        amount = _i(j, 'amount'),
        ownerName = _s(j, 'owner_name');
}

class Template {
  final String id;
  final String name;
  final String kind;
  final int amount;
  final String accountId;
  final String toAccountId;
  final String categoryId;
  final String payee;
  final bool isPrivate;

  Template.fromJson(Map<String, dynamic> j)
      : id = _s(j, 'id'),
        name = _s(j, 'name'),
        kind = _s(j, 'kind'),
        amount = _i(j, 'amount'),
        accountId = _s(j, 'account'),
        toAccountId = _s(j, 'to_account'),
        categoryId = _s(j, 'category'),
        payee = _s(j, 'payee'),
        isPrivate = _b(j, 'private');
}

class Reserve {
  final String id;
  final String name;
  final String accountId;
  final String categoryId;
  final int amountYear;
  final int dueMonth; // 0 = Reserve ohne Fälligkeit
  final int target;
  final bool active;

  Reserve.fromJson(Map<String, dynamic> j)
      : id = _s(j, 'id'),
        name = _s(j, 'name'),
        accountId = _s(j, 'account'),
        categoryId = _s(j, 'category'),
        amountYear = _i(j, 'amount_year'),
        dueMonth = _i(j, 'due_month'),
        target = _i(j, 'target'),
        active = _b(j, 'active');

  int get monthly => (amountYear / 12).round();

  /// Nächste Fälligkeit ab [today] (nur bei Jahresrechnungen).
  DateTime? nextDue(DateTime today) {
    if (dueMonth < 1) return null;
    final thisYear = DateTime(today.year, dueMonth, 1);
    return thisYear.isBefore(DateTime(today.year, today.month, 1)) ? DateTime(today.year + 1, dueMonth, 1) : thisYear;
  }

  /// Soll-Bestand heute: angespart seit der letzten Fälligkeit (wie in der Master-Datei).
  int soll(DateTime today) {
    if (dueMonth < 1) {
      return target > 0 ? target : amountYear;
    }
    // Wie in der Master-Datei: Jahresbetrag minus das, was bis zur Fälligkeit noch einbezahlt wird.
    final monthsUntilDue = (dueMonth - today.month + 12) % 12;
    return (amountYear * (12 - monthsUntilDue) / 12).round();
  }
}

class Document {
  final String id;
  final String kind; // receipt, invoice
  final String status; // open, paid
  final String file;
  final int amount;
  final String creditor;
  final String iban;
  final String reference;
  final String message;
  final DateTime? dueDate;
  final String categoryId;
  final String accountId;
  final String transactionId;
  final bool isPrivate;
  final String createdBy;
  final DateTime created;

  Document.fromJson(Map<String, dynamic> j)
      : id = _s(j, 'id'),
        kind = _s(j, 'kind'),
        status = _s(j, 'status'),
        file = _s(j, 'file'),
        amount = _i(j, 'amount'),
        creditor = _s(j, 'creditor'),
        iban = _s(j, 'iban'),
        reference = _s(j, 'reference'),
        message = _s(j, 'message'),
        dueDate = _s(j, 'due_date').isEmpty ? null : parsePbDate(_s(j, 'due_date')),
        categoryId = _s(j, 'category'),
        accountId = _s(j, 'account'),
        transactionId = _s(j, 'transaction'),
        isPrivate = _b(j, 'private'),
        createdBy = _s(j, 'created_by'),
        created = parsePbDate(_s(j, 'created'));

  bool get isPdf => file.toLowerCase().endsWith('.pdf');
}
