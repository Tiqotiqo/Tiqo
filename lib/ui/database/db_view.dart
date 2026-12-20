import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/back_layer.dart';
import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../data/vault.dart';
import '../common.dart';
import '../empty.dart';
import '../glyph.dart';
import '../kit.dart';
import '../pickers.dart';
import 'db_cells.dart';

abstract final class DbNav {
  static final open = ValueNotifier<String?>(null);
}

void openDbPage(String id) {
  DbNav.open.value = id;
  Nav.instance.go(Dest.data);
}

String rowCount(int n) => n == 1 ? tr('1 row', '1 fila') : tr('$n rows', '$n filas');

String viewKindLabel(ViewKind k) => switch (k) {
      ViewKind.table => tr('Table', 'Tabla'),
      ViewKind.board => tr('Board', 'Tablero'),
      ViewKind.gallery => tr('Gallery', 'Galería'),
    };

IconData viewKindIcon(ViewKind k) => switch (k) {
      ViewKind.table => Ic.columns3,
      ViewKind.board => Ic.daysCols,
      ViewKind.gallery => Ic.gallery,
    };

Future<Database?> newDatabase(BuildContext context, {String? template}) async {
  final v = Vault.instance;
  if (template != null) {
    final d = dbFromTemplate(template);
    v.saveDb(d);
    return d;
  }
  final name = await askText(context, tr('New database', 'Nueva base de datos'), hint: tr('Name: Courses, Recipes, Trips…', 'Nombre: Cursos, Recetas, Viajes…'), ok: tr('Create', 'Crear'));
  if (name == null) return null;
  return v.newDb(name: name.isEmpty ? tr('Untitled', 'Sin título') : name);
}

Future<void> deleteDatabase(BuildContext context, Database d) async {
  Vault.instance.deleteDb(d);
  toast(context, tr('«${d.name}» deleted', '«${d.name}» borrada'), onUndo: () => Vault.instance.restoreDb(d));
}

class DatabasesView extends StatefulWidget {
  const DatabasesView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  State<DatabasesView> createState() => _DatabasesViewState();
}

class _DatabasesViewState extends State<DatabasesView> {
  String? _open = DbNav.open.value;

  @override
  void initState() {
    super.initState();
    DbNav.open.value = null;
    DbNav.open.addListener(_nav);
  }

  @override
  void dispose() {
    DbNav.open.removeListener(_nav);
    super.dispose();
  }

  void _nav() {
    final id = DbNav.open.value;
    if (id == null || !mounted) return;
    setState(() => _open = id);
    DbNav.open.value = null;
  }

  Future<void> _new({String? template}) async {
    final d = await newDatabase(context, template: template);
    if (d != null && mounted) setState(() => _open = d.id);
  }

  Future<void> _menu(Database d, Offset at) async {
    final r = await menuAt<String>(context, at, [
      MenuOpt('open', tr('Open', 'Abrir'), icon: Ic.maximize2),
      MenuOpt('rename', tr('Rename', 'Renombrar'), icon: Ic.pencil),
      MenuOpt('copy', tr('Duplicate', 'Duplicar'), icon: Ic.copy),
      MenuOpt('delete', tr('Delete', 'Borrar'), icon: Ic.trash2, danger: true, divider: true),
    ]);
    if (!mounted || r == null) return;
    switch (r) {
      case 'open':
        setState(() => _open = d.id);
      case 'rename':
        await renameDb(context, d);
      case 'copy':
        duplicateDb(context, d);
      case 'delete':
        await deleteDatabase(context, d);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final open = _open == null ? null : v.dbs[_open];
    if (open != null) {
      return OpenZoom(
        key: ValueKey(open.id),
        child: BackLayer(
          hideDock: false,
          onBack: () => setState(() => _open = null),
          child: DbPage(db: open, onBack: () => setState(() => _open = null), onMenu: widget.onMenu),
        ),
      );
    }
    final all = v.dbs.values.toList()..sort((a, b) => b.updated.compareTo(a.updated));
    final wide = Nav.instance.wide;
    final side = wide ? Sp.xl + 2 : Sp.lg;
    final count = all.length == 1 ? tr('1 database', '1 base de datos') : tr('${all.length} databases', '${all.length} bases de datos');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FabClaim(onTap: _new),
      PageHead(
        title: tr('Databases', 'Bases de datos'),
        sub: all.isEmpty ? tr('Tables of anything, with your own columns', 'Tablas de lo que quieras, con tus propias columnas') : count,
        onMenu: widget.onMenu,
        actions: [if (all.isNotEmpty) Btn(tr('New database', 'Nueva base de datos'), icon: Ic.plus, primary: true, onTap: _new)],
      ),
      Expanded(
        child: all.isEmpty
            ? EmptyHero(
                icon: Ic.database,
                title: tr('Your own databases', 'Tus propias bases de datos'),
                body: tr('Courses, recipes, trips, words to learn… Pick the columns, then see it as a table, a board or a gallery. You can also put one inside a note with /database.',
                    'Cursos, recetas, viajes, palabras por aprender… Elige las columnas y míralo como tabla, tablero o galería. También puedes meterla en una nota con /base.'),
                action: tr('New database', 'Nueva base de datos'),
                onAction: _new,
                examples: [for (final t in dbTemplates) EmptyExample(templateName(t), () => _new(template: t))],
              )
            : EdgeFade(
                bottom: 0,
                child: GridView.builder(
                  padding: EdgeInsets.fromLTRB(side, Sp.xs, side, touchUI(context) ? 120 : Sp.xl),
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 340,
                    mainAxisSpacing: Sp.md,
                    crossAxisSpacing: Sp.md,
                    mainAxisExtent: 208 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.3),
                  ),
                  itemCount: all.length + 1,
                  itemBuilder: (_, i) => i == all.length
                      ? NewTile(label: tr('New database', 'Nueva base de datos'), onTap: _new)
                      : Entrance(
                          delay: Duration(milliseconds: min(i, 8) * 30),
                          child: _DbCard(db: all[i], onTap: () => setState(() => _open = all[i].id), onMenu: (at) => _menu(all[i], at)),
                        ),
                ),
              ),
      ),
    ]);
  }
}

