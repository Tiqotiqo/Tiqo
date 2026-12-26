import 'dart:math' show pi;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/icons.dart';
import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../logic/nlp.dart';
import '../logic/paste_lines.dart';
import '../logic/recurrence.dart';
import '../ui/tasks/priority_mark.dart';
import '../ui/common.dart';
import '../ui/kit.dart';
import '../ui/motion/motion.dart' show KeyboardPad, takeOrigin;
import '../ui/tasks/due_picker.dart';
import '../ui/tasks/quick_add.dart' show QuickAddController;
import 'm_kit.dart';
import 'm_sheet.dart';
import '../app/lang.dart';

Future<void> showMQuickAdd(BuildContext context, Sel sel, {DateTime? day}) => pushMSheet<void>(context, (_) => _Sheet(sel: sel, day: day), from: takeOrigin());

const _size = 20.0;

class _Sheet extends StatefulWidget {
  const _Sheet({required this.sel, this.day});
  final Sel sel;

  final DateTime? day;

  @override
  State<_Sheet> createState() => _SheetState();
}

class _SheetState extends State<_Sheet> with WidgetsBindingObserver {
  final _c = QuickAddController();
  final _focus = FocusNode();
  ParsedTask? _p;
  DateTime? _due;
  bool _hasTime = false;
  Priority? _prio;
  String? _list;
  String _parsed = '';
  int _added = 0;
  bool _away = false;
  List<PastedTask>? _pasted;
  final _rows = ScrollController();

  @override
  void initState() {
    super.initState();
    final today = dateOnly(DateTime.now());
    if (widget.sel.smart == SmartList.today) _due = today;
    if (widget.sel.smart == SmartList.tomorrow) _due = addDays(today, 1);
    if (widget.day != null) _due = dateOnly(widget.day!);
    if (widget.sel.listId != null) _list = AppState.instance.lists[widget.sel.listId]?.name;
    _c.addListener(_changed);
    WidgetsBinding.instance.addObserver(this);
  }

