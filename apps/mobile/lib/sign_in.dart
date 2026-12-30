import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'app_state.dart';
import 'models.dart';
import 'report.dart';
import 'ui.dart';

/// The privacy text people agree to. The same version as on the website.
const noticeVersion = 'draft-1';

class SignInPage extends StatefulWidget {
  const SignInPage({super.key});
  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> with Saving {
  final phone = TextEditingController();
  final code = TextEditingController();
  String? sentTo;
  List<SampleNumber> samples = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadSamples());
  }

  Future<void> _loadSamples() async {
    try {
      final list = await context.api.sampleNumbers();
      if (mounted) setState(() => samples = list);
    } on ApiError {
      // Signing in shows the error, if there still is one.
    }
  }

  @override
  void dispose() {
    phone.dispose();
    code.dispose();
    super.dispose();
  }

  void _send() => run(() async {
        if (samples.isEmpty) await _loadSamples();
        if (!mounted) return;
        final to = await context.api.requestCode(phone.text);
        if (mounted) setState(() { sentTo = to; code.clear(); });
      });

  void _check() => run(() async {
        final app = context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
        await app.api.verifyCode(sentTo!, code.text);
        await app.signedIn();
      });

  @override
  Widget build(BuildContext context) {
    final asking = sentTo == null;
    return Scaffold(
      body: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ColoredBox(
            color: sky,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Align(alignment: AlignmentDirectional.centerEnd, child: LanguageButton()),
                Text(context.t('brand'), style: const TextStyle(fontSize: 50, height: 1.25, fontWeight: FontWeight.w700)),
                Text(context.t('tagline'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
                const Align(alignment: AlignmentDirectional.centerEnd, child: TankPicture('rooftop', width: 200)),
              ]),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 18, children: [
                if (asking) ...[
                  OutlinedButton(onPressed: () => open<void>(context, const ReportPage()), child: Text(context.t('report_problem'))),
                  Text(context.t('report_open'), style: small),
                  Labelled(
                    label: context.t('mobile'), hint: samples.isEmpty ? context.t('mobile_hint') : null,
                    child: _digits(phone, context.t('mobile'), hint: '05x xxx xxxx', autofill: AutofillHints.telephoneNumber, onDone: _send),
                  ),
                ] else ...[
                  Text(context.t('code_title'), style: Theme.of(context).textTheme.headlineSmall),
                  Text('${context.t(samples.isEmpty ? 'code_sent' : 'code_for')} ${ltr(sentTo!)}'),
                  Labelled(
                    label: context.t('code'),
                    child: _digits(code, context.t('code'), focus: true, autofill: AutofillHints.oneTimeCode, max: 6, onDone: _check),
                  ),
                ],
                if (saveError != null) Problem(saveError),
                FilledButton(onPressed: busy ? null : (asking ? _send : _check), child: Text(context.t(asking ? 'send_code' : 'check_code'))),
                if (!asking)
                  TextButton(
                    onPressed: busy ? null : () => setState(() { sentTo = null; saveError = null; }),
                    child: Text(context.t('change_number')),
                  ),
                if (samples.isNotEmpty)
                  Panel(children: [
                    Heading(context.t('test_sign_in')),
                    for (final s in samples)
                      InkWell(
                        onTap: () => asking ? phone.text = s.phone : code.text = s.code,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Text('${ltr(s.phone)}  ${context.t('test_code')} ${ltr(s.code)}'),
                        ),
                      ),
                  ]),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _digits(TextEditingController c, String label,
          {String? hint, required String autofill, int max = 30, bool focus = false, required VoidCallback onDone}) =>
      Semantics(
        label: label,
        child: TextField(
          key: ValueKey(label), controller: c, maxLength: max, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr,
          autofocus: focus, autofillHints: [autofill], onSubmitted: (_) => onDone(),
          decoration: InputDecoration(counterText: '', hintText: hint, hintTextDirection: TextDirection.ltr),
        ),
      );
}

class LanguageButton extends StatelessWidget {
  const LanguageButton({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return FilledButton(
      style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: ink, minimumSize: const Size(88, 48)),
      onPressed: app.switchLanguage, child: Text(app.ar ? 'English' : 'العربية'),
    );
  }
}

class WelcomePage extends StatefulWidget {
  const WelcomePage({super.key});
  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> with Saving {
  final _form = GlobalKey<FormState>();
  late final name = TextEditingController(text: context.getInheritedWidgetOfExactType<AppScope>()!.notifier!.me?.name);
  bool service = false;
  bool marketing = false;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final app = context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
    run(() async {
      if (name.text.trim() != app.me!.name) await app.api.changeMe({'name': name.text.trim()});
      if (marketing) await app.api.consent('marketing', noticeVersion);
      app.update(await app.api.consent('service', noticeVersion));
    });
  }

  @override
  Widget build(BuildContext context) => Form(
        key: _form,
        child: PageShell(
          title: context.t('welcome_title'),
          actions: [TextButton(onPressed: context.app.signOut, child: Text(context.t('sign_out')))],
          children: [
            TextInput(label: context.t('your_name'), controller: name, max: 100, autofill: const [AutofillHints.name]),
            Panel(children: [Heading(context.t('consent_title')), Text(context.t('consent_text'))]),
            CheckRow(label: context.t('consent_service'), value: service, error: context.t('agree'), onChanged: (v) => setState(() => service = v)),
            CheckRow(label: '${context.t('consent_marketing')} (${context.t('optional')})', value: marketing, onChanged: (v) => setState(() => marketing = v)),
            if (saveError != null) Problem(saveError),
            FilledButton(onPressed: busy ? null : _save, child: Text(context.t('create_account'))),
          ],
        ),
      );
}
