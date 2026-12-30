import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'models.dart';
import 'requests.dart';
import 'ui.dart';

class TankCard extends StatelessWidget {
  const TankCard(this.k, {super.key});
  final Tank k;

  @override
  Widget build(BuildContext context) => Material(
        color: k.type == 'rooftop' ? wash : sand,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => open<void>(context, TankPage(k.id)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(spacing: 16, children: [
              TankPicture(k.type),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Heading(k.name),
                  Text(context.join([context.t(k.type), context.t(k.band)])),
                  Text('${context.t('next_cleaning')}: ${dueText(context, k)}', style: TextStyle(color: isDue(k) ? alert : null)),
                ]),
              ),
            ]),
          ),
        ),
      );
}

bool isDue(Tank k) => k.reminderOn != null && k.reminderOn!.compareTo(isoDay(todayInRiyadh())) <= 0;

String dueText(BuildContext context, Tank k) => k.reminderOn == null
    ? context.t('no_reminder')
    : '${context.day(k.reminderOn!)}${isDue(k) ? ' (${context.t('overdue')})' : ''}';

class TankPage extends StatelessWidget {
  const TankPage(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) {
    final api = context.api;
    return Load(
      load: () => api.tank(id),
      builder: (context, k, reload) => PageShell(title: k.name, onRefresh: reload, children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: k.type == 'rooftop' ? sky : const Color(0xFFD9C7A6), borderRadius: BorderRadius.circular(18)),
          child: Row(spacing: 14, children: [
            TankPicture(k.type, width: 118),
            Expanded(
              child: Panel(color: Colors.white, children: [
                _fact(context.t('last_cleaned'), k.lastCleanedOn == null ? context.t('not_recorded') : context.day(k.lastCleanedOn!),
                    switch (k.lastCleanedSource) { null => null, 'customer' => context.t('by_customer'), _ => context.t('by_job') }),
                _fact(context.t('next_cleaning'), dueText(context, k),
                    k.reminderSource == null ? null : context.t('reminder_${k.reminderSource}'), due: isDue(k)),
              ]),
            ),
          ]),
        ),
        RequestActions(tankId: k.id),
        _Reminder(k),
        Facts([
          (context.t('tank_number'), ltr(k.number)),
          (context.t('tank_type'), context.t(k.type)),
          (context.t('size'), '${context.t(k.band)}${k.litres == null ? '' : ' (${formatNumber(k.litres!)} ${context.t('litres')})'}'),
          (context.t('material'), context.t(k.material == 'unknown' ? 'unknown_value' : k.material)),
          if (k.locationNote != null) (context.t('location_note'), k.locationNote!),
          if (k.installedYear != null) (context.t('installed_year'), '${k.installedYear}'),
        ]),
        OutlinedButton(onPressed: () => open<void>(context, TankForm(existing: k)), child: Text(context.t('edit_tank'))),
        ConfirmButton(
          label: context.t('remove_tank'), ask: context.t('remove_tank_ask'), confirm: context.t('remove'),
          onConfirm: () async {
            await api.removeTank(k.id);
            if (context.mounted) Navigator.pop(context);
          },
        ),
      ]),
    );
  }

  Widget _fact(String label, String value, String? source, {bool due = false}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: quiet, fontSize: 13)),
          Text(value, style: strong.copyWith(color: due ? alert : null, height: 1.4)),
          if (source != null) Text(source, style: const TextStyle(fontSize: 13, height: 1.4)),
        ],
      );
}

/// Changes the date of the next cleaning.
class _Reminder extends StatefulWidget {
  const _Reminder(this.k);
  final Tank k;
  @override
  State<_Reminder> createState() => _ReminderState();
}

class _ReminderState extends State<_Reminder> with Saving {
  bool editing = false;
  String? day;

  @override
  Widget build(BuildContext context) {
    if (!editing) {
      return OutlinedButton(
        onPressed: () => setState(() { day = widget.k.reminderOn; editing = true; }), child: Text(context.t('change_date')),
      );
    }
    final today = todayInRiyadh();
    return Panel(children: [
      DayField(
        label: context.t('next_cleaning'), value: day, optional: true, first: today, last: DateTime(today.year + 5, today.month, today.day),
        onChanged: (d) => setState(() => day = d),
      ),
      if (saveError != null) Problem(saveError),
      Row(spacing: 10, children: [
        Expanded(child: OutlinedButton(onPressed: () => setState(() { editing = false; saveError = null; }), child: Text(context.t('cancel')))),
        Expanded(
          child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            onPressed: busy ? null : () => run(() async {
              await context.api.setReminder(widget.k.id, day);
              if (mounted) setState(() => editing = false);
            }),
            child: Text(context.t('save')),
          ),
        ),
      ]),
    ]);
  }
}

class TankForm extends StatelessWidget {
  const TankForm({super.key, this.existing, this.propertyId});
  final Tank? existing;
  final String? propertyId;

