import 'dart:convert';
import 'dart:math';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/native/win_native.dart' show isDesktop;
import '../../data/vault.dart';
import '../common.dart';
import '../glyph.dart';
import '../kit.dart';
import '../pickers.dart';
import 'db_cells.dart';
import 'db_cover.dart';

String rowCount(int n) => n == 1 ? tr('1 row', '1 fila') : tr('$n rows', '$n filas');

void withUndo(BuildContext context, Database db, String text, VoidCallback change) {
  final snap = jsonEncode(db.toJson());
  change();
  saveDb(db);
  toast(context, text, onUndo: () {
    db.restore(snap);
    saveDb(db);
  });
}

DbFilter freshFilter(Database db, DbView view) {
  final p = db.props.where((p) => p.type == PropType.select && !view.filters.any((f) => f.prop == p.id)).firstOrNull ?? db.titleProp;
  return DbFilter(prop: p.id, op: opsFor(p.type).first);
}

final _colorNames = [
  tr('Blue', 'Azul'),
  tr('Pink', 'Rosa'),
  tr('Green', 'Verde'),
  tr('Orange', 'Naranja'),
  tr('Violet', 'Violeta'),
  tr('Teal', 'Turquesa'),
  tr('Yellow', 'Amarillo'),
  tr('Red', 'Rojo'),
  tr('Grey', 'Gris'),
];

String optionColorName(int i) => _colorNames[i];

class _Done extends StatelessWidget {
  const _Done(this.ctx);
  final BuildContext ctx;

  @override
  Widget build(BuildContext context) => SizedBox(width: double.infinity, child: Btn(tr('Done', 'Listo'), pill: true, primary: true, onTap: () => Navigator.pop(ctx)));
}

class DbIcon extends StatelessWidget {
  const DbIcon({super.key, required this.db, this.size = 28});
  final Database db;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: C.s6, borderRadius: BorderRadius.circular(size * .28)),
        alignment: Alignment.center,
        child: db.icon.isEmpty ? Icon(Ic.database, size: size * .5, color: C.text2) : Glyph(db.icon, size: size * .5, color: C.text2),
      );
}

void addRow(BuildContext context, Database db, DbView view, {String? group, DateTime? day, bool open = false}) {
  final r = db.addRow();
  final dp = db.prop(view.dateProp);
  if (day != null && dp != null) r.cells[dp.id] = dayKey(day);
  final gp = db.prop(view.groupProp);
  if (group != null && gp != null) r.cells[gp.id] = gp.type == PropType.check ? true : group;
  for (final f in view.filters) {
    final p = db.prop(f.prop);
    if (p == null || r.cells.containsKey(p.id)) continue;
    if (f.op == FilterOp.checked) r.cells[p.id] = true;
    if (f.op == FilterOp.equals && f.value != null && (p.type == PropType.select || p.type == PropType.number || p.type == PropType.date)) r.cells[p.id] = f.value;
    if (f.op == FilterOp.contains && f.value != null && p.type == PropType.multi) r.cells[p.id] = [f.value];
  }
  DbFocus.row = r.id;
  saveDb(db, r);
  if (open || view.kind != ViewKind.table || touchUI(context)) openRow(context, db, r);
}

abstract final class DbFocus {
  static String? row;
}

DbProp addStatusProp(Database db) {
  final p = db.addProp(PropType.select, name: tr('Status', 'Estado'));
  for (final (n, c) in [(tr('To do', 'Por hacer'), 8), (tr('Doing', 'En curso'), 0), (tr('Done', 'Hecho'), 2)]) {
    p.options.add(DbOption(id: dbId(), name: n, color: optionColors[c]));
  }
  return p;
}

