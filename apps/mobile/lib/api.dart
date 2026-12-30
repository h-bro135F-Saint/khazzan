import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'models.dart';

/// Every failure is a code. The screens hold the Arabic and English text.
class ApiError implements Exception {
  const ApiError(this.code);
  final String code;
  @override
  String toString() => 'ApiError($code)';
}

/// Keeps the long-lived sign-in token. On the phone this is the system's secure storage.
abstract interface class TokenStore {
  Future<String?> read();
  Future<void> write(String? token);
}

class Api {
  Api({required this.base, required this.store, http.Client? client}) : _http = client ?? http.Client();

  final String base;
  final TokenStore store;
  final http.Client _http;

  /// Called when the server no longer accepts this sign-in.
  void Function() onSignedOut = () {};

  /// Goes up after every saved change, so open screens can load again.
  final changes = ValueNotifier(0);

  String? _access; // Held in memory only.
  Future<bool>? _refreshing;

  Future<http.Response> _send(String method, String path, [Object? body, Duration wait = const Duration(seconds: 25)]) async {
    final request = http.Request(method, Uri.parse('$base/api/v1$path'))
      ..headers['X-Khazzan-Client'] = 'mobile'
      ..headers['Accept'] = 'application/json';
    if (_access != null) request.headers['Authorization'] = 'Bearer $_access';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    try {
      return await _http.send(request).then(http.Response.fromStream).timeout(wait);
    } on http.ClientException {
      throw const ApiError('offline');
    } on TimeoutException {
      throw const ApiError('offline');
    } on Exception {
      throw const ApiError('offline'); // Socket and TLS failures.
    }
  }

  static dynamic _read(http.Response r) {
    if (r.statusCode == 204) return null;
    dynamic data;
    try {
      data = jsonDecode(utf8.decode(r.bodyBytes));
    } on FormatException {
      throw const ApiError('try_again');
    }
    if (r.statusCode < 300) return data;
    final error = data is Map ? data['error'] : null;
    throw ApiError(error is Map && error['code'] is String ? error['code'] as String : 'try_again');
  }

  Future<void> _keep(http.Response r) async {
    final session = _read(r) as Map<String, dynamic>;
    // Save first: the server may already have retired the old token.
    await store.write(session['refresh_token'] as String);
    _access = session['access_token'] as String;
  }

  /// Signs back in with the stored token. False means nobody is signed in.
  /// Calls made at the same time share one refresh, because a token works once.
  Future<bool> resume() => _refreshing ??= _resume().whenComplete(() => _refreshing = null);

  Future<bool> _resume() async {
    final token = await store.read();
    if (token == null) return false;
    _access = null;
    final r = await _send('POST', '/auth/refresh', {'refresh_token': token});
    if (r.statusCode == 401) {
      await store.write(null);
      return false;
    }
    await _keep(r);
    return true;
  }

  Future<dynamic> call(String method, String path, [Object? body, Duration wait = const Duration(seconds: 25)]) async {
    final data = _read(await _signedIn(method, path, body, wait));
    if (method != 'GET') changes.value++;
    return data;
  }

  Future<http.Response> _signedIn(String method, String path, [Object? body, Duration wait = const Duration(seconds: 25)]) async {
    final used = _access;
    var r = await _send(method, path, body, wait);
    if (r.statusCode == 401) {
      // Another call may have refreshed the token while this one was on its way.
      final fresh = _access != null && _access != used;
      if (fresh || await resume()) r = await _send(method, path, body, wait);
      if (r.statusCode == 401) {
        _access = null;
        await store.write(null);
        onSignedOut();
      }
    }
    return r;
  }

  Future<List<T>> _items<T>(String path, T Function(Map<String, dynamic>) make) async =>
      [for (final x in (await call('GET', path) as Map)['items'] as List) make(x as Map<String, dynamic>)];

  Future<T> _one<T>(String method, String path, T Function(Map<String, dynamic>) make, [Object? body]) async =>
      make(await call(method, path, body) as Map<String, dynamic>);

  // Sign-in
  Future<List<SampleNumber>> sampleNumbers() async => [
        for (final x in (_read(await _send('GET', '/auth/options')) as Map)['test_numbers'] as List)
          (phone: x['phone'] as String, code: x['code'] as String),
      ];

