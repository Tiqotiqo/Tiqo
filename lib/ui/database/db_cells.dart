import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:solar_icons/solar_icons.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/native/win_native.dart' show openExternal;
import '../../app/theme.dart';
import '../../data/vault.dart';
import '../common.dart' show StarMark, haptic;
import '../dots.dart';
import '../kit.dart';
import '../pickers.dart';
import 'db_file.dart';

IconData propIcon(PropType t) => switch (t) {
      PropType.text => Ic.alignLeft,
      PropType.number => Ic.hash,
      PropType.select => Ic.circleDashed,
      PropType.multi => Ic.tag,
      PropType.date => Ic.calendar,
      PropType.check => Ic.squareCheckBig,
      PropType.url => Ic.link,
      PropType.progress => Ic.target,
      PropType.rating => Ic.star,
      PropType.file => Ic.paperclip,
    };

double defaultWidth(DbProp p, bool title) => title
    ? 260
    : switch (p.type) {
        PropType.check => 110,
        PropType.number || PropType.rating || PropType.progress => 140,
        PropType.text || PropType.url || PropType.file => 200,
        _ => 170,
      };

void saveDb(Database db, [DbRow? r]) {
  r?.updated = DateTime.now();
  Vault.instance.saveDb(db);
}

String dateLabel(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  final now = d.year == DateTime.now().year;
  return DateFormat(Lang.es ? (now ? 'd MMM' : 'd MMM y') : (now ? 'MMM d' : 'MMM d, y'), Lang.code).format(d);
}

String dayKey(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

Offset belowOf(BuildContext c) {
  final b = c.findRenderObject() as RenderBox;
  return b.localToGlobal(Offset(0, b.size.height + 4));
}

class OptChip extends StatelessWidget {
  const OptChip(this.o, {super.key});
  final DbOption o;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(7, 2, 8, 2),
        decoration: BoxDecoration(color: tintBg(Color(o.color)), borderRadius: BorderRadius.circular(R.pill)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 7, height: 7, decoration: BoxDecoration(color: Color(o.color), shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Flexible(child: Text(o.name.isEmpty ? '—' : o.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: tintInk(Color(o.color))))),
        ]),
      );
}

class DbCheck extends StatelessWidget {
  const DbCheck({super.key, required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) {
    final a = Tq.of(context).accent;
    return AnimatedContainer(
      duration: Mo.fast,
      width: 17,
      height: 17,
      decoration: sqBox(color: on ? a : Colors.transparent, r: 5, border: on ? null : Colors.white38, bw: 1.6),
      child: on ? Icon(Ic.check, size: 11, color: onAccent(a)) : null,
    );
  }
}

class DbCellView extends StatelessWidget {
  const DbCellView({super.key, required this.prop, required this.value, this.wrap = false});
  final DbProp prop;
  final Object? value;
  final bool wrap;

