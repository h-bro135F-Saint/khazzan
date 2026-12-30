import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:khazzan/api.dart';
import 'package:khazzan/app_state.dart';
import 'package:khazzan/main.dart';
import 'package:khazzan/models.dart';
import 'package:khazzan/report.dart';
import 'package:khazzan/ui.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_server.dart';

void main() {
  Future<(FakeServer, MemoryStore)> start(WidgetTester t, {String? token = 'r1', bool ar = false, void Function(FakeServer)? prepare, double text = 1}) async {
    t.view
      ..physicalSize = const Size(360, 720)
      ..devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final server = FakeServer();
    prepare?.call(server);
    final store = MemoryStore(token);
    final state = AppState(Api(base: 'http://x', store: store, client: server.client), arabicFirst: ar);
    await t.pumpWidget(KhazzanApp(state));
    await state.start();
    await t.pumpAndSettle();
    return (server, store);
  }

  Future<void> tap(WidgetTester t, String text) async {
    await t.ensureVisible(find.text(text).last);
    await t.pumpAndSettle();
    await t.tap(find.text(text).last);
    await t.pumpAndSettle();
  }

  testWidgets('a new customer signs in and agrees', (t) async {
    final (server, store) = await start(t, token: null, prepare: (s) => s.me = {...s.me, 'name': null, 'consents': {}});
    await t.enterText(find.byType(EditableText), '0500000001');
    await tap(t, 'Send code');
    await t.enterText(find.byType(EditableText), '999999');
    await tap(t, 'Sign in');
    expect(find.textContaining('That code is wrong'), findsOneWidget);
    await t.enterText(find.byType(EditableText), '111111');
    await tap(t, 'Sign in');
    expect(find.text('Set up your account'), findsOneWidget);
    await tap(t, 'Continue');
    expect(server.sent, isEmpty);
    await t.enterText(find.byType(EditableText), 'Sara');
    await tap(t, 'I agree to this use of my details');
    await tap(t, 'Continue');
    expect(find.text('Add your first property'), findsOneWidget);
    expect(store.token, server.refresh);
  });

  testWidgets('asks for a cleaning, then cancels it', (t) async {
    final (server, _) = await start(t, prepare: (s) => s.addHome(tankCount: 2));
    await tap(t, 'Ask for a cleaning');
    await tap(t, 'Send request');
    expect(find.text('Choose at least one tank.'), findsOneWidget);
    expect(server.sent, isEmpty);
    await tap(t, 'Tank 1');
    await tap(t, 'Tank 2');
    await tap(t, 'Choose a date');
    await tap(t, 'OK');
    await tap(t, 'Evening');
    await tap(t, 'Send request');
    final tomorrow = isoDay(todayInRiyadh().add(const Duration(days: 1, hours: 2)));
    expect(server.sent.single.$1, 'POST /requests');
    expect(server.sent.single.$2, {
      'kind': 'cleaning', 'property_id': 'p1', 'tank_ids': ['t1', 't2'], 'note': null,
      'preferred_on': tomorrow, 'time_of_day': 'evening', 'disinfection': false,
    });
    expect(find.text('Received'), findsOneWidget);
    await tap(t, 'Cancel request');
    await tap(t, 'Cancel request');
    expect(find.text('Cancelled'), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.text('Tank cleaning'), findsOneWidget); // Home shows it without a restart.
    expect(find.text('Cancelled'), findsOneWidget);
  });

  testWidgets('reports a problem in four steps, and shows why it was refused', (t) async {
    final (server, _) = await start(t, prepare: (s) => s.addHome());
    await tap(t, 'Report a problem');
    await tap(t, 'Continue');
    final fields = find.byType(EditableText);
    expect(t.widget<EditableText>(fields.at(0)).controller.text, 'Sara');
    expect(t.widget<EditableText>(fields.at(1)).controller.text, '0500000001');
    await t.enterText(fields.at(1), '123');
    await tap(t, 'Continue');
    expect(find.textContaining('Enter a Saudi mobile number'), findsOneWidget);
    await t.enterText(fields.at(1), '٠٥٠ ٠٠٠ ٠٠٠٢');
    await t.enterText(fields.at(2), 'Second gate');
    await tap(t, 'Continue');
    await tap(t, 'Something else');
    await tap(t, 'Continue');
    expect(find.text('Fill this in.'), findsOneWidget);
    await t.enterText(fields, 'Drips');
    await tap(t, 'Continue');
    expect(find.text('Check your report'), findsOneWidget);
    // The phone's back button goes one step back and keeps the answers.
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(t.widget<EditableText>(fields).controller.text, 'Drips');
    await tap(t, 'Continue');
    server.failWith = 'already_requested';
    await tap(t, 'Send report');
    expect(find.text('You already have an open request for this tank.'), findsOneWidget);
    server.failWith = null;
    await tap(t, 'Send report');
    expect(server.sent.last.$2, {
      'kind': 'problem', 'property_id': 'p1', 'tank_ids': ['t1'], 'note': 'Drips', 'problem': 'other',
      'contact_name': 'Sara', 'contact_phone': '0500000002', 'address': 'Second gate', 'photos': [],
    });
    expect(find.text('Second gate'), findsOneWidget);
  });

  testWidgets('adds photos, removes one, and shows the sent one', (t) async {
    final (server, _) = await start(t, prepare: (s) => s.addHome());
    final jpg = img.encodeJpg(img.Image(width: 40, height: 30));
    final rooms = <int>[];
    open<void>(
      t.element(find.text('Report a problem')),
      ReportSteps([for (final p in server.properties) Property(p)], [for (final k in server.tanks) Tank(k)], null, pick: ({required camera, required room}) async {
        rooms.add(room);
        return [XFile.fromData(jpg), if (!camera) XFile.fromData(utf8.encode('not a photo'))];
      }),
    ).ignore();
    await t.pumpAndSettle();
    await tap(t, 'Continue');
    await tap(t, 'Continue');
    await tap(t, 'Leak');
    await tap(t, 'Continue');
    Future<void> add(String text, int count) async {
      await t.ensureVisible(find.text(text));
      await t.pumpAndSettle();
      await t.runAsync(() async {
        await t.tap(find.text(text));
        for (var i = 0; i < 100 && (find.text(text).evaluate().isEmpty || i < 3); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await t.pump();
        }
      });
      await t.pumpAndSettle();
      expect(find.text('Remove'), findsNWidgets(count));
    }

    await add('Take a photo', 1);
    await add('Choose from your photos', 2);
    expect(find.textContaining('We can’t open this photo'), findsOneWidget);
    expect(rooms, [3, 2]);
    await tap(t, 'Remove');
    await tap(t, 'Send report');
    expect(((server.sent.last.$2! as Map)['photos'] as List).length, 1);
    expect(find.text('Photos'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('signing out closes every screen', (t) async {
    final (_, store) = await start(t, prepare: (s) => s.addHome());
    await t.tap(find.byTooltip('Account'));
    await t.pumpAndSettle();
    await tap(t, 'Sign out');
    expect(find.text('Mobile number'), findsOneWidget);
    expect(store.token, null);
  });

  for (final text in [1.0, 2.0]) {
    testWidgets('Arabic screens fit a small phone at text size $text', (t) async {
      await start(t, ar: true, text: text, prepare: (s) => s.addHome(tankCount: 2));
      expect(Directionality.of(t.element(find.byType(PageShell))), TextDirection.rtl);
      await tap(t, 'اطلب تنظيف خزان');
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      await tap(t, 'أبلغ عن مشكلة');
      await tap(t, 'Tank 1');
      await tap(t, 'متابعة');
      await tap(t, 'متابعة');
      await tap(t, 'تسرّب');
      await tap(t, 'متابعة');
      expect(find.text('راجع بلاغك'), findsOneWidget);
      for (var i = 0; i < 4; i++) {
        await t.tap(find.byType(BackButton));
        await t.pumpAndSettle();
      }
      await tap(t, 'إضافة عقار');
      expect(find.text('الموقع'), findsOneWidget);
    });
  }
}
