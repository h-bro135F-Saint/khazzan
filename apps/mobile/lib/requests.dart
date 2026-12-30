import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'app_state.dart';
import 'models.dart';
import 'properties.dart';
import 'tanks.dart';
import 'ui.dart';

/// The two things a customer comes to do.
class RequestActions extends StatelessWidget {
  const RequestActions({super.key, this.tankId});
  final String? tankId;

  @override
  Widget build(BuildContext context) => Column(spacing: 10, children: [
        FilledButton(onPressed: () => open<void>(context, RequestForm(cleaning: true, tankId: tankId)), child: Text(context.t('ask_cleaning'))),
        OutlinedButton(onPressed: () => open<void>(context, RequestForm(cleaning: false, tankId: tankId)), child: Text(context.t('report_problem'))),
      ]);
}

class RequestRow extends StatelessWidget {
  const RequestRow(this.r, {super.key});
  final ServiceRequest r;

  @override
  Widget build(BuildContext context) {
    final confirmed = r.status == 'confirmed';
    return LinkRow(
      title: context.t(r.title), onTap: () => open<void>(context, RequestPage(r.id)),
      lines: [Text(context.join(r.tankNames)), if (r.preferredOn != null) Text(context.day(r.preferredOn!), style: soft)],
      trailing: Container(
        padding: EdgeInsets.symmetric(horizontal: r.isOpen ? 10 : 0, vertical: 3),
        decoration: BoxDecoration(color: confirmed ? water : r.isOpen ? wash : null, borderRadius: BorderRadius.circular(99)),
        child: Text(
          context.t('status_${r.status}'),
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: confirmed ? Colors.white : r.isOpen ? ink : quiet),
        ),
      ),
    );
  }
}

class RequestsPage extends StatelessWidget {
  const RequestsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final api = context.api;
    return Load(
      load: api.requests,
      builder: (context, items, reload) => PageShell(title: context.t('requests'), onRefresh: reload, children: [
        if (items.isEmpty) Text(context.t('no_requests')),
        Column(children: [for (final r in items) RequestRow(r)]),
      ]),
    );
  }
}

class RequestPage extends StatelessWidget {
  const RequestPage(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) {
    final api = context.api;
    return Load(
      load: () => api.request(id),
      builder: (context, r, reload) => PageShell(title: context.t(r.title), onRefresh: reload, children: [
        Panel(children: [Heading(context.t('status_${r.status}')), Text(context.t('status_${r.status}_hint'))]),
        Facts([
          (context.t('request_number'), ltr(r.number)),
          (context.t('property'), r.propertyName),
          (context.t('tanks'), r.tankNames.join('\n')),
          if (r.preferredOn != null) (context.t('preferred_time'), '${context.day(r.preferredOn!)}\n${context.t(r.timeOfDay!)}'),
          if (r.isCleaning) (context.t('disinfection'), context.t(r.disinfection ? 'yes' : 'no')),
        ]),
        if (r.note != null) ...[Heading(context.t('note')), Text(r.note!)],
        if (r.isOpen)
          ConfirmButton(
            label: context.t('cancel_request'), ask: context.t('cancel_request_ask'), confirm: context.t('cancel_request'),
            onConfirm: () => api.cancelRequest(r.id),
          ),
      ]),
    );
  }
}

class RequestForm extends StatelessWidget {
  const RequestForm({super.key, required this.cleaning, this.tankId});
  final bool cleaning;
  final String? tankId;

  @override
  Widget build(BuildContext context) {
    final api = context.api;
    return Load(
      load: () => both(api.properties(), api.tanks()),
      builder: (context, data, _) {
        final (properties, tanks) = data;
        final places = [for (final p in properties) if (tanks.any((k) => k.propertyId == p.id)) p];
        if (places.isNotEmpty) return _RequestFields(cleaning, places, tanks, tankId);
        final none = properties.isEmpty;
        return PageShell(title: context.t(cleaning ? 'ask_cleaning' : 'report_problem'), children: [
          Text(context.t('need_tank_first')),
          FilledButton(
            onPressed: () => openInstead(context, none ? const PropertyForm() : TankForm(propertyId: properties.first.id)),
            child: Text(context.t(none ? 'add_property' : 'add_tank')),
          ),
        ]);
      },
    );
  }
}

