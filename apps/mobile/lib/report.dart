import 'dart:convert';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'models.dart';
import 'photos.dart';
import 'requests.dart';
import 'sign_in.dart';
import 'ui.dart';

const _steps = ['step_basic', 'step_personal', 'step_problem', 'step_photos'];

/// The same limits as khazzan.tank_size_bands, which only signed-in customers can read.
const _limits = {'rooftop': (2500, 5000), 'ground': (5000, 15000)};

typedef Pick = Future<List<XFile>> Function({required bool camera, required int room});
typedef _Saved = ({Tank tank, Property property});

/// Reporting a problem. Open to everyone: no sign-in, saved property or tank is needed.
class ReportPage extends StatelessWidget {
  const ReportPage({super.key, this.tankId, this.pick = pickPhotos});

  /// One of the customer's own tanks, so they don't describe it again.
  final String? tankId;
  final Pick pick;

  @override
  Widget build(BuildContext context) {
    if (tankId == null) return _ReportForm(null, pick);
    final api = context.api;
    Future<(_Saved?,)> load() async {
      try {
        final tank = await api.tank(tankId!);
        return ((tank: tank, property: await api.property(tank.propertyId)),);
      } catch (_) {
        return (null,); // The form still works without it.
      }
    }

    return Load(load: load, builder: (context, saved, _) => _ReportForm(saved.$1, pick));
  }
}

/// One step at a time, as on the website.
class _ReportForm extends StatefulWidget {
  const _ReportForm(this.saved, this.pick);
  final _Saved? saved;
  final Pick pick;

