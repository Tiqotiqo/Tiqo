import 'dart:convert';
import 'dart:math';

import 'package:file_picker/file_picker.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:solar_icons/solar_icons.dart';

import '../../app/back_layer.dart';
import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../app/nav_place.dart';
import '../../data/vault.dart';
import '../../logic/csv_db.dart';
import '../../mobile/m_kit.dart' show MRound;
import '../common.dart';
import '../empty.dart';
import '../glyph.dart';
import '../../logic/tiqo_context.dart';
import '../ai/ask_tiqo.dart';
import '../ai/tiqo_views.dart';
import '../kit.dart';
import 'db_actions.dart';
import 'db_calendar.dart';
import 'db_canvas.dart';
import 'db_card.dart';
import 'db_cells.dart';
import 'db_cover.dart';
import 'db_faces.dart';
import 'db_list.dart';
import 'db_table.dart';
import 'db_timeline.dart';

export 'db_actions.dart';

abstract final class DbNav {
  static final open = ValueNotifier<String?>(null);
}

void openDbPage(String id) {
  DbNav.open.value = id;
  Nav.instance.go(Dest.data);
}

String viewKindLabel(ViewKind k) => switch (k) {
      ViewKind.table => tr('Table', 'Tabla'),
      ViewKind.list => tr('List', 'Lista'),
      ViewKind.timeline => tr('Timeline', 'Cronograma'),
      ViewKind.board => tr('Board', 'Tablero'),
      ViewKind.gallery => tr('Gallery', 'Galería'),
      ViewKind.calendar => tr('Calendar', 'Calendario'),
      ViewKind.canvas => tr('Canvas', 'Lienzo'),
    };

IconData viewKindIcon(ViewKind k) => switch (k) {
      ViewKind.table => Ic.table,
      ViewKind.list => Ic.list,
      ViewKind.timeline => Ic.alignLeft,
      ViewKind.board => Ic.columns3,
      ViewKind.gallery => Ic.gallery,
      ViewKind.calendar => Ic.calendar,
      ViewKind.canvas => Ic.board,
    };

IconData templateIcon(String k) => switch (k) {
      'courses' => Ic.student,
      'readings' => Ic.file,
      'projects' => Ic.target,
      'vocabulary' => SolarIconsOutline.translation,
      'manga' => Ic.book2,
      'books' => Ic.book,
      'games' => SolarIconsOutline.gamepad,
      'music' => Ic.music,
      'watch' => SolarIconsOutline.videocamera,
      _ => Ic.gallery,
    };

Future<Database?> newDatabase(BuildContext context, {String? template}) async {
  final v = Vault.instance;
  if (template == null) {
    final how = await pickOneSq<String>(context, tr('Start from', 'Empezar desde'), [
      PickOpt('', tr('Blank', 'En blanco'), icon: Ic.plus),
      for (final t in dbTemplates) PickOpt(t, templateName(t), icon: templateIcon(t), sub: templateSays(t)),
      PickOpt('csv', tr('A CSV file…', 'Un archivo CSV…'), icon: Ic.fileSpreadsheet),
    ]);
    if (how == null || !context.mounted) return null;
    if (how == 'csv') return _fromCsv(context);
    if (how == 'collection') {
      final what = await pickOneSq<String>(context, tr('What do you want to keep?', '¿Qué quieres guardar?'), [for (final t in dbCollections) PickOpt(t, templateName(t), icon: templateIcon(t), sub: templateSays(t))]);
      if (what == null || !context.mounted) return null;
      template = what;
    } else if (how.isNotEmpty) {
      template = how;
    }
  }
  if (template != null) {
    final d = dbFromTemplate(template);
    v.saveDb(d);
    return d;
  }
  final name = await askText(context, tr('New database', 'Nueva base de datos'), hint: tr('Name: Courses, Recipes, Trips…', 'Nombre: Cursos, Recetas, Viajes…'), ok: tr('Create', 'Crear'));
  if (name == null) return null;
  return v.newDb(name: name.isEmpty ? tr('Untitled', 'Sin título') : name);
}

