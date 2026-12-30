import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'app_state.dart';
import 'map_page.dart';
import 'models.dart';
import 'tanks.dart';
import 'ui.dart';

class PropertyPage extends StatelessWidget {
  const PropertyPage(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) {
    final api = context.api;
    return Load(
      load: () => both(api.property(id), api.tanks(id)),
      builder: (context, data, reload) {
        final (p, tanks) = data;
        return PageShell(title: p.name, onRefresh: reload, children: [
          Text([
            context.join([context.t(p.type), p.district]),
            if (p.zone != null) '${context.t('in_area')} ${p.zone!.name(context.app.ar)}',
          ].join('\n')),
          if (p.accessNotes != null) Text(p.accessNotes!, style: soft),
          Heading(context.t('tanks')),
          if (tanks.isEmpty) Text(context.t('no_tanks')),
          for (final k in tanks) TankCard(k),
          FilledButton(onPressed: () => open<void>(context, TankForm(propertyId: p.id)), child: Text(context.t('add_tank'))),
          OutlinedButton(onPressed: () => open<void>(context, PropertyForm(existing: p)), child: Text(context.t('edit_property'))),
          ConfirmButton(
            label: context.t('remove_property'), ask: context.t('remove_property_ask'), confirm: context.t('remove'),
            onConfirm: () async {
              await api.removeProperty(p.id);
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ]);
      },
    );
  }
}

class PropertyForm extends StatefulWidget {
  const PropertyForm({super.key, this.existing});
  final Property? existing;
  @override
  State<PropertyForm> createState() => _PropertyFormState();
}

class _PropertyFormState extends State<PropertyForm> with Saving {
  final _form = GlobalKey<FormState>();
  late final p = widget.existing;
  late final name = TextEditingController(text: p?.name);
  late final district = TextEditingController(text: p?.district);
  late final notes = TextEditingController(text: p?.accessNotes);
  late String? type = p?.type;
  late LatLng? at = p == null ? null : LatLng(p!.latitude, p!.longitude);

  bool locating = false;
  bool checking = false;
  bool joined = false;
  String? placeProblem; // A key in words.dart.
  Object? areaError;
  Zone? zone;
  bool? covered;

  @override
  void initState() {
    super.initState();
    if (at != null) WidgetsBinding.instance.addPostFrameCallback((_) => _checkArea());
  }

  @override
  void dispose() {
    name.dispose();
    district.dispose();
    notes.dispose();
    super.dispose();
  }

  Future<void> _checkArea() async {
    final place = at!;
    setState(() { checking = true; joined = false; covered = null; zone = null; areaError = null; placeProblem = null; });
    try {
      final z = await context.api.zoneAt(place.latitude, place.longitude);
      if (mounted && at == place) setState(() { zone = z; covered = z != null; });
    } catch (e) {
      if (mounted && at == place) setState(() => areaError = e);
    } finally {
      if (mounted && at == place) setState(() => checking = false);
    }
  }

  Future<void> _locate() async {
    setState(() { locating = true; placeProblem = null; });
    try {
      var allowed = await Geolocator.checkPermission();
      if (allowed == LocationPermission.denied) allowed = await Geolocator.requestPermission();
      if (allowed == LocationPermission.denied || allowed == LocationPermission.deniedForever) throw const PermissionDeniedException(null);
      final here = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)),
      );
      if (!mounted) return;
      at = LatLng(double.parse(here.latitude.toStringAsFixed(6)), double.parse(here.longitude.toStringAsFixed(6)));
      _checkArea().ignore();
    } catch (_) {
      if (mounted) setState(() => placeProblem = 'location_denied');
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  Future<void> _openMap() async {
    final picked = await open<LatLng>(context, MapPage(start: at));
    if (picked == null || !mounted) return;
    at = picked;
    await _checkArea();
  }

  void _join() => run(() async {
        await context.api.joinWaitingList(at!.latitude, at!.longitude);
        if (mounted) setState(() => joined = true);
      });

  void _save() {
    final complete = _form.currentState!.validate();
    if (at == null) setState(() => placeProblem = 'location_need');
    if (!complete || at == null) return;
    run(() async {
      final saved = await context.api.saveProperty(p?.id, {
        'name': name.text.trim(), 'type': type, 'district': district.text.trim(),
        'latitude': at!.latitude, 'longitude': at!.longitude,
        'access_notes': notes.text.trim().isEmpty ? null : notes.text.trim(),
      });
      if (!mounted) return;
      p == null ? openInstead(context, PropertyPage(saved.id)) : Navigator.pop(context);
    });
  }

  @override
  Widget build(BuildContext context) => Form(
        key: _form,
        child: PageShell(title: context.t(p == null ? 'add_property' : 'edit_property'), children: [
          TextInput(label: context.t('property_name'), hint: context.t('property_name_hint'), controller: name, max: 80),
          Choices<String>(
            label: context.t('property_type'), chosen: {?type}, onTap: (v) => setState(() => type = v),
            options: [for (final v in const ['villa', 'apartment', 'building', 'other']) (value: v, label: context.t(v), note: null)],
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
            Text(context.t('location'), style: strong),
            if (at != null) MapPreview(at!, onTap: _openMap),
            OutlinedButton(onPressed: _openMap, child: Text(context.t('map_open'))),
            OutlinedButton(onPressed: locating ? null : _locate, child: Text(context.t(locating ? 'loading' : 'use_location'))),
            if (placeProblem != null) ProblemText(context.t(placeProblem!)),
            if (checking) Text(context.t('checking'), style: soft),
            if (areaError != null) Problem(areaError, retry: _checkArea),
            if (zone != null)
              Text('${context.t('in_area')} ${zone!.name(context.app.ar)}', style: strong.copyWith(color: water)),
            if (covered == false)
              Panel(children: [
                Heading(context.t(joined ? 'joined' : 'not_yet')),
                Text(context.t(joined ? 'joined_hint' : 'not_yet_hint')),
                if (!joined) FilledButton(onPressed: busy ? null : _join, child: Text(context.t('join_list'))),
              ]),
          ]),
          TextInput(label: context.t('district'), controller: district, max: 120),
          TextInput(label: context.t('access_notes'), hint: context.t('access_hint'), controller: notes, optional: true, max: 500, lines: 3),
          if (saveError != null) Problem(saveError),
          FilledButton(onPressed: busy || covered == false ? null : _save, child: Text(context.t('save'))),
        ]),
      );
}
