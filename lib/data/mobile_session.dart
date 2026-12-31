import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'api_client.dart' show ApiException;

class MobileSession {
  static const clientId = 'equitensa-flutter';
  static const callback = 'eu.equitensa.equitensa:/oauth2redirect';
  static const storage = FlutterSecureStorage();
  final String base;
  final http.Client client;
  final bool persist;
  MobileSession(this.base, this.client, this.persist) {
    final u = Uri.parse(base);
    final local = kDebugMode && u.scheme == 'http' && ['127.0.0.1', 'localhost', '10.0.2.2'].contains(u.host);
    if ((!local && u.scheme != 'https') || u.host.isEmpty || u.userInfo.isNotEmpty || u.origin != base) {
      throw ArgumentError('Invalid API_BASE origin');
    }
  }
  late final _key = 'eq_mobile_${sha256.convert(utf8.encode(base))}';
  String get _pendingKey => '$_key-pending';
  String? _pending, _access, _refresh;
  int _revision = 0;
  int _scopeRevision = 0;
  String? _payCompany, _financeCompany;
  void selectCompany({required bool finance, String? id}) {
    if (id != null && !RegExp(r'^[a-f0-9-]{36}$').hasMatch(id)) throw const ApiException(400, 'INVALID_COMPANY');
    _scopeRevision++;
    if (finance) {
      _financeCompany = id;
    } else {
      _payCompany = id;
    }
  }

  bool get connected => _refresh != null;
  void Function()? onLost;
  Future<void>? _renewing;
  Future<void> _writes = Future.value();
  Future<void> _save(String key, String? value) {
    if (!persist) return Future.value();
    final work = _writes.then((_) => value == null ? storage.delete(key: key) : storage.write(key: key, value: value));
    _writes = work.catchError((Object _) {});
    return work;
  }

  Future<void> restore() async {
    if (!persist) return;
    await storage.delete(key: 'equitensa_dev_session');
    _pending = await storage.read(key: _pendingKey);
    final raw = await storage.read(key: _key);
    if (raw != null) {
      try {
        _readPair(jsonDecode(raw));
      } catch (_) {
        await clear();
      }
    }
  }

  void _readPair(Map<String, dynamic> pair) {
    final a = pair['access_token'], r = pair['refresh_token'];
    final valid = RegExp(r'^[\w-]{43}$');
    if (a is! String || r is! String || !valid.hasMatch(a) || !valid.hasMatch(r) || pair['token_type'] != 'Bearer') {
      throw const ApiException(400, 'INVALID_TOKEN_RESPONSE');
    }
    _access = a;
    _refresh = r;
  }

  Future<void> clear() async {
    _revision++;
    _payCompany = _financeCompany = null;
    _access = _refresh = _pending = null;
    _renewing = null;
    await Future.wait([_save(_key, null), _save(_pendingKey, null)]);
  }

  static String _encode(List<int> input) => base64Url.encode(input).replaceAll('=', '');
  static String _nonce() {
    final random = Random.secure();
    return _encode(List.generate(32, (_) => random.nextInt(256)));
  }

  Future<Uri> begin({String language = 'de'}) async {
    final state = _nonce(), verifier = _nonce();
    _pending = jsonEncode({
      'state': state,
      'verifier': verifier,
      'expires': DateTime.now().add(const Duration(minutes: 10)).millisecondsSinceEpoch,
    });
    await _save(_pendingKey, _pending);
    return Uri.parse('$base/oauth/authorize').replace(
      queryParameters: {
        'client_id': clientId,
        'redirect_uri': callback,
        'response_type': 'code',
        'state': state,
        'code_challenge_method': 'S256',
        'code_challenge': _encode(sha256.convert(ascii.encode(verifier)).bytes),
        'ui_locales': language,
      },
    );
  }

  Future<void> finish(Uri url) async {
    final rev = _revision;
    final params = url.queryParametersAll;
    if (_pending == null ||
        url.hasFragment ||
        url.toString().split('?').first != callback ||
        params.values.any((v) => v.length != 1)) {
      throw const ApiException(400, 'INVALID_CALLBACK');
    }
    final request = jsonDecode(_pending!);
    if (request['state'] != url.queryParameters['state'] ||
        request['expires'] < DateTime.now().millisecondsSinceEpoch) {
      throw const ApiException(400, 'INVALID_CALLBACK');
    }
    _pending = null;
    await _save(_pendingKey, null);
    final code = url.queryParameters['code'];
    if (params.containsKey('error') || code == null) throw const ApiException(403, 'ACCESS_DENIED');
    await _exchange({
      'grant_type': 'authorization_code',
      'code': code,
      'redirect_uri': callback,
      'code_verifier': request['verifier'],
    }, rev);
  }