  @override
  Widget build(BuildContext context) {
    final v = value;
    const st = TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text2);
    switch (prop.type) {
      case PropType.select:
        final o = prop.option(v);
        return o == null ? const SizedBox.shrink() : OptChip(o);
      case PropType.multi:
        final os = [for (final id in (v is List ? v : const [])) ?prop.option(id)];
        if (os.isEmpty) return const SizedBox.shrink();
        if (wrap) return Wrap(spacing: 4, runSpacing: 4, children: [for (final o in os) OptChip(o)]);
        return ClipRect(child: Row(children: [for (final o in os) Padding(padding: const EdgeInsets.only(right: 4), child: OptChip(o))]));
      case PropType.check:
        return DbCheck(on: v == true);
      case PropType.progress:
        final n = (v is num ? v : 0).clamp(0, 100) / 100;
        if (v == null) return const SizedBox.shrink();
        return Row(children: [
          Expanded(
            child: DotTrack(n.toDouble()),
          ),
          const SizedBox(width: 8),
          Text('${(n * 100).round()} %', style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
        ]);
      case PropType.rating:
        final n = v is num ? v.round() : 0;
        if (n == 0) return const SizedBox.shrink();
        return Row(mainAxisSize: MainAxisSize.min, children: [for (var i = 1; i <= 5; i++) StarMark(size: 14, color: i <= n ? C.text2 : C.s7)]);
      case PropType.date:
        return Text(v is String ? dateLabel(v) : '', maxLines: 1, overflow: TextOverflow.ellipsis, style: st);
      case PropType.url:
        return Text('${v ?? ''}'.replaceFirst(RegExp(r'^https?://(www\.)?'), ''), maxLines: 1, overflow: TextOverflow.ellipsis, style: st.copyWith(decoration: TextDecoration.underline, decorationColor: C.ghost));
      case PropType.file:
        return FileTag(v);
      case PropType.number:
        return Text(cellText(prop, v), maxLines: 1, textAlign: TextAlign.right, style: st.copyWith(fontFeatures: const [FontFeature.tabularFigures()]));
      case PropType.text:
        return Text('${v ?? ''}', maxLines: wrap ? null : 1, overflow: wrap ? null : TextOverflow.ellipsis, style: st);
    }
  }
}

class DbCell extends StatefulWidget {
  const DbCell({super.key, required this.db, required this.prop, required this.row, this.title = false, this.padding = const EdgeInsets.symmetric(horizontal: 10), this.wrap = false, this.placeholder, this.autofocus = false, this.slots, this.onSelect, this.onMove});
  final Database db;
  final DbProp prop;
  final DbRow row;
  final bool title;
  final EdgeInsets padding;
  final bool wrap;
  final String? placeholder;
  final bool autofocus;

  /// Dónde se apunta la celda para que la tabla la maneje con el teclado, por «fila/propiedad».
  final Map<String, DbCellState>? slots;
  final VoidCallback? onSelect;
  final void Function(int dx, int dy)? onMove;

  @override
  State<DbCell> createState() => DbCellState();
}

class DbCellState extends State<DbCell> {
  bool _editing = false;
  TextEditingController? _c;
  final _focus = FocusNode();

  Database get db => widget.db;
  DbProp get p => widget.prop;
  DbRow get r => widget.row;
  bool get _textual => p.type == PropType.text || p.type == PropType.url || p.type == PropType.number;

  bool get editing => _editing;
  String get _slot => '${r.id}/${p.id}';

  /// Abre la celda desde el teclado. Con [typed], lo escrito sustituye a lo que había.
  void open({String? typed}) {
    if (p.type == PropType.rating) {
      final n = int.tryParse(typed ?? '');
      if (n != null) _set(n == 0 ? null : n.clamp(1, 5));
      return;
    }
    if (typed != null && !_textual) return;
    _tap(belowOf(context));
    if (typed != null) {
      _c!.text = typed;
      WidgetsBinding.instance.addPostFrameCallback((_) => _c?.selection = TextSelection.collapsed(offset: _c!.text.length));
    }
  }

  void clear() => _set(null);

  @override
  void didUpdateWidget(DbCell oldWidget) {
    final old = oldWidget;
    super.didUpdateWidget(old);
    if (old.row.id == r.id && old.prop.id == p.id) return;
    if (old.slots?['${old.row.id}/${old.prop.id}'] == this) old.slots?.remove('${old.row.id}/${old.prop.id}');
    widget.slots?[_slot] = this;
  }

  void _cancel() {
    setState(() => _editing = false);
    widget.onMove?.call(0, 0);
  }

  void _done(int dx, int dy) {
    _commit();
    widget.onMove?.call(dx, dy);
  }

  @override
  void initState() {
    super.initState();
    widget.slots?[_slot] = this;
    _focus.addListener(() {
      if (!_focus.hasFocus && _editing) _commit();
    });
    if (widget.autofocus && _textual) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _tap(Offset.zero) : null);
  }

