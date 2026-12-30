import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:khazzan/api.dart';
import 'package:khazzan/app_state.dart';
import 'package:khazzan/main.dart';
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

  /// Picks from the drop-down list under [label].
  Future<void> pick(WidgetTester t, String label, String option) async {
    final field = find.descendant(
      of: find.byWidgetPredicate((w) => w is PickList && w.label == label), matching: find.byType(DropdownButtonFormField<String?>));
    await t.ensureVisible(field);
    await t.pumpAndSettle();
    await t.tap(field);
    await t.pumpAndSettle();
    if (find.text(option).evaluate().isEmpty) {
      await t.drag(find.byType(Scrollable).last, const Offset(0, -400)); // A long list scrolls.
      await t.pumpAndSettle();
    }
    await t.ensureVisible(find.text(option).last);
    await t.pumpAndSettle();
    await t.tap(find.text(option).last);
    await t.pumpAndSettle();
  }

  Finder box(String label) =>
      find.descendant(of: find.byWidgetPredicate((w) => w is TextInput && w.label == label), matching: find.byType(EditableText));
  Future<void> type(WidgetTester t, String label, String text) async {
    await t.enterText(box(label), text);
    await t.pumpAndSettle();
  }

  bool ready(WidgetTester t, String text) => t.widget<FilledButton>(find.widgetWithText(FilledButton, text)).onPressed != null;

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

  testWidgets('anyone reports a problem without signing in', (t) async {
    final (server, _) = await start(t, token: null);
    await tap(t, 'Report a problem');
    expect(ready(t, 'Confirm'), false);
    await pick(t, 'Tank type', 'Ground tank');
    await pick(t, 'Tank size', 'Medium (Up to 15,000 litres)');
    await type(t, 'Mobile number', '123');
    await tap(t, 'Confirm');
    expect(find.textContaining('Enter a Saudi mobile number'), findsOneWidget);
    await type(t, 'Mobile number', '٠٥٠ ٠٠٠ ٠٠٠٢');
    await tap(t, 'Confirm');
    await type(t, 'First name', 'Sara');
    await type(t, 'Last name', 'Ali');
    await pick(t, 'City', 'Khobar');
    await type(t, 'District', 'Corniche');
    expect(ready(t, 'Confirm'), false);
    await type(t, 'Address', 'Second gate');
    await type(t, 'Email', 'nope');
    await tap(t, 'Confirm');
    expect(find.text('Check this email address.'), findsOneWidget);
    await type(t, 'Email', '');
    await tap(t, 'Confirm');
    await pick(t, 'What’s wrong?', 'Leak');
    await type(t, 'Describe the problem', 'Drips');
    await tap(t, 'Confirm');
    expect(find.text('Take a photo'), findsOneWidget);
    // The phone's back button goes one step back and keeps the answers.
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(t.widget<EditableText>(box('Describe the problem')).controller.text, 'Drips');
    expect(find.text('Leak'), findsOneWidget);
    await tap(t, 'Confirm');
    server.failWith = 'too_many_attempts';
    await tap(t, 'Send report');
    expect(find.textContaining('Too many tries'), findsOneWidget);
    server.failWith = null;
    await tap(t, 'Send report');
    expect(server.sent.last.$1, 'open report');
    expect(server.sent.last.$2, {
      'tank_type': 'ground', 'size_band': 'medium', 'contact_phone': '0500000002', 'first_name': 'Sara', 'last_name': 'Ali',
      'contact_email': null, 'city': 'khobar', 'district': 'Corniche', 'address': 'Second gate', 'material': 'unknown', 'requester': null,
      'problem': 'leak', 'note': 'Drips', 'photos': [], 'privacy_version': 'draft-1', 'tank_id': null,
    });
    expect(find.textContaining('KR-1001'), findsOneWidget);
    await tap(t, 'Back to home page');
    expect(find.text('Send code'), findsOneWidget);
  });

  testWidgets('a signed-in customer reports with photos, and finds the report in the list', (t) async {
    final (server, _) = await start(t, prepare: (s) => s.addHome());
    final jpg = img.encodeJpg(img.Image(width: 40, height: 30));
    final rooms = <int>[];
    open<void>(
      t.element(find.text('Report a problem')),
      ReportPage(pick: ({required camera, required room}) async {
        rooms.add(room);
        return [XFile.fromData(jpg), if (!camera) XFile.fromData(utf8.encode('not a photo'))];
      }),
    ).ignore();
    await t.pumpAndSettle();
    expect(t.widget<EditableText>(box('Mobile number')).controller.text, '0500000001');
    await pick(t, 'Tank type', 'Roof tank');
    await pick(t, 'Tank size', 'Small (Up to 2,500 litres)');
    await tap(t, 'Confirm');
    expect(t.widget<EditableText>(box('First name')).controller.text, 'Sara');
    await type(t, 'Last name', 'Ali');
    await pick(t, 'City', 'Another city');
    await type(t, 'District', 'Corniche');
    await type(t, 'Address', 'Second gate');
    await tap(t, 'Confirm');
    await pick(t, 'What’s wrong?', 'Leak');
    await type(t, 'Describe the problem', 'Drips');
    await tap(t, 'Confirm');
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
    expect(server.sent.last.$1, 'POST /reports');
    expect(((server.sent.last.$2! as Map)['photos'] as List).length, 1);
    await tap(t, 'See the report');
    expect(find.text('Photos'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('Roof tank'), findsOneWidget);
    expect(find.text('District'), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.text('Leak'), findsOneWidget);
    expect(find.text('Roof tank'), findsOneWidget);
  });

  testWidgets('a report from a saved tank starts filled in', (t) async {
    final (server, _) = await start(t, prepare: (s) => s.addHome());
    open<void>(t.element(find.text('Report a problem')), const ReportPage(tankId: 't1')).ignore();
    await t.pumpAndSettle();
    expect(ready(t, 'Confirm'), true);
    await tap(t, 'Confirm');
    expect(t.widget<EditableText>(box('District')).controller.text, 'Corniche');
    expect(server.sent, isEmpty);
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
      await pick(t, 'نوع الخزان', 'خزان أرضي');
      await pick(t, 'حجم الخزان', 'كبير (أكثر من 15,000 لتر)');
      await tap(t, 'تأكيد');
      await type(t, 'اسم العائلة', 'علي');
      await pick(t, 'المدينة', 'الخبر');
      await type(t, 'الحي', 'الكورنيش');
      await type(t, 'العنوان', 'البوابة الثانية');
      await tap(t, 'تأكيد');
      await pick(t, 'ما المشكلة؟', 'تسرّب');
      await type(t, 'صف المشكلة', 'الماء يقطر');
      await tap(t, 'تأكيد');
      await tap(t, 'أرسل البلاغ');
      expect(find.text('وصلنا بلاغك'), findsOneWidget);
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      await tap(t, 'إضافة عقار');
      expect(find.text('الموقع'), findsOneWidget);
    });
  }
}