class _DbCard extends StatelessWidget {
  const _DbCard({required this.db, required this.onTap, required this.onMenu});
  final Database db;
  final VoidCallback onTap;
  final ValueChanged<Offset> onMenu;

  @override
  Widget build(BuildContext context) {
    final props = [db.titleProp, ...db.props.where((p) => p.id != db.titleProp.id && p.type != PropType.url).take(1)];
    final rows = db.rows.take(3).toList();
    Widget line(List<Widget> cells, {bool last = false}) => Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: Sp.md),
          decoration: last ? null : const BoxDecoration(border: Border(bottom: BorderSide(color: C.line))),
          child: Row(children: [
            for (final (i, c) in cells.indexed) ...[if (i > 0) const SizedBox(width: Sp.md), Expanded(flex: i == 0 ? 3 : 2, child: Align(alignment: Alignment.centerLeft, child: c))],
          ]),
        );
    return GestureDetector(
      onSecondaryTapUp: (d) => onMenu(d.globalPosition),
      onLongPressStart: (d) => onMenu(d.globalPosition),
      child: Hover(
        r: R.lg,
        color: C.s3,
        hoverColor: C.s4,
        padding: const EdgeInsets.all(Sp.sm),
        onTap: onTap,
        builder: (_) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: C.s1, borderRadius: BorderRadius.circular(R.sm)),
              child: IgnorePointer(
                child: EdgeFade(
                  top: 0,
                  bottom: 24,
                  child: ListView(padding: EdgeInsets.zero, physics: const NeverScrollableScrollPhysics(), children: [
                    line([
                      for (final p in props) Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.dim)),
                    ]),
                    for (final (i, r) in rows.indexed)
                      line(last: i == rows.length - 1, [
                        for (final (k, p) in props.indexed)
                          k == 0
                              ? Text(db.rowTitle(r).isEmpty ? tr('Untitled', 'Sin título') : db.rowTitle(r),
                                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.text2))
                              : DbCellView(prop: p, value: r.cells[p.id]),
                      ]),
                  ]),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.sm, Sp.md, Sp.sm, Sp.xs),
            child: Row(children: [
              db.icon.isEmpty ? const Icon(Ic.database, size: 16, color: C.muted) : Glyph(db.icon, size: 16, color: C.muted),
              const SizedBox(width: Sp.sm),
              Expanded(
                child: Text(db.name.isEmpty ? tr('Untitled', 'Sin título') : db.name,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text)),
              ),
              const SizedBox(width: Sp.sm),
              Tooltip(
                message: tr('Edited ${DateFormat.MMMd(Lang.code).format(db.updated)}', 'Editada el ${DateFormat.MMMd(Lang.code).format(db.updated)}'),
                child: Text(rowCount(db.rows.length), style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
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

Future<void> renameDb(BuildContext context, Database d) async {
  final name = await askText(context, tr('Rename', 'Renombrar'), initial: d.name, hint: tr('Name', 'Nombre'));
  if (name == null || name.isEmpty) return;
  d.name = name;
  saveDb(d);
}

void duplicateDb(BuildContext context, Database d) {
  final copy = Database.fromJson({...d.toJson(), 'id': dbId(), 'name': tr('${d.name} (copy)', '${d.name} (copia)')});
  Vault.instance.saveDb(copy);
  toast(context, tr('Duplicated', 'Duplicada'));
}

class DbPage extends StatefulWidget {
  const DbPage({super.key, required this.db, required this.onBack, this.onMenu});
  final Database db;
  final VoidCallback onBack;
  final VoidCallback? onMenu;

  @override
  State<DbPage> createState() => _DbPageState();
}

class _DbPageState extends State<DbPage> {
  late String _view = widget.db.views.first.id;
  String _q = '';

  Database get db => widget.db;

  Future<void> _menu(Offset at) async {
    final r = await menuAt<String>(context, at, [
      MenuOpt('rename', tr('Rename', 'Renombrar'), icon: Ic.pencil),
      MenuOpt('icon', tr('Change icon', 'Cambiar icono'), icon: Ic.smiley),
      MenuOpt('copy', tr('Duplicate', 'Duplicar'), icon: Ic.copy),
      MenuOpt('md', tr('Copy as Markdown', 'Copiar como Markdown'), icon: Ic.clipboardCopy),
      MenuOpt('delete', tr('Delete', 'Borrar'), icon: Ic.trash2, danger: true, divider: true),
    ]);
    if (!mounted || r == null) return;
    switch (r) {
      case 'rename':
        await renameDb(context, db);
      case 'icon':
        final ic = await pickIcon(context, items: const [], value: db.icon);
        if (ic != null) {
          db.icon = ic;
          saveDb(db);
        }
      case 'copy':
        duplicateDb(context, db);
      case 'md':
        await Clipboard.setData(ClipboardData(text: dbMarkdown(db, db.view(_view))));
        if (mounted) toast(context, tr('Copied', 'Copiado'));
      case 'delete':
        widget.onBack();
        await deleteDatabase(context, db);
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<Vault>();
    final view = db.view(_view);
    final phone = MediaQuery.sizeOf(context).width < 600;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FabClaim(onTap: () => addRow(context, db, view)),
      PageHead(
        title: db.name.isEmpty ? tr('Untitled', 'Sin título') : db.name,
        sub: '${rowCount(db.rows.length)} · ${db.props.length == 1 ? tr('1 property', '1 propiedad') : tr('${db.props.length} properties', '${db.props.length} propiedades')}',
        leading: Padding(padding: const EdgeInsets.only(top: 4), child: IconBtn(Ic.chevronLeft, tip: tr('Databases', 'Bases de datos'), onTap: widget.onBack)),
        actions: [
          Builder(builder: (bc) => IconBtn(Ic.ellipsis, tip: tr('More', 'Más'), onTap: () {
                final b = bc.findRenderObject() as RenderBox;
                _menu(b.localToGlobal(Offset(0, b.size.height + 4)));
              })),
          if (!phone) ...[const SizedBox(width: Sp.sm), Btn(tr('New', 'Nueva'), icon: Ic.plus, primary: true, onTap: () => addRow(context, db, view))],
        ],
      ),
      DbToolbar(db: db, view: view, onView: (id) => setState(() => _view = id), onSearch: (q) => setState(() => _q = q)),
      Expanded(child: DbBody(db: db, view: view, query: _q)),
    ]);
  }
}

void addRow(BuildContext context, Database db, DbView view, {String? group, bool open = false}) {
  final r = db.addRow();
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

class DbToolbar extends StatelessWidget {
  const DbToolbar({super.key, required this.db, required this.view, required this.onView, this.onSearch, this.compact = false});
  final Database db;
  final DbView view;
  final ValueChanged<String> onView;
  final ValueChanged<String>? onSearch;
  final bool compact;

  Offset _below(BuildContext c) {
    final b = c.findRenderObject() as RenderBox;
    return b.localToGlobal(Offset(0, b.size.height + 4));
  }

  Future<void> _viewMenu(BuildContext context, DbView v, Offset at) async {
    final r = await menuAt<String>(context, at, [
      MenuOpt('rename', tr('Rename', 'Renombrar'), icon: Ic.pencil),
      for (final k in ViewKind.values) MenuOpt('k:${k.name}', viewKindLabel(k), icon: viewKindIcon(k), selected: v.kind == k, divider: k == ViewKind.table),
      MenuOpt('copy', tr('Duplicate', 'Duplicar'), icon: Ic.copy, divider: true),
      if (db.views.length > 1) MenuOpt('delete', tr('Delete view', 'Borrar vista'), icon: Ic.trash2, danger: true),
    ], title: v.name);
    if (r == null || !context.mounted) return;
    if (r == 'rename') {
      final n = await askText(context, tr('Rename view', 'Renombrar vista'), initial: v.name);
      if (n == null || n.isEmpty) return;
      v.name = n;
    } else if (r.startsWith('k:')) {
      final k = ViewKind.values.byName(r.substring(2));
      if (v.name == viewKindLabel(v.kind)) v.name = viewKindLabel(k);
      v.kind = k;
      if (k == ViewKind.board) v.groupProp ??= db.props.where(groupable).firstOrNull?.id;
    } else if (r == 'copy') {
      final c = DbView.fromJson({...v.toJson(), 'id': dbId(), 'name': tr('${v.name} (copy)', '${v.name} (copia)')});
      db.views.insert(db.views.indexOf(v) + 1, c);
      onView(c.id);
    } else if (r == 'delete') {
      db.views.remove(v);
      onView(db.views.first.id);
    }
    saveDb(db);
  }

  Future<void> _addView(BuildContext context, Offset at) async {
    final k = await menuAt<ViewKind>(context, at, [for (final k in ViewKind.values) MenuOpt(k, viewKindLabel(k), icon: viewKindIcon(k))], title: tr('New view', 'Nueva vista'));
    if (k == null) return;
    final v = DbView(id: dbId(), name: viewKindLabel(k), kind: k, groupProp: k == ViewKind.board ? db.props.where(groupable).firstOrNull?.id : null);
    db.views.add(v);
    saveDb(db);
    onView(v.id);
  }

  Future<void> _sort(BuildContext context, Offset at) async {
    final r = await menuAt<String>(context, at, [
      for (final p in db.props) MenuOpt('p:${p.id}', p.name, icon: propIcon(p.type), selected: view.sortProp == p.id),
      if (view.sortProp != null) ...[
        MenuOpt('asc', tr('Ascending', 'Ascendente'), icon: Ic.arrowUp, selected: view.asc, divider: true),
        MenuOpt('desc', tr('Descending', 'Descendente'), icon: Ic.arrowDown, selected: !view.asc),
        MenuOpt('none', tr('No sorting', 'Sin ordenar'), icon: Ic.x, divider: true),
      ],
    ], title: tr('Sort by', 'Ordenar por'));
    if (r == null) return;
    if (r.startsWith('p:')) view.sortProp = r.substring(2);
    if (r == 'asc') view.asc = true;
    if (r == 'desc') view.asc = false;
    if (r == 'none') view.sortProp = null;
    saveDb(db);
  }

  Future<void> _group(BuildContext context, Offset at) async {
    final r = await menuAt<String>(context, at, [
      for (final p in db.props.where(groupable)) MenuOpt(p.id, p.name, icon: propIcon(p.type), selected: view.groupProp == p.id),
      MenuOpt('+', tr('New Select property', 'Nueva propiedad de opción'), icon: Ic.plus, divider: db.props.any(groupable)),
    ], title: tr('Columns by', 'Columnas según'));
    if (r == null || !context.mounted) return;
    view.groupProp = r == '+' ? addStatusProp(db).id : r;
    saveDb(db);
  }

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < 600;
    final side = compact ? 0.0 : (phone ? Sp.lg : Sp.xl + 2);
    final tabs = [
      for (final v in db.views)
        Builder(
          builder: (bc) => GestureDetector(
            onSecondaryTapUp: (d) => _viewMenu(context, v, d.globalPosition),
            onLongPressStart: (d) => _viewMenu(context, v, d.globalPosition),
            child: Hover(
              r: R.sm,
              on: v.id == view.id,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              onTap: () => v.id == view.id ? _viewMenu(context, v, _below(bc)) : onView(v.id),
              builder: (_) => Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(viewKindIcon(v.kind), size: 14, color: v.id == view.id ? C.text : C.faint),
                const SizedBox(width: 6),
                Text(v.name, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: v.id == view.id ? C.text : C.faint)),
              ]),
            ),
          ),
        ),
      Builder(builder: (bc) => IconBtn(Ic.plus, size: 30, iconSize: 15, tip: tr('New view', 'Nueva vista'), onTap: () => _addView(context, _below(bc)))),
    ];
    final nf = view.filters.length;
    final tools = [
      if (onSearch != null && !phone) ...[
        SizedBox(width: 180, child: Field(hint: tr('Search', 'Buscar'), icon: Ic.search, dense: true, onChanged: onSearch)),
        const SizedBox(width: 6),
      ],
      Builder(
        builder: (bc) => Btn(nf == 0 ? tr('Filter', 'Filtrar') : (nf == 1 ? tr('1 filter', '1 filtro') : tr('$nf filters', '$nf filtros')),
            icon: Ic.funnel, ghost: nf == 0, dense: true, onTap: () => editFilters(context, db, view)),
      ),
      const SizedBox(width: 4),
      Builder(
        builder: (bc) => Btn(db.prop(view.sortProp)?.name ?? tr('Sort', 'Ordenar'),
            icon: view.sortProp == null ? Ic.sortIcon : (view.asc ? Ic.arrowUp : Ic.arrowDown), ghost: view.sortProp == null, dense: true, onTap: () => _sort(context, _below(bc))),
      ),
      if (view.kind == ViewKind.board) ...[
        const SizedBox(width: 4),
        Builder(builder: (bc) => Btn(db.prop(view.groupProp)?.name ?? tr('Group', 'Agrupar'), icon: Ic.daysCols, ghost: true, dense: true, onTap: () => _group(context, _below(bc)))),
      ],
      const SizedBox(width: 4),
      IconBtn(Ic.eye, size: 30, iconSize: 16, tip: tr('Properties', 'Propiedades'), onTap: () => editProps(context, db, view)),
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(side, 0, side - (compact ? 0 : 4), Sp.md),
      child: phone || compact
          ? SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [...tabs, const SizedBox(width: Sp.md), ...tools]))
          : Row(children: [
              Expanded(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: tabs))),
              const SizedBox(width: Sp.md),
              ...tools,
            ]),
    );
  }
}

