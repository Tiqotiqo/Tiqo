import 'priority_mark.dart';
import 'dart:math' show pi;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../logic/nlp.dart';
import '../../logic/recurrence.dart';
import '../common.dart';
import '../kit.dart' show showSqDialog, menuAt, MenuOpt;
import '../../logic/paste_lines.dart';
import 'due_picker.dart';
import 'paste_tasks.dart';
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
  List<PastedTask>? _pasted;

  void _paste(List<PastedTask> lines) {
    if (mounted) setState(() => _pasted = lines);
  }

  void _addPasted() {
    final lines = _pasted!;
    final made = addPasted(lines, sel: widget.sel, sectionId: widget.sectionId, day: widget.day);
    haptic(true);
    setState(() => _pasted = null);
    _focus.requestFocus();
    toast(context, tr('${lines.length} tasks added', '${lines.length} tareas añadidas'), undo: true);
    widget.onAdded?.call(made.last);
  }

  void _joinPasted() {
    final one = _pasted!.map((l) => l.text).join(' ');
    final v = _c.value, at = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
    setState(() => _pasted = null);
    _c.value = TextEditingValue(text: v.text.replaceRange(at.start, at.end, one), selection: TextSelection.collapsed(offset: at.start + one.length));
    _focus.requestFocus();
  }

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
    if (_pasted != null) return _addPasted();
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
          for (final x in [Priority.high, Priority.medium, Priority.low, Priority.none]) MenuOpt(x, priorityNames[x]!, icon: Ic.flag, mark: PriorityMark(x), selected: x == (p.priority ?? Priority.none)),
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
      if (p.priority != null) chips.add(_chip(Ic.flag, priorityNames[p.priority]!, priorityColor(p.priority!, t.muted), edit: TokenKind.priority, mark: PriorityMark(p.priority!, size: 12)));
      if (p.listName != null) chips.add(_chip(Ic.list, p.listName!, C.amber, edit: TokenKind.list));
      for (final tag in p.tags) {
        chips.add(_chip(Ic.hash, tag, C.green));
      }
    }
    final open = !widget.compact;
    final size = open ? Fs.lg : Fs.md;
    return AnimatedContainer(
      duration: springMs,
      curve: spring,
      decoration: open
          ? BoxDecoration(border: Border(bottom: BorderSide(color: _focused ? C.text : C.lineStrong, width: 1)))
          : BoxDecoration(
              color: _focused ? C.s4 : C.s3,
              borderRadius: BorderRadius.circular(R.md),
              border: Border.all(color: _focused ? C.lineStrong : Colors.transparent),
            ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              SizedBox(width: open ? 11 : 13),
              if (open) _Blank(live: _focused, full: p != null) else Icon(Ic.plus, size: 15, color: _focused ? C.text : C.faint),
              Expanded(
                child: Builder(
                  builder: (fc) => CallbackShortcuts(
                    bindings: {if (_pasted != null) const SingleActivator(LogicalKeyboardKey.escape): () => setState(() => _pasted = null)},
                    child: Actions(
                    actions: {PasteTextIntent: PasteTasksAction(_paste)},
                    child: TextField(
                    contextMenuBuilder: (ctx, st) => AdaptiveTextSelectionToolbar.buttonItems(
                      anchors: st.contextMenuAnchors,
                      buttonItems: [
                        for (final b in st.contextMenuButtonItems)
                          b.type == ContextMenuButtonType.paste ? b.copyWith(onPressed: () => pasteOr((l) {
                            st.hideToolbar();
                            _paste(l);
                          }, () => b.onPressed?.call())) : b,
                      ],
                    ),
                    controller: _c,
                    focusNode: _focus,
                    onTap: () {
                      final tk = _c.tokenAt(_c.selection.baseOffset);
                      if (tk != null) _edit(tk.kind, fc);
                    },
                    autofocus: widget.autofocus,
                    onSubmitted: (_) => _submit(),
                    textInputAction: TextInputAction.done,
                    style: TextStyle(fontSize: size, fontWeight: open ? FontWeight.w600 : FontWeight.w500, color: C.text),
                    decoration: InputDecoration(
                      hint: open && widget.hint == null ? const _Example() : null,
                      hintStyle: TextStyle(fontSize: size, fontWeight: FontWeight.w500, color: C.faint),
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: open && widget.hint == null ? null : (widget.hint ?? tr('New task', 'Nueva tarea')),
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(horizontal: open ? 12 : 11, vertical: open ? 15 : 11),
                    ),
                  ),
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
            child: _pasted != null
                ? PastePreview(lines: _pasted!, onAdd: _addPasted, onJoin: _joinPasted, onCancel: () => setState(() => _pasted = null))
                : chips.isEmpty
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: EdgeInsets.fromLTRB(open ? 41 : 12, 0, 12, open ? 14 : 10),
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

  Widget _chip(IconData icon, String label, Color c, {TokenKind? edit, Widget? mark}) => Entrance(
    offset: 6,
    child: edit == null
        ? _chipBody(icon, label, c, mark)
        : Builder(
            builder: (bc) => MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => _edit(edit, bc),
                child: Tooltip(message: tr('Change', 'Cambiar'), child: _chipBody(icon, label, c, mark)),
              ),
            ),
          ),
  );

  Widget _chipBody(IconData icon, String label, Color c, [Widget? mark]) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(color: c.withValues(alpha: .14), borderRadius: BorderRadius.circular(999)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark ?? Icon(icon, size: 12, color: C.ink(c)),
        const SizedBox(width: 4),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: Fs.xs, color: C.ink(c), fontWeight: FontWeight.w500),
        ),
      ],
    ),
  );
}

class _Blank extends StatelessWidget {
  const _Blank({required this.live, required this.full});
  final bool live, full;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: full ? 1 : 0),
        duration: springMs,
        curve: spring,
        builder: (_, v, _) => CustomPaint(size: const Size.square(18), painter: _BlankPainter(v.clamp(0.0, 1.0), live ? C.text : C.faint)),
      );
}

class _BlankPainter extends CustomPainter {
  const _BlankPainter(this.v, this.color);
  final double v;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(1);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..color = color;
    const n = 8;
    for (var i = 0; i < n; i++) {
      canvas.drawArc(r, (i + .5 * v) * 2 * pi / n + pi * v, 2 * pi / n * (.46 + .54 * v), false, p);
    }
  }

  @override
  bool shouldRepaint(_BlankPainter o) => o.v != v || o.color != color;
}

class _Example extends StatelessWidget {
  const _Example();

  @override
  Widget build(BuildContext context) {
    final all = [
      (tr('Call Ana ', 'Llamar a Ana '), tr('tomorrow 5pm', 'mañana 17:00'), tr(' #family', ' #familia')),
      (tr('Hand in the essay ', 'Entregar el trabajo '), tr('friday', 'el viernes'), tr(' #history', ' #historia')),
      (tr('Water the plants ', 'Regar las plantas '), tr('every sunday', 'cada domingo'), tr(' #home', ' #casa')),
    ];
    final (what, day, tag) = all[DateTime.now().day % all.length];
    TextSpan t(String s, Color c) => TextSpan(text: s, style: TextStyle(color: c));
    return Text.rich(
      TextSpan(children: [t(what, C.faint), t(day, C.ink(C.blue)), t(tag, C.ink(C.green))]),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, letterSpacing: -.2),
    );
  }
}

Future<void> showQuickAddSheet(BuildContext context, Sel sel, {DateTime? day}) {
  return showSqDialog(
    context,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(16),
      child: QuickAdd(sel: sel, day: day, autofocus: true),
    ),
  );
}