Future<void> propMenu(BuildContext context, Database db, DbView view, DbProp p, Offset at) async {
  final title = p == db.titleProp;
  final r = await menuAt<Object>(context, at, [
    MenuOpt('rename', tr('Rename', 'Renombrar'), icon: Ic.pencil),
    if (!title)
      MenuOpt('type', '${tr('Type', 'Tipo')}: ${propTypeLabel(p.type)}', icon: propIcon(p.type), children: [
        for (final t in PropType.values) MenuOpt(t, propTypeLabel(t), icon: propIcon(t), selected: t == p.type),
      ]),
    if (p.type == PropType.select || p.type == PropType.multi) MenuOpt('options', tr('Edit options', 'Editar opciones'), icon: Ic.palette),
    MenuOpt('asc', tr('Sort ascending', 'Orden ascendente'), icon: Ic.arrowUp, divider: true, selected: view.sortProp == p.id && view.asc),
    MenuOpt('desc', tr('Sort descending', 'Orden descendente'), icon: Ic.arrowDown, selected: view.sortProp == p.id && !view.asc),
    if (view.sortProp == p.id) MenuOpt('unsort', tr('No sorting', 'Sin ordenar'), icon: Ic.x),
    MenuOpt('filter', tr('Filter by this', 'Filtrar por esto'), icon: Ic.funnel),
    if (!title) MenuOpt('hide', tr('Hide in this view', 'Ocultar en esta vista'), icon: Ic.eyeOff, divider: true),
    if (!title) MenuOpt('copy', tr('Duplicate', 'Duplicar'), icon: Ic.copy),
    if (!title) MenuOpt('delete', tr('Delete property', 'Borrar propiedad'), icon: Ic.trash2, danger: true),
  ], title: p.name);
  if (r == null || !context.mounted) return;
  switch (r) {
    case final PropType t:
      if (t == p.type) return;
      return withUndo(context, db, tr('«${p.name}» is now ${propTypeLabel(t).toLowerCase()}', '«${p.name}» ahora es ${propTypeLabel(t).toLowerCase()}'), () => db.changeType(p, t));
    case 'rename':
      final n = await askText(context, tr('Rename property', 'Renombrar propiedad'), initial: p.name);
      if (n == null || n.isEmpty) return;
      p.name = n;
    case 'options':
      await editOptions(context, db, p);
    case 'asc' || 'desc':
      view.sortProp = p.id;
      view.asc = r == 'asc';
    case 'unsort':
      view.sortProp = null;
    case 'filter':
      if (!view.filters.any((f) => f.prop == p.id)) view.filters.add(DbFilter(prop: p.id, op: opsFor(p.type).first));
      return editFilters(context, db, view);
    case 'hide':
      view.hidden.add(p.id);
    case 'copy':
      final c = DbProp(id: dbId(), name: tr('${p.name} (copy)', '${p.name} (copia)'), type: p.type, options: [for (final o in p.options) DbOption.fromJson(o.toJson())]);
      db.props.insert(db.props.indexOf(p) + 1, c);
      for (final row in db.rows) {
        final v = row.cells[p.id];
        if (v != null) row.cells.addAll(copyCells({c.id: v}));
      }
    case 'delete':
      return withUndo(context, db, tr('«${p.name}» deleted', '«${p.name}» borrada'), () => db.removeProp(p));
  }
  saveDb(db);
}

Future<void> addProp(BuildContext context, Database db, DbView view, Offset at) async {
  final t = await menuAt<PropType>(context, at, [for (final t in PropType.values) MenuOpt(t, propTypeLabel(t), icon: propIcon(t))], title: tr('New property', 'Nueva propiedad'));
  if (t == null || !context.mounted) return;
  final n = await askText(context, tr('New property', 'Nueva propiedad'), initial: propTypeLabel(t), ok: tr('Add', 'Añadir'));
  if (n == null) return;
  db.addProp(t, name: n.isEmpty ? propTypeLabel(t) : n);
  saveDb(db);
}

