import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../logic/nlp.dart';
import '../../logic/recurrence.dart';
import '../common.dart';
import '../kit.dart' show showSqDialog, menuAt, MenuOpt;
import 'due_picker.dart';
import '../../mobile/m_kit.dart' show MRound;
import '../../app/icons.dart';
import '../../app/lang.dart';

class QuickAddController extends TextEditingController {
  List<Token> tokens = [];
  Color accent = Colors.blue;

  /// La ficha que hay bajo esa posición del texto (sin contar los bordes, para poder poner el cursor).
  Token? tokenAt(int off) {
    for (final t in tokens) {
      if (t.start < off && off < t.end) return t;
    }
    return null;
  }

  /// Cambia en el propio texto las fichas de esos tipos por [words] (vacío las quita).
  /// Devuelve false si el texto no tenía ninguna (diseño.md 1.38).
  bool rewrite(Set<TokenKind> kinds, String words) {
    final hits = [
      for (final t in tokens)
        if (kinds.contains(t.kind)) t,
    ]..sort((a, b) => b.start.compareTo(a.start));
    if (hits.isEmpty) return false;
    var out = text;
    for (final (i, t) in hits.indexed) {
      if (t.end > out.length) continue;
      out = out.replaceRange(t.start, t.end, i == hits.length - 1 ? words : '');
    }
    out = out.replaceAll(RegExp(r' {2,}'), ' ');
    final at = out.trimRight().length;
    value = TextEditingValue(
      text: out,
      selection: TextSelection.collapsed(offset: at < out.length ? at + 1 : out.length),
    );
    return true;
  }

  void reparse() {
    final p = parseQuick(text, DateTime.now(), listNames: [for (final l in AppState.instance.activeLists) l.name]);
    tokens = p.tokens;
  }

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    if (tokens.isEmpty || value.composing.isValid && withComposing) return super.buildTextSpan(context: context, style: style, withComposing: withComposing);
    final spans = <TextSpan>[];
    var i = 0;
    for (final tk in tokens) {
      if (tk.start > text.length || tk.end > text.length) break;
      if (tk.start > i) spans.add(TextSpan(text: text.substring(i, tk.start)));
      final c = switch (tk.kind) {
        TokenKind.priority => C.red,
        TokenKind.tag => C.green,
        TokenKind.list => C.amber,
        _ => accent,
      };
      spans.add(
        TextSpan(
          text: text.substring(tk.start, tk.end),
          style: TextStyle(color: c, backgroundColor: c.withValues(alpha: .14), fontWeight: FontWeight.w500),
        ),
      );
      i = tk.end;
    }
    if (i < text.length) spans.add(TextSpan(text: text.substring(i)));
    return TextSpan(style: style, children: spans);
  }
}

class QuickAdd extends StatefulWidget {
  const QuickAdd({super.key, required this.sel, this.sectionId, this.autofocus = false, this.onAdded, this.focusNode, this.compact = false, this.day, this.hint});

  final DateTime? day;
  final String? hint;

  final Sel sel;
  final String? sectionId;
  final bool autofocus;
  final bool compact;
  final FocusNode? focusNode;
  final void Function(Task t)? onAdded;

  @override
  State<QuickAdd> createState() => _QuickAddState();
}

