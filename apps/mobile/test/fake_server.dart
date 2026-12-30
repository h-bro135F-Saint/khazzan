import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:khazzan/api.dart';

class MemoryStore implements TokenStore {
  MemoryStore([this.token]);
  String? token;
  @override
  Future<String?> read() async => token;
  @override
  Future<void> write(String? t) async => token = t;
}

/// Answers like the real API. Each refresh token works once, as in Supabase.
class FakeServer {
  String refresh = 'r1';
  String access = 'a1';
  int refreshes = 0;
  int _turn = 1;
  Map<String, Object?> me = {'phone': '+966500000001', 'name': 'Sara', 'language': 'en', 'consents': {'service': 'draft-1'}};
  List<Map<String, Object?>> properties = [];
  List<Map<String, Object?>> tanks = [];
  List<Map<String, Object?>> requests = [];
  final sent = <(String, Object?)>[];
  String? failWith;
  bool offline = false;

  late final client = MockClient((r) async {
    if (offline) throw http.ClientException('down');
    final path = r.url.path.replaceFirst('/api/v1', '');
    final body = r.body.isEmpty ? null : jsonDecode(r.body) as Map<String, dynamic>;
    http.Response ok(Object? data, [int status = 200]) =>
        http.Response(jsonEncode(data), status, headers: {'content-type': 'application/json; charset=utf-8'});
    http.Response no(int status, String code) => ok({'error': {'code': code}}, status);
    http.Response session() {
      _turn++;
      refresh = 'r$_turn';
      access = 'a$_turn';
      return ok({'access_token': access, 'expires_in': 3600, 'refresh_token': refresh});
    }

    if (r.headers['X-Khazzan-Client'] != 'mobile') return no(400, 'not_mobile');
    if (path == '/auth/options') return ok({'test_numbers': [{'phone': '0500000001', 'code': '111111'}]});
    if (path == '/auth/otp/request') return ok({'phone': '+966500000001'}, 202);
    if (path == '/auth/otp/verify') return body!['code'] == '111111' ? session() : no(422, 'wrong_code');
    if (path == '/auth/refresh') {
      refreshes++;
      return body!['refresh_token'] == refresh ? session() : no(401, 'signed_out');
    }
    if (path == '/auth/logout') return http.Response('', 204);
    if (path == '/reports' && r.headers['Authorization'] == null) {
      sent.add(('open report', body));
      return failWith == null ? ok({'request_number': 'KR-1001', 'id': null}, 201) : no(429, failWith!);
    }
    if (r.headers['Authorization'] != 'Bearer $access') return no(401, 'signed_out');
    if (r.method != 'GET') {
      sent.add(('${r.method} $path', body));
      if (failWith != null) return no(409, failWith!);
    }
    switch ((r.method, path)) {
      case (_, '/me'):
        me = {...me, ...?body};
        return ok(me);
      case ('POST', '/me/consents'):
        me = {...me, 'consents': {...me['consents']! as Map, body!['purpose']: body['version']}};
        return ok(me);
      case ('GET', '/properties'):
        return ok({'items': properties});
      case ('GET', '/tanks'):
        return ok({'items': tanks});
      case ('GET', '/requests'):
        return ok({'items': requests});
      case ('GET', '/tanks/t1'):
        return ok(tanks.first);
      case ('GET', '/properties/p1'):
        return ok(properties.first);
      case ('POST', '/reports'):
        final saved = body!['tank_id'] != null;
        requests = [
          {
            ...body, 'id': 'q1', 'request_number': 'KR-1001', 'status': 'new', 'kind': 'problem', 'preferred_on': null, 'time_of_day': null,
            'disinfection': false, 'contact_name': '${body['first_name']} ${body['last_name']}', 'property_id': saved ? 'p1' : null,
            'property_name': saved ? 'Home' : body['district'], 'tanks': [if (saved) tanks.first],
            'photos': [for (var i = 0; i < (body['photos'] as List).length; i++) 'f$i'],
          },
        ];
        return ok({'request_number': 'KR-1001', 'id': 'q1'}, 201);
      case ('POST', '/requests'):
        requests = [
          {
            'id': 'q1', 'request_number': 'KR-1001', 'status': 'new', 'property_name': 'Home', 'disinfection': false, 'problem': null, 'photos': [],
            ...body!, 'tanks': [for (final k in tanks) if ((body['tank_ids'] as List).contains(k['id'])) k],
          },
        ];
        return ok(requests.single, 201);
      case ('POST', '/requests/q1/cancel'):
        requests = [{...requests.single, 'status': 'cancelled'}];
        return ok(requests.single);
      case ('GET', '/requests/q1/photos/f0'):
        return http.Response.bytes(base64Decode(((sent.last.$2! as Map)['photos'] as List).first as String), 200);
      case ('GET', '/requests/q1'):
        return ok(requests.single);
    }
    return no(404, 'not_found');
  });

  void addHome({int tankCount = 1}) {
    properties = [
      {'id': 'p1', 'name': 'Home', 'type': 'villa', 'district': 'Corniche', 'latitude': 26.43, 'longitude': 50.1, 'access_notes': null, 'zone': null, 'tank_count': tankCount},
    ];
    tanks = [
      for (var i = 1; i <= tankCount; i++)
        {'id': 't$i', 'tank_number': 'KZ-$i', 'property_id': 'p1', 'name': 'Tank $i', 'type': 'rooftop', 'size_band': 'small', 'litres': null,
          'material': 'unknown', 'location_note': null, 'installed_year': null, 'last_cleaned_on': null, 'last_cleaned_source': null,
          'reminder_on': null, 'reminder_source': null},
    ];
  }
}