DbProp addStatusProp(Database db) {
  final p = db.addProp(PropType.select, name: tr('Status', 'Estado'));
  for (final (n, c) in [(tr('To do', 'Por hacer'), 8), (tr('Doing', 'En curso'), 0), (tr('Done', 'Hecho'), 2)]) {
    p.options.add(DbOption(id: dbId(), name: n, color: optionColors[c]));
  }
  return p;
}

class DbBody extends StatelessWidget {
  const DbBody({super.key, required this.db, required this.view, this.query = '', this.embedded = false, this.limit});
  final Database db;
  final DbView view;
  final String query;
  final bool embedded;
  final int? limit;

  @override
  Widget build(BuildContext context) {
    final all = viewRows(db, view, query: query);
    final rows = limit == null || view.kind == ViewKind.board ? all : all.take(limit!).toList();
    return switch (view.kind) {
      ViewKind.table => DbTable(db: db, view: view, rows: rows, embedded: embedded),
      ViewKind.board => DbBoard(db: db, view: view, rows: rows, embedded: embedded),
      ViewKind.gallery => DbGallery(db: db, view: view, rows: rows, embedded: embedded),
    };
  }
}

Future<void> propMenu(BuildContext context, Database db, DbView view, DbProp p, Offset at) async {
  final title = p == db.titleProp;
  final r = await menuAt<String>(context, at, [
    MenuOpt('rename', tr('Rename', 'Renombrar'), icon: Ic.pencil),
    if (!title) MenuOpt('type', '${tr('Type', 'Tipo')}: ${propTypeLabel(p.type)}', icon: propIcon(p.type)),
    if (p.type == PropType.select || p.type == PropType.multi) MenuOpt('options', tr('Edit options', 'Editar opciones'), icon: Ic.palette),
    MenuOpt('asc', tr('Sort ascending', 'Orden ascendente'), icon: Ic.arrowUp, divider: true),
    MenuOpt('desc', tr('Sort descending', 'Orden descendente'), icon: Ic.arrowDown),
    if (!title) MenuOpt('hide', tr('Hide in this view', 'Ocultar en esta vista'), icon: Ic.eyeOff, divider: true),
    if (!title) MenuOpt('delete', tr('Delete property', 'Borrar propiedad'), icon: Ic.trash2, danger: true),
  ], title: p.name);
  if (r == null || !context.mounted) return;
  switch (r) {
    case 'rename':
      final n = await askText(context, tr('Rename property', 'Renombrar propiedad'), initial: p.name);
      if (n == null || n.isEmpty) return;
      p.name = n;
    case 'type':
      final t = await menuAt<PropType>(context, at, [for (final t in PropType.values) MenuOpt(t, propTypeLabel(t), icon: propIcon(t), selected: t == p.type)], title: tr('Type', 'Tipo'));
      if (t == null) return;
      db.changeType(p, t);
    case 'options':
      await editOptions(context, db, p);
    case 'asc' || 'desc':
      view.sortProp = p.id;
      view.asc = r == 'asc';
    case 'hide':
      view.hidden.add(p.id);
    case 'delete':
      final ok = await confirmSq(context, tr('Delete «${p.name}»?', '¿Borrar «${p.name}»?'), tr('Its values in every row are deleted too.', 'También se borran sus valores en todas las filas.'));
      if (!ok) return;
      db.removeProp(p);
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
          Text(p.name, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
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
                      final b = bc.findRenderObject() as RenderBox;
                      final c = await menuAt<int>(bc, b.localToGlobal(Offset(0, b.size.height + 4)), [
                        for (final c in optionColors) MenuOpt(c, '', icon: Ic.dot, color: Color(c), selected: c == o.color),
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
          SizedBox(width: double.infinity, child: Btn(tr('Done', 'Listo'), pill: true, primary: true, onTap: () => Navigator.pop(ctx))),
        ]),
      );
    }),
  );
  for (final c in ctrls.values) {
    c.dispose();
  }
  add.dispose();
}