Future<Database?> _fromCsv(BuildContext context) async {
  try {
    final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['csv', 'tsv'], withData: true);
    final f = r?.files.single;
    if (f?.bytes == null) return null;
    final d = dbFromCsv(csvText(f!.bytes!), name: f.name.replaceAll(RegExp(r'\.(csv|tsv)$', caseSensitive: false), ''));
    if (d != null) {
      Vault.instance.saveDb(d);
      return d;
    }
  } catch (_) {}
  if (context.mounted) toast(context, tr('That file has no rows to import', 'Ese archivo no tiene filas que importar'), bad: true);
  return null;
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

class _DatabasesViewState extends State<DatabasesView> with OpensInside {
  @override
  Dest get section => Dest.data;

  @override
  String? takeAsked() {
    final id = DbNav.open.value;
    DbNav.open.value = null;
    return id;
  }

  String? get _open => inside;

  @override
  void initState() {
    super.initState();
    DbNav.open.addListener(_nav);
  }

  @override
  void dispose() {
    DbNav.open.removeListener(_nav);
    super.dispose();
  }

  void _nav() {
    final id = DbNav.open.value;
    if (id == null || !mounted || Nav.instance.dest != Dest.data) return;
    DbNav.open.value = null;
    openInside(id);
  }

  Future<void> _new({String? template}) async {
    final d = await newDatabase(context, template: template);
    if (d != null && mounted) openInside(d.id);
  }

  Future<void> _menu(Database d, Offset at) async {
    final r = await menuAt<String>(context, at, [
      MenuOpt('open', tr('Open', 'Abrir'), icon: Ic.maximize2),
      MenuOpt('ask', tr('Ask Tiqo', 'Pregúntale a Tiqo'), icon: Ic.chatAi),
      MenuOpt('rename', tr('Rename', 'Renombrar'), icon: Ic.pencil),
      MenuOpt('copy', tr('Duplicate', 'Duplicar'), icon: Ic.copy),
      MenuOpt('delete', tr('Delete', 'Borrar'), icon: Ic.trash2, danger: true, divider: true),
    ]);
    if (!mounted || r == null) return;
    switch (r) {
      case 'open':
        openInside(d.id);
      case 'ask':
        await askTiqo(context, view: dbTiqoView(d, d.views.first));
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
          onBack: closeInside,
          child: DbPage(db: open, onBack: closeInside, onMenu: widget.onMenu),
        ),
      );
    }
    final all = v.dbs.values.toList()..sort((a, b) => b.updated.compareTo(a.updated));
    final side = pageSide(context);
    final count = all.length == 1 ? tr('1 database', '1 base de datos') : tr('${all.length} databases', '${all.length} bases de datos');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FabClaim(onTap: _new),
      PageHead(
        title: tr('Databases', 'Bases de datos'),
        sub: all.isEmpty ? tr('Tables of anything, with your own columns', 'Tablas de lo que quieras, con tus propias columnas') : count,
        phoneSub: all.isEmpty ? tr('Tables with your own columns', 'Tablas con tus columnas') : null,
        onMenu: widget.onMenu,
        actions: [if (all.isNotEmpty) Btn(tr('New database', 'Nueva base de datos'), icon: Ic.plus, primary: true, onTap: _new)],
      ),
      Expanded(
        child: all.isEmpty
            ? EmptyHero(
                icon: Ic.database,
                title: tr('Your own databases', 'Tus propias bases de datos'),
                body: tr('Courses, recipes, trips, words to learn… Your own columns, seen as a table, a board or a calendar.',
                    'Cursos, recetas, viajes, palabras por aprender… Con tus columnas, y vista como tabla, tablero o calendario.'),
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
                          child: _DbCard(db: all[i], onTap: () => openInside(all[i].id), onMenu: (at) => _menu(all[i], at)),
                        ),
                ),
              ),
      ),
    ]);
  }
}

