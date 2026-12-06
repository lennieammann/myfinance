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
  String? error;
  bool discreet = false;

  Map<String, dynamic>? household;
  List<Account> accounts = [];
  List<Kategorie> categories = [];
  Map<String, int> balances = {};
  List<Txn> txns = [];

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
      try {
        await api.refresh();
        await _saveAuth();
        await loadAll();
      } on ApiException catch (e) {
        if (e.status == 401 || e.status == 403 || e.status == 404) {
          await logout();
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
    await _saveAuth();
    notifyListeners();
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

  Future<void> loadAll() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final hh = await api.list('households', limit: 1);
      household = hh.isEmpty ? null : hh.first;
      if (household != null) {
        final results = await Future.wait([
          api.list('accounts', sort: 'sort'),
          api.list('categories', sort: 'sort'),
          api.list('transactions', sort: '-date,-created', limit: 1000),
          api.get('/api/myfinance/balances'),
        ]);
        accounts = (results[0] as List<Map<String, dynamic>>).map(Account.fromJson).toList();
        categories = (results[1] as List<Map<String, dynamic>>).map(Kategorie.fromJson).toList();
        txns = (results[2] as List<Map<String, dynamic>>).map(Txn.fromJson).toList();
        balances = {
          for (final b in (results[3] as List)) (b as Map)['id'].toString(): ((b['balance'] ?? 0) as num).round(),
        };
      }
    } on ApiException catch (e) {
      error = e.message;
      if (e.status == 401) await logout();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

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
      'expense' => {'expense', 'saving'},
      _ => {'saving', 'expense', 'income'},
    };
    return categories.where((c) => c.parentId.isNotEmpty && !c.archived && allowed.contains(c.kind)).toList();
  }

  String _clientId() {
    final r = Random.secure();
    return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  Future<void> saveTxn({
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
    };
    if (id == null) {
      body['household'] = household!['id'];
      body['created_by'] = userId;
      body['client_id'] = _clientId();
      await api.create('transactions', body);
    } else {
      await api.update('transactions', id, body);
    }
    await prefs.setString('lastAccount', accountId);
    await loadAll();
  }

  Future<void> deleteTxn(String id) async {
    await api.remove('transactions', id);
    await loadAll();
  }

  Future<void> updateAccount(String id, Map<String, dynamic> body) async {
    await api.update('accounts', id, body);
    await loadAll();
  }
}