Future<void> editProps(BuildContext context, Database db, DbView view) => showSqDialog<void>(
      context,
      width: 420,
      scroll: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        return Padding(
          padding: const EdgeInsets.all(Sp.xl),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Properties', 'Propiedades'), style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
            const SizedBox(height: 4),
            Text(tr('What this view shows. Drag to reorder.', 'Lo que muestra esta vista. Arrastra para reordenar.'), style: const TextStyle(fontSize: Fs.sm, color: C.faint)),
            const SizedBox(height: Sp.lg),
            ReorderableListView(
              shrinkWrap: true,
              buildDefaultDragHandles: false,
              physics: const NeverScrollableScrollPhysics(),
              onReorder: (a, b) {
                if (a == 0 || b == 0) return;
                if (b > a) b--;
                db.props.insert(max(1, b), db.props.removeAt(a));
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
                        height: 40,
                        child: Row(children: [
                          Icon(i == 0 ? Ic.lock : Ic.mDragIndicator, size: 15, color: C.dim),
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
            SizedBox(width: double.infinity, child: Btn(tr('Done', 'Listo'), pill: true, primary: true, onTap: () => Navigator.pop(ctx))),
          ]),
        );
      }),
    );

Future<void> editFilters(BuildContext context, Database db, DbView view) async {
  final ctrls = <DbFilter, TextEditingController>{};
  TextEditingController ctrl(DbFilter f) => ctrls[f] ??= TextEditingController(text: f.value is String || f.value is num ? '${f.value}' : '');
  if (view.filters.isEmpty) view.filters.add(DbFilter(prop: db.titleProp.id, op: FilterOp.contains));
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
              r: R.sm,
              color: C.s5,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              onTap: () {
                final b = bc.findRenderObject() as RenderBox;
                onTap(b.localToGlobal(Offset(0, b.size.height + 4)));
              },
              builder: (_) => Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[Icon(icon, size: 13, color: C.faint), const SizedBox(width: 6)],
                Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text2))),
                const SizedBox(width: 4),
                const Icon(Ic.mExpandMoreRounded, size: 14, color: C.faint),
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

      return Padding(
        padding: const EdgeInsets.all(Sp.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Filters', 'Filtros'), style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
          const SizedBox(height: 4),
          Text(tr('Rows must match all of them.', 'Las filas tienen que cumplirlos todos.'), style: const TextStyle(fontSize: Fs.sm, color: C.faint)),
          const SizedBox(height: Sp.lg),
          for (final f in [...view.filters])
            if (db.prop(f.prop) case final p?)
              Padding(
                padding: const EdgeInsets.only(bottom: Sp.sm),
                child: Row(children: [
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
                  const SizedBox(width: 6),
                  Expanded(flex: 4, child: value(f, p)),
                  IconBtn(Ic.x, size: 30, iconSize: 15, tip: tr('Remove', 'Quitar'), onTap: () {
                    view.filters.remove(f);
                    changed();
                  }),
                ]),
              ),
          Align(
            alignment: Alignment.centerLeft,
            child: Btn(tr('Add filter', 'Añadir filtro'), icon: Ic.plus, ghost: true, dense: true, onTap: () {
              view.filters.add(DbFilter(prop: db.titleProp.id, op: FilterOp.contains));
              changed();
            }),
          ),
          const SizedBox(height: Sp.xl),
          SizedBox(width: double.infinity, child: Btn(tr('Done', 'Listo'), pill: true, primary: true, onTap: () => Navigator.pop(ctx))),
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

Future<void> openRow(BuildContext context, Database db, DbRow r) async {
  final title = TextEditingController(text: '${r.cells[db.titleProp.id] ?? ''}');
  final fresh = title.text.isEmpty;
  await showSqDialog<void>(
    context,
    width: 560,
    scroll: true,
    builder: (ctx) => ListenableBuilder(
      listenable: Vault.instance,
      builder: (ctx, _) => Padding(
        padding: const EdgeInsets.all(Sp.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            DbIcon(db: db, size: 22),
            const SizedBox(width: Sp.sm),
            Expanded(child: Text(db.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint))),
          ]),
          const SizedBox(height: Sp.md),
          TextField(
            controller: title,
            autofocus: fresh,
            maxLines: null,
            onChanged: (t) {
              t.trim().isEmpty ? r.cells.remove(db.titleProp.id) : r.cells[db.titleProp.id] = t;
              saveDb(db, r);
            },
            style: const TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.5, height: 1.2),
            cursorColor: C.text,
            decoration: InputDecoration(isDense: true, filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, contentPadding: EdgeInsets.zero, hintText: tr('Untitled', 'Sin título'), hintStyle: const TextStyle(color: C.dim)),
          ),
          const SizedBox(height: Sp.lg),
          for (final p in db.props.skip(1))
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 38),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                  width: 150,
                  child: Builder(
                    builder: (bc) => Hover(
                      r: R.sm,
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
                      onTap: () {
                        final b = bc.findRenderObject() as RenderBox;
                        propMenu(bc, db, db.views.first, p, b.localToGlobal(Offset(0, b.size.height + 4)));
                      },
                      builder: (_) => Row(children: [
                        Icon(propIcon(p.type), size: 14, color: C.faint),
                        const SizedBox(width: 8),
                        Expanded(child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint))),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(width: Sp.sm),
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 38),
                    child: DbCell(db: db, prop: p, row: r, wrap: true, padding: const EdgeInsets.symmetric(horizontal: 6), placeholder: tr('Empty', 'Vacío')),
                  ),
                ),
              ]),
            ),
          const SizedBox(height: Sp.sm),
          Builder(
            builder: (bc) => Align(
              alignment: Alignment.centerLeft,
              child: Btn(tr('Add property', 'Añadir propiedad'), icon: Ic.plus, ghost: true, dense: true, onTap: () {
                final b = bc.findRenderObject() as RenderBox;
                addProp(bc, db, db.views.first, b.localToGlobal(Offset(0, b.size.height)));
              }),
            ),
          ),
          const SizedBox(height: Sp.xl),
          Row(children: [
            Expanded(
              child: Btn(tr('Delete', 'Borrar'), icon: Ic.trash2, pill: true, danger: true, onTap: () {
                Navigator.pop(ctx);
                deleteRow(context, db, r);
              }),
            ),
            const SizedBox(width: Sp.sm + 2),
            Expanded(child: Btn(tr('Done', 'Listo'), pill: true, primary: true, onTap: () => Navigator.pop(ctx))),
          ]),
        ]),
      ),
    ),
  );
  title.dispose();
}

