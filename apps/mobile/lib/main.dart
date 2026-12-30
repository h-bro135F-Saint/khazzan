import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'app_state.dart';
import 'home.dart';
import 'sign_in.dart';
import 'ui.dart';

const _server = String.fromEnvironment('KHAZZAN_API', defaultValue: 'https://khazzan-phi.vercel.app');

class SecureTokenStore implements TokenStore {
  const SecureTokenStore(this._box);
  final FlutterSecureStorage _box;
  static const _key = 'refresh_token';

  @override
  Future<String?> read() => _box.read(key: _key);
  @override
  Future<void> write(String? token) => token == null ? _box.delete(key: _key) : _box.write(key: _key, value: token);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Readex Pro'], await rootBundle.loadString('assets/ReadexPro-OFL.txt'));
  });
  const box = FlutterSecureStorage();
  String? language;
  try {
    language = await box.read(key: 'language');
  } catch (_) {
    // Storage that can't be read (a phone restored from a backup, say) starts fresh.
    await box.deleteAll();
  }
  final state = AppState(
    Api(base: _server, store: const SecureTokenStore(box)),
    arabicFirst: language != 'en',
    saveLanguage: (ar) => box.write(key: 'language', value: ar ? 'ar' : 'en'),
  );
  runApp(KhazzanApp(state));
  await state.start();
}

class KhazzanApp extends StatefulWidget {
  const KhazzanApp(this.state, {super.key});
  final AppState state;

  @override
  State<KhazzanApp> createState() => _KhazzanAppState();
}

class _KhazzanAppState extends State<KhazzanApp> {
  final _navigator = GlobalKey<NavigatorState>();
  late Stage _stage = widget.state.stage;

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_follow);
  }

  @override
  void dispose() {
    widget.state.removeListener(_follow);
    super.dispose();
  }

  void _follow() {
    if (_stage != widget.state.stage) {
      _stage = widget.state.stage;
      _navigator.currentState?.popUntil((r) => r.isFirst); // Signing out closes every open screen.
    }
  }

  @override
  Widget build(BuildContext context) => AppScope(
        state: widget.state,
        child: Builder(
          builder: (context) => MaterialApp(
            navigatorKey: _navigator,
            title: context.t('brand'),
            debugShowCheckedModeBanner: false,
            theme: khazzanTheme(),
            locale: Locale(context.app.ar ? 'ar' : 'en'),
            supportedLocales: const [Locale('ar'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            builder: (context, child) => _TestBanner(child: child!),
            home: const _Gate(),
          ),
        ),
      );
}

class _Gate extends StatelessWidget {
  const _Gate();

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    if (app.startError != null) {
      return Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(20), child: Problem(app.startError, retry: app.start))));
    }
    return switch (app.stage) {
      Stage.starting => const Scaffold(backgroundColor: sky, body: Center(child: TankPicture('rooftop', width: 140))),
      Stage.signedOut => const SignInPage(),
      Stage.signedIn => app.me!.name == null || !app.me!.agreed ? const WelcomePage() : const HomePage(),
    };
  }
}

/// Every screen says that this is a test, until real customers can use it.
class _TestBanner extends StatelessWidget {
  const _TestBanner({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(children: [
        Material(
          color: ink,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: SizedBox(
                width: double.infinity,
                child: Text(context.t('test_note'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 13)),
              ),
            ),
          ),
        ),
        Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: child)),
      ]);
}