  @override
  State<_ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends State<_ReportForm> with Saving {
  final _form = GlobalKey<FormState>();
  late final _Saved? saved = widget.saved;
  late final Me? me = context.getInheritedWidgetOfExactType<AppScope>()!.notifier!.me;
  late final List<String> _names = (me?.name ?? '').trim().split(RegExp(r'\s+'));

  late final phone = _field(saudiMobile(me?.phone ?? '') ?? '');
  late final firstName = _field(_cut(_names.first, 49));
  late final lastName = _field(_cut(_names.skip(1).join(' '), 50));
  late final email = _field();
  late final district = _field(saved?.property.district ?? '');
  late final address = _field();
  late final note = _field();
  late String? tankType = saved?.tank.type;
  late String? size = saved?.tank.band;
  late String? material = saved?.tank.material;
  String? city;
  String? requester;
  String? problem;
  List<Uint8List> photos = [];
  bool reading = false;
  String? photoProblem; // A key in words.dart.
  ({String number, String? id})? sent;
  int step = 1;
  int reached = 1;

  final _fields = <TextEditingController>[];
  TextEditingController _field([String text = '']) {
    final c = TextEditingController(text: text)..addListener(_typed);
    _fields.add(c);
    return c;
  }

  static String _cut(String text, int max) => text.characters.take(max).toString();

  /// The button is ready once everything with a star is filled in.
  void _typed() => setState(() {});

  @override
  void dispose() {
    for (final c in _fields) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _ready {
    bool typed(List<TextEditingController> all) => all.every((c) => c.text.trim().isNotEmpty);
    return switch (step) {
      1 => tankType != null && size != null && typed([phone]),
      2 => city != null && typed([firstName, lastName, district, address]),
      3 => problem != null && typed([note]),
      _ => !reading,
    };
  }

  void _go(int to) {
    FocusScope.of(context).unfocus();
    setState(() {
      step = to;
      if (to > reached) reached = to;
      saveError = null;
    });
  }

  void _next() {
    if (!_form.currentState!.validate()) return;
    step < _steps.length ? _go(step + 1) : _send();
  }

  void _send() => run(() async {
        final mail = email.text.trim();
        final done = await context.api.sendReport({
          'tank_type': tankType, 'size_band': size, 'contact_phone': saudiMobile(phone.text),
          'first_name': firstName.text.trim(), 'last_name': lastName.text.trim(), 'contact_email': mail.isEmpty ? null : mail,
          'city': city, 'district': district.text.trim(), 'address': address.text.trim(),
          'material': material ?? 'unknown', 'requester': requester, 'problem': problem, 'note': note.text.trim(),
          'photos': [for (final p in photos) base64Encode(p)], 'privacy_version': noticeVersion, 'tank_id': saved?.tank.id,
        });
        if (mounted) setState(() => sent = done);
      });

  Future<void> _addPhotos({required bool camera}) async {
    setState(() { reading = true; photoProblem = null; });
    try {
      final room = maxPhotos - photos.length;
      final picked = await widget.pick(camera: camera, room: room);
      if (mounted && picked.length > room) setState(() => photoProblem = 'photo_many'); // Older phones ignore the limit.
      for (final f in picked.take(room)) {
        try {
          final small = await shrink(await f.readAsBytes());
          if (!mounted) return;
          setState(() => photos = [...photos, small]);
        } catch (_) {
          if (mounted) setState(() => photoProblem = 'photo_bad'); // The other photos still count.
        }
      }
    } catch (_) {
      if (mounted) setState(() => photoProblem = 'photo_bad');
    } finally {
      if (mounted) setState(() => reading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    if (sent case final sent?) {
      return PageShell(key: const ValueKey('sent'), title: context.t('report_title'), children: [
        Semantics(
          liveRegion: true,
          child: Panel(children: [
            Heading(context.t('report_sent')),
            Text(context.t('report_sent_hint')),
            Facts([(context.t('request_number'), ltr(sent.number)), (context.t('mobile'), ltr(saudiMobile(phone.text)!))]),
          ]),
        ),
        FilledButton(
          onPressed: () => sent.id == null ? Navigator.of(context).pop() : openInstead(context, RequestPage(sent.id!)),
          child: Text(context.t(sent.id == null ? 'back_home' : 'see_report')),
        ),
      ]);
    }
    return PopScope(
      canPop: step == 1 && !busy,
      onPopInvokedWithResult: (left, _) {
        if (!left && !busy) _go(step - 1);
      },
      child: Form(
        key: _form,
        child: PageShell(
          key: ValueKey(step), // Each step starts at the top.
          title: context.t('report_title'),
          actions: [if (me == null) TextButton(onPressed: app.switchLanguage, child: Text(app.ar ? 'English' : 'العربية'))],
          children: [
            Text(context.t('finish_steps'), style: soft),
            _StepBar(step: step, reached: reached, onTap: busy ? null : _go),
            Heading(context.t(_steps[step - 1])),
            ...switch (step) { 1 => _basic(), 2 => _personal(), 3 => _problem(), _ => _photoStep() },
            if (saveError != null) Problem(saveError),
            FilledButton(onPressed: busy || !_ready ? null : _next, child: Text(context.t(step == _steps.length ? 'send_report' : 'confirm'))),
          ],
        ),
      ),
    );
  }

  List<Widget> _basic() => [
        PickList(
          label: context.t('tank_type_pick'), value: tankType, onChanged: (v) => setState(() => tankType = v),
          options: {for (final v in const ['rooftop', 'ground']) v: context.t('tank_$v')},
        ),
        PickList(
          label: context.t('tank_size_pick'), value: size, onChanged: (v) => setState(() => size = v),
          options: {for (final v in const ['small', 'medium', 'large']) v: _sizeName(v)},
        ),
        TextInput(
          label: context.t('mobile'), controller: phone, required: true, max: 30, keyboard: TextInputType.phone, leftToRight: true,
          placeholder: '05x xxx xxxx', autofill: const [AutofillHints.telephoneNumber],
          check: (text) => saudiMobile(text) == null ? context.t('e_invalid_phone') : null,
        ),
      ];

  String _sizeName(String band) {
    final limits = _limits[tankType];
    if (limits == null) return context.t(band);
    final (small, medium) = limits;
    final range = band == 'large'
        ? '${context.t('over')} ${formatNumber(medium)}'
        : '${context.t('up_to')} ${formatNumber(band == 'small' ? small : medium)}';
    return '${context.t(band)} ($range ${context.t('litres')})';
  }

  List<Widget> _personal() => [
        TextInput(label: context.t('first_name'), controller: firstName, required: true, max: 49, autofill: const [AutofillHints.givenName]),
        TextInput(label: context.t('last_name'), controller: lastName, required: true, max: 50, autofill: const [AutofillHints.familyName]),
        TextInput(
          label: context.t('email'), controller: email, optional: true, max: 254, keyboard: TextInputType.emailAddress, leftToRight: true,
          autofill: const [AutofillHints.email],
          check: (text) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text) ? null : context.t('bad_email'),
        ),
        PickList(
          label: context.t('city'), value: city, onChanged: (v) => setState(() => city = v),
          options: {for (final v in const ['dammam', 'khobar', 'dhahran', 'other']) v: context.t(v == 'other' ? 'city_other' : v)},
        ),
        TextInput(label: context.t('district'), controller: district, required: true, max: 120),
        TextInput(
          label: context.t('address'), hint: context.t('address_hint'), controller: address, required: true,
          autofill: const [AutofillHints.fullStreetAddress],
        ),
      ];

  List<Widget> _problem() => [
        PickList(
          label: context.t('tank_material'), value: material, optional: true, onChanged: (v) => setState(() => material = v),
          options: {for (final v in const ['plastic', 'fiberglass', 'concrete', 'steel', 'other', 'unknown']) v: context.t(v)},
        ),
        PickList(
          label: context.t('requester'), value: requester, optional: true, onChanged: (v) => setState(() => requester = v),
          options: {for (final v in const ['owner', 'tenant', 'manager']) v: context.t('requester_$v')},
        ),
        PickList(
          label: context.t('what_problem'), value: problem, onChanged: (v) => setState(() => problem = v),
          options: {for (final v in const ['leak', 'dirty', 'smell', 'cover', 'other']) v: context.t('problem_$v')},
        ),
        TextInput(label: context.t('describe'), hint: context.t('describe_hint'), controller: note, required: true, max: 500, lines: 4),
        Panel(children: [Text(context.t('stay_out'), style: strong)]),
      ];

  List<Widget> _photoStep() => [
        Text(context.t('photos_hint')),
        if (photos.isNotEmpty)
          PhotoRow([
            for (final (i, p) in photos.indexed)
              (p, busy ? null : () => setState(() { photos = [...photos]..removeAt(i); photoProblem = null; })),
          ]),
        if (reading)
          Text(context.t('photo_reading'), style: soft)
        else if (photos.length < maxPhotos)
          Column(spacing: 10, children: [
            for (final (key, icon, camera) in const [('photo_take', Icons.photo_camera_outlined, true), ('photo_pick', Icons.photo_library_outlined, false)])
              OutlinedButton.icon(onPressed: busy ? null : () => _addPhotos(camera: camera), icon: Icon(icon), label: Text(context.t(key))),
          ]),
        if (photoProblem != null) ProblemText(context.t(photoProblem!)),
        Text(context.t('details_use'), style: small),
      ];
}

/// The four steps. Steps already reached can be opened again.
class _StepBar extends StatelessWidget {
  const _StepBar({required this.step, required this.reached, required this.onTap});
  final int step;
  final int reached;
  final void Function(int step)? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true, explicitChildNodes: true, label: context.t('steps'),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (i, key) in _steps.indexed) Expanded(child: _one(context, i + 1, key)),
        ]),
      );

  Widget _one(BuildContext context, int n, String key) {
    final done = n < step, now = n == step;
    // Very large text doesn't fit four across. The current step's name is also the heading below.
    final names = MediaQuery.textScalerOf(context).scale(1) < 1.4;
    return Semantics(
      button: true, selected: now, label: names ? null : context.t(key), enabled: n <= reached && !now, value: done ? context.t('step_done') : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: n <= reached && !now && onTap != null ? () => onTap!(n) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          child: Column(spacing: 4, children: [
            Container(
              width: 34, height: 34, alignment: Alignment.center,
              decoration: BoxDecoration(
                color: now ? water : done ? wash : Colors.white, shape: BoxShape.circle, border: Border.all(color: now || done ? water : line, width: 2),
              ),
              child: done
                  ? const Icon(Icons.check, size: 20, color: water)
                  : ExcludeSemantics(
                      child: Text('$n', textScaler: TextScaler.noScaling, style: strong.copyWith(height: 1, color: now ? Colors.white : quiet)),
                    ),
            ),
            if (names) Text(
              context.t(key), textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, height: 1.3, color: now ? ink : quiet, fontWeight: now ? FontWeight.w600 : FontWeight.w400),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Up to three photos side by side, each with an optional way to remove it.
class PhotoRow extends StatelessWidget {
  const PhotoRow(this.photos, {super.key});
  final List<(Uint8List, VoidCallback?)> photos;

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
        for (var i = 0; i < maxPhotos; i++)
          Expanded(child: i < photos.length ? _one(context, i, photos[i].$1, photos[i].$2) : const SizedBox.shrink()),
      ]);

  Widget _one(BuildContext context, int i, Uint8List photo, VoidCallback? remove) {
    final label = '${context.t('photo')} ${i + 1}';
    return Column(children: [
      Semantics(
        button: true, image: true, label: label,
        child: GestureDetector(
          onTap: () => open<void>(context, _PhotoPage(label, photo)),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: AspectRatio(
              aspectRatio: 1,
              child: Image.memory(photo, fit: BoxFit.cover, gaplessPlayback: true, excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => const ColoredBox(color: wash, child: Icon(Icons.broken_image_outlined, color: quiet))),
            ),
          ),
        ),
      ),
      if (remove != null)
        TextButton(onPressed: remove, child: Text(context.t('remove'), semanticsLabel: '${context.t('remove')} $label')),
    ]);
  }
}

class _PhotoPage extends StatelessWidget {
  const _PhotoPage(this.label, this.photo);
  final String label;
  final Uint8List photo;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(label, style: Theme.of(context).textTheme.titleMedium)),
        body: InteractiveViewer(maxScale: 5, child: Center(child: Image.memory(photo, semanticLabel: label))),
      );
}

/// Photos already sent with a report.
class SentPhotos extends StatelessWidget {
  const SentPhotos(this.r, {super.key});
  final ServiceRequest r;

  @override
  Widget build(BuildContext context) {
    final api = context.api;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
      Heading(context.t('photos')),
      Load(
        page: false, load: () => Future.wait([for (final p in r.photos) api.photo(r.id, p)]),
        builder: (context, photos, _) => PhotoRow([for (final p in photos) (p, null)]),
      ),
    ]);
  }
}