void deleteRow(BuildContext context, Database db, DbRow r) {
  final i = db.rows.indexOf(r);
  if (i < 0) return;
  db.rows.removeAt(i);
  saveDb(db);
  toast(context, tr('Row deleted', 'Fila borrada'), onUndo: () {
    db.rows.insert(min(i, db.rows.length), r);
    saveDb(db);
  });
}

Future<void> rowMenu(BuildContext context, Database db, DbRow r, Offset at) async {
  final v = await menuAt<String>(context, at, [
    MenuOpt('open', tr('Open', 'Abrir'), icon: Ic.maximize2),
    MenuOpt('copy', tr('Duplicate', 'Duplicar'), icon: Ic.copy),
    MenuOpt('delete', tr('Delete', 'Borrar'), icon: Ic.trash2, danger: true, divider: true),
  ]);
  if (v == null || !context.mounted) return;
  switch (v) {
    case 'open':
      await openRow(context, db, r);
    case 'copy':
      final c = DbRow(id: dbId(), cells: {for (final e in r.cells.entries) e.key: e.value is List ? [...e.value as List] : e.value});
      db.rows.insert(db.rows.indexOf(r) + 1, c);
      saveDb(db);
    case 'delete':
      deleteRow(context, db, r);
  }
}

class DbTable extends StatefulWidget {
  const DbTable({super.key, required this.db, required this.view, required this.rows, this.embedded = false});
  final Database db;
  final DbView view;
  final List<DbRow> rows;
  final bool embedded;