  Future<String> requestCode(String phone) async =>
      (_read(await _send('POST', '/auth/otp/request', {'phone': phone})) as Map)['phone'] as String;

  Future<void> verifyCode(String phone, String code) async =>
      _keep(await _send('POST', '/auth/otp/verify', {'phone': phone, 'code': code}));

  /// Always signs out on this phone, even when the server can't be reached.
  Future<void> signOut() async {
    try {
      await _send('POST', '/auth/logout');
    } on ApiError {
      // The stored token is deleted below.
    }
    _access = null;
    await store.write(null);
  }

  // Account
  Future<Me> me() => _one('GET', '/me', Me.new);
  Future<Me> changeMe(Map<String, Object?> body) => _one('PATCH', '/me', Me.new, body);
  Future<Me> consent(String purpose, String version) =>
      _one('POST', '/me/consents', Me.new, {'purpose': purpose, 'version': version, 'given': true});

  // Coverage
  Future<Zone?> zoneAt(double lat, double lng) async {
    final zone = (await call('GET', '/zones/check?latitude=$lat&longitude=$lng') as Map)['zone'];
    return zone == null ? null : Zone(zone as Map<String, dynamic>);
  }

  Future<void> joinWaitingList(double lat, double lng) =>
      call('POST', '/waiting-list', {'latitude': lat, 'longitude': lng, 'city': null});
  Future<List<SizeBand>> sizeBands() => _items('/tank-size-bands', SizeBand.new);

  // Properties and tanks
  Future<List<Property>> properties() => _items('/properties?limit=100', Property.new);
  Future<Property> property(String id) => _one('GET', '/properties/$id', Property.new);
  Future<Property> saveProperty(String? id, Map<String, Object?> body) =>
      _one(id == null ? 'POST' : 'PATCH', id == null ? '/properties' : '/properties/$id', Property.new, body);
  Future<void> removeProperty(String id) => call('DELETE', '/properties/$id');

  Future<List<Tank>> tanks([String? propertyId]) =>
      _items('/tanks?limit=100${propertyId == null ? '' : '&property_id=$propertyId'}', Tank.new);
  Future<Tank> tank(String id) => _one('GET', '/tanks/$id', Tank.new);
  Future<Tank> saveTank(String? id, Map<String, Object?> body) =>
      _one(id == null ? 'POST' : 'PATCH', id == null ? '/tanks' : '/tanks/$id', Tank.new, body);
  Future<Tank> setReminder(String id, String? day) =>
      _one('PUT', '/tanks/$id/reminder', Tank.new, {'reminder_on': day});
  Future<void> removeTank(String id) => call('DELETE', '/tanks/$id');

  // Cleaning requests and problem reports
  Future<List<ServiceRequest>> requests({int limit = 100}) => _items('/requests?limit=$limit', ServiceRequest.new);
  Future<ServiceRequest> request(String id) => _one('GET', '/requests/$id', ServiceRequest.new);

  Future<ServiceRequest> sendRequest(Map<String, Object?> body) => _one('POST', '/requests', ServiceRequest.new, body);

  /// Open to everyone. Someone signed in also gets the report in their own list, so only they get an id.
  /// Photos can take a while on a slow connection, so this waits longer.
  Future<({String number, String? id})> sendReport(Map<String, Object?> body) async {
    const wait = Duration(seconds: 90);
    final sent = (_access == null ? _read(await _send('POST', '/reports', body, wait)) : await call('POST', '/reports', body, wait)) as Map;
    return (number: sent['request_number'] as String, id: sent['id'] as String?);
  }

  /// A photo already sent. Only the customer who sent it can read it.
  Future<Uint8List> photo(String request, String id) async {
    final r = await _signedIn('GET', '/requests/$request/photos/$id');
    if (r.statusCode != 200) _read(r);
    return r.bodyBytes;
  }

  Future<ServiceRequest> cancelRequest(String id) => _one('POST', '/requests/$id/cancel', ServiceRequest.new);
}

/// Waits for two loads. If one fails, its own error is the one thrown.
Future<(A, B)> both<A, B>(Future<A> a, Future<B> b) async {
  await Future.wait<Object?>([a, b]);
  return (await a, await b);
}
