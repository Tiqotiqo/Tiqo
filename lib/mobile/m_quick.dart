import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/icons.dart';
import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../logic/nlp.dart';
import '../ui/common.dart';
import '../ui/kit.dart';
import '../ui/tasks/due_picker.dart';
import '../ui/tasks/quick_add.dart' show QuickAddController;
import 'm_kit.dart';
import '../app/lang.dart';

Future<void> showMQuickAdd(BuildContext context, Sel sel, {DateTime? day}) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: .5),
      elevation: 0,
      builder: (_) => _Sheet(sel: sel, day: day),
    );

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

  void _submit() {
    final text = _c.text.trim();
    if (text.isEmpty) return;
    final p = parseQuick(text, DateTime.now(), listNames: _names);
    if (p.due == null && _due != null) {
      p.due = _due;
      p.hasTime = _hasTime;
    }
    p.priority ??= _prio;
    p.listName ??= _list;
    AppState.instance.addParsed(p, context: widget.sel);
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
    if (!_c.rewrite(kinds, words)) return false;
    HapticFeedback.selectionClick();
    return true;
  }

  Future<void> _pickDate() async {
    final r = await pickDue(context, due: _p?.due ?? _due, hasTime: _p?.hasTime ?? _hasTime);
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
      for (final p in [Priority.high, Priority.medium, Priority.low, Priority.none]) MenuOpt(p, priorityNames[p]!, icon: Ic.flag),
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
    _c.accent = accent;
    final now = DateTime.now();
    final p = _p;
    final due = p?.due ?? _due;
    final hasTime = p?.due != null ? p!.hasTime : _hasTime;
    final prio = p?.priority ?? _prio;
    final list = p?.listName ?? _list;
    String dueLabel() {
      if (due == null) return tr('Date', 'Fecha');
      final fake = Task(id: '', title: '', due: due, hasTime: hasTime, createdAt: now, updatedAt: now);
      return fmtDue(fake, now);
    }

    final extra = <Widget>[
      if (p?.recurrence != null) _chip(Ic.repeat, tr('Repeats', 'Se repite'), accent),
      if (p?.duration != null) _chip(Ic.timer, '${p!.duration} min', accent),
      for (final t in p?.tags ?? const <String>[]) _chip(Ic.hash, t, C.green),
    ];
    final empty = _c.text.trim().isEmpty;
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final safe = MediaQuery.paddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(8, 0, 8, 8 + (inset > 0 ? inset : safe)),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 10, 12, 12),
        decoration: BoxDecoration(
          color: const Color(0xFF1C1C1C),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: Colors.white.withValues(alpha: .06)),
          boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 40, offset: Offset(0, 16))],
        ),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(child: Container(width: 36, height: 4, margin: const EdgeInsets.only(bottom: 10), decoration: BoxDecoration(color: Colors.white.withValues(alpha: .14), borderRadius: BorderRadius.circular(2)))),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Builder(builder: (fc) => TextField(
              controller: _c,
              onTap: () => _tapToken(fc),
              focusNode: _focus,
              autofocus: true,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.done,
              keyboardType: TextInputType.text,
              onSubmitted: (_) => _submit(),
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: C.text, height: 1.3),
              decoration: InputDecoration(
                isCollapsed: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: _added > 0 ? tr('One more…', 'Otra más…') : tr('New task', 'Nueva tarea'),
                hintStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500, color: C.dim),
              ),
            )),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: const Cubic(0.23, 1, 0.32, 1),
            alignment: Alignment.topLeft,
            child: empty
                ? Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(_added > 0 ? (_added == 1 ? tr('1 added', '1 añadida') : tr('$_added added', '$_added añadidas')) : tr('Try "tomorrow 5pm #work !high"', 'Prueba «mañana 17:00 #trabajo !alta»'),
                        style: const TextStyle(fontSize: Fs.sm, color: C.faint)),
                  )
                : extra.isEmpty
                    ? (_added == 0 && _c.tokens.any((t) => _tappable.contains(t.kind))
                        ? Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(tr('Tap a highlighted word to change it', 'Toca lo resaltado para cambiarlo'), style: const TextStyle(fontSize: Fs.sm, color: C.faint)),
                          )
                        : const SizedBox(width: double.infinity))
                    : Padding(padding: const EdgeInsets.only(top: 10), child: Wrap(spacing: 6, runSpacing: 6, children: extra)),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: SizedBox(
                height: 40,
                child: EdgeFade(
                  horizontal: true,
                  top: 0,
                  bottom: 24,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                  _Opt(icon: Ic.calendar, label: dueLabel(), on: due != null, color: C.text, onTap: _pickDate),
                  const SizedBox(width: 6),
                  Builder(builder: (bc) => _Opt(icon: Ic.flag, label: prio == null ? tr('Priority', 'Prioridad') : priorityNames[prio]!, on: prio != null, color: prio == null ? M.slate : priorityColor(prio, C.muted), onTap: () => _pickPrio(bc))),
                  const SizedBox(width: 6),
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
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 44,
                height: 44,
                decoration: BoxDecoration(shape: BoxShape.circle, color: empty ? Colors.white.withValues(alpha: .08) : accent),
                child: Icon(Ic.mArrowUpwardRounded, size: 24, color: empty ? C.dim : onAccent(accent)),
              ),
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _chip(IconData icon, String label, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(color: c.withValues(alpha: .14), borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 13, color: c),
          const SizedBox(width: 4),
          Text(label, maxLines: 1, style: TextStyle(fontSize: Fs.xs, color: c, fontWeight: FontWeight.w600)),
        ]),
      );
}

class _Opt extends StatelessWidget {
  const _Opt({required this.icon, required this.label, required this.on, required this.color, required this.onTap});
  final IconData icon;
  final String label;
  final bool on;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MPress(
        onTap: onTap,
        haptic: true,
        radius: 18,
        scale: .95,
        child: Semantics(
          label: label,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 40,
            constraints: const BoxConstraints(minWidth: 40),
            padding: EdgeInsets.symmetric(horizontal: on ? 12 : 0),
            decoration: BoxDecoration(
              color: on ? color.withValues(alpha: .16) : Colors.white.withValues(alpha: .06),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 18, color: on ? color : C.muted),
              if (on) ...[
                const SizedBox(width: 6),
                Text(label, maxLines: 1, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: color)),
              ],
            ]),
          ),
        ),
      );
}