  @override
  void dispose() {
    if (widget.slots?[_slot] == this) widget.slots?.remove(_slot);
    _focus.dispose();
    _c?.dispose();
    super.dispose();
  }

  void _set(Object? v) {
    if (v == null || (v is String && v.trim().isEmpty) || (v is List && v.isEmpty)) {
      if (!r.cells.containsKey(p.id)) return;
      r.cells.remove(p.id);
    } else {
      r.cells[p.id] = v;
    }
    saveDb(db, r);
  }

  void _commit() {
    if (!_editing) return;
    final t = _c?.text ?? '';
    setState(() => _editing = false);
    if (t == (p.type == PropType.number ? cellText(p, r.cells[p.id]) : '${r.cells[p.id] ?? ''}')) return;
    if (p.type == PropType.number) {
      _set(t.trim().isEmpty ? null : num.tryParse(t.replaceAll(',', '.').trim()) ?? r.cells[p.id]);
    } else {
      _set(t.trim().isEmpty ? null : (p.type == PropType.text ? t : t.trim()));
    }
  }

  Future<void> _tap(Offset at) async {
    switch (p.type) {
      case PropType.text:
      case PropType.url:
      case PropType.number:
        _c?.dispose();
        _c = TextEditingController(text: p.type == PropType.number ? cellText(p, r.cells[p.id]) : '${r.cells[p.id] ?? ''}');
        setState(() => _editing = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _focus.requestFocus();
          if (!widget.wrap) _c!.selection = TextSelection(baseOffset: 0, extentOffset: _c!.text.length);
        });
      case PropType.check:
        _set(r.cells[p.id] == true ? null : true);
      case PropType.select:
        await _pickSelect(at);
      case PropType.file:
        await fileMenu(context, value: r.cells[p.id], title: p.name, at: at, set: _set);
      case PropType.multi:
        await editTags(context, db, p, r);
      case PropType.date:
        final cur = DateTime.tryParse('${r.cells[p.id] ?? ''}');
        final pick = await menuAt<String>(context, at, [
          MenuOpt('pick', tr('Pick a date…', 'Elegir fecha…'), icon: Ic.calendar),
          MenuOpt('today', tr('Today', 'Hoy'), icon: Ic.sun),
          if (cur != null) MenuOpt('clear', tr('Clear', 'Quitar'), icon: Ic.x, divider: true),
        ]);
        if (!mounted || pick == null) return;
        if (pick == 'clear') return _set(null);
        final d = pick == 'today'
            ? DateTime.now()
            : await pickDateSq(context: context, initialDate: cur, firstDate: DateTime(1900), lastDate: DateTime(2200), title: p.name);
        if (d != null) _set(DateFormat('yyyy-MM-dd').format(d));
      case PropType.progress:
        final cur = r.cells[p.id];
        final v = await menuAt<int>(context, at, [
          for (final n in [0, 10, 25, 50, 75, 90, 100]) MenuOpt(n, '$n %', selected: cur == n),
          if (cur != null) MenuOpt(-1, tr('Clear', 'Quitar'), icon: Ic.x, divider: true),
        ]);
        if (v != null) _set(v < 0 ? null : v);
      case PropType.rating:
        break;
    }
  }

  Future<void> _pickSelect(Offset at) async {
    final cur = r.cells[p.id];
    final v = await menuAt<String>(context, at, [
      for (final o in p.options) MenuOpt(o.id, o.name, icon: Ic.dot, color: Color(o.color), selected: o.id == cur),
      MenuOpt('+', tr('New option…', 'Nueva opción…'), icon: Ic.plus, divider: p.options.isNotEmpty),
      if (cur != null) MenuOpt('-', tr('Clear', 'Quitar'), icon: Ic.x),
    ], title: p.name);
    if (!mounted || v == null) return;
    if (v == '-') return _set(null);
    if (v == '+') {
      final name = await askText(context, tr('New option', 'Nueva opción'), hint: tr('Name', 'Nombre'), ok: tr('Add', 'Añadir'));
      if (name == null || name.isEmpty) return;
      _set(optionFor(p, name).id);
      return;
    }
    _set(v);
  }

  @override
  Widget build(BuildContext context) {
    if (_editing && _textual) {
      return Padding(
        padding: widget.padding,
        child: Align(
          alignment: Alignment.centerLeft,
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): _cancel,
              if (widget.onMove != null) ...{
                const SingleActivator(LogicalKeyboardKey.tab): () => _done(1, 0),
                const SingleActivator(LogicalKeyboardKey.tab, shift: true): () => _done(-1, 0),
              },
            },
            child: TextField(
              controller: _c,
              focusNode: _focus,
              maxLines: widget.wrap && p.type == PropType.text ? null : 1,
              keyboardType: p.type == PropType.number ? const TextInputType.numberWithOptions(decimal: true, signed: true) : (p.type == PropType.url ? TextInputType.url : TextInputType.text),
              textAlign: p.type == PropType.number && !widget.wrap ? TextAlign.right : TextAlign.left,
              onEditingComplete: () {},
              onSubmitted: (_) {
                if (widget.onMove != null) return _done(0, 1);
                _commit();
                _focus.unfocus();
              },
              style: TextStyle(fontSize: Fs.sm, fontWeight: widget.title ? FontWeight.w600 : FontWeight.w500, color: C.text),
              cursorColor: C.text,
              decoration: const InputDecoration(isDense: true, filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, contentPadding: EdgeInsets.symmetric(vertical: 6)),
            ),
          ),
        ),
      );
    }
    final v = r.cells[p.id];
    Widget child;
    if (p.type == PropType.rating) {
      final n = v is num ? v.round() : 0;
      child = Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 1; i <= 5; i++)
          GestureDetector(
            onTap: () => _set(n == i ? null : i),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Padding(padding: const EdgeInsets.all(1.5), child: StarMark(size: 14, color: i <= n ? C.text2 : C.s7)),
            ),
          ),
      ]);
    } else if (p.type == PropType.progress && widget.wrap) {
      child = DotSlider(value: v is num ? v : null, onChanged: _set);
    } else if (p.type == PropType.file && v != null) {
      child = FileTag(v, onOpen: () => openDbFile(context, v));
    } else if (widget.title) {
      final t = '${v ?? ''}';
      child = Text(t.isEmpty ? (widget.placeholder ?? tr('Untitled', 'Sin título')) : t,
          maxLines: widget.wrap ? null : 1, overflow: widget.wrap ? null : TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: t.isEmpty ? C.dim : C.text));
    } else if ((v == null || v == '' || (v is List && v.isEmpty)) && widget.placeholder != null && p.type != PropType.check) {
      child = Text(widget.placeholder!, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.dim));
    } else {
      child = DbCellView(prop: p, value: v, wrap: widget.wrap);
    }
    final url = p.type == PropType.url && '${v ?? ''}'.isNotEmpty;
    final own = p.type == PropType.rating || (p.type == PropType.progress && widget.wrap);
    return Builder(
      builder: (bc) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: own
            ? null
            : (d) {
                widget.onSelect?.call();
                _tap(d.globalPosition);
              },
        child: MouseRegion(
          cursor: own ? MouseCursor.defer : SystemMouseCursors.click,
          child: Padding(
            padding: widget.padding,
            child: Align(
              alignment: p.type == PropType.number && !widget.wrap ? Alignment.centerRight : Alignment.centerLeft,
              child: url
                  ? Row(children: [
                      Flexible(child: child),
                      IconBtn(SolarIconsOutline.roundArrowRightUp, size: 24, iconSize: 13, tip: tr('Open link', 'Abrir enlace'), onTap: () {
                        final s = '$v';
                        openExternal(s.contains('://') ? s : 'https://$s');
                      }),
                    ])
                  : child,
            ),
          ),
        ),
      ),
    );
  }
}