Future<void> editOptions(BuildContext context, Database db, DbProp p) async {
  final ctrls = {for (final o in p.options) o.id: TextEditingController(text: o.name)};
  final add = TextEditingController();
  await showSqDialog<void>(
    context,
    width: 420,
    scroll: true,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      void create() {
        final t = add.text.trim();
        if (t.isEmpty) return;
        final o = optionFor(p, t);
        ctrls[o.id] ??= TextEditingController(text: o.name);
        add.clear();
        saveDb(db);
        set(() {});
      }

      return Padding(
        padding: const EdgeInsets.all(Sp.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(p.name, style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
          const SizedBox(height: Sp.lg),
          for (final o in [...p.options])
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                Builder(
                  builder: (bc) => Hover(
                    r: R.pill,
                    padding: const EdgeInsets.all(7),
                    onTap: () async {
                      final c = await menuAt<int>(bc, belowOf(bc), [
                        for (final (i, c) in optionColors.indexed) MenuOpt(c, _colorNames[i], icon: Ic.dot, color: Color(c), selected: c == o.color),
                      ]);
                      if (c == null) return;
                      o.color = c;
                      saveDb(db);
                      set(() {});
                    },
                    builder: (_) => Container(width: 14, height: 14, decoration: BoxDecoration(color: Color(o.color), shape: BoxShape.circle)),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Field(
                    controller: ctrls[o.id],
                    dense: true,
                    onChanged: (t) {
                      o.name = t;
                      saveDb(db);
                    },
                  ),
                ),
                SizedBox(
                  width: 34,
                  child: Text('${db.rows.where((r) => r.cells[p.id] == o.id || (r.cells[p.id] is List && (r.cells[p.id]! as List).contains(o.id))).length}',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.dim, fontFeatures: [FontFeature.tabularFigures()])),
                ),
                IconBtn(Ic.x, size: 30, iconSize: 15, tip: tr('Delete', 'Borrar'), onTap: () {
                  p.options.remove(o);
                  for (final r in db.rows) {
                    final v = r.cells[p.id];
                    if (v == o.id) r.cells.remove(p.id);
                    if (v is List) {
                      v.remove(o.id);
                      if (v.isEmpty) r.cells.remove(p.id);
                    }
                  }
                  saveDb(db);
                  set(() {});
                }),
              ]),
            ),
          const SizedBox(height: 4),
          Field(controller: add, hint: tr('New option', 'Nueva opción'), icon: Ic.plus, dense: true, autofocus: p.options.isEmpty, onSubmit: (_) => create()),
          const SizedBox(height: Sp.xl),
          _Done(ctx),
        ]),
      );
    }),
  );
  Future.delayed(Mo.slow + const Duration(milliseconds: 200), () {
    for (final c in [...ctrls.values, add]) {
      c.dispose();
    }
  });
}

Future<void> editProps(BuildContext context, Database db, DbView view) => showSqDialog<void>(
      context,
      width: 420,
      scroll: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        return Padding(
          padding: const EdgeInsets.all(Sp.xl),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Properties', 'Propiedades'), style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
            const SizedBox(height: 4),
            Text(tr('What this view shows. Drag to reorder.', 'Lo que muestra esta vista. Arrastra para reordenar.'), style: TextStyle(fontSize: Fs.sm, color: C.faint)),
            const SizedBox(height: Sp.lg),
            ReorderableListView(
              shrinkWrap: true,
              buildDefaultDragHandles: false,
              physics: const NeverScrollableScrollPhysics(),
              onReorder: (a, b) {
                if (a == 0 || b == 0) return;
                db.moveProp(db.props[a], b);
                saveDb(db);
                set(() {});
              },
              children: [
                for (final (i, p) in db.props.indexed)
                  Builder(
                    key: ValueKey(p.id),
                    builder: (bc) {
                      final shown = !view.hidden.contains(p.id);
                      final row = SizedBox(
                        height: touchUI(bc) ? 46 : 38,
                        child: Row(children: [
                          SizedBox(width: 15, child: i == 0 ? null : Icon(Ic.mDragIndicator, size: 15, color: C.dim)),
                          const SizedBox(width: 10),
                          Icon(propIcon(p.type), size: 15, color: C.faint),
                          const SizedBox(width: 8),
                          Expanded(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTapUp: (d) async {
                                await propMenu(bc, db, view, p, d.globalPosition);
                                set(() {});
                              },
                              child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: shown ? C.text : C.dim)),
                            ),
                          ),
                          if (i > 0)
                            IconBtn(shown ? Ic.eye : Ic.eyeOff, size: 30, iconSize: 15, color: shown ? C.text2 : C.dim, tip: shown ? tr('Hide', 'Ocultar') : tr('Show', 'Mostrar'), onTap: () {
                              shown ? view.hidden.add(p.id) : view.hidden.remove(p.id);
                              saveDb(db);
                              set(() {});
                            }),
                        ]),
                      );
                      return i == 0 ? row : ReorderableDragStartListener(index: i, child: row);
                    },
                  ),
              ],
            ),
            const SizedBox(height: Sp.sm),
            Builder(
              builder: (bc) => Align(
                alignment: Alignment.centerLeft,
                child: Btn(tr('Add property', 'Añadir propiedad'), icon: Ic.plus, ghost: true, dense: true, onTap: () async {
                  final b = bc.findRenderObject() as RenderBox;
                  await addProp(bc, db, view, b.localToGlobal(Offset(0, b.size.height)));
                  set(() {});
                }),
              ),
            ),
            const SizedBox(height: Sp.xl),
            _Done(ctx),
          ]),
        );
      }),
    );