  @override
  State<DbTable> createState() => _DbTableState();
}

class _DbTableState extends State<DbTable> {
  final _h = ScrollController();
  static const _gutter = 30.0;

  @override
  void dispose() {
    _h.dispose();
    super.dispose();
  }

  Database get db => widget.db;
  DbView get view => widget.view;

  double _w(DbProp p) => view.widths[p.id] ?? defaultWidth(p, p == db.titleProp);

  @override
  Widget build(BuildContext context) {
    final props = [for (final p in db.props) if (p == db.titleProp || !view.hidden.contains(p.id)) p];
    final touch = touchUI(context);
    final rowH = touch ? 44.0 : 36.0;
    final phone = MediaQuery.sizeOf(context).width < 600;
    final side = widget.embedded ? 0.0 : (phone ? Sp.lg : Sp.xl + 2);
    final total = _gutter + props.fold<double>(0, (a, p) => a + _w(p)) + 44;

    Widget header() => Container(
          height: 34,
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.line))),
          child: Row(children: [
            const SizedBox(width: _gutter),
            for (final p in props)
              SizedBox(
                width: _w(p),
                child: Stack(children: [
                  Positioned.fill(
                    child: Builder(
                      builder: (bc) => Hover(
                        r: R.xs,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        onTap: () {
                          final b = bc.findRenderObject() as RenderBox;
                          propMenu(context, db, view, p, b.localToGlobal(Offset(0, b.size.height + 2)));
                        },
                        builder: (_) => Row(children: [
                          Icon(propIcon(p.type), size: 13, color: C.dim),
                          const SizedBox(width: 6),
                          Expanded(child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint))),
                          if (view.sortProp == p.id) Icon(view.asc ? Ic.arrowUp : Ic.arrowDown, size: 12, color: C.faint),
                        ]),
                      ),
                    ),
                  ),
                  if (!touch)
                    Positioned(
                      right: 0,
                      top: 0,
                      bottom: 0,
                      width: 8,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.resizeColumn,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onHorizontalDragUpdate: (d) => setState(() => view.widths[p.id] = (_w(p) + d.delta.dx).clamp(80, 640)),
                          onHorizontalDragEnd: (_) => saveDb(db),
                          onDoubleTap: () {
                            view.widths.remove(p.id);
                            saveDb(db);
                          },
                        ),
                      ),
                    ),
                ]),
              ),
            Builder(
              builder: (bc) => IconBtn(Ic.plus, size: 30, iconSize: 15, tip: tr('Add property', 'Añadir propiedad'), onTap: () {
                final b = bc.findRenderObject() as RenderBox;
                addProp(context, db, view, b.localToGlobal(Offset(0, b.size.height + 2)));
              }),
            ),
          ]),
        );

    Widget newRow() => Hover(
          r: R.xs,
          padding: const EdgeInsets.only(left: _gutter + 10),
          onTap: () => addRow(context, db, view),
          builder: (_) => SizedBox(
            height: rowH,
            child: Row(children: [
              const Icon(Ic.plus, size: 14, color: C.dim),
              const SizedBox(width: 8),
              Text(tr('New', 'Nueva'), style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.dim)),
            ]),
          ),
        );

    final rows = [for (final r in widget.rows) _TableRow(key: ValueKey(r.id), db: db, row: r, props: props, width: _w, height: rowH, gutter: _gutter)];
    final count = Padding(
      padding: const EdgeInsets.only(left: _gutter + 10, top: Sp.xs),
      child: Text(widget.rows.length == db.rows.length ? rowCount(db.rows.length) : tr('${widget.rows.length} of ${db.rows.length}', '${widget.rows.length} de ${db.rows.length}'),
          style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.dim)),
    );

    if (widget.embedded) {
      return Scrollbar(
        controller: _h,
        child: SingleChildScrollView(
          controller: _h,
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: total,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [header(), ...rows, newRow()]),
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, c) => Scrollbar(
        controller: _h,
        child: SingleChildScrollView(
          controller: _h,
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: max(0, side - _gutter)),
          child: SizedBox(
            width: max(total, c.maxWidth - 2 * max(0, side - _gutter)),
            height: c.maxHeight,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              header(),
              Expanded(
                child: ListView(padding: EdgeInsets.only(bottom: touch ? 120 : Sp.xl), children: [...rows, newRow(), count]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _TableRow extends StatefulWidget {
  const _TableRow({super.key, required this.db, required this.row, required this.props, required this.width, required this.height, required this.gutter});
  final Database db;
  final DbRow row;
  final List<DbProp> props;
  final double Function(DbProp) width;
  final double height;
  final double gutter;

  @override
  State<_TableRow> createState() => _TableRowState();
}

class _TableRowState extends State<_TableRow> {
  bool _hover = false;
  late final bool _focus = DbFocus.row == widget.row.id;

  @override
  void initState() {
    super.initState();
    if (_focus) DbFocus.row = null;
  }

  @override
  Widget build(BuildContext context) {
    final db = widget.db, r = widget.row;
    final touch = touchUI(context);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onSecondaryTapUp: (d) => rowMenu(context, db, r, d.globalPosition),
        child: AnimatedContainer(
          duration: Mo.fast,
          height: widget.height,
          decoration: BoxDecoration(color: _hover ? C.hover : Colors.transparent, border: const Border(bottom: BorderSide(color: C.lineSoft))),
          child: Row(children: [
            SizedBox(
              width: widget.gutter,
              child: AnimatedOpacity(
                duration: Mo.fast,
                opacity: _hover || touch ? 1 : 0,
                child: IconBtn(touch ? Ic.chevronRight : Ic.maximize2, size: 24, iconSize: 13, color: C.faint, tip: tr('Open', 'Abrir'), onTap: () => openRow(context, db, r)),
              ),
            ),
            for (final p in widget.props)
              Container(
                width: widget.width(p),
                decoration: const BoxDecoration(border: Border(right: BorderSide(color: C.lineSoft))),
                child: DbCell(db: db, prop: p, row: r, title: p == db.titleProp, autofocus: _focus && p == db.titleProp),
              ),
          ]),
        ),
      ),
    );
  }
}

class _BoardCard extends StatelessWidget {
  const _BoardCard({required this.db, required this.view, required this.row, this.lifted = false});
  final Database db;
  final DbView view;
  final DbRow row;
  final bool lifted;

  @override
  Widget build(BuildContext context) {
    final props = [
      for (final p in db.props.skip(1))
        if (!view.hidden.contains(p.id) && p.id != view.groupProp && row.cells[p.id] != null && row.cells[p.id] != false) p,
    ].take(5);
    final t = db.rowTitle(row);
    return Container(
      padding: const EdgeInsets.fromLTRB(Sp.md, 10, Sp.md, Sp.md),
      decoration: sqBox(color: lifted ? C.s6 : C.s4, r: R.md, border: C.lineSoft),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(t.isEmpty ? tr('Untitled', 'Sin título') : t, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: t.isEmpty ? C.dim : C.text, height: 1.3)),
        for (final p in props) ...[
          const SizedBox(height: 7),
          p.type == PropType.check
              ? Row(children: [const DbCheck(on: true), const SizedBox(width: 6), Flexible(child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, color: C.faint)))])
              : DbCellView(prop: p, value: row.cells[p.id], wrap: true),
        ],
      ]),
    );
  }
}

