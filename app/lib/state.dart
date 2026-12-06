import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'models.dart';

const defaultServer = 'https://finance.lennieammann.ch';

late AppState app;

class AppState extends ChangeNotifier {
  final SharedPreferences prefs;
  final Api api;

  bool booting = true;
  bool loading = false;
  bool offline = false;
  String? error;
  bool discreet = false;
  bool showCodes = false;

  Map<String, dynamic>? household;
  List<Account> accounts = [];
  List<Kategorie> categories = [];
  Map<String, int> balances = {};
  List<Txn> txns = [];
  List<Recurring> recurring = [];
  List<Budget> budgets = [];
  List<Template> templates = [];
  List<Reserve> reserves = [];
  List<Map<String, dynamic>> payslips = [];
  List<Document> documents = [];

  /// Offline erfasste Buchungen, die noch an den Server gehen.
  List<Map<String, dynamic>> pending = [];

  AppState._(this.prefs, this.api);

  static Future<AppState> create() async {
    final prefs = await SharedPreferences.getInstance();
    var server = prefs.getString('server') ?? defaultServer;
    // Die Web-App läuft auf dem eigenen Server: dann immer dieselbe Adresse verwenden.
    if (kIsWeb) server = Uri.base.origin;
    final api = Api(server);
    api.token = prefs.getString('token');
    final u = prefs.getString('user');
    if (u != null) {
      try {
        api.user = Map<String, dynamic>.from(jsonDecode(u) as Map);
      } catch (_) {}
    }
    final s = AppState._(prefs, api);
    s.discreet = prefs.getBool('discreet') ?? false;
    s.showCodes = prefs.getBool('showCodes') ?? false;
    try {
      final p = prefs.getString('pending');
      if (p != null) s.pending = (jsonDecode(p) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {}
    return s;
  }

  bool get loggedIn => api.token != null;
  String get userId => (api.user?['id'] ?? '').toString();
  String get userEmail => (api.user?['email'] ?? '').toString();
  String get userName => (api.user?['name'] ?? '').toString();
  String get server => api.baseUrl;
  String get lastAccountId => prefs.getString('lastAccount') ?? '';

  Future<void> init() async {
    if (loggedIn) {
      _loadCache();
      try {
        await api.refresh();
        await _saveAuth();
        await loadAll();
      } on ApiException catch (e) {
        if (e.status == 401 || e.status == 403 || e.status == 404) {
          await logout();
        } else if (e.status == 0) {
          offline = true; // mit zwischengespeicherten Daten weiterarbeiten
        } else {
          error = e.message;
        }
      }
    }
    booting = false;
    notifyListeners();
  }

  Future<void> _saveAuth() async {
    if (api.token == null) {
      await prefs.remove('token');
      await prefs.remove('user');
    } else {
      await prefs.setString('token', api.token!);
      await prefs.setString('user', jsonEncode(api.user));
    }
  }

  Future<void> login(String server, String email, String password) async {
    if (!kIsWeb) {
      api.baseUrl = server.trim();
      await prefs.setString('server', api.baseUrl);
    }
    await api.login(email.trim(), password);
    await _saveAuth();
    await loadAll();
  }

  Future<void> logout() async {
    api.token = null;
    api.user = null;
    household = null;
    accounts = [];
    categories = [];
    balances = {};
    txns = [];
    recurring = [];
    budgets = [];
    templates = [];
    reserves = [];
    await prefs.remove('cache');
    await _saveAuth();
    notifyListeners();
  }

  Future<void> toggleShowCodes() async {
    showCodes = !showCodes;
    await prefs.setBool('showCodes', showCodes);
    notifyListeners();
  }

  /// Zuletzt verwendete Kategorien dieser Person (für die Schnellauswahl).
  List<Kategorie> recentCategories(String kind, {int max = 5}) {
    final allowed = categoriesFor(kind).toSet();
    final out = <Kategorie>[];
    for (final t in txns) {
      if (t.createdBy != userId || t.categoryId.isEmpty) continue;
      final c = category(t.categoryId);
      if (c == null || !allowed.contains(c) || out.contains(c)) continue;
      out.add(c);
      if (out.length >= max) break;
    }
    return out;
  }

  /// Kategorie der letzten Buchung beim gleichen Händler.
  String? categoryForPayee(String payee, String kind) {
    final p = payee.trim().toLowerCase();
    if (p.length < 2) return null;
    for (final t in txns) {
      if (t.kind == kind && t.categoryId.isNotEmpty && t.payee.trim().toLowerCase() == p) return t.categoryId;
    }
    return null;
  }

  /// Bekannte Händler, die mit [prefix] beginnen (für Vorschläge beim Tippen).
  List<String> payeeSuggestions(String prefix, {int max = 4}) {
    final p = prefix.trim().toLowerCase();
    if (p.isEmpty) return [];
    final out = <String>[];
    for (final t in txns) {
      final name = t.payee.trim();
      if (name.isEmpty || !name.toLowerCase().startsWith(p) || name.toLowerCase() == p) continue;
      if (out.any((o) => o.toLowerCase() == name.toLowerCase())) continue;
      out.add(name);
      if (out.length >= max) break;
    }
    return out;
  }

  Future<void> changePassword(String oldPassword, String newPassword) async {
    await api.patch('/api/collections/users/records/$userId', {
      'oldPassword': oldPassword,
      'password': newPassword,
      'passwordConfirm': newPassword,
    });
    // Nach der Änderung ist die alte Anmeldung ungültig: neu anmelden
    await api.login(userEmail, newPassword);
    await _saveAuth();
  }

  Future<void> toggleDiscreet() async {
    discreet = !discreet;
    await prefs.setBool('discreet', discreet);
    notifyListeners();
  }

  Future<void> setupHousehold({required String householdName, required String selfName, required String partnerName}) async {
    await api.post('/api/myfinance/setup', {
      'householdName': householdName,
      'selfName': selfName,
      'partnerName': partnerName,
      'openingDate': '2027-01-01',
    });
    await loadAll();
  }

  // ---------- Laden, Zwischenspeicher ----------

  void _apply(Map<String, dynamic> raw) {
    household = raw['household'] == null ? null : Map<String, dynamic>.from(raw['household'] as Map);
    List<Map<String, dynamic>> rows(String k) =>
        ((raw[k] ?? const []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    accounts = rows('accounts').map(Account.fromJson).toList();
    categories = rows('categories').map(Kategorie.fromJson).toList();
    txns = rows('transactions').map(Txn.fromJson).toList();
    recurring = rows('recurring').map(Recurring.fromJson).toList();
    budgets = rows('budgets').map(Budget.fromJson).toList();
    templates = rows('templates').map(Template.fromJson).toList();
    reserves = rows('reserves').map(Reserve.fromJson).toList();
    payslips = rows('payslips');
    documents = rows('documents').map(Document.fromJson).toList();
    balances = {
      for (final b in rows('balances')) b['id'].toString(): ((b['balance'] ?? 0) as num).round(),
    };
    _applyPending();
  }

  /// Offline erfasste Buchungen in Liste und Salden einrechnen.
  void _applyPending() {
    for (final p in pending) {
      final t = Txn.fromJson({...p, 'id': 'local-${p['client_id']}'});
      if (txns.any((x) => x.id == t.id)) continue;
      txns.insert(0, t);
      for (final a in [t.accountId, t.toAccountId]) {
        if (a.isEmpty) continue;
        balances[a] = (balances[a] ?? 0) + t.effectOn(a);
      }
    }
    txns.sort((a, b) => b.date.compareTo(a.date));
  }

  void _loadCache() {
    final c = prefs.getString('cache');
    if (c == null) return;
    try {
      _apply(Map<String, dynamic>.from(jsonDecode(c) as Map));
    } catch (_) {}
  }

  Future<void> loadAll() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      await syncPending();
      final hh = await api.list('households', limit: 1);
      final raw = <String, dynamic>{'household': hh.isEmpty ? null : hh.first};
      if (hh.isNotEmpty) {
        final results = await Future.wait([
          api.list('accounts', sort: 'sort'),
          api.list('categories', sort: 'sort'),
          api.list('transactions', sort: '-date,-created', limit: 10000),
          api.list('recurring', sort: 'next_date'),
          api.get('/api/myfinance/balances'),
          api.list('budgets'),
          api.list('templates', sort: 'sort,name'),
          api.list('reserves', sort: 'sort'),
          api.list('payslips', sort: '-period,-created', limit: 60),
          api.list('documents', sort: 'due_date,-created', filter: "kind = 'invoice'", limit: 300),
        ]);
        raw['accounts'] = results[0];
        raw['categories'] = results[1];
        raw['transactions'] = results[2];
        raw['recurring'] = results[3];
        raw['balances'] = results[4];
        raw['budgets'] = results[5];
        raw['templates'] = results[6];
        raw['reserves'] = results[7];
        raw['payslips'] = results[8];
        raw['documents'] = results[9];
      }
      _apply(raw);
      offline = false;
      await prefs.setString('cache', jsonEncode(raw));
    } on ApiException catch (e) {
      if (e.status == 0) {
        offline = true;
      } else {
        error = e.message;
        if (e.status == 401) await logout();
      }
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> _savePending() async => prefs.setString('pending', jsonEncode(pending));

  /// Schickt offline erfasste Buchungen an den Server. Bricht ab, wenn das Netz fehlt.
  Future<void> syncPending() async {
    while (pending.isNotEmpty) {
      final p = pending.first;
      try {
        await api.create('transactions', p);
      } on ApiException catch (e) {
        if (e.status == 0) rethrow;
        // 400 bei doppelter client_id: schon auf dem Server, also erledigt.
        if (e.status != 400) rethrow;
      }
      pending.removeAt(0);
      await _savePending();
    }
  }

  // ---------- Nachschlagen ----------

  Account? account(String id) {
    for (final a in accounts) {
      if (a.id == id) return a;
    }
    return null;
  }

  Kategorie? category(String id) {
    for (final c in categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  List<Account> get activeAccounts => accounts.where((a) => !a.archived).toList();

  /// Unterkategorien, passend zur Buchungsart.
  List<Kategorie> categoriesFor(String kind) {
    final allowed = switch (kind) {
      'income' => {'income'},
      'expense' => {'expense', 'saving'}, // Lohnabzüge nur über die Lohnabrechnung
      _ => {'saving', 'expense', 'income'},
    };
    return categories.where((c) => c.parentId.isNotEmpty && !c.archived && allowed.contains(c.kind)).toList();
  }

  String _clientId() {
    final r = Random.secure();
    return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  // ---------- Buchungen ----------

  /// Speichert eine Buchung. Gibt false zurück, wenn sie nur offline gespeichert wurde.
  Future<bool> saveTxn({
    String? id,
    required String kind,
    required String date,
    required int amount,
    required String accountId,
    String toAccountId = '',
    String categoryId = '',
    String payee = '',
    String note = '',
    bool isPrivate = false,
    String shareMode = '',
    String groupId = '',
    List<int>? receiptBytes,
    String receiptName = 'beleg.jpg',
    bool reload = true,
    bool rememberAccount = true,
  }) async {
    final body = <String, dynamic>{
      'kind': kind,
      'date': date,
      'amount': amount,
      'account': accountId,
      'to_account': kind == 'transfer' ? toAccountId : '',
      'category': categoryId,
      'payee': payee.trim(),
      'note': note.trim(),
      'private': isPrivate,
      'share_mode': shareMode,
      'group_id': groupId,
    };
    if (rememberAccount) await prefs.setString('lastAccount', accountId);
    if (id != null && id.startsWith('local-')) {
      // Noch nicht synchronisierte Buchung ändern
      final cid = id.substring(6);
      final i = pending.indexWhere((p) => p['client_id'] == cid);
      if (i >= 0) pending[i] = {...pending[i], ...body};
      await _savePending();
      _loadCache();
      notifyListeners();
      return false;
    }
    if (id == null) {
      body['household'] = household!['id'];
      body['created_by'] = userId;
      body['client_id'] = _clientId();
      try {
        final rec = await api.create('transactions', body);
        if (receiptBytes != null) await api.uploadFile('transactions', rec['id'].toString(), 'receipt', receiptBytes, receiptName);
      } on ApiException catch (e) {
        if (e.status != 0) rethrow;
        pending.add(body);
        await _savePending();
        offline = true;
        _loadCache();
        notifyListeners();
        return false;
      }
    } else {
      await api.update('transactions', id, body);
      if (receiptBytes != null) await api.uploadFile('transactions', id, 'receipt', receiptBytes, receiptName);
    }
    if (reload) await loadAll();
    return true;
  }

  String newGroupId() => _clientId();

  String receiptUrl(Txn t, {bool thumb = false}) => api.fileUrl('transactions', t.id, t.receipt, thumb: thumb);

  /// Gelöschte Buchung wiederherstellen (Rückgängig).
  Future<void> restoreTxn(Txn t) async {
    await saveTxn(
      kind: t.kind,
      date: '${t.date.year.toString().padLeft(4, '0')}-${t.date.month.toString().padLeft(2, '0')}-${t.date.day.toString().padLeft(2, '0')} 00:00:00.000Z',
      amount: t.amount,
      accountId: t.accountId,
      toAccountId: t.toAccountId,
      categoryId: t.categoryId,
      payee: t.payee,
      note: t.note,
      isPrivate: t.isPrivate,
      shareMode: t.shareMode,
      groupId: t.groupId,
      rememberAccount: false,
    );
  }

  Future<void> deleteTxn(String id) async {
    if (id.startsWith('local-')) {
      final cid = id.substring(6);
      pending.removeWhere((p) => p['client_id'] == cid);
      await _savePending();
      _loadCache();
      notifyListeners();
      return;
    }
    await api.remove('transactions', id);
    await loadAll();
  }

  Future<void> updateAccount(String id, Map<String, dynamic> body) async {
    await api.update('accounts', id, body);
    await loadAll();
  }

  // ---------- Daueraufträge ----------

  Future<void> saveRecurring(String? id, Map<String, dynamic> body) async {
    if (id == null) {
      await api.create('recurring', {...body, 'household': household!['id'], 'created_by': userId});
    } else {
      await api.update('recurring', id, body);
    }
    await loadAll();
  }

  Future<void> deleteRecurring(String id) async {
    await api.remove('recurring', id);
    await loadAll();
  }

  // ---------- Budgets, Vorlagen, Rückstellungen ----------

  Future<void> saveBudget(String? id, String categoryId, int amount) async {
    if (id == null) {
      await api.create('budgets', {'household': household!['id'], 'category': categoryId, 'amount': amount});
    } else {
      await api.update('budgets', id, {'amount': amount});
    }
    await loadAll();
  }

  Future<void> deleteBudget(String id) async {
    await api.remove('budgets', id);
    await loadAll();
  }

  Future<void> saveTemplate(Map<String, dynamic> body) async {
    await api.create('templates', {...body, 'household': household!['id'], 'created_by': userId});
    await loadAll();
  }

  Future<void> deleteTemplate(String id) async {
    await api.remove('templates', id);
    await loadAll();
  }

  Future<void> saveReserve(String? id, Map<String, dynamic> body) async {
    if (id == null) {
      await api.create('reserves', {...body, 'household': household!['id']});
    } else {
      await api.update('reserves', id, body);
    }
    await loadAll();
  }

  Future<void> deleteReserve(String id) async {
    await api.remove('reserves', id);
    await loadAll();
  }

  Future<int> seedReserves() async {
    final r = await api.post('/api/myfinance/seed-reserves');
    await loadAll();
    return ((r as Map)['created'] as num).round();
  }

  // ---------- Gemeinsam ----------

  /// Einkommensprofile: Name -> {net (Rappen/Monat), count (12/13), month13}
  Map<String, Map<String, int>> get profiles {
    final raw = household?['profiles'];
    final out = <String, Map<String, int>>{};
    if (raw is Map) {
      raw.forEach((k, v) {
        if (v is Map) {
          int n(String key, int def) => v[key] is num ? (v[key] as num).round() : def;
          out[k.toString()] = {'net': n('net', 0), 'count': n('count', 12), 'month13': n('month13', 12)};
        }
      });
    }
    return out;
  }

  String get shareBasis => (household?['share_basis'] ?? 'manual').toString();

  /// Jahreslohn netto einer Person gemäss Profil (Rappen).
  int annualNet(String person) {
    final p = profiles[person];
    if (p == null) return 0;
    return (p['net'] ?? 0) * (p['count'] ?? 12);
  }

  Future<void> saveProfiles(Map<String, Map<String, int>> p, String basis) async {
    await api.update('households', household!['id'].toString(), {'profiles': p, 'share_basis': basis});
    await loadAll();
  }

  Map<String, double> get shares {
    if (shareBasis == 'annual') {
      final names = people;
      final total = names.fold<int>(0, (s, n) => s + annualNet(n));
      if (total > 0) return {for (final n in names) n: annualNet(n) * 100 / total};
    }
    final raw = household?['shares'];
    final out = <String, double>{};
    if (raw is Map) {
      raw.forEach((k, v) {
        if (v is num) out[k.toString()] = v.toDouble();
      });
    }
    return out;
  }

  /// Namen der Personen im Haushalt (aus den Kontobesitzern).
  List<String> get people {
    final names = <String>{};
    for (final a in accounts) {
      if (a.ownerName.isNotEmpty && a.ownerName != 'Gemeinsam') names.add(a.ownerName);
    }
    return names.toList()..sort();
  }

  Future<void> saveShares(Map<String, double> s) async {
    await api.update('households', household!['id'].toString(), {'shares': s});
    await loadAll();
  }

  Future<int> addMember(String email, String ownerName) async {
    final r = await api.post('/api/myfinance/add-member', {'email': email.trim(), 'ownerName': ownerName.trim()});
    await loadAll();
    return ((r as Map)['accounts'] as num).round();
  }

  // ---------- Lohnabrechnung ----------

  /// PDF hochladen und auslesen. Gibt die erkannten Positionen zurück.
  Future<(String, Map<String, dynamic>)> uploadPayslip(List<int> bytes, String filename) async {
    final rec = await api.createWithFile(
      'payslips',
      {'household': household!['id'].toString(), 'created_by': userId},
      'file',
      bytes,
      filename.toLowerCase().endsWith('.pdf') ? filename : '$filename.pdf',
    );
    final id = rec['id'].toString();
    final parsed = await api.post('/api/myfinance/parse-payslip/$id');
    return (id, Map<String, dynamic>.from(parsed as Map));
  }

  /// Positionen einer Lohnabrechnung als zusammengehörende Buchungen erfassen.
  Future<void> bookPayslip({
    required String payslipId,
    required List<(String label, int amount, String categoryId)> items,
    required String accountId,
    required DateTime date,
    String period = '',
  }) async {
    final group = newGroupId();
    for (var i = 0; i < items.length; i++) {
      final it = items[i];
      await saveTxn(
        kind: it.$2 >= 0 ? 'income' : 'expense',
        date: '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} 00:00:00.000Z',
        amount: it.$2.abs(),
        accountId: accountId,
        categoryId: it.$3,
        payee: 'Lohn ${period.isEmpty ? '' : period}'.trim(),
        note: it.$1,
        groupId: group,
        reload: false,
        rememberAccount: false,
      );
    }
    await api.post('/api/myfinance/payslip-rules', {
      'rules': {for (final it in items) it.$1.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim(): it.$3},
    });
    await api.update('payslips', payslipId, {'group_id': group});
    await loadAll();
  }

  // ---------- Quittungen und Rechnungen ----------

  List<Document> get openInvoices => documents.where((d) => d.kind == 'invoice' && d.status == 'open').toList()
    ..sort((a, b) => (a.dueDate ?? DateTime(2100)).compareTo(b.dueDate ?? DateTime(2100)));

  /// Datei hochladen und auslesen. Gibt Dokument-ID und erkannte Daten zurück.
  Future<(String, Map<String, dynamic>)> scanDocument(List<int> bytes, String filename) async {
    final rec = await api.createWithFile(
      'documents',
      {'household': household!['id'].toString(), 'created_by': userId},
      'file',
      bytes,
      filename,
    );
    final id = rec['id'].toString();
    final parsed = await api.post('/api/myfinance/scan/$id');
    return (id, Map<String, dynamic>.from(parsed as Map));
  }

  Future<void> updateDocument(String id, Map<String, dynamic> body, {bool reload = true}) async {
    await api.update('documents', id, body);
    if (reload) await loadAll();
  }

  Future<void> deleteDocument(String id, {bool reload = true}) async {
    await api.remove('documents', id);
    if (reload) await loadAll();
  }

  /// Offene Rechnung als bezahlt markieren und die Ausgabe buchen.
  Future<void> payInvoice(Document d, {required int amount, required String accountId, required String categoryId, required DateTime date}) async {
    final rec = await api.create('transactions', {
      'household': household!['id'],
      'kind': 'expense',
      'date': '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} 00:00:00.000Z',
      'amount': amount,
      'account': accountId,
      'category': categoryId,
      'payee': d.creditor,
      'note': [d.message, if (d.reference.isNotEmpty) 'Ref. ${d.reference}'].where((x) => x.isNotEmpty).join(' · '),
      'private': d.isPrivate,
      'created_by': userId,
      'client_id': newGroupId(),
    });
    await api.update('documents', d.id, {
      'status': 'paid',
      'transaction': rec['id'],
      'amount': amount,
      'account': accountId,
      'category': categoryId,
    });
    await prefs.setString('lastInvoiceAccount', accountId);
    await loadAll();
  }

  /// Link zu einer geschützten Datei (gültig für einige Minuten).
  Future<String> documentUrl(Document d) async {
    final t = await api.post('/api/files/token');
    final token = (t as Map)['token'].toString();
    final base = api.baseUrl.endsWith('/') ? api.baseUrl.substring(0, api.baseUrl.length - 1) : api.baseUrl;
    return '$base/api/files/documents/${d.id}/${d.file}?token=$token';
  }

  // ---------- Kategorien verwalten ----------

  Future<void> saveCategory(String? id, Map<String, dynamic> body) async {
    if (id == null) {
      await api.create('categories', {...body, 'household': household!['id']});
    } else {
      await api.update('categories', id, body);
    }
    await loadAll();
  }
}