Future<void> editFilters(BuildContext context, Database db, DbView view) async {
  final ctrls = <DbFilter, TextEditingController>{};
  TextEditingController ctrl(DbFilter f) => ctrls[f] ??= TextEditingController(text: f.value is String || f.value is num ? '${f.value}' : '');
  if (view.filters.isEmpty) view.filters.add(freshFilter(db, view));
  await showSqDialog<void>(
    context,
    width: 600,
    scroll: true,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      void changed() {
        saveDb(db);
        set(() {});
      }

      Widget pill(String label, Future<void> Function(Offset at) onTap, {IconData? icon}) => Builder(
            builder: (bc) => Hover(
              r: R.pill,
              color: C.s7,
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: touchUI(bc) ? 12 : 7),
              onTap: () {
                onTap(belowOf(bc));
              },
              builder: (_) => Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[Icon(icon, size: 13, color: C.faint), const SizedBox(width: 6)],
                Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text2))),
                const SizedBox(width: 4),
                Icon(Ic.mExpandMoreRounded, size: 14, color: C.faint),
              ]),
            ),
          );

      Widget value(DbFilter f, DbProp p) {
        if (!opNeedsValue(f.op)) return const SizedBox.shrink();
        switch (p.type) {
          case PropType.select:
          case PropType.multi:
            return pill(p.option(f.value)?.name ?? tr('Choose…', 'Elegir…'), (at) async {
              final o = await menuAt<String>(ctx, at, [for (final o in p.options) MenuOpt(o.id, o.name, icon: Ic.dot, color: Color(o.color), selected: o.id == f.value)]);
              if (o == null) return;
              f.value = o;
              changed();
            });
          case PropType.date:
            return pill(f.value is String ? dateLabel(f.value as String) : tr('Pick a date', 'Elegir fecha'), (at) async {
              final d = await pickDateSq(context: ctx, initialDate: DateTime.tryParse('${f.value}'), firstDate: DateTime(1900), lastDate: DateTime(2200));
              if (d == null) return;
              f.value = DateFormat('yyyy-MM-dd').format(d);
              changed();
            }, icon: Ic.calendar);
          default:
            final num = p.type == PropType.number || p.type == PropType.progress || p.type == PropType.rating;
            return Field(
              controller: ctrl(f),
              hint: tr('Value', 'Valor'),
              dense: true,
              keyboard: num ? const TextInputType.numberWithOptions(decimal: true, signed: true) : null,
              onChanged: (t) {
                f.value = num ? (double.tryParse(t.replaceAll(',', '.'))) : t;
                saveDb(db);
              },
            );
        }
      }

      final phone = MediaQuery.sizeOf(ctx).width < 600;
      Widget line(List<Widget> head, Widget? value, Widget remove) => phone
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [Expanded(child: Row(children: head)), remove]),
              if (value != null) Padding(padding: const EdgeInsets.only(top: 6), child: Align(alignment: Alignment.centerLeft, child: value)),
            ])
          : Row(children: [...head, const SizedBox(width: 6), Expanded(flex: 4, child: value == null ? const SizedBox.shrink() : Align(alignment: Alignment.centerLeft, child: value)), remove]);

      return Padding(
        padding: const EdgeInsets.all(Sp.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Filters', 'Filtros'), style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
          const SizedBox(height: 4),
          Text(tr('Rows must match all of them.', 'Las filas tienen que cumplirlos todos.'), style: TextStyle(fontSize: Fs.sm, color: C.faint)),
          const SizedBox(height: Sp.lg),
          if (view.filters.isEmpty) Padding(padding: const EdgeInsets.only(bottom: Sp.md), child: Text(tr('No filters: every row shows.', 'Sin filtros: se ven todas las filas.'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.dim))),
          for (final f in [...view.filters])
            if (db.prop(f.prop) case final p?)
              Padding(
                key: ObjectKey(f),
                padding: EdgeInsets.only(bottom: phone ? Sp.md : Sp.sm),
                child: line([
                  Flexible(
                    flex: 3,
                    child: pill(p.name, (at) async {
                      final np = await menuAt<DbProp>(ctx, at, [for (final x in db.props) MenuOpt(x, x.name, icon: propIcon(x.type), selected: x == p)]);
                      if (np == null || np == p) return;
                      f.prop = np.id;
                      f.op = opsFor(np.type).first;
                      f.value = null;
                      ctrls.remove(f)?.dispose();
                      changed();
                    }, icon: propIcon(p.type)),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    flex: 3,
                    child: pill(filterOpLabel(f.op), (at) async {
                      final o = await menuAt<FilterOp>(ctx, at, [for (final o in opsFor(p.type)) MenuOpt(o, filterOpLabel(o), selected: o == f.op)]);
                      if (o == null) return;
                      f.op = o;
                      changed();
                    }),
                  ),
                ], !opNeedsValue(f.op) ? null : value(f, p),
                  IconBtn(Ic.x, size: 30, iconSize: 15, tip: tr('Remove', 'Quitar'), onTap: () {
                    view.filters.remove(f);
                    changed();
                  }),
                ),
              ),
          Align(
            alignment: Alignment.centerLeft,
            child: Btn(tr('Add filter', 'Añadir filtro'), icon: Ic.plus, ghost: true, dense: true, onTap: () {
              view.filters.add(freshFilter(db, view));
              changed();
            }),
          ),
          const SizedBox(height: Sp.xl),
          _Done(ctx),
        ]),
      );
    }),
  );
  view.filters.removeWhere((f) => opNeedsValue(f.op) && (f.value == null || '${f.value}'.isEmpty));
  saveDb(db);
  for (final c in ctrls.values) {
    c.dispose();
  }
}