/// El avance se arrastra sobre sus propios puntos, de cinco en cinco.
class DotSlider extends StatefulWidget {
  const DotSlider({super.key, required this.value, required this.onChanged});
  final num? value;
  final ValueChanged<int?> onChanged;

  @override
  State<DotSlider> createState() => _DotSliderState();
}

class _DotSliderState extends State<DotSlider> {
  int? _live;

  int get _now => _live ?? (widget.value ?? 0).round().clamp(0, 100);

  @override
  Widget build(BuildContext context) => Semantics(
        slider: true,
        value: '$_now %',
        increasedValue: '${(_now + 5).clamp(0, 100)} %',
        decreasedValue: '${(_now - 5).clamp(0, 100)} %',
        onIncrease: () => widget.onChanged((_now + 5).clamp(0, 100)),
        onDecrease: () => widget.onChanged((_now - 5).clamp(0, 100)),
        child: Row(children: [
          Expanded(
            child: LayoutBuilder(builder: (_, c) {
              int at(double x) => ((x / c.maxWidth) * 20).round().clamp(0, 20) * 5;
              void move(double x) {
                final n = at(x);
                if (n == _live) return;
                haptic();
                setState(() => _live = n);
              }

              void end() {
                final n = _live;
                if (n == null) return;
                widget.onChanged(n);
                setState(() => _live = null);
              }

              return MouseRegion(
                cursor: SystemMouseCursors.resizeLeftRight,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) => widget.onChanged(at(d.localPosition.dx)),
                  onHorizontalDragStart: (d) => move(d.localPosition.dx),
                  onHorizontalDragUpdate: (d) => move(d.localPosition.dx),
                  onHorizontalDragEnd: (_) => end(),
                  onHorizontalDragCancel: end,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: Sp.md),
                    child: AnimatedScale(scale: _live == null ? 1 : 1.02, duration: Mo.fast, child: DotTrack(_now / 100, dot: 6)),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(width: Sp.sm + 2),
          SizedBox(
            width: 40,
            child: Text(widget.value == null && _live == null ? '—' : '$_now %',
                textAlign: TextAlign.right, maxLines: 1, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.muted, fontFeatures: [FontFeature.tabularFigures()])),
          ),
        ]),
      );
}

Future<void> editTags(BuildContext context, Database db, DbProp p, DbRow r) async {
  final add = TextEditingController();
  await showSqDialog<void>(
    context,
    width: 420,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final cur = [for (final x in (r.cells[p.id] is List ? r.cells[p.id] as List : const [])) '$x'];
      void toggle(String id) {
        cur.contains(id) ? cur.remove(id) : cur.add(id);
        cur.isEmpty ? r.cells.remove(p.id) : r.cells[p.id] = [...cur];
        saveDb(db, r);
        set(() {});
      }

      void create() {
        final t = add.text.trim();
        if (t.isEmpty) return;
        final o = optionFor(p, t);
        add.clear();
        if (!cur.contains(o.id)) toggle(o.id);
      }

      return Padding(
        padding: const EdgeInsets.all(Sp.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(p.name, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
          const SizedBox(height: Sp.lg),
          if (p.options.isNotEmpty) ...[
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final o in p.options) Chip2(o.name, icon: cur.contains(o.id) ? Ic.check : null, color: Color(o.color), on: cur.contains(o.id), onTap: () => toggle(o.id)),
            ]),
            const SizedBox(height: Sp.lg),
          ],
          Field(controller: add, hint: tr('New tag', 'Nueva etiqueta'), icon: Ic.plus, dense: true, autofocus: p.options.isEmpty, onSubmit: (_) => set(create)),
          const SizedBox(height: Sp.xl),
          SizedBox(width: double.infinity, child: Btn(tr('Done', 'Listo'), pill: true, primary: true, onTap: () => Navigator.pop(ctx))),
        ]),
      );
    }),
  );
  add.dispose();
}
