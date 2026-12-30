import 'package:material_ui/material_ui.dart';

import 'app_state.dart';

const ink = Color(0xFF0B3240);
const water = Color(0xFF0B6E9B);
const sky = Color(0xFF5EB3D3);
const pale = Color(0xFFEEF7FA);
const wash = Color(0xFFDCEFF7);
const line = Color(0xFFC3D8E1);
const edge = Color(0xFF7F9AA6);
const quiet = Color(0xFF46636F);
const alert = Color(0xFFA33F08);
const alertWash = Color(0xFFFDE7DA);
const sand = Color(0xFFF1E8D6);

const strong = TextStyle(fontWeight: FontWeight.w600);
const soft = TextStyle(color: quiet);
const small = TextStyle(color: quiet, fontSize: 14);

ThemeData khazzanTheme() {
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  const button = TextStyle(fontFamily: 'Readex Pro', fontSize: 17, fontWeight: FontWeight.w600);
  OutlineInputBorder box(Color c) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c, width: 2));
  return ThemeData(
    fontFamily: 'Readex Pro',
    colorScheme: ColorScheme.fromSeed(
      seedColor: water, primary: water, onPrimary: Colors.white, error: alert, surface: Colors.white, onSurface: ink,
      onSurfaceVariant: quiet, primaryContainer: wash, outline: edge,
    ),
    scaffoldBackgroundColor: Colors.white,
    textTheme: const TextTheme(
      headlineSmall: TextStyle(fontSize: 26, height: 1.3, fontWeight: FontWeight.w700),
      titleMedium: TextStyle(fontSize: 18, height: 1.4, fontWeight: FontWeight.w600),
      bodyLarge: TextStyle(fontSize: 16, height: 1.55),
      bodyMedium: TextStyle(fontSize: 16, height: 1.55),
    ).apply(bodyColor: ink, displayColor: ink),
    appBarTheme: const AppBarTheme(backgroundColor: Colors.white, foregroundColor: ink, scrolledUnderElevation: 0),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), shape: shape, textStyle: button),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(50), shape: shape, foregroundColor: ink,
        side: const BorderSide(color: ink, width: 2), textStyle: button.copyWith(fontSize: 16),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48), textStyle: button.copyWith(fontSize: 16)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      enabledBorder: box(edge), focusedBorder: box(water), errorBorder: box(alert), focusedErrorBorder: box(alert),
      disabledBorder: box(line), errorMaxLines: 3, hintStyle: const TextStyle(color: edge),
    ),
  );
}

/// One scrolling screen. The title sits in the page, as on the website.
class PageShell extends StatelessWidget {
  const PageShell({super.key, required this.title, required this.children, this.actions, this.onRefresh});
  final String title;
  final List<Widget> children;
  final List<Widget>? actions;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final list = SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 48),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 18,
            children: [Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.headlineSmall)), ...children],
          ),
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(actions: actions),
      body: SafeArea(top: false, child: onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, child: list)),
    );
  }
}

/// Loads something, shows it, and loads it again after any saved change.
class Load<T> extends StatefulWidget {
  const Load({super.key, required this.load, required this.builder, this.page = true});
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, Future<void> Function() reload) builder;

  /// Whether it fills the screen, so waiting and errors need their own way back.
  final bool page;

  @override
  State<Load<T>> createState() => _LoadState<T>();
}

class _LoadState<T> extends State<Load<T>> {
  T? data;
  Object? error;
  int _turn = 0;
  ValueNotifier<int>? _changes;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_changes != null) return;
    _changes = context.api.changes..addListener(reload);
    reload();
  }

  @override
  void dispose() {
    _changes?.removeListener(reload);
    super.dispose();
  }

  Future<void> reload() async {
    final turn = ++_turn;
    if (error != null) setState(() => error = null);
    try {
      final fresh = await widget.load();
      if (mounted && turn == _turn) setState(() => data = fresh);
    } catch (e) {
      if (mounted && turn == _turn) setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    if (d != null) return widget.builder(context, d, reload); // An old copy is better than an error page.
    final waiting = error == null
        ? Center(child: Padding(padding: const EdgeInsets.all(24), child: CircularProgressIndicator(semanticsLabel: context.t('loading'))))
        : Problem(error, retry: reload);
    return widget.page
        ? Scaffold(appBar: AppBar(), body: Padding(padding: const EdgeInsets.all(20), child: waiting))
        : waiting;
  }
}