class _QuickAddState extends State<QuickAdd> {
  final _c = QuickAddController();
  late final FocusNode _focus = widget.focusNode ?? FocusNode();
  ParsedTask? _preview;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(_changed);
    _focus.addListener(_focusChanged);
  }

  void _focusChanged() {
    if (mounted && _focused != _focus.hasFocus) setState(() => _focused = _focus.hasFocus);
  }

  String _parsed = '';

  void _changed() {
    if (_c.text == _parsed) return;
    _parsed = _c.text;
    final p = parseQuick(_c.text, DateTime.now(), listNames: [for (final l in AppState.instance.activeLists) l.name]);
    _c.tokens = p.tokens;
    if (mounted) setState(() => _preview = _c.text.trim().isEmpty ? null : p);
  }

  @override
  void dispose() {
    _focus.removeListener(_focusChanged);
    _c.removeListener(_changed);
    _c.dispose();
    if (widget.focusNode == null) _focus.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _c.text.trim();
    if (text.isEmpty) return;
    final p = parseQuick(text, DateTime.now(), listNames: [for (final l in AppState.instance.activeLists) l.name]);
    if (p.due == null && widget.day != null) p.due = widget.day;
    final t = AppState.instance.addParsed(p, context: widget.sel, sectionId: widget.sectionId);
    haptic();
    _c.clear();
    _focus.requestFocus();
    widget.onAdded?.call(t);
  }

  /// Abre el selector de esa ficha y escribe la elección en el texto.
  Future<void> _edit(TokenKind kind, BuildContext anchor) async {
    final p = _preview;
    if (p == null) return;
    final box = anchor.findRenderObject() as RenderBox;
    final at = box.localToGlobal(Offset(0, box.size.height + 6));
    switch (kind) {
      case TokenKind.date || TokenKind.time:
        final r = await pickDue(context, due: p.due, hasTime: p.hasTime);
        if (r == null || !mounted) return;
        _c.rewrite({TokenKind.date, TokenKind.time}, r.due == null ? '' : dueWords(r.due!, r.hasTime, DateTime.now(), es: Lang.es));
      case TokenKind.priority:
        if (!anchor.mounted) return;
        final v = await menuAt<Priority>(anchor, at, [
          for (final x in [Priority.high, Priority.medium, Priority.low, Priority.none]) MenuOpt(x, priorityNames[x]!, icon: Ic.flag),
        ]);
        if (v == null || !mounted) return;
        _c.rewrite({TokenKind.priority}, priorityWord(v, es: Lang.es));
      case TokenKind.list:
        if (!anchor.mounted) return;
        final v = await menuAt<String>(anchor, at, [
          MenuOpt('', tr('Inbox', 'Bandeja de entrada'), icon: Ic.inbox),
          for (final l in AppState.instance.activeLists)
            if (listWord(l.name) != null) MenuOpt(l.name, l.name, icon: Ic.list),
        ]);
        if (v == null || !mounted) return;
        _c.rewrite({TokenKind.list}, v.isEmpty ? '' : listWord(v)!);
      default:
        return;
    }
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final t = Tq.of(context);
    _c.accent = t.accent;
    final p = _preview;
    final now = DateTime.now();
    final chips = <Widget>[];
    if (p != null) {
      if (p.due != null) {
        final fake = Task(id: '', title: '', due: p.due, hasTime: p.hasTime, createdAt: now, updatedAt: now);
        chips.add(_chip(Ic.calendar, fmtDue(fake, now), t.accent, edit: TokenKind.date));
      }
      if (p.recurrence != null) chips.add(_chip(Ic.repeat, describeRecurrence(p.recurrence!), t.accent));
      if (p.duration != null) chips.add(_chip(Ic.timer, '${p.duration} min', t.accent));
      if (p.priority != null) chips.add(_chip(Ic.flag, priorityNames[p.priority]!, priorityColor(p.priority!, t.muted), edit: TokenKind.priority));
      if (p.listName != null) chips.add(_chip(Ic.list, p.listName!, C.amber, edit: TokenKind.list));
      for (final tag in p.tags) {
        chips.add(_chip(Ic.hash, tag, C.green));
      }
    }
    return AnimatedContainer(
      duration: springMs,
      curve: spring,
      decoration: BoxDecoration(
        color: _focused ? C.s4 : C.s3,
        borderRadius: BorderRadius.circular(R.md),
        border: Border.all(color: _focused ? C.lineStrong : Colors.transparent),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const SizedBox(width: 13),
              Icon(Ic.plus, size: 15, color: _focused ? C.text : C.faint),
              Expanded(
                child: Builder(
                  builder: (fc) => TextField(
                    controller: _c,
                    focusNode: _focus,
                    onTap: () {
                      final tk = _c.tokenAt(_c.selection.baseOffset);
                      if (tk != null) _edit(tk.kind, fc);
                    },
                    autofocus: widget.autofocus,
                    onSubmitted: (_) => _submit(),
                    textInputAction: TextInputAction.done,
                    style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.text),
                    decoration: InputDecoration(
                      hintStyle: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.faint),
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText:
                          widget.hint ??
                          (widget.compact ? tr('New task', 'Nueva tarea') : tr('New task: "Call Ana tomorrow 5pm #work !high"', 'Nueva tarea: "Llamar a Ana mañana 17:00 #trabajo !alta"')),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 11),
                    ),
                  ),
                ),
              ),
              if (p != null)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Padding(
                    padding: EdgeInsets.only(right: widget.compact ? 6 : 0),
                    child: MRound(Ic.mArrowUpwardRounded, tip: tr('Add', 'Añadir'), size: widget.compact ? 24 : 34, color: C.onPrimary, fill: C.primary, onTap: _submit),
                  ),
                ),
            ],
          ),
          AnimatedSize(
            duration: springMs,
            curve: spring,
            alignment: Alignment.topCenter,
            child: chips.isEmpty
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Wrap(spacing: 6, runSpacing: 6, children: chips),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _chip(IconData icon, String label, Color c, {TokenKind? edit}) => Entrance(
    offset: 6,
    child: edit == null
        ? _chipBody(icon, label, c)
        : Builder(
            builder: (bc) => MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => _edit(edit, bc),
                child: Tooltip(message: tr('Change', 'Cambiar'), child: _chipBody(icon, label, c)),
              ),
            ),
          ),
  );

  Widget _chipBody(IconData icon, String label, Color c) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(color: c.withValues(alpha: .14), borderRadius: BorderRadius.circular(999)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: c),
        const SizedBox(width: 4),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: Fs.xs, color: c, fontWeight: FontWeight.w500),
        ),
      ],
    ),
  );
}

Future<void> showQuickAddSheet(BuildContext context, Sel sel) {
  return showSqDialog(
    context,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(16),
      child: QuickAdd(sel: sel, autofocus: true),
    ),
  );
}
