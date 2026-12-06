import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  final int status;
  final String message;
  ApiException(this.status, this.message);
  @override
  String toString() => message;
}

/// Schlanker Client für die PocketBase-REST-API.
class Api {
  String baseUrl;
  String? token;
  Map<String, dynamic>? user;

  Api(this.baseUrl);

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': token!,
      };

  Uri _uri(String path, [Map<String, String>? query]) {
    final base = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
    final uri = Uri.parse('$base$path');
    return (query == null || query.isEmpty) ? uri : uri.replace(queryParameters: query);
  }

  Future<dynamic> send(String method, String path, {Map<String, String>? query, Object? body}) async {
    final req = http.Request(method, _uri(path, query));
    req.headers.addAll(_headers);
    if (body != null) req.body = jsonEncode(body);
    final http.Response res;
    try {
      final streamed = await req.send().timeout(const Duration(seconds: 20));
      res = await http.Response.fromStream(streamed);
    } catch (_) {
      throw ApiException(0, 'Server nicht erreichbar. Bitte Internetverbindung prüfen.');
    }
    final text = utf8.decode(res.bodyBytes);
    dynamic data;
    if (text.isNotEmpty) {
      try {
        data = jsonDecode(text);
      } catch (_) {
        data = null;
      }
    }
    if (res.statusCode >= 400) {
      var msg = 'Fehler ${res.statusCode}';
      if (data is Map && data['message'] is String) msg = data['message'] as String;
      if (data is Map && data['data'] is Map && (data['data'] as Map).isNotEmpty) {
        final first = (data['data'] as Map).entries.first;
        if (first.value is Map && (first.value as Map)['message'] is String) {
          msg = '$msg (${first.key}: ${(first.value as Map)['message']})';
        }
      }
      throw ApiException(res.statusCode, msg);
    }
    return data;
  }

  Future<dynamic> get(String path, {Map<String, String>? query}) => send('GET', path, query: query);
  Future<dynamic> post(String path, [Object? body]) => send('POST', path, body: body ?? {});
  Future<dynamic> patch(String path, Object body) => send('PATCH', path, body: body);
  Future<dynamic> delete(String path) => send('DELETE', path);

  Future<void> login(String email, String password) async {
    final d = await post('/api/collections/users/auth-with-password', {'identity': email, 'password': password});
    token = d['token'] as String;
    user = Map<String, dynamic>.from(d['record'] as Map);
  }

  Future<void> refresh() async {
    final d = await post('/api/collections/users/auth-refresh');
    token = d['token'] as String;
    user = Map<String, dynamic>.from(d['record'] as Map);
  }

  /// Lädt Datensätze einer Tabelle, seitenweise bis [limit].
  Future<List<Map<String, dynamic>>> list(String collection, {String sort = '', String filter = '', int limit = 5000}) async {
    final out = <Map<String, dynamic>>[];
    var page = 1;
    while (out.length < limit) {
      final rest = limit - out.length;
      final int perPage = rest > 500 ? 500 : rest;
      final d = await get('/api/collections/$collection/records', query: {
        'page': '$page',
        'perPage': '$perPage',
        'skipTotal': '1',
        if (sort.isNotEmpty) 'sort': sort,
        if (filter.isNotEmpty) 'filter': filter,
      });
      final items = (d['items'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      out.addAll(items);
      if (items.length < perPage) break;
      page++;
    }
    return out;
  }

  Future<Map<String, dynamic>> create(String collection, Map<String, dynamic> body) async =>
      Map<String, dynamic>.from(await post('/api/collections/$collection/records', body) as Map);

  Future<Map<String, dynamic>> update(String collection, String id, Map<String, dynamic> body) async =>
      Map<String, dynamic>.from(await patch('/api/collections/$collection/records/$id', body) as Map);

  Future<void> remove(String collection, String id) async => delete('/api/collections/$collection/records/$id');

  /// Datei (z. B. Belegfoto) an einen Datensatz hängen.
  Future<void> uploadFile(String collection, String id, String field, List<int> bytes, String filename) async {
    final req = http.MultipartRequest('PATCH', _uri('/api/collections/$collection/records/$id'));
    if (token != null) req.headers['Authorization'] = token!;
    req.files.add(http.MultipartFile.fromBytes(field, bytes, filename: filename));
    final http.Response res;
    try {
      res = await http.Response.fromStream(await req.send().timeout(const Duration(seconds: 60)));
    } catch (_) {
      throw ApiException(0, 'Server nicht erreichbar. Bitte Internetverbindung prüfen.');
    }
    if (res.statusCode >= 400) throw ApiException(res.statusCode, 'Beleg konnte nicht hochgeladen werden (${res.statusCode}).');
  }

  /// Datensatz mit Datei anlegen (z. B. Lohnabrechnung).
  Future<Map<String, dynamic>> createWithFile(
      String collection, Map<String, String> fields, String fileField, List<int> bytes, String filename) async {
    final req = http.MultipartRequest('POST', _uri('/api/collections/$collection/records'));
    if (token != null) req.headers['Authorization'] = token!;
    req.fields.addAll(fields);
    req.files.add(http.MultipartFile.fromBytes(fileField, bytes, filename: filename));
    final http.Response res;
    try {
      res = await http.Response.fromStream(await req.send().timeout(const Duration(seconds: 60)));
    } catch (_) {
      throw ApiException(0, 'Server nicht erreichbar. Bitte Internetverbindung prüfen.');
    }
    final text = utf8.decode(res.bodyBytes);
    if (res.statusCode >= 400) {
      var msg = 'Hochladen fehlgeschlagen (${res.statusCode})';
      try {
        final d = jsonDecode(text);
        if (d is Map && d['message'] is String) msg = d['message'] as String;
      } catch (_) {}
      throw ApiException(res.statusCode, msg);
    }
    return Map<String, dynamic>.from(jsonDecode(text) as Map);
  }

  String fileUrl(String collection, String id, String filename, {bool thumb = false}) {
    final base = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
    return '$base/api/files/$collection/$id/$filename${thumb ? '?thumb=300x300' : ''}';
  }
}