Future<void> openRow(BuildContext context, Database db, DbRow r, {List<DbRow>? among}) => showSqDialog<void>(
      context,
      width: 580,
      scroll: true,
      builder: (ctx) => _RowSheet(db: db, first: r, among: [for (final x in among ?? const <DbRow>[]) x.id], host: context),
    );

class _RowSheet extends StatefulWidget {
  const _RowSheet({required this.db, required this.first, required this.among, required this.host});
  final Database db;
  final DbRow first;
  final List<String> among;
  final BuildContext host;

  @override
  State<_RowSheet> createState() => _RowSheetState();
}

class _RowSheetState extends State<_RowSheet> {
  late DbRow _last = widget.first;
  late final _title = TextEditingController(text: _titleOf(widget.first));
  late final _fresh = _title.text.isEmpty;
  int _dir = 1;

  Database get db => widget.db;
  DbRow get r => _last = db.row(_last.id) ?? _last;
  String _titleOf(DbRow r) => '${r.cells[db.titleProp.id] ?? ''}';

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _step(int by) {
    final i = widget.among.indexOf(_last.id) + by;
    final next = i < 0 || i >= widget.among.length ? null : db.row(widget.among[i]);
    if (next == null) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _dir = by;
      _last = next;
      _title.text = _titleOf(next);
    });
  }

  Future<void> _firstCover(BuildContext bc) async {
    final at = belowOf(bc), p = db.addProp(PropType.image, name: tr('Cover', 'Portada'));
    saveDb(db);
    await coverMenu(context, db, r, p, at);
  }

  Future<void> _more(BuildContext bc) async {
    final v = await menuAt<String>(bc, belowOf(bc), [
      if (db.firstImage == null) MenuOpt('cover', tr('Add a cover', 'Poner portada'), icon: Ic.imagePlus),
      MenuOpt('copy', tr('Duplicate', 'Duplicar'), icon: Ic.copy),
      MenuOpt('delete', tr('Delete', 'Borrar'), icon: Ic.trash2, danger: true, divider: true),
    ]);
    if (v == null || !mounted) return;
    if (v == 'cover' && bc.mounted) return _firstCover(bc);
    if (v == 'copy') {
      final c = db.copyRow(r);
      saveDb(db);
      setState(() {
        _last = c;
        _title.text = _titleOf(c);
      });
      return;
    }
    final gone = r;
    Navigator.pop(context);
    if (widget.host.mounted) deleteRows(widget.host, db, [gone]);
  }

  Size _coverSize(DbRow r, bool phone) {
    final ratio = coverRatio(r.cells[db.firstImage?.id]) ?? (db.views.map((v) => v.shape).nonNulls.firstOrNull ?? CoverShape.tall).ratio;
    final wide = ratio > 1.1 ? (phone ? 150.0 : 210.0) : (phone ? 100.0 : 132.0);
    return Size(wide, wide / ratio);
  }

  Widget _head(DbRow r, bool phone, Widget title, List<Widget> near) {
    final p = db.firstImage;
    if (p == null) return title;
    final v = r.cells[p.id], has = v is Map;
    final size = _coverSize(r, phone);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Builder(
        builder: (bc) => Tooltip(
          message: has ? tr('Change the cover', 'Cambiar la portada') : tr('Choose, paste (Ctrl V) or drop an image', 'Elige, pega (Ctrl V) o suelta una imagen'),
          child: Pressable(
            onTap: () => coverMenu(bc, db, r, p, belowOf(bc), place: true),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: AnimatedContainer(
                duration: Mo.fast,
                width: size.width,
                height: size.height,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(color: C.s3, borderRadius: BorderRadius.circular(R.sm)),
                foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(R.sm), border: Border.all(color: _drop ? C.text2 : C.line, width: _drop ? 2 : 1)),
                child: has
                    ? CoverFace(value: v, tone: rowColor(db, r), seed: coverSeed(r), main: true)
                    : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(Ic.imagePlus, size: 22, color: C.muted),
                        const SizedBox(height: Sp.sm),
                        Padding(padding: const EdgeInsets.symmetric(horizontal: Sp.sm), child: Text(tr('Add a cover', 'Poner portada'), textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.muted))),
                      ]),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(width: Sp.lg),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.fromLTRB(6, Sp.xs, 0, Sp.sm), child: title),
          ...near,
        ]),
      ),
    ]);
  }

  bool _drop = false;

  Future<void> _paste() async {
    final p = db.firstImage, r = this.r;
    if (p == null || ((await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '').isNotEmpty || !mounted) return;
    await pasteCover(context, db, r, p, quiet: true);
  }

  Future<void> _dropped(List<DropItem> files) async {
    setState(() => _drop = false);
    final f = files.where((f) => isImageName(f.name)).firstOrNull;
    final v = f == null ? null : await keepImage(f.name, await f.readAsBytes());
    if (v == null || !mounted) return;
    setCover(context, db, r, db.firstImage ?? db.addProp(PropType.image, name: tr('Cover', 'Portada')), v);
  }

  Widget _takes(Widget child) => !isDesktop
      ? child
      : DropTarget(
          onDragEntered: (_) => setState(() => _drop = true),
          onDragExited: (_) => setState(() => _drop = false),
          onDragDone: (d) => _dropped(d.files),
          child: Actions(
            actions: {PasteTextIntent: _PasteImage(_paste)},
            child: Focus(autofocus: !_fresh, child: child),
          ),
        );

  @override
  Widget build(BuildContext context) => _takes(ListenableBuilder(
        listenable: Vault.instance,
        builder: (context, _) {
          final r = this.r;
          final phone = MediaQuery.sizeOf(context).width < 600;
          final at = widget.among.indexOf(r.id), n = widget.among.length;
          final view = db.views.first;
          final lines = [for (final p in db.props.skip(1)) if (p != db.firstImage) p];
          final near = db.firstImage == null || phone ? 0 : ((_coverSize(r, phone).height - 48) / 38).round().clamp(0, lines.length);
          return CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): () => _step(-1),
              const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): () => _step(1),
            },
            child: Padding(
              padding: EdgeInsets.fromLTRB(phone ? Sp.lg : Sp.xl, phone ? Sp.sm : Sp.lg, phone ? Sp.lg : Sp.xl, phone ? Sp.lg : Sp.xl),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  DbIcon(db: db, size: 22),
                  const SizedBox(width: Sp.sm),
                  Expanded(child: Text(db.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint))),
                  if (n > 1 && at >= 0) ...[
                    Text('${at + 1} / $n', style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.dim, fontFeatures: [FontFeature.tabularFigures()])),
                    const SizedBox(width: 4),
                    IconBtn(Ic.chevronUp, size: 28, iconSize: 15, tip: tr('Previous (Alt+↑)', 'Anterior (Alt+↑)'), onTap: at > 0 ? () => _step(-1) : null),
                    IconBtn(Ic.chevronDown, size: 28, iconSize: 15, tip: tr('Next (Alt+↓)', 'Siguiente (Alt+↓)'), onTap: at < n - 1 ? () => _step(1) : null),
                  ],
                  Builder(builder: (bc) => IconBtn(Ic.ellipsis, size: 28, iconSize: 15, tip: tr('More', 'Más'), onTap: () => _more(bc))),
                ]),
                const SizedBox(height: Sp.md),
                AnimatedSwitcher(
                  duration: reduceMotion ? Duration.zero : Mo.slow,
                  reverseDuration: const Duration(milliseconds: 1),
                  switchInCurve: Mo.enter,
                  transitionBuilder: (w, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: Offset(0, .04 * _dir), end: Offset.zero).animate(a), child: w)),
                  child: Column(key: ValueKey(r.id), crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                    _head(r, phone, TextField(
                      controller: _title,
                      autofocus: _fresh,
                      maxLines: null,
                      onChanged: (t) {
                        t.trim().isEmpty ? r.cells.remove(db.titleProp.id) : r.cells[db.titleProp.id] = t;
                        saveDb(db, r);
                      },
                      style: TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.5, height: 1.2),
                      cursorColor: C.text,
                      decoration: InputDecoration(isDense: true, filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, contentPadding: EdgeInsets.zero, hintText: tr('Untitled', 'Sin título'), hintStyle: TextStyle(color: C.dim)),
                    ), [for (final p in lines.take(near)) _PropLine(db: db, view: view, prop: p, row: r, phone: true)]),
                    const SizedBox(height: Sp.lg),
                    for (final p in lines.skip(near)) _PropLine(db: db, view: view, prop: p, row: r, phone: phone),
                  ]),
                ),
                const SizedBox(height: Sp.xs),
                Builder(
                  builder: (bc) => Align(
                    alignment: Alignment.centerLeft,
                    child: Transform.translate(
                      offset: const Offset(-6, 0),
                      child: Wrap(spacing: Sp.xs, children: [
                        Btn(tr('Add property', 'Añadir propiedad'), icon: Ic.plus, ghost: true, dense: true, onTap: () => addProp(bc, db, view, belowOf(bc))),
                        if (db.firstImage == null) Btn(tr('Add a cover', 'Poner portada'), icon: Ic.imagePlus, ghost: true, dense: true, onTap: () => _firstCover(bc)),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(height: Sp.lg),
                _Done(context),
              ]),
            ),
          );
        },
      ));
}