  Future<http.Response> _send(http.Request request) async {
    request.followRedirects = false;
    final response = await client.send(request).then(http.Response.fromStream).timeout(const Duration(seconds: 70));
    if (response.statusCode >= 300 && response.statusCode < 400) throw const ApiException(400, 'REDIRECT_BLOCKED');
    return response;
  }

  Future<http.Response> _form(String endpoint, Map<String, String> values) =>
      _send(http.Request('POST', Uri.parse('$base/oauth/$endpoint'))..bodyFields = {'client_id': clientId, ...values});
  Future<void> _exchange(Map<String, String> fields, int rev) async {
    final response = await _form('token', fields);
    if (rev != _revision) throw const ApiException(401, 'SESSION_CHANGED');
    if (response.statusCode != 200) throw ApiException(response.statusCode, 'TOKEN_FAILED');
    _readPair(jsonDecode(response.body));
    try {
      await _save(_key, response.body);
    } catch (_) {
      await clear();
      rethrow;
    }
  }

  Future<void> _renew() async {
    final rev = _revision;
    try {
      await _exchange({'grant_type': 'refresh_token', 'refresh_token': _refresh!}, rev);
    } catch (_) {
      if (_revision == rev) {
        await clear();
        onLost?.call();
      }
      throw const ApiException(401, 'AUTH_REQUIRED');
    } finally {
      if (rev == _revision) _renewing = null;
    }
  }

  Future<Uint8List> workerReport(String company, int year) async {
    final response = await _request('GET', '/reports/pdf?audience=workers&prepared=true&year=$year', reader: company);
    if (response.statusCode != 200) throw ApiException(response.statusCode, 'REPORT_UNAVAILABLE');
    return response.bodyBytes;
  }

  Future<http.Response> request(
    String method,
    String path, {
    String? json,
    List<int>? bytes,
    Map<String, String> headers = const {},
  }) => _request(method, path, json: json, bytes: bytes, headers: headers);
  Future<http.Response> _request(
    String method,
    String path, {
    String? reader,
    String? json,
    List<int>? bytes,
    Map<String, String> headers = const {},
  }) async {
    final rev = _revision;
    if (_access == null) throw const ApiException(401, 'AUTH_REQUIRED');
    final scope = _scopeRevision;
    var uri = Uri.parse('$base/api/v1$path');
    if (!uri.path.startsWith('/api/v1/')) throw const ApiException(400, 'INVALID_PATH');
    final route = uri.path.substring('/api/v1'.length);
    if (uri.queryParameters.containsKey('workspace') || headers.keys.any((h) => h.toLowerCase() == 'x-pay-company')) {
      throw const ApiException(400, 'INVALID_SCOPE');
    }
    final finance = route == '/finance' || route.startsWith('/finance/');
    if (finance && _financeCompany != null) {
      uri = uri.replace(queryParameters: {...uri.queryParametersAll, 'workspace': _financeCompany!});
    }
    if (reader != null) {
      headers = {'X-Pay-Company': reader};
    } else if (!finance && !route.startsWith('/auth/') &&
        _payCompany != null &&
        !const ['/me', '/finance-spaces', '/pay-office/spaces'].contains(route)) {
      headers = {...headers, 'X-Pay-Company': _payCompany!};
    }
    if (uri.origin != base || !uri.path.startsWith('/api/v1/')) throw const ApiException(400, 'INVALID_PATH');
    Future<http.Response> send() async {
      if (rev != _revision || scope != _scopeRevision) throw const ApiException(409, 'WORKSPACE_CHANGED');
      final req = http.Request(method, uri);
      req.headers.addAll({...headers, 'Authorization': 'Bearer $_access', 'Accept': 'application/json'});
      if (json != null) {
        req.headers['Content-Type'] = 'application/json';
        req.bodyBytes = utf8.encode(json);
      } else if (bytes != null) {
        req.bodyBytes = bytes;
      }
      final result = await _send(req);
      if (rev != _revision || scope != _scopeRevision) throw const ApiException(409, 'WORKSPACE_CHANGED');
      return result;
    }

    final used = _access;
    final first = await send();
    if (first.statusCode != 401 || first.headers['www-authenticate'] != 'Bearer') return first;
    if (used == _access) await (_renewing ??= _renew());
    return send();
  }

  Future<void> logout() async {
    final token = _refresh;
    await clear();
    if (token != null) {
      final response = await _form('revoke', {'token': token}).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) throw ApiException(response.statusCode, 'REVOKE_FAILED');
    }
  }
}
