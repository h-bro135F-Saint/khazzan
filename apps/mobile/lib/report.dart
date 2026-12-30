import 'dart:convert';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'models.dart';
import 'photos.dart';
import 'requests.dart';
import 'ui.dart';

const _steps = ['step_tank', 'step_you', 'step_problem', 'step_photos'];

/// Reporting a problem, one short step at a time, as on the website.
class ReportSteps extends StatefulWidget {
  const ReportSteps(this.places, this.tanks, this.first, {super.key, this.pick = pickPhotos});
  final List<Property> places;
  final List<Tank> tanks;
  final String? first;
  final Future<List<XFile>> Function({required bool camera, required int room}) pick;

  @override
  State<ReportSteps> createState() => _ReportStepsState();
}

class _ReportStepsState extends State<ReportSteps> with Saving {
  final _form = GlobalKey<FormState>();
  final name = TextEditingController();
  final phone = TextEditingController();
  final address = TextEditingController();
  final note = TextEditingController();
  String? place;
  String? tank;
  String? problem;
  List<Uint8List> photos = [];
  bool reading = false;
  String? photoProblem; // A key in words.dart.
  int step = 1;
  int reached = 1;

  List<Tank> get _here => [for (final k in widget.tanks) if (k.propertyId == place) k];

  @override
  void initState() {
    super.initState();
    final start = widget.tanks.where((k) => k.id == widget.first).firstOrNull;
    if (start != null) {
      place = start.propertyId;
      tank = start.id;
    } else if (widget.places.length == 1) {
      _choosePlace(widget.places.single.id);
    }
    final me = context.getInheritedWidgetOfExactType<AppScope>()!.notifier!.me;
    name.text = me?.name ?? '';
    phone.text = saudiMobile(me?.phone ?? '') ?? '';
  }

  void _choosePlace(String id) {
    place = id;
    tank = _here.length == 1 ? _here.single.id : null;
  }

  @override
  void dispose() {
    for (final c in [name, phone, address, note]) {
      c.dispose();
    }
    super.dispose();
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
        String? written(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
        final r = await context.api.sendRequest({
          'kind': 'problem', 'property_id': place, 'tank_ids': [tank], 'problem': problem, 'note': written(note),
          'contact_name': name.text.trim(), 'contact_phone': saudiMobile(phone.text), 'address': written(address),
          'photos': [for (final p in photos) base64Encode(p)],
        });
        if (mounted) openInstead(context, RequestPage(r.id));
      });