/// Runs one save at a time and keeps its error.
mixin Saving<W extends StatefulWidget> on State<W> {
  bool busy = false;
  Object? saveError;

  Future<void> run(Future<void> Function() work) async {
    if (busy) return;
    setState(() { busy = true; saveError = null; });
    try {
      await work();
    } catch (e) {
      if (mounted) setState(() => saveError = e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

class Problem extends StatelessWidget {
  const Problem(this.error, {super.key, this.retry});
  final Object? error;
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) {
    if (error == null) return const SizedBox.shrink();
    return ProblemText(context.errorText(error!), retry: retry);
  }
}

class ProblemText extends StatelessWidget {
  const ProblemText(this.text, {super.key, this.retry});
  final String text;
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Panel(color: alertWash, children: [
          Text(text, style: const TextStyle(color: alert, fontWeight: FontWeight.w500)),
          if (retry != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(onPressed: retry, style: TextButton.styleFrom(foregroundColor: alert), child: Text(context.t('retry'))),
            ),
        ]),
      );
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.children, this.color = wash});
  final List<Widget> children;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: children),
      );
}

class Heading extends StatelessWidget {
  const Heading(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) =>
      Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleMedium));
}

/// A label above its field, with an optional hint below.
class Labelled extends StatelessWidget {
  const Labelled({super.key, required this.label, required this.child, this.hint, this.optional = false, this.required = false});
  final String label;
  final String? hint;
  final bool optional;

  /// Shows a star after the label.
  final bool required;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          // The field itself carries the label for screen readers.
          ExcludeSemantics(
            child: Text.rich(TextSpan(text: label, style: strong, children: [
              if (optional) TextSpan(text: ' (${context.t('optional')})', style: soft.copyWith(fontWeight: FontWeight.w400)),
              if (required) const TextSpan(text: ' *', style: TextStyle(color: alert)),
            ])),
          ),
          child,
          if (hint != null) Text(hint!, style: small),
        ],
      );
}

class TextInput extends StatelessWidget {
  const TextInput({
    super.key, required this.label, required this.controller, this.hint, this.optional = false, this.max = 200,
    this.lines = 1, this.keyboard, this.check, this.onChanged, this.autofill, this.leftToRight = false, this.required = false,
    this.placeholder,
  });

  /// For numbers, which read left to right in Arabic too.
  final bool leftToRight;
  final bool required;
  final String? placeholder;
  final String label;
  final TextEditingController controller;
  final String? hint;
  final bool optional;
  final int max;
  final int lines;
  final TextInputType? keyboard;
  final String? Function(String text)? check;
  final ValueChanged<String>? onChanged;
  final Iterable<String>? autofill;

  @override
  Widget build(BuildContext context) => Labelled(
        label: label, hint: hint, optional: optional, required: required,
        child: Semantics(
          label: label,
          child: TextFormField(
            controller: controller, maxLength: max, minLines: lines, maxLines: lines == 1 ? 1 : 6,
            keyboardType: keyboard, onChanged: onChanged, autofillHints: autofill,
            textDirection: leftToRight ? TextDirection.ltr : null,
            decoration: InputDecoration(counterText: '', hintText: placeholder, hintTextDirection: leftToRight ? TextDirection.ltr : null),
            validator: (v) {
              final text = (v ?? '').trim();
              if (text.isEmpty) return optional ? null : context.t('fill');
              return check?.call(text);
            },
          ),
        ),
      );
}

/// Pick one from a drop-down list.
class PickList extends StatelessWidget {
  const PickList({super.key, required this.label, required this.value, required this.options, required this.onChanged, this.optional = false});
  final String label;
  final String? value;

  /// Each value with its name.
  final Map<String, String> options;
  final ValueChanged<String?> onChanged;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    final none = Text(context.t('choose'), style: soft);
    return Labelled(
      label: label, optional: optional, required: !optional,
      child: Semantics(
        label: label,
        child: DropdownButtonFormField<String?>(
          initialValue: value, isExpanded: true, isDense: false, itemHeight: null, borderRadius: BorderRadius.circular(12), hint: none, onChanged: onChanged,
          style: Theme.of(context).textTheme.bodyLarge,
          decoration: const InputDecoration(contentPadding: EdgeInsets.symmetric(horizontal: 14)), // The items bring their own height.
          items: [
            if (optional) DropdownMenuItem(value: null, child: none),
            for (final MapEntry(:key, :value) in options.entries)
              DropdownMenuItem(value: key, child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(value))),
          ],
        ),
      ),
    );
  }
}

typedef Choice<T> = ({T value, String label, String? note});

/// Pick one (or, with [many], several) from tiles.
class Choices<T> extends StatelessWidget {
  const Choices({super.key, required this.label, required this.options, required this.chosen, required this.onTap,
    this.many = false, this.columns = 2, this.missing});
  final String label;
  final List<Choice<T>> options;
  final Set<T> chosen;
  final ValueChanged<T> onTap;
  final bool many;
  final int columns;