Color dbColor(Database db) => Color(listColors[db.id.codeUnits.fold(7, (a, c) => (a * 31 + c) & 0xffff) % 8]);

class _DbCard extends StatelessWidget {
  const _DbCard({required this.db, required this.onTap, required this.onMenu});
  final Database db;
  final VoidCallback onTap;
  final ValueChanged<Offset> onMenu;

  @override
  Widget build(BuildContext context) {
    final rest = db.props.where((p) => p.id != db.titleProp.id && p.type != PropType.url);
    final props = [db.titleProp, ?(rest.where((p) => p.type == PropType.select).firstOrNull ?? rest.firstOrNull)];
    final tint = dbColor(db);
    final rows = db.rows.take(3).toList();
    final art = db.firstImage, faces = art == null ? const <DbRow>[] : db.rows.where((r) => r.cells[art.id] is Map).take(4).toList();
    Widget line(List<Widget> cells, {bool last = false}) => Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: Sp.md),
          decoration: last ? null : BoxDecoration(border: Border(bottom: BorderSide(color: C.line))),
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
        hoverColor: C.light ? C.s6 : C.s4,
        padding: const EdgeInsets.all(Sp.sm),
        onTap: onTap,
        builder: (_) => LayoutBuilder(builder: (context, box) {
          final tight = box.maxWidth < 210;
          int? dot(DbRow r) => props.length < 2 || props[1].type != PropType.select ? null : props[1].options.where((o) => o.id == r.cells[props[1].id]).firstOrNull?.color;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: C.s1, borderRadius: BorderRadius.circular(R.sm)),
              child: faces.length > 2
                  ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      for (final (i, r) in faces.take(tight ? 2 : 4).indexed)
                        Expanded(child: Padding(padding: EdgeInsets.only(left: i == 0 ? 0 : 3), child: CoverFace(value: r.cells[art!.id], tone: rowColor(db, r), seed: coverSeed(r)))),
                    ])
                  : IgnorePointer(
                child: EdgeFade(
                  top: 0,
                  bottom: 24,
                  child: ListView(padding: EdgeInsets.zero, physics: const NeverScrollableScrollPhysics(), children: [
                    line([
                      for (final p in tight ? props.take(1) : props) Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.dim)),
                    ]),
                    for (final (i, r) in rows.indexed)
                      line(last: i == rows.length - 1, [
                        for (final (k, p) in (tight ? props.take(1) : props).indexed)
                          k == 0
                              ? _Dotted(tight ? dot(r) : null, Text(db.rowTitle(r).isEmpty ? tr('Untitled', 'Sin título') : db.rowTitle(r),
                                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.text2)))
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
              db.icon.isEmpty ? Icon(IcF.database, size: 16, color: C.tone(tint)) : Glyph(db.icon, size: 16, color: C.tone(tint)),
              const SizedBox(width: Sp.sm),
              Expanded(
                child: Text(db.name.isEmpty ? tr('Untitled', 'Sin título') : db.name,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text)),
              ),
              const SizedBox(width: Sp.sm),
              Tooltip(
                message: tr('Edited ${DateFormat.MMMd(Lang.code).format(db.updated)}', 'Editada el ${DateFormat.MMMd(Lang.code).format(db.updated)}'),
                child: Text(rowCount(db.rows.length), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
              ),
            ]),
          ),
        ]);
        }),
      ),
    );
  }
}

class _Dotted extends StatelessWidget {
  const _Dotted(this.color, this.child);
  final int? color;
  final Widget child;

  @override
  Widget build(BuildContext context) => color == null
      ? child
      : Row(children: [
          Container(width: 6, height: 6, decoration: BoxDecoration(color: Color(color!), shape: BoxShape.circle)),
          const SizedBox(width: Sp.sm),
          Flexible(child: child),
        ]);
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