  Future<void> _addPhotos({required bool camera}) async {
    setState(() { reading = true; photoProblem = null; });
    try {
      final room = maxPhotos - photos.length;
      final picked = await widget.pick(camera: camera, room: room);
      if (mounted && picked.length > room) setState(() => photoProblem = 'photo_many'); // Older phones ignore the limit.
      for (final f in picked.take(room)) {
        final small = await shrink(await f.readAsBytes());
        if (!mounted) return;
        setState(() => photos = [...photos, small]);
      }
    } catch (_) {
      if (mounted) setState(() => photoProblem = 'photo_bad');
    } finally {
      if (mounted) setState(() => reading = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: step == 1 && !busy,
        onPopInvokedWithResult: (left, _) {
          if (!left && !busy) _go(step - 1);
        },
        child: Form(
          key: _form,
          child: PageShell(
            key: ValueKey(step), // Each step starts at the top.
            title: context.t('report_problem'),
            children: [
              _StepBar(step: step, reached: reached, onTap: busy ? null : _go),
              Heading(context.t(step == 4 ? 'photos_ask' : _steps[step - 1])),
              ...switch (step) { 1 => _tankStep(), 2 => _contactStep(), 3 => _problemStep(), _ => _photoStep() },
              if (saveError != null) Problem(saveError),
              FilledButton(onPressed: busy || reading ? null : _next, child: Text(context.t(step == 4 ? 'send_report' : 'continue'))),
              if (step > 1) OutlinedButton(onPressed: busy ? null : () => _go(step - 1), child: Text(context.t('back'))),
              if (step == 4) Text(context.t('report_next'), style: small),
            ],
          ),
        ),
      );

  List<Widget> _tankStep() => [
        if (widget.places.length > 1)
          Choices<String>(
            label: context.t('which_property'), chosen: {?place}, onTap: (v) => setState(() => _choosePlace(v)),
            options: [for (final p in widget.places) (value: p.id, label: p.name, note: p.district)],
          ),
        if (place != null)
          Choices<String>(
            label: context.t('which_tank'), chosen: {?tank}, onTap: (v) => setState(() => tank = v),
            options: [for (final k in _here) (value: k.id, label: k.name, note: context.t(k.type))],
          ),
      ];

  List<Widget> _contactStep() {
    final p = widget.places.firstWhere((p) => p.id == place);
    return [
      TextInput(label: context.t('contact_name'), hint: context.t('contact_hint'), controller: name, max: 100, autofill: const [AutofillHints.name]),
      TextInput(
        label: context.t('contact_phone'), controller: phone, max: 30, keyboard: TextInputType.phone, leftToRight: true,
        autofill: const [AutofillHints.telephoneNumber],
        check: (text) => saudiMobile(text) == null ? context.t('e_invalid_phone') : null,
      ),
      Facts([(context.t('on_map'), context.join([p.name, p.district, ?p.zone?.name(context.app.ar)]))], columns: 1),
      TextInput(label: context.t('address'), hint: context.t('address_hint'), controller: address, optional: true),
      Text(context.t('details_use'), style: small),
    ];
  }

  List<Widget> _problemStep() => [
        Choices<String>(
          label: context.t('what_problem'), chosen: {?problem}, onTap: (v) => setState(() => problem = v),
          options: [for (final v in const ['leak', 'dirty', 'smell', 'cover', 'other']) (value: v, label: context.t('problem_$v'), note: null)],
        ),
        Panel(children: [Text(context.t('stay_out'), style: strong)]),
        TextInput(
          label: context.t('describe'), hint: context.t('describe_hint'), controller: note, optional: problem != 'other', max: 500, lines: 4,
        ),
      ];

  List<Widget> _photoStep() => [
        Text(context.t('photos_hint')),
        if (photos.isNotEmpty)
          PhotoRow([
            for (final (i, p) in photos.indexed)
              (p, () => setState(() { photos = [...photos]..removeAt(i); photoProblem = null; })),
          ]),
        if (reading)
          Text(context.t('photo_reading'), style: soft)
        else if (photos.length < maxPhotos)
          Column(spacing: 10, children: [
            for (final (key, icon, camera) in const [('photo_take', Icons.photo_camera_outlined, true), ('photo_pick', Icons.photo_library_outlined, false)])
              OutlinedButton.icon(onPressed: busy ? null : () => _addPhotos(camera: camera), icon: Icon(icon), label: Text(context.t(key))),
          ]),
        if (photoProblem != null) ProblemText(context.t(photoProblem!)),
        Panel(children: [
          Heading(context.t('check_report')),
          _check(1, 'which_tank', [widget.tanks.firstWhere((k) => k.id == tank).name]),
          _check(2, 'contact', [name.text.trim(), ltr(phone.text.trim()), if (address.text.trim().isNotEmpty) address.text.trim()]),
          _check(3, 'what_problem', [context.t('problem_$problem'), if (note.text.trim().isNotEmpty) note.text.trim()]),
        ]),
      ];

  Widget _check(int to, String label, List<String> lines) => Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.t(label), style: const TextStyle(color: quiet, fontSize: 13)),
            for (final (i, l) in lines.indexed) Text(l, style: i == 0 ? strong : null),
          ]),
        ),
        Semantics(
          label: context.t(label),
          child: TextButton(onPressed: busy ? null : () => _go(to), child: Text(context.t('edit'))),
        ),
      ]);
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
    return Semantics(
      button: true, selected: now, enabled: n <= reached && !now, value: done ? context.t('step_done') : null,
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
            Text(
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
      Heading(context.t('step_photos')),
      Load(
        page: false, load: () => Future.wait([for (final p in r.photos) api.photo(r.id, p)]),
        builder: (context, photos, _) => PhotoRow([for (final p in photos) (p, null)]),
      ),
    ]);
  }
}