  /// Shown when nothing is chosen yet.
  final String? missing;

  @override
  Widget build(BuildContext context) => FormField<void>(
        validator: (_) => chosen.isEmpty ? missing ?? context.t('choose_first') : null,
        builder: (field) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Text(label, style: strong),
            for (var i = 0; i < options.length; i += columns)
              IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
                  for (var j = i; j < i + columns; j++)
                    Expanded(child: j < options.length ? _tile(options[j], field) : const SizedBox.shrink()),
                ]),
              ),
            if (field.hasError && chosen.isEmpty)
              Semantics(liveRegion: true, child: Text(field.errorText!, style: const TextStyle(color: alert, fontSize: 14))),
          ],
        ),
      );

  Widget _tile(Choice<T> o, FormFieldState<void> field) {
    final on = chosen.contains(o.value);
    return Semantics(
      inMutuallyExclusiveGroup: !many, checked: on, button: true,
      child: Material(
        color: on ? wash : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: on ? water : line, width: 2)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onTap(o.value),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 50),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(spacing: 8, children: [
                if (many) Icon(on ? Icons.check_box : Icons.check_box_outline_blank, color: on ? water : edge),
                Expanded(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(o.label, style: const TextStyle(fontWeight: FontWeight.w500)),
                    if (o.note != null) Text(o.note!, style: const TextStyle(color: quiet, fontSize: 13, height: 1.4)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class DayField extends StatelessWidget {
  const DayField({super.key, required this.label, required this.value, required this.first, required this.last,
    required this.onChanged, this.hint, this.optional = false, this.enabled = true});
  final String label;
  final String? value;
  final DateTime first;
  final DateTime last;
  final ValueChanged<String?> onChanged;
  final String? hint;
  final bool optional;
  final bool enabled;

  Future<void> _pick(BuildContext context) async {
    var start = value == null ? todayInRiyadh() : DateTime.parse(value!);
    if (start.isBefore(first)) start = first;
    if (start.isAfter(last)) start = last;
    final d = await showDatePicker(context: context, initialDate: start, firstDate: first, lastDate: last);
    if (d != null) onChanged(isoDay(d));
  }

  @override
  Widget build(BuildContext context) => FormField<void>(
        validator: (_) => value == null && !optional ? context.t('choose_first') : null,
        builder: (field) => Labelled(
          label: label, hint: hint, optional: optional,
          child: Semantics(
            button: true, enabled: enabled, label: label,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: enabled ? () => _pick(context) : null,
              child: InputDecorator(
                decoration: InputDecoration(
                  enabled: enabled,
                  errorText: value == null ? field.errorText : null,
                  suffixIcon: value != null && optional && enabled
                      ? IconButton(onPressed: () => onChanged(null), icon: const Icon(Icons.close), tooltip: context.t('clear'))
                      : const Icon(Icons.calendar_today_outlined, size: 20),
                ),
                child: Text(value == null ? context.t('pick_date') : context.day(value!), style: value == null ? soft : null),
              ),
            ),
          ),
        ),
      );
}

class CheckRow extends StatelessWidget {
  const CheckRow({super.key, required this.label, required this.value, required this.onChanged, this.error});
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  /// Shown when it must be ticked and is not.
  final String? error;

  @override
  Widget build(BuildContext context) => FormField<void>(
        validator: (_) => value ? null : error,
        builder: (field) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CheckboxListTile(
            value: value, onChanged: (v) => onChanged(v ?? false), title: Text(label),
            controlAffinity: ListTileControlAffinity.leading, contentPadding: EdgeInsets.zero,
          ),
          if (field.hasError && !value) Text(field.errorText!, style: const TextStyle(color: alert, fontSize: 14)),
        ]),
      );
}

/// A two-step button for things that are hard to undo.
class ConfirmButton extends StatefulWidget {
  const ConfirmButton({super.key, required this.label, required this.ask, required this.confirm, required this.onConfirm});
  final String label;
  final String ask;
  final String confirm;
  final Future<void> Function() onConfirm;

  @override
  State<ConfirmButton> createState() => _ConfirmButtonState();
}

class _ConfirmButtonState extends State<ConfirmButton> with Saving {
  bool open = false;

  @override
  Widget build(BuildContext context) {
    if (!open) {
      return TextButton(
        style: TextButton.styleFrom(foregroundColor: alert),
        onPressed: () => setState(() => open = true), child: Text(widget.label),
      );
    }
    return Panel(color: pale, children: [
      Text(widget.ask),
      Problem(saveError),
      Row(spacing: 10, children: [
        Expanded(child: OutlinedButton(onPressed: busy ? null : () => setState(() { open = false; saveError = null; }), child: Text(context.t('keep')))),
        Expanded(
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: alert, minimumSize: const Size.fromHeight(50)),
            onPressed: busy ? null : () => run(widget.onConfirm), child: Text(widget.confirm, textAlign: TextAlign.center),
          ),
        ),
      ]),
    ]);
  }
}