class _PasteImage extends ContextAction<PasteTextIntent> {
  _PasteImage(this.also);
  final Future<void> Function() also;

  @override
  Object? invoke(PasteTextIntent intent, [BuildContext? context]) {
    also();
    return callingAction?.invoke(intent);
  }

  @override
  bool get isActionEnabled => true;
}

class _PropLine extends StatelessWidget {
  const _PropLine({required this.db, required this.view, required this.prop, required this.row, required this.phone});
  final Database db;
  final DbView view;
  final DbProp prop;
  final DbRow row;
  final bool phone;

  @override
  Widget build(BuildContext context) {
    final p = prop;
    final h = touchUI(context) ? 46.0 : 38.0;
    return Hover(
      r: R.sm,
      cursor: MouseCursor.defer,
      builder: (_) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: phone ? 120 : 160,
          height: h,
          child: Builder(
            builder: (bc) => Hover(
              r: R.sm,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              onTap: () => propMenu(bc, db, view, p, belowOf(bc)),
              builder: (_) => Row(children: [
                Icon(propIcon(p.type), size: 14, color: C.dim),
                const SizedBox(width: 8),
                Expanded(child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint))),
              ]),
            ),
          ),
        ),
        const SizedBox(width: Sp.sm),
        Expanded(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: h),
            child: DbCell(db: db, prop: p, row: row, wrap: true, padding: EdgeInsets.symmetric(horizontal: 6, vertical: p.type == PropType.text || p.type == PropType.multi ? 9 : 0), placeholder: tr('Empty', 'Vacío')),
          ),
        ),
      ]),
    );
  }
}