  // Algunos móviles descartan la conexión con el teclado en segundo plano: al volver hace falta una nueva.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _away = true;
    if (state != AppLifecycleState.resumed || !_away) return;
    _away = false;
    if (!_focus.hasFocus) return;
    _focus.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c.removeListener(_changed);
    _c.dispose();
    _rows.dispose();
    _focus.dispose();
    super.dispose();
  }

  static const _tappable = {TokenKind.date, TokenKind.time, TokenKind.priority, TokenKind.list};

  List<String> get _names => [for (final l in AppState.instance.activeLists) l.name];

  void _changed() {
    if (_c.text == _parsed) return;
    _parsed = _c.text;
    final p = parseQuick(_c.text, DateTime.now(), listNames: _names);
    _c.tokens = p.tokens;
    setState(() => _p = _c.text.trim().isEmpty ? null : p);
  }

  ParsedTask _parse(String text) => parseQuick(text, DateTime.now(), listNames: _names);

  ParsedTask _filled(String text) {
    final p = _parse(text);
    if (p.due == null && _due != null) {
      p.due = _due;
      p.hasTime = _hasTime;
    }
    p.priority ??= _prio;
    p.listName ??= _list;
    return p;
  }

  TextEditingValue _filter(TextEditingValue old, TextEditingValue now) {
    if (_pasted != null) return old;
    final from = old.selection.isValid ? old.selection.start : old.text.length;
    final tail = old.text.length - (old.selection.isValid ? old.selection.end : old.text.length);
    final to = now.text.length - tail;
    if (to <= from) return now;
    final piece = now.text.substring(from, to);
    if (!piece.trim().contains(RegExp(r'[\r\n]'))) return now;
    final lines = pastedTasks(piece);
    if (lines.length > 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        HapticFeedback.selectionClick();
        setState(() => _pasted = lines);
      });
      WidgetsBinding.instance.ensureVisualUpdate();
      return old;
    }
    final one = lines.isEmpty ? piece.trim().replaceAll(RegExp(r'\s*[\r\n]+\s*'), ' ') : lines.first.text;
    return TextEditingValue(text: now.text.replaceRange(from, to, one), selection: TextSelection.collapsed(offset: from + one.length));
  }

  void _addPasted() {
    final lines = _pasted!, s = AppState.instance;
    s.group(tr('Paste ${lines.length} tasks', 'Pegar ${lines.length} tareas'), () {
      Task? top;
      for (final l in lines) {
        if (l.depth == 0 || top == null) {
          top = s.addParsed(_filled(l.text), context: widget.sel);
        } else {
          s.addParsed(_parse(l.text), parentId: top.id);
        }
      }
    });
    HapticFeedback.mediumImpact();
    setState(() {
      _added += lines.length;
      _pasted = null;
    });
    _focus.requestFocus();
    toast(context, tr('${lines.length} tasks added', '${lines.length} tareas añadidas'), undo: true);
  }

  void _joinPasted() {
    final one = _pasted!.map((l) => l.text).join(' ');
    final v = _c.value, at = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
    setState(() => _pasted = null);
    _c.value = TextEditingValue(text: v.text.replaceRange(at.start, at.end, one), selection: TextSelection.collapsed(offset: at.start + one.length));
    _focus.requestFocus();
  }

  void _submit() {
    if (_pasted != null) return _addPasted();
    final text = _c.text.trim();
    if (text.isEmpty) return;
    AppState.instance.addParsed(_filled(text), context: widget.sel);
    HapticFeedback.lightImpact();
    _c.clear();
    setState(() {
      _added++;
      _p = null;
    });
    _focus.requestFocus();
  }

  /// Cambia en el propio texto las fichas de esos tipos por [words] (vacío las quita).
  /// Devuelve false si el texto no tenía ninguna y el valor debe guardarse aparte.
  bool _rewrite(Set<TokenKind> kinds, String words) {
    if (_pasted != null || !_c.rewrite(kinds, words)) return false;
    HapticFeedback.selectionClick();
    return true;
  }

  Future<void> _pickDate() async {
    final p = _pasted == null ? _p : null;
    final r = await pickDue(context, due: p?.due ?? _due, hasTime: p?.due != null ? p!.hasTime : _hasTime);
    if (r == null || !mounted) return;
    final words = r.due == null ? '' : dueWords(r.due!, r.hasTime, DateTime.now(), es: Lang.es);
    if (_rewrite({TokenKind.date, TokenKind.time}, words)) return;
    setState(() {
      _due = r.due;
      _hasTime = r.hasTime;
    });
  }

  Future<void> _pickPrio(BuildContext bc, {Offset at = const Offset(0, -8)}) async {
    final box = bc.findRenderObject() as RenderBox;
    final v = await menuAt<Priority>(bc, box.localToGlobal(at), [
      for (final p in [Priority.high, Priority.medium, Priority.low, Priority.none]) MenuOpt(p, priorityNames[p]!, icon: Ic.flag, mark: PriorityMark(p, size: 16), selected: p == (_prio ?? Priority.none)),
    ]);
    if (v == null || !mounted) return;
    if (_rewrite({TokenKind.priority}, priorityWord(v, es: Lang.es))) return;
    setState(() => _prio = v == Priority.none ? null : v);
  }

  Future<void> _pickList(BuildContext bc, {Offset at = const Offset(0, -8)}) async {
    final box = bc.findRenderObject() as RenderBox;
    final v = await menuAt<String>(bc, box.localToGlobal(at), [
      MenuOpt('', tr('Inbox', 'Bandeja de entrada'), icon: Ic.inbox),
      for (final n in _names) MenuOpt(n, n, icon: Ic.list),
    ]);
    if (v == null || !mounted) return;
    final w = v.isEmpty ? '' : listWord(v);
    if (_rewrite({TokenKind.list}, w ?? '')) {
      if (w == null) setState(() => _list = v);
      return;
    }
    setState(() => _list = v.isEmpty ? null : v);
  }

  /// Tocar una ficha del texto abre su selector justo ahí (diseño.md 1.38).
  void _tapToken(BuildContext fc) {
    final hit = _c.tokenAt(_c.selection.baseOffset);
    if (hit == null) return;
    final box = fc.findRenderObject() as RenderBox;
    final below = Offset(0, box.size.height + 8);
    switch (hit.kind) {
      case TokenKind.date || TokenKind.time:
        _pickDate();
      case TokenKind.priority:
        _pickPrio(fc, at: below);
      case TokenKind.list:
        _pickList(fc, at: below);
      default:
        return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = Tq.of(context).accent;
    _c.accent = C.ink(C.blue);
    final now = DateTime.now();
    final pasted = _pasted;
    final p = pasted == null ? _p : null;
    final due = p?.due ?? _due;
    final hasTime = p?.due != null ? p!.hasTime : _hasTime;
    final prio = p?.priority ?? _prio;
    final list = p?.listName ?? _list;
    String dueLabel() {
      if (due == null) return tr('Date', 'Fecha');
      final fake = Task(id: '', title: '', due: due, hasTime: hasTime, createdAt: now, updatedAt: now);
      return fmtDue(fake, now);
    }

    final said = [
      if (p?.recurrence != null) describeRecurrence(p!.recurrence!),
      if (p?.duration != null) '${p!.duration} min',
    ].join(' · ');
    final empty = pasted == null && _c.text.trim().isEmpty;
    final safe = MediaQuery.paddingOf(context).bottom;

    return KeyboardPad(
      rest: safe,
      child: Padding(
      padding: const EdgeInsets.fromLTRB(Sp.sm, 0, Sp.sm, Sp.sm),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        decoration: BoxDecoration(
          color: M.card,
          borderRadius: BorderRadius.circular(28),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(child: Container(width: 36, height: 4, margin: const EdgeInsets.only(bottom: 14), decoration: BoxDecoration(color: M.grabber, borderRadius: BorderRadius.circular(2)))),
          Offstage(offstage: pasted != null, child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: EdgeInsets.only(top: (MediaQuery.textScalerOf(context).scale(_size) * 1.3 - 20) / 2), child: _Blank(full: !empty)),
              const SizedBox(width: 12),
              Expanded(child: Builder(builder: (fc) => TextField(
              controller: _c,
              inputFormatters: [TextInputFormatter.withFunction(_filter)],
              onTap: () => _tapToken(fc),
              focusNode: _focus,
              autofocus: true,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.done,
              keyboardType: TextInputType.text,
              onSubmitted: (_) => _submit(),
              textCapitalization: TextCapitalization.sentences,
              style: TextStyle(fontSize: _size, fontWeight: FontWeight.w600, letterSpacing: -.3, color: C.text, height: 1.3),
              decoration: InputDecoration(
                isCollapsed: true,
                contentPadding: EdgeInsets.zero,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hint: _added > 0 ? null : const _Example(),
                hintText: _added > 0 ? tr('One more…', 'Otra más…') : null,
                hintStyle: TextStyle(fontSize: _size, fontWeight: FontWeight.w600, letterSpacing: -.3, color: C.faint),
              ),
            ))),
            ]),
          )),
          if (pasted == null) Container(height: 1, color: empty ? C.lineStrong : C.text),
          if (pasted != null) Flexible(child: _preview(pasted, now)) else AnimatedSize(
            duration: Mo.page,
            curve: Mo.enter,
            alignment: Alignment.topLeft,
            child: Builder(builder: (_) {
              final note = empty
                  ? (_added == 0 ? '' : (_added == 1 ? tr('1 added', '1 añadida') : tr('$_added added', '$_added añadidas')))
                  : said.isNotEmpty
                      ? said
                      : (_added == 0 && _c.tokens.any((t) => _tappable.contains(t.kind)) ? tr('Tap a highlighted word to change it', 'Toca lo resaltado para cambiarlo') : '');
              if (note.isEmpty) return const SizedBox(width: double.infinity);
              return Padding(padding: const EdgeInsets.only(top: 10), child: Text(note, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint)));
            }),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: SizedBox(
                height: M.tap,
                child: EdgeFade(
                  horizontal: true,
                  top: 0,
                  bottom: 24,
                  child: ListView(scrollDirection: Axis.horizontal, padding: EdgeInsets.zero, children: [
                  _Opt(icon: Ic.calendar, label: dueLabel(), on: due != null, color: C.blue, onTap: _pickDate),
                  SizedBox(width: due != null ? Sp.lg : 0),
                  Builder(builder: (bc) => _Opt(icon: Ic.flag, mark: prio == null || prio == Priority.none ? null : PriorityMark(prio, size: 16), label: prio == null ? tr('Priority', 'Prioridad') : priorityNames[prio]!, on: prio != null, color: prio == null ? M.slate : priorityColor(prio, C.muted), onTap: () => _pickPrio(bc))),
                  SizedBox(width: prio != null ? Sp.lg : 0),
                  Builder(builder: (bc) => _Opt(icon: Ic.list, label: list ?? tr('List', 'Lista'), on: list != null, color: C.text, onTap: () => _pickList(bc))),
                  const SizedBox(width: 12),
                ]),
                ),
              ),
            ),
            const SizedBox(width: 10),
            MPress(
              onTap: empty ? null : _submit,
              scale: .9,
              wash: false,
              child: Semantics(
                label: pasted == null ? tr('Add', 'Añadir') : null,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  constraints: const BoxConstraints(minWidth: M.tap),
                  height: M.tap,
                  padding: EdgeInsets.symmetric(horizontal: pasted == null ? 0 : Sp.lg),
                  alignment: pasted == null ? Alignment.center : null,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(M.tap / 2), color: empty ? C.veil(.08) : accent),
                  child: pasted == null
                      ? Icon(Ic.mArrowUpwardRounded, size: 22, color: empty ? C.dim : onAccent(accent))
                      : Center(widthFactor: 1, child: Text(tr('Add ${pasted.length}', 'Añadir ${pasted.length}'), maxLines: 1, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: onAccent(accent)))),
                ),
              ),
            ),
          ]),
        ]),
      ),
      ),
    );
  }

  Widget _preview(List<PastedTask> lines, DateTime now) {
    final subs = lines.where((l) => l.depth > 0).length, tops = lines.length - subs;
    Widget row(PastedTask l) {
      final p = _parse(l.text), sub = l.depth > 0;
      final due = p.due == null ? null : fmtDue(Task(id: '', title: '', due: p.due, hasTime: p.hasTime, createdAt: now, updatedAt: now), now);
      final ring = sub ? 12.0 : 18.0;
      return Padding(
        padding: EdgeInsets.only(left: sub ? 30 : 0, right: 8),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: sub ? 32 : 40),
          child: Row(children: [
            Container(width: ring, height: ring, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.priority == null ? C.dim : priorityColor(p.priority!, C.dim), width: 1.5))),
            const SizedBox(width: 12),
            Expanded(child: Text(p.title.isEmpty ? l.text : p.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: sub ? Fs.md : Fs.base, fontWeight: FontWeight.w500, height: 1.25, color: sub ? C.text2 : C.text))),
            if (due != null) Padding(padding: const EdgeInsets.only(left: Sp.sm), child: Text(due, maxLines: 1, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint))),
          ]),
        ),
      );
    }

    final title = tops == 1 ? tr('1 task', '1 tarea') : tr('$tops tasks', '$tops tareas');
    final more = subs == 0 ? '' : (subs == 1 ? tr('1 subtask', '1 subtarea') : tr('$subs subtasks', '$subs subtareas'));
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: title),
              if (more.isNotEmpty) TextSpan(text: '  $more', style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint, letterSpacing: 0)),
            ]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.3),
          ),
        ),
        const SizedBox(width: Sp.sm),
        MLink(tr('Just one', 'Solo una'), onTap: _joinPasted),
        const SizedBox(width: Sp.xs),
        MRound(Ic.x, tip: tr('Cancel', 'Cancelar'), fill: Colors.transparent, color: C.faint, onTap: () => setState(() => _pasted = null)),
      ]),
      Flexible(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 320),
          child: EdgeFade(
            top: 0,
            bottom: 20,
            child: ListView.builder(controller: _rows, shrinkWrap: true, padding: const EdgeInsets.only(bottom: Sp.xs), itemCount: lines.length, itemBuilder: (_, i) => row(lines[i])),
          ),
        ),
      ),
    ]);
  }
}