class DbBoard extends StatefulWidget {
  const DbBoard({super.key, required this.db, required this.view, required this.rows, this.embedded = false});
  final Database db;
  final DbView view;
  final List<DbRow> rows;
  final bool embedded;

  @override
  State<DbBoard> createState() => _DbBoardState();
}

class _DbBoardState extends State<DbBoard> {
  final _h = ScrollController();
  String? _over;

  @override
  void dispose() {
    _h.dispose();
    super.dispose();
  }

  void _move(DbRow r, DbProp p, String? key) {
    if (key == null) {
      r.cells.remove(p.id);
    } else {
      r.cells[p.id] = p.type == PropType.check ? true : key;
    }
    saveDb(widget.db, r);
  }

  @override
  Widget build(BuildContext context) {
    final db = widget.db, view = widget.view;
    final p = db.prop(view.groupProp) ?? db.props.where(groupable).firstOrNull;
    final phone = MediaQuery.sizeOf(context).width < 600;
    final side = widget.embedded ? 0.0 : (phone ? Sp.lg : Sp.xl + 2);
    final touch = touchUI(context);
    if (p == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Sp.xl),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(tr('A board needs a Select property for its columns.', 'Un tablero necesita una propiedad de opción para sus columnas.'), textAlign: TextAlign.center, style: const TextStyle(fontSize: Fs.sm, color: C.faint)),
            const SizedBox(height: Sp.md),
            Btn(tr('Add Status', 'Añadir Estado'), icon: Ic.plus, onTap: () {
              view.groupProp = addStatusProp(db).id;
              saveDb(db);
            }),
          ]),
        ),
      );
    }
    final cols = groupRows(p, widget.rows);
    Widget column((String?, String, int, List<DbRow>) g) {
      final (key, label, color, rows) = g;
      final cards = [
        for (final r in widget.embedded ? rows.take(6) : rows)
          Padding(
            key: ValueKey(r.id),
            padding: const EdgeInsets.only(bottom: Sp.sm),
            child: LayoutBuilder(builder: (context, c) {
              final card = Pressable(onTap: () => openRow(context, db, r), child: _BoardCard(db: db, view: view, row: r));
              final feedback = Material(type: MaterialType.transparency, child: SizedBox(width: c.maxWidth, child: Transform.rotate(angle: .02, child: _BoardCard(db: db, view: view, row: r, lifted: true))));
              final ghost = Opacity(opacity: .3, child: _BoardCard(db: db, view: view, row: r));
              return GestureDetector(
                onSecondaryTapUp: (d) => rowMenu(context, db, r, d.globalPosition),
                child: touch
                    ? LongPressDraggable<DbRow>(data: r, feedback: feedback, childWhenDragging: ghost, child: card)
                    : Draggable<DbRow>(data: r, feedback: feedback, childWhenDragging: ghost, child: MouseRegion(cursor: SystemMouseCursors.click, child: card)),
              );
            }),
          ),
      ];
      return DragTarget<DbRow>(
        onWillAcceptWithDetails: (d) {
          setState(() => _over = key ?? '');
          return true;
        },
        onLeave: (_) => setState(() => _over = null),
        onAcceptWithDetails: (d) {
          setState(() => _over = null);
          _move(d.data, p, key);
        },
        builder: (context, cand, _) => AnimatedContainer(
          duration: Mo.fast,
          width: 272,
          margin: const EdgeInsets.only(right: Sp.md),
          padding: const EdgeInsets.fromLTRB(Sp.sm, Sp.sm, Sp.sm, 0),
          decoration: BoxDecoration(color: _over == (key ?? '') ? C.active : C.s2, borderRadius: BorderRadius.circular(R.lg)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: widget.embedded ? MainAxisSize.min : MainAxisSize.max, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 0, Sp.sm),
              child: Row(children: [
                Container(width: 8, height: 8, decoration: BoxDecoration(color: Color(color), shape: BoxShape.circle)),
                const SizedBox(width: 8),
                Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text))),
                const SizedBox(width: 6),
                Text('${rows.length}', style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
                const Spacer(),
                IconBtn(Ic.plus, size: 26, iconSize: 14, tip: tr('New', 'Nueva'), onTap: () => addRow(context, db, view, group: key)),
              ]),
            ),
            if (widget.embedded) ...[
              ...cards,
              if (rows.length > 6)
                Padding(
                  padding: const EdgeInsets.only(left: 6, bottom: Sp.sm),
                  child: Text(tr('${rows.length - 6} more', '${rows.length - 6} más'), style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
                ),
            ] else
              Expanded(child: ListView(padding: EdgeInsets.only(bottom: touch ? 120 : Sp.sm), children: cards)),
          ]),
        ),
      );
    }

    final list = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final g in cols) column(g)]);
    return Scrollbar(
      controller: _h,
      child: SingleChildScrollView(
        controller: _h,
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.fromLTRB(side, 0, side, widget.embedded ? Sp.sm : 0),
        child: widget.embedded ? list : LayoutBuilder(builder: (context, c) => SizedBox(height: c.maxHeight, child: list)),
      ),
    );
  }
}