/// Label and value pairs in two columns.
class Facts extends StatelessWidget {
  const Facts(this.items, {super.key});
  final List<(String, String)> items;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => Wrap(spacing: 14, runSpacing: 14, children: [
          for (final (label, value) in items)
            SizedBox(
              width: (box.maxWidth - 14) / 2,
              child: MergeSemantics(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: const TextStyle(color: quiet, fontSize: 13)),
                  Text(value, style: strong),
                ]),
              ),
            ),
        ]),
      );
}

/// Digits and codes read left to right, also inside Arabic text.
String ltr(String s) => '\u2066$s\u2069';

/// A row in a list that opens another screen.
class LinkRow extends StatelessWidget {
  const LinkRow({super.key, required this.title, required this.lines, required this.onTap, this.trailing});
  final String title;
  final List<Widget> lines;
  final Widget? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Container(
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: line))),
          padding: const EdgeInsets.symmetric(vertical: 13),
          child: Row(spacing: 8, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Heading(title), ...lines])),
            if (trailing != null) ConstrainedBox(constraints: const BoxConstraints(maxWidth: 160), child: trailing), // Leaves room for the title in very large text.
            const Icon(Icons.chevron_right, color: edge),
          ]),
        ),
      );
}

Future<R?> open<R>(BuildContext context, Widget page) =>
    Navigator.of(context).push<R>(MaterialPageRoute(builder: (_) => page));

/// Replaces a finished form with the thing it made.
void openInstead(BuildContext context, Widget page) =>
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => page));

/// A roof tank stands above ground; a ground tank sits under a hatch.
class TankPicture extends StatelessWidget {
  const TankPicture(this.type, {super.key, this.width = 84});
  final String type;
  final double width;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(width, width * 186 / 200), painter: _TankPainter(type == 'rooftop'));
}

class _TankPainter extends CustomPainter {
  const _TankPainter(this.rooftop);
  final bool rooftop;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 200);
    Paint fill(Color c) => Paint()..color = c;
    Paint stroke(double w) => Paint()..color = ink..style = PaintingStyle.stroke..strokeWidth = w;
    final lid = RRect.fromRectAndRadius(Rect.fromLTWH(rooftop ? 80 : 70, rooftop ? 12 : 30, rooftop ? 40 : 60, 14), const Radius.circular(4));
    if (rooftop) {
      canvas.drawRect(const Rect.fromLTWH(20, 172, 160, 10), fill(ink));
      final body = Path()..moveTo(32, 42)..quadraticBezierTo(100, 8, 168, 42)..lineTo(168, 172)..lineTo(32, 172)..close();
      canvas..drawPath(body, fill(Colors.white))..drawPath(body, stroke(5))..drawRRect(lid, fill(ink));
      for (final y in const [74.0, 106.0, 138.0]) {
        canvas.drawLine(Offset(32, y), Offset(168, y), stroke(4));
      }
      canvas.drawPath(Path()..moveTo(168, 158)..lineTo(188, 158)..lineTo(188, 180), stroke(7));
    } else {
      canvas.drawRect(const Rect.fromLTWH(0, 44, 200, 142), fill(const Color(0xFFD9C7A6)));
      const body = Rect.fromLTWH(22, 62, 156, 106);
      canvas..drawRect(body, fill(Colors.white))..drawRect(body, stroke(5));
      final water = Path()..moveTo(25, 104)..relativeQuadraticBezierTo(19, -9, 38, 0)..relativeQuadraticBezierTo(19, 9, 38, 0)
        ..relativeQuadraticBezierTo(19, -9, 38, 0)..relativeQuadraticBezierTo(19, 9, 37, 0)..lineTo(176, 165)..lineTo(25, 165)..close();
      canvas..drawPath(water, fill(sky))..drawLine(const Offset(0, 44), const Offset(200, 44), stroke(5));
      final neck = Path()..moveTo(78, 44)..lineTo(78, 62)..lineTo(122, 62)..lineTo(122, 44);
      canvas..drawPath(neck, fill(Colors.white))..drawPath(neck, stroke(5))..drawRRect(lid, fill(ink));
    }
  }

  @override
  bool shouldRepaint(_TankPainter old) => old.rooftop != rooftop;
}
