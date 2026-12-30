import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:khazzan/api.dart';
import 'package:khazzan/app_state.dart';
import 'package:khazzan/photos.dart';
import 'package:khazzan/tanks.dart';
import 'package:khazzan/ui.dart';
import 'package:khazzan/words.dart';

import 'fake_server.dart';

void main() {
  (Api, FakeServer, MemoryStore) setUpApi([String? token]) {
    final server = FakeServer();
    final store = MemoryStore(token);
    return (Api(base: 'http://x', store: store, client: server.client), server, store);
  }

  Matcher fails(String code) => throwsA(isA<ApiError>().having((e) => e.code, 'code', code));

  test('calls made together share one refresh, and the new token is kept', () async {
    final (api, server, store) = setUpApi('r1');
    await Future.wait([api.me(), api.properties(), api.tanks()]);
    expect(server.refreshes, 1);
    expect(store.token, server.refresh);
  });

  test('a session that ends in the middle is renewed', () async {
    final (api, server, _) = setUpApi('r1');
    await api.resume();
    server.access = 'expired';
    expect((await api.me()).name, 'Sara');
    expect(server.refreshes, 2);
  });

  test('a token the server refuses signs the person out', () async {
    final (api, _, store) = setUpApi('old');
    var out = false;
    api.onSignedOut = () => out = true;
    await expectLater(api.me(), fails('signed_out'));
    expect((out, store.token), (true, null));
  });

  test('being offline does not sign anyone out', () async {
    final (api, server, store) = setUpApi('r1');
    server.offline = true;
    await expectLater(api.resume(), fails('offline'));
    expect(store.token, 'r1');
    await expectLater(both(api.me(), api.tanks()), fails('offline'));
  });

  test('signing out works offline', () async {
    final (api, server, store) = setUpApi('r1');
    await api.resume();
    server.offline = true;
    await api.signOut();
    expect(store.token, null);
  });

  test('both languages have every word the screens use', () {
    expect(arabic.keys.toSet(), english.keys.toSet());
    final used = <String>{};
    for (final f in Directory('lib').listSync().whereType<File>().where((f) => !f.path.endsWith('words.dart'))) {
      final code = f.readAsStringSync();
      for (final call in RegExp(r"\.t\(([^()]*)\)").allMatches(code)) {
        used.addAll(RegExp(r"'([a-z_]+)'").allMatches(call[1]!).map((m) => m[1]!));
      }
    }
    expect(used.length, greaterThan(90));
    final values = {'rooftop', 'ground', 'customer', 'unknown'};
    expect(used.difference(english.keys.toSet()).difference(values), isEmpty);
  });

  test('a photo is made small, upright and free of its hidden details', () async {
    final photo = img.Image(width: 3000, height: 1000)..exif.imageIfd.orientation = 6;
    photo.exif.gpsIfd.setGpsLocation(latitude: 26.4, longitude: 50.1);
    final before = img.encodeJpg(photo);
    expect(img.decodeJpgExif(before)!.gpsIfd.isEmpty, false);
    final after = await shrink(before);
    final read = img.decodeJpg(after)!;
    expect((read.width, read.height), (427, 1280));
    expect(img.decodeJpgExif(after)?.gpsIfd.isEmpty ?? true, true);
    expect(latin1.decode(after).contains('Exif'), false);
    await expectLater(shrink(utf8.encode('not a photo')), throwsFormatException);
  });

  test('mobile numbers', () {
    for (final n in ['0500000001', '500000001', '+966 50 000 0001', '00966500000001', '٠٥٠٠٠٠٠٠٠١', ltr('+966500000001')]) {
      expect(saudiMobile(n), '0500000001');
    }
    expect([saudiMobile(''), saudiMobile('0112345678'), saudiMobile('05000')], [null, null, null]);
  });

  test('dates, numbers and counts', () {
    expect(formatDay('2026-01-05', ar: false), '5 January 2026');
    expect(formatDay('2026-01-05', ar: true), '5 يناير 2026');
    expect(formatNumber(1234567), '1,234,567');
    expect([for (final n in [0, 1, 2, 3, 11, 100, 103]) tankCount(n, ar: true)],
        ['لا توجد خزانات', 'خزان واحد', 'خزانان', '3 خزانات', '11 خزانًا', '100 خزان', '103 خزانات']);
    expect(readNumber('٢٬٠٠٠'), 2000);
    expect(readNumber('two'), null);
  });
}