void deleteRows(BuildContext context, Database db, List<DbRow> rows) {
  final at = {for (final r in rows) if (db.rows.contains(r)) r: db.rows.indexOf(r)};
  if (at.isEmpty) return;
  db.rows.removeWhere(at.containsKey);
  saveDb(db);
  toast(context, at.length == 1 ? tr('Row deleted', 'Fila borrada') : tr('${at.length} rows deleted', '${at.length} filas borradas'), n: at.length, many: (n) => n == 1 ? tr('Row deleted', 'Fila borrada') : tr('$n rows deleted', '$n filas borradas'), onUndo: () {
    for (final e in at.entries.toList()..sort((a, b) => a.value.compareTo(b.value))) {
      db.rows.insert(min(e.value, db.rows.length), e.key);
    }
    saveDb(db);
  });
}

Future<void> rowMenu(BuildContext context, Database db, DbRow r, Offset at, {List<DbRow>? among, VoidCallback? onPick}) async {
  final v = await menuAt<String>(context, at, [
    MenuOpt('open', tr('Open', 'Abrir'), icon: Ic.maximize2),
    if (onPick != null) MenuOpt('pick', tr('Select', 'Elegir'), icon: Ic.circleCheck),
    MenuOpt('copy', tr('Duplicate', 'Duplicar'), icon: Ic.copy),
    MenuOpt('delete', tr('Delete', 'Borrar'), icon: Ic.trash2, danger: true, divider: true),
  ], title: db.rowTitle(r).isEmpty ? tr('Untitled', 'Sin título') : db.rowTitle(r));
  if (v == null || !context.mounted) return;
  switch (v) {
    case 'open':
      await openRow(context, db, r, among: among);
    case 'pick':
      onPick!();
    case 'copy':
      db.copyRow(r);
      saveDb(db);
    case 'delete':
      deleteRows(context, db, [r]);
  }
}