class DbGallery extends StatelessWidget {
  const DbGallery({super.key, required this.db, required this.view, required this.rows, this.embedded = false});
  final Database db;
  final DbView view;
  final List<DbRow> rows;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < 600;
    final side = embedded ? 0.0 : (phone ? Sp.lg : Sp.xl + 2);
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.3);
    final grid = SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 260, mainAxisSpacing: Sp.md, crossAxisSpacing: Sp.md, mainAxisExtent: 168 * scale.toDouble());
    Widget item(int i) => i == rows.length
        ? NewTile(label: tr('New', 'Nueva'), onTap: () => addRow(context, db, view))
        : GestureDetector(
            onSecondaryTapUp: (d) => rowMenu(context, db, rows[i], d.globalPosition),
            onLongPressStart: (d) => rowMenu(context, db, rows[i], d.globalPosition),
            child: Pressable(onTap: () => openRow(context, db, rows[i]), child: ClipRect(child: _BoardCard(db: db, view: view, row: rows[i]))),
          );
    if (embedded) {
      return GridView.builder(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), gridDelegate: grid, itemCount: rows.length + 1, itemBuilder: (_, i) => item(i));
    }
    return GridView.builder(
      padding: EdgeInsets.fromLTRB(side, 0, side, touchUI(context) ? 120 : Sp.xl),
      gridDelegate: grid,
      itemCount: rows.length + 1,
      itemBuilder: (_, i) => item(i),
    );
  }
}