class _RequestFields extends StatefulWidget {
  const _RequestFields(this.cleaning, this.places, this.tanks, this.first);
  final bool cleaning;
  final List<Property> places;
  final List<Tank> tanks;
  final String? first;
  @override
  State<_RequestFields> createState() => _RequestFieldsState();
}

class _RequestFieldsState extends State<_RequestFields> with Saving {
  final _form = GlobalKey<FormState>();
  final note = TextEditingController();
  String? place;
  Set<String> chosen = {};
  String? day;
  String? time;
  bool disinfection = false;
  String? problem;

  bool get cleaning => widget.cleaning;
  List<Tank> _tanksAt(String? id) => [for (final k in widget.tanks) if (k.propertyId == id) k];

  @override
  void initState() {
    super.initState();
    final start = widget.tanks.where((k) => k.id == widget.first).firstOrNull;
    if (start != null) {
      place = start.propertyId;
      chosen = {start.id};
    } else if (widget.places.length == 1) {
      _choosePlace(widget.places.single.id);
    }
  }

  void _choosePlace(String id) {
    place = id;
    final here = _tanksAt(id);
    chosen = here.length == 1 ? {here.single.id} : {}; // The only tank there needs no question.
  }

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  void _send() {
    if (!_form.currentState!.validate()) return;
    run(() async {
      final text = note.text.trim();
      final r = await context.api.sendRequest({
        'kind': cleaning ? 'cleaning' : 'problem', 'property_id': place, 'tank_ids': [...chosen], 'note': text.isEmpty ? null : text,
        if (cleaning) ...{'preferred_on': day, 'time_of_day': time, 'disinfection': disinfection} else 'problem': problem,
      });
      if (mounted) openInstead(context, RequestPage(r.id));
    });
  }

  @override
  Widget build(BuildContext context) {
    final today = todayInRiyadh();
    DateTime later(int days) => DateTime(today.year, today.month, today.day + days);
    return Form(
      key: _form,
      child: PageShell(title: context.t(cleaning ? 'ask_cleaning' : 'report_problem'), children: [
        if (widget.places.length > 1)
          Choices<String>(
            label: context.t('which_property'), chosen: {?place}, onTap: (v) => setState(() => _choosePlace(v)),
            options: [for (final p in widget.places) (value: p.id, label: p.name, note: p.district)],
          ),
        if (place != null)
          Choices<String>(
            label: context.t(cleaning ? 'which_tanks' : 'which_tank'), chosen: chosen, many: cleaning, columns: cleaning ? 1 : 2,
            missing: context.t('choose_tank'),
            onTap: (v) => setState(() => chosen = !cleaning ? {v} : chosen.contains(v) ? chosen.difference({v}) : {...chosen, v}),
            options: [for (final k in _tanksAt(place)) (value: k.id, label: k.name, note: context.t(k.type))],
          ),
        if (cleaning) ...[
          DayField(label: context.t('preferred_day'), value: day, first: later(1), last: later(90), onChanged: (d) => setState(() => day = d)),
          Choices<String>(
            label: context.t('preferred_time'), chosen: {?time}, columns: 3, onTap: (v) => setState(() => time = v),
            options: [for (final v in const ['morning', 'afternoon', 'evening']) (value: v, label: context.t(v), note: null)],
          ),
          CheckRow(label: context.t('with_disinfection'), value: disinfection, onChanged: (v) => setState(() => disinfection = v)),
        ] else ...[
          Choices<String>(
            label: context.t('what_problem'), chosen: {?problem}, onTap: (v) => setState(() => problem = v),
            options: [for (final v in const ['leak', 'dirty', 'smell', 'cover', 'other']) (value: v, label: context.t('problem_$v'), note: null)],
          ),
          Panel(children: [Text(context.t('stay_out'), style: strong)]),
        ],
        TextInput(
          label: context.t(cleaning ? 'note' : 'describe'), hint: context.t(cleaning ? 'note_hint' : 'describe_hint'),
          controller: note, optional: problem != 'other', max: 500, lines: 3,
        ),
        if (saveError != null) Problem(saveError),
        FilledButton(onPressed: busy ? null : _send, child: Text(context.t(cleaning ? 'send_request' : 'send_report'))),
        Text(context.t(cleaning ? 'request_not_booking' : 'report_next'), style: small),
      ]),
    );
  }
}
