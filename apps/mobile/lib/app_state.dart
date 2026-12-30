import 'package:flutter/widgets.dart';

import 'api.dart';
import 'models.dart';
import 'words.dart';

enum Stage { starting, signedOut, signedIn }

/// Who is signed in, and the language they read.
class AppState extends ChangeNotifier {
  AppState(this.api, {bool arabicFirst = true, this.saveLanguage}) : _ar = arabicFirst {
    api.onSignedOut = _leave;
  }

  final Api api;
  final Future<void> Function(bool ar)? saveLanguage;
  bool _ar;
  Stage stage = Stage.starting;
  Me? me;
  Object? startError;

  bool get ar => _ar;

  Future<void> start() async {
    startError = null;
    stage = Stage.starting;
    notifyListeners();
    try {
      if (await api.resume()) {
        me = await api.me();
        stage = Stage.signedIn;
      } else {
        stage = Stage.signedOut;
      }
    } catch (e) {
      startError = e;
    }
    notifyListeners();
  }

  Future<void> signedIn() async {
    var m = await api.me();
    // Someone who picked a language on the sign-in page keeps it.
    final language = _ar ? 'ar' : 'en';
    if (m.language != language) m = await api.changeMe({'language': language});
    me = m;
    stage = Stage.signedIn;
    notifyListeners();
  }

  void update(Me m) {
    me = m;
    notifyListeners();
  }

  void switchLanguage() {
    _ar = !_ar;
    notifyListeners();
    saveLanguage?.call(_ar).ignore();
    if (stage == Stage.signedIn) api.changeMe({'language': _ar ? 'ar' : 'en'}).ignore();
  }

  Future<void> signOut() async {
    await api.signOut();
    _leave();
  }

  void _leave() {
    me = null;
    stage = Stage.signedOut;
    notifyListeners();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);
}

extension AppContext on BuildContext {
  AppState get app => dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// For button handlers, which must not listen for changes.
  Api get api => getInheritedWidgetOfExactType<AppScope>()!.notifier!.api;
  String t(String key) => (app.ar ? arabic : english)[key]!;

  String errorText(Object error) {
    final words = app.ar ? arabic : english;
    return words['e_${error is ApiError ? error.code : 'try_again'}'] ?? words['e_try_again']!;
  }

  String day(String iso) => formatDay(iso, ar: app.ar);
  String join(Iterable<String> parts) => parts.join(app.ar ? '، ' : ', ');
}

const _months = {
  'en': ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'],
  'ar': ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'],
};

String formatDay(String iso, {required bool ar}) {
  final d = DateTime.parse(iso);
  return '${d.day} ${_months[ar ? 'ar' : 'en']![d.month - 1]} ${d.year}';
}

/// Today in Riyadh, whatever the phone's own time zone.
DateTime todayInRiyadh() {
  final now = DateTime.now().toUtc().add(const Duration(hours: 3));
  return DateTime(now.year, now.month, now.day);
}

String isoDay(DateTime d) => d.toIso8601String().substring(0, 10);
String formatNumber(int n) => '$n'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');

String tankCount(int n, {required bool ar}) {
  if (!ar) return n == 0 ? 'No tanks' : n == 1 ? '1 tank' : '$n tanks';
  if (n == 0) return 'لا توجد خزانات';
  if (n == 1) return 'خزان واحد';
  if (n == 2) return 'خزانان';
  final last = n % 100;
  return last >= 3 && last <= 10 ? '$n خزانات' : last >= 11 ? '$n خزانًا' : '$n خزان';
}

/// Turns Arabic digits into Latin ones.
String latinDigits(String text) =>
    text.replaceAllMapped(RegExp('[٠-٩]'), (m) => '${'٠١٢٣٤٥٦٧٨٩'.indexOf(m[0]!)}');

/// The number as people write it, 05…, or null when it isn't a Saudi mobile. The server has the final say.
String? saudiMobile(String raw) {
  final plain = latinDigits(raw).replaceAll(RegExp(r'[\s()\-\u200e\u200f\u202a-\u202e\u2066-\u2069]'), '');
  final m = RegExp(r'^(?:\+?966|00966|0)?(5\d{8})$').firstMatch(plain);
  return m == null ? null : '0${m[1]}';
}