  @override
  Widget build(BuildContext context) {
    final api = context.api;
    return Load(load: api.sizeBands, builder: (context, bands, _) => _TankFields(bands, existing, existing?.propertyId ?? propertyId!));
  }
}

class _TankFields extends StatefulWidget {
  const _TankFields(this.bands, this.k, this.propertyId);
  final List<SizeBand> bands;
  final Tank? k;
  final String propertyId;
  @override
  State<_TankFields> createState() => _TankFieldsState();
}

class _TankFieldsState extends State<_TankFields> with Saving {
  final _form = GlobalKey<FormState>();
  late final k = widget.k;
  late final name = TextEditingController(text: k?.name);
  late final litres = TextEditingController(text: k?.litres?.toString());
  late final note = TextEditingController(text: k?.locationNote);
  late final year = TextEditingController(text: k?.installedYear?.toString());
  late String? type = k?.type;
  late String? band = k?.band;
  late String material = k?.material ?? 'unknown';
  late String? cleaned = k?.lastCleanedOn;
  late final verified = k?.lastCleanedSource == 'verified_job';

  @override
  void dispose() {
    for (final c in [name, litres, note, year]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _bandFor(int? n) => n == null || type == null
      ? null
      : widget.bands.where((b) => b.type == type && b.holds(n)).map((b) => b.band).firstOrNull;

  String _range(SizeBand b) => b.max == null
      ? '${context.t('over')} ${formatNumber(b.min - 1)} ${context.t('litres')}'
      : '${context.t('up_to')} ${formatNumber(b.max!)} ${context.t('litres')}';

  String? Function(String) _between(int low, int high) => (text) {
        final n = readNumber(text);
        return n == null || n < low || n > high ? context.t('bad_number') : null;
      };

  void _save() {
    if (!_form.currentState!.validate()) return;
    run(() async {
      final saved = await context.api.saveTank(k?.id, {
        if (k == null) 'property_id': widget.propertyId,
        'name': name.text.trim(), 'type': type, 'size_band': band, 'litres': readNumber(litres.text), 'material': material,
        'location_note': note.text.trim().isEmpty ? null : note.text.trim(), 'installed_year': readNumber(year.text),
        if (!verified) 'last_cleaned_on': cleaned,
      });
      if (!mounted) return;
      k == null ? openInstead(context, TankPage(saved.id)) : Navigator.pop(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final today = todayInRiyadh();
    return Form(
      key: _form,
      child: PageShell(title: context.t(k == null ? 'add_tank' : 'edit_tank'), children: [
        TextInput(label: context.t('tank_name'), hint: context.t('tank_name_hint'), controller: name, max: 80),
        Choices<String>(
          label: context.t('tank_type'), chosen: {?type},
          onTap: (v) => setState(() { type = v; band = _bandFor(readNumber(litres.text)) ?? band; }),
          options: [for (final v in const ['rooftop', 'ground']) (value: v, label: context.t(v), note: null)],
        ),
        if (type != null)
          Choices<String>(
            label: context.t('size'), chosen: {?band}, columns: 3,
            onTap: (v) => setState(() { band = v; if (_bandFor(readNumber(litres.text)) != v) litres.clear(); }),
            options: [for (final b in widget.bands) if (b.type == type) (value: b.band, label: context.t(b.band), note: _range(b))],
          ),
        TextInput(
          label: context.t('litres_exact'), controller: litres, optional: true, max: 7, keyboard: TextInputType.number, check: _between(100, 1000000),
          onChanged: (v) => setState(() => band = _bandFor(readNumber(v)) ?? band),
        ),
        Choices<String>(
          label: context.t('material'), chosen: {material}, onTap: (v) => setState(() => material = v),
          options: [for (final v in const ['plastic', 'fiberglass', 'concrete', 'steel', 'other', 'unknown']) (value: v, label: context.t(v), note: null)],
        ),
        DayField(
          label: context.t('last_cleaned'), value: cleaned, optional: true, enabled: !verified, first: DateTime(1950), last: today,
          hint: context.t(verified ? 'e_last_cleaned_verified' : 'last_cleaned_hint'), onChanged: (d) => setState(() => cleaned = d),
        ),
        TextInput(label: context.t('location_note'), hint: context.t('location_note_hint'), controller: note, optional: true),
        TextInput(
          label: context.t('installed_year'), controller: year, optional: true, max: 4, keyboard: TextInputType.number, check: _between(1950, today.year),
        ),
        if (saveError != null) Problem(saveError),
        FilledButton(onPressed: busy ? null : _save, child: Text(context.t('save'))),
      ]),
    );
  }
}

/// Reads a whole number typed with Latin or Arabic digits.
int? readNumber(String text) => int.tryParse(
    text.trim().replaceAll(RegExp('[,٬]'), '').replaceAllMapped(RegExp('[٠-٩]'), (m) => '${'٠١٢٣٤٥٦٧٨٩'.indexOf(m[0]!)}'));