class _Opt extends StatelessWidget {
  const _Opt({required this.icon, this.mark, required this.label, required this.on, required this.color, required this.onTap});
  final IconData icon;
  final Widget? mark;
  final String label;
  final bool on;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MPress(
        onTap: onTap,
        haptic: true,
        radius: M.tap / 2,
        scale: .95,
        child: Semantics(
          label: label,
          child: Container(
            height: M.tap,
            constraints: const BoxConstraints(minWidth: M.tap),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              mark ?? Icon(icon, size: 20, color: on ? C.ink(color) : C.muted),
              if (on) ...[
                const SizedBox(width: 6),
                Text(label, maxLines: 1, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.ink(color))),
              ],
            ]),
          ),
        ),
      );
}

class _Blank extends StatelessWidget {
  const _Blank({required this.full});
  final bool full;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: full ? 1 : 0),
        duration: Mo.base,
        curve: Mo.enter,
        builder: (_, v, _) => CustomPaint(size: const Size.square(20), painter: _BlankPainter(v.clamp(0.0, 1.0), full ? C.text : C.faint)),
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
    return FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text.rich(
      TextSpan(children: [t(what, C.faint), t(day, C.ink(C.blue).withValues(alpha: .8)), t(tag, C.ink(C.green).withValues(alpha: .8))]),
      maxLines: 1,
      style: const TextStyle(fontSize: _size, height: 1.3, fontWeight: FontWeight.w600, letterSpacing: -.3),
    ));
  }
}