  @override
  void initState() {
    super.initState();
    TiqoContext.show(this, () => dbTiqoView(db, db.view(_view)));
  }

  @override
  void dispose() {
    TiqoContext.hide(this);
    super.dispose();
  }

  Future<void> _menu(Offset at) async {
    final r = await menuAt<String>(context, at, [
      MenuOpt('ask', tr('Ask Tiqo', 'Pregúntale a Tiqo'), icon: Ic.chatAi),
      MenuOpt('rename', tr('Rename', 'Renombrar'), icon: Ic.pencil, divider: true),
      MenuOpt('icon', tr('Change icon', 'Cambiar icono'), icon: Ic.smiley),
      MenuOpt('copy', tr('Duplicate', 'Duplicar'), icon: Ic.copy),
      MenuOpt('md', tr('Copy as Markdown', 'Copiar como Markdown'), icon: Ic.clipboardCopy),
      MenuOpt('csv', tr('Export as CSV…', 'Exportar como CSV…'), icon: Ic.fileSpreadsheet),
      MenuOpt('delete', tr('Delete', 'Borrar'), icon: Ic.trash2, danger: true, divider: true),
    ]);
    if (!mounted || r == null) return;
    switch (r) {
      case 'ask':
        await askTiqo(context);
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
      case 'csv':
        final name = (db.name.isEmpty ? tr('Untitled', 'Sin título') : db.name).replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
        try {
          final to = await FilePicker.platform.saveFile(fileName: '$name.csv', bytes: utf8.encode(dbToCsv(db, db.view(_view))));
          if (to != null && mounted) toast(context, tr('Exported', 'Exportada'));
        } catch (_) {
          if (mounted) toast(context, tr('Couldn\'t export', 'No se pudo exportar'), bad: true);
        }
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
        leading: phone ? MRound(Ic.chevronLeft, tip: tr('Databases', 'Bases de datos'), onTap: widget.onBack) : Transform.translate(offset: const Offset(-9, 3), child: IconBtn(Ic.chevronLeft, tip: tr('Databases', 'Bases de datos'), onTap: widget.onBack)),
        actions: [
          Builder(builder: (bc) {
            void open() {
              final b = bc.findRenderObject() as RenderBox;
              _menu(b.localToGlobal(Offset(0, b.size.height + 4)));
            }

            return phone ? MRound(Ic.ellipsis, tip: tr('More', 'Más'), onTap: open) : IconBtn(Ic.ellipsis, tip: tr('More', 'Más'), onTap: open);
          }),
          if (!phone) ...[const SizedBox(width: Sp.sm), Btn(tr('New', 'Nueva'), icon: Ic.plus, primary: true, onTap: () => addRow(context, db, view))],
        ],
      ),
      DbToolbar(db: db, view: view, onView: (id) => setState(() => _view = id), onSearch: (q) => setState(() => _q = q)),
      Expanded(child: DbBody(db: db, view: view, query: _q)),
    ]);
  }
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

  static bool _dated(ViewKind k) => k == ViewKind.calendar || k == ViewKind.timeline;

  DbProp? get _firstDate => db.props.where((p) => p.type == PropType.date).firstOrNull;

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
      if (_dated(k)) v.dateProp ??= _firstDate?.id;
      if (k == ViewKind.timeline) v.endProp ??= guessEnd(db, v.dateProp)?.id;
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
    final v = DbView(id: dbId(), name: viewKindLabel(k), kind: k, groupProp: k == ViewKind.board ? db.props.where(groupable).firstOrNull?.id : null, dateProp: _dated(k) ? _firstDate?.id : null, endProp: k == ViewKind.timeline ? guessEnd(db, _firstDate?.id)?.id : null);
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

  Future<void> _date(BuildContext context, Offset at) async {
    final r = await menuAt<String>(context, at, [
      for (final p in db.props.where((p) => p.type == PropType.date)) MenuOpt(p.id, p.name, icon: propIcon(p.type), selected: (view.dateProp ?? _firstDate?.id) == p.id),
      MenuOpt('+', tr('New Date property', 'Nueva propiedad de fecha'), icon: Ic.plus, divider: _firstDate != null),
      if (view.kind == ViewKind.timeline && _firstDate != null) ...[
        for (final p in db.props.where((p) => p.type == PropType.date && p.id != (view.dateProp ?? _firstDate?.id)))
          MenuOpt('e:${p.id}', tr('Ends by ${p.name}', 'Termina según ${p.name}'), icon: propIcon(p.type), selected: view.endProp == p.id, divider: true),
        if (view.endProp != null) MenuOpt('e:', tr('No end date', 'Sin fecha de fin'), icon: Ic.x),
      ],
    ], title: view.kind == ViewKind.timeline ? tr('Starts by', 'Empieza según') : tr('Days by', 'Días según'));
    if (r == null || !context.mounted) return;
    if (r.startsWith('e:')) {
      view.endProp = r.length == 2 ? null : r.substring(2);
      saveDb(db);
      return;
    }
    if (view.endProp == r) view.endProp = null;
    view.dateProp = r == '+' ? db.addProp(PropType.date, name: tr('Date', 'Fecha')).id : r;
    saveDb(db);
  }

  Future<void> _covers(BuildContext context, Offset at) async {
    final on = db.coverOf(view), shape = view.shape ?? CoverShape.wide, gallery = view.kind == ViewKind.gallery;
    final or = gallery ? galleryWidth(DbView(id: '', name: '', shape: view.shape)) : (view.kind == ViewKind.canvas ? DbSpread.wide : 272.0);
    final now = cardWidth(view, or);
    final images = db.props.where((p) => p.type == PropType.image).toList();
    final r = await menuAt<Object>(context, at, [
      for (final p in images) MenuOpt(p.id, p.name, icon: propIcon(p.type), selected: on == p),
      if (images.isEmpty) MenuOpt('+', tr('Add covers', 'Añadir portadas'), icon: Ic.imagePlus) else MenuOpt('', tr('No covers', 'Sin portadas'), icon: Ic.eyeOff, selected: on == null),
      if (on != null)
        for (final s in CoverShape.values)
          MenuOpt(s, switch (s) { CoverShape.tall => tr('Upright, like a poster', 'De pie, como un póster'), CoverShape.wide => tr('Wide', 'Apaisadas'), CoverShape.square => tr('Square', 'Cuadradas') },
              icon: switch (s) { CoverShape.tall => SolarIconsOutline.smartphone, CoverShape.wide => SolarIconsOutline.galleryWide, CoverShape.square => SolarIconsOutline.gallery }, selected: s == shape, divider: s == CoverShape.values.first),
      if (view.kind != ViewKind.canvas)
        for (final (i, (k, name)) in [(.8, tr('Small cards', 'Fichas pequeñas')), (1.0, tr('Medium cards', 'Fichas medianas')), (1.35, tr('Large cards', 'Fichas grandes'))].indexed) MenuOpt(k, name, selected: (now / or - k).abs() < .05, divider: i == 0),
    ], title: tr('Cards', 'Fichas'));
    if (r == null) return;
    switch (r) {
      case final CoverShape s:
        view.shape = s;
      case final double k:
        k == 1 ? view.widths.remove('#card') : setCardWidth(view, or * k);
      case '+':
        view.cover = db.addProp(PropType.image, name: tr('Cover', 'Portada')).id;
        view.shape ??= gallery ? CoverShape.tall : null;
      case final String id:
        view.cover = id;
    }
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
    final side = compact ? 0.0 : pageSide(context);
    final tabs = [
      for (final v in db.views)
        Builder(
          builder: (bc) => Padding(
            padding: EdgeInsets.only(right: phone ? 6 : 2),
            child: TabChip(v.name, icon: viewKindIcon(v.kind), on: v.id == view.id, onTap: () => v.id == view.id ? _viewMenu(context, v, _below(bc)) : onView(v.id), onMenu: (at) => _viewMenu(context, v, at)),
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
      if (view.kind != ViewKind.canvas) const SizedBox(width: 4),
      if (view.kind != ViewKind.canvas) Builder(
        builder: (bc) => Btn(db.prop(view.sortProp)?.name ?? tr('Sort', 'Ordenar'),
            icon: view.sortProp == null ? Ic.sortIcon : (view.asc ? Ic.arrowUp : Ic.arrowDown), ghost: view.sortProp == null, dense: true, onTap: () => _sort(context, _below(bc))),
      ),
      if (view.kind == ViewKind.board) ...[
        const SizedBox(width: 4),
        Builder(builder: (bc) => Btn(db.prop(view.groupProp)?.name ?? tr('Group', 'Agrupar'), icon: Ic.columns3, ghost: true, dense: true, onTap: () => _group(context, _below(bc)))),
      ],
      if (const {ViewKind.board, ViewKind.gallery, ViewKind.canvas}.contains(view.kind)) ...[
        const SizedBox(width: 4),
        Builder(builder: (bc) => Btn(view.kind == ViewKind.gallery && db.firstImage == null ? tr('Add covers', 'Añadir portadas') : tr('Cards', 'Fichas'), icon: Ic.gallery, ghost: true, dense: true, onTap: () => _covers(context, _below(bc)))),
      ],
      if (_dated(view.kind)) ...[
        const SizedBox(width: 4),
        Builder(builder: (bc) => Btn((db.prop(view.dateProp) ?? _firstDate)?.name ?? tr('Date', 'Fecha'), icon: Ic.calendar, ghost: true, dense: true, onTap: () => _date(context, _below(bc)))),
      ],
      const SizedBox(width: 4),
      IconBtn(Ic.eye, size: 30, iconSize: 16, tip: tr('Properties', 'Propiedades'), onTap: () => editProps(context, db, view)),
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(phone ? 0 : side, 0, phone ? 0 : side, Sp.md),
      child: phone || compact
          ? EdgeFade(horizontal: true, top: 24, bottom: 40, child: SingleChildScrollView(scrollDirection: Axis.horizontal, padding: EdgeInsets.symmetric(horizontal: phone ? side : 0), child: Row(children: [...tabs, const SizedBox(width: Sp.sm), ...tools])))
          : Row(children: [
              Expanded(child: EdgeFade(horizontal: true, top: 24, bottom: 40, child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: tabs)))),
              const SizedBox(width: Sp.md),
              ...tools,
            ]),
    );
  }
}

bool cutsRows(ViewKind k) => const {ViewKind.table, ViewKind.list, ViewKind.gallery}.contains(k);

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
    final rows = limit == null || !cutsRows(view.kind) ? all : all.take(limit!).toList();
    final body = switch (view.kind) {
      ViewKind.table => DbTable(db: db, view: view, rows: rows, embedded: embedded, filtered: query.trim().isNotEmpty),
      ViewKind.list => DbList(db: db, view: view, rows: rows, embedded: embedded, filtered: query.trim().isNotEmpty),
      ViewKind.timeline => DbTimeline(db: db, view: view, rows: rows, embedded: embedded),
      ViewKind.board => DbBoard(db: db, view: view, rows: rows, embedded: embedded),
      ViewKind.gallery => DbGallery(db: db, view: view, rows: rows, embedded: embedded),
      ViewKind.calendar => DbCalendar(db: db, view: view, rows: rows, embedded: embedded),
      ViewKind.canvas => DbCanvas(key: ValueKey(view.id), db: db, view: view, rows: rows, embedded: embedded),
    };
    return embedded || !const {ViewKind.board, ViewKind.gallery, ViewKind.canvas}.contains(view.kind) ? body : CoverDrop(db: db, view: view, child: body);
  }
}
