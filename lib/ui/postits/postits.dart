import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../../logic/plain.dart';
import '../../mobile/m_sheet.dart';
import '../common.dart';
import '../kit.dart';
import 'postit_paper.dart';

export 'postit_paper.dart' show PostItTarget, PostItMark;

BuildContext _root(BuildContext c) => Nav.instance.navigatorKey.currentContext ?? c;

void deletePostIt(BuildContext context, PostIt p) {
  AppState.instance.deletePostIt(p);
  toast(_root(context), tr('Sticky note deleted', 'Post-it borrado'), undo: true);
}

Future<void> newPostIt(BuildContext context, {String? on}) => _edit(context, null, on);
Future<void> openPostIt(BuildContext context, PostIt p) => _edit(context, p.id, null);

Future<void> _edit(BuildContext context, String? id, String? on) => showSqDialog<void>(context, width: 372, builder: (_) => _Editor(id: id, on: on));

Future<void> postItMenu(BuildContext context, PostIt p, Offset at) async {
  final stuck = AppState.instance.placeName(p.on);
  final r = await menuAt<String>(context, at, [
    MenuOpt('edit', tr('Edit', 'Editar'), icon: Ic.pencil),
    MenuOpt('stick', tr('Stick on…', 'Pegar en…'), icon: Ic.pin),
    if (stuck != null) MenuOpt('off', tr('Unstick', 'Despegar'), icon: Ic.undo2),
    MenuOpt('delete', tr('Delete', 'Borrar'), icon: Ic.trash2, danger: true, divider: true),
  ], title: p.text.split('\n').first, sub: stuck);
  if (r == null || !context.mounted) return;
  switch (r) {
    case 'edit':
      openPostIt(context, p);
    case 'stick':
      final to = await pickPlace(context);
      if (to != null && context.mounted) stickAt(_root(context), p, to);
    case 'off':
      stickAt(_root(context), p, null);
    case 'delete':
      deletePostIt(context, p);
  }
}

class _Editor extends StatefulWidget {
  const _Editor({this.id, this.on});
  final String? id, on;

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  final s = AppState.instance;
  late String? _id = widget.id;
  late String? _on = _p?.on ?? widget.on;
  late int _tone = _p?.tone ?? s.setting<int>('postTone', 0).clamp(0, PostIt.tones - 1);
  late final _text = TextEditingController(text: _p?.text ?? '');
  late final _key = 'postit:${identityHashCode(this)}';

  PostIt? get _p => _id == null ? null : s.postIts[_id];

  void _save() {
    final t = _text.text.trim();
    final p = _p;
    if (p != null) {
      if (t.isNotEmpty && t != p.text) s.editPostIt(p, text: t);
    } else if (_id == null && t.isNotEmpty) {
      _id = s.addPostIt(t, tone: _tone, on: _on).id;
    }
  }

  @override
  void dispose() {
    closeSaves(_key);
    if (_text.text.trim().isEmpty && _p != null) s.whileClosing(() => s.deletePostIt(_p!));
    _text.dispose();
    super.dispose();
  }

  void _pick(int i) {
    haptic();
    setState(() => _tone = i);
    s.setSettingQuiet('postTone', i);
    if (_p != null) s.editPostIt(_p!, tone: i);
  }

  Future<void> _stick() async {
    final to = await pickPlace(context);
    if (to == null || !mounted) return;
    flushSaves(_key);
    if (_p != null) stickAt(_root(context), _p!, to);
    setState(() => _on = to);
  }

  @override
  Widget build(BuildContext context) {
    final where = s.placeName(_on);
    final touch = touchUI(context);
    final side = touch ? 34.0 : 24.0;
    return Padding(
      padding: const EdgeInsets.all(Sp.xl),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 232,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: reduceMotion ? 0 : 1, end: 0),
            duration: const Duration(milliseconds: 420),
            curve: Mo.settle,
            builder: (_, v, child) => Transform.rotate(angle: -.012 - .05 * v, child: PaperFace(tone: _tone, lift: .15 + .6 * v, padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.lg, Sp.lg, Sp.md), child: child!)),
            child: Material(
              type: MaterialType.transparency,
              child: TextField(
                controller: _text,
                autofocus: true,
                expands: true,
                maxLines: null,
                maxLength: 280,
                textAlignVertical: TextAlignVertical.top,
                cursorColor: postInk,
                style: const TextStyle(fontSize: Fs.xl, height: 1.3, fontWeight: FontWeight.w600, letterSpacing: -.3, color: postInk),
                decoration: InputDecoration(
                  counterText: '',
                  filled: false,
                  isCollapsed: true,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  hintText: tr('Something to remember', 'Algo que recordar'),
                  hintStyle: TextStyle(color: postInk.withValues(alpha: .62)),
                ),
                onChanged: (_) => saveSoon(_key, _save),
              ),
            ),
          ),
        ),
        const SizedBox(height: Sp.lg),
        Row(children: [
          for (var i = 0; i < PostIt.tones; i++)
            Semantics(
              button: true,
              selected: i == _tone,
              label: postToneName(i),
              child: Tooltip(
                message: postToneName(i),
                excludeFromSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _pick(i),
                  child: Padding(
                    padding: const EdgeInsets.only(right: Sp.sm),
                    child: SizedBox(
                      width: side,
                      height: touch ? 44 : 32,
                      child: AnimatedAlign(
                        duration: reduceMotion ? Duration.zero : Mo.base,
                        curve: Mo.settle,
                        alignment: i == _tone ? Alignment.topCenter : Alignment.bottomCenter,
                        child: Container(width: side, height: side, decoration: BoxDecoration(color: postTone(i), borderRadius: BorderRadius.circular(2), boxShadow: Sh.thumb)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          const Spacer(),
          if (_p != null)
            IconBtn(Ic.trash2, tip: tr('Delete', 'Borrar'), onTap: () {
              final p = _p!;
              Navigator.pop(context);
              _text.text = p.text;
              deletePostIt(context, p);
            }),
        ]),
        const SizedBox(height: Sp.md),
        Row(children: [
          Expanded(
            child: Hover(
              onTap: _stick,
              padding: const EdgeInsets.symmetric(vertical: Sp.sm),
              hoverColor: Colors.transparent,
              builder: (h) => Text.rich(
                TextSpan(children: [
                  TextSpan(text: where == null ? tr('In the tray. ', 'En la bandeja. ') : tr('On ', 'En '), style: TextStyle(color: C.muted)),
                  TextSpan(text: where ?? tr('Stick on…', 'Pegar en…'), style: TextStyle(fontWeight: FontWeight.w700, color: C.text, decoration: h ? TextDecoration.underline : null)),
                ]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500),
              ),
            ),
          ),
          const SizedBox(width: Sp.md),
          Btn(tr('Done', 'Listo'), primary: true, pill: true, onTap: () => Navigator.pop(context)),
        ]),
      ]),
    );
  }
}

Future<String?> pickPlace(BuildContext context) => showSqDialog<String>(context, width: 440, builder: (_) => const _Places());

class _Places extends StatefulWidget {
  const _Places();
  @override
  State<_Places> createState() => _PlacesState();
}

class _PlacesState extends State<_Places> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance, v = Vault.instance;
    final q = plain(_q);
    String or(String t) => t.trim().isEmpty ? tr('Untitled', 'Sin título') : t;
    List<(String, String, String)> cut(Iterable<(String, String, String)> l, int n) => [for (final x in l) if (q.isEmpty || plain('${x.$2} ${x.$3}').contains(q)) x].take(q.isEmpty ? n : 30).toList();
    final today = DateTime.now().subtract(const Duration(days: 1));
    final exams = [for (final x in v.subjects.values) for (final e in x.exams) if (q.isNotEmpty || e.date.isAfter(today)) (x, e)]..sort((a, b) => a.$2.date.compareTo(b.$2.date));
    final tasks = [for (final t in s.tasks.values) if (t.isOpen && !t.template && t.deletedAt == null) t]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final notes = v.notes.values.toList()..sort((a, b) => b.updated.compareTo(a.updated));
    final groups = [
      (tr('Subjects', 'Asignaturas'), Ic.student, cut([for (final x in v.subjects.values) ('s:${x.id}', or(x.name), '')], 8)),
      (tr('Exams', 'Exámenes'), Ic.exam, cut([for (final (x, e) in exams) ('e:${e.id}', or(e.title), x.name)], 5)),
      (tr('Tasks', 'Tareas'), Ic.squareCheck, cut([for (final t in tasks) ('t:${t.id}', or(t.title), s.listOf(t)?.name ?? '')], 8)),
      (tr('Notes', 'Notas'), Ic.notebook, cut([for (final n in notes) ('n:${n.id}', or(n.title), n.folder)], 5)),
    ];
    final touch = touchUI(context);
    return SqAlert(
      title: tr('Stick on…', 'Pegar en…'),
      child: SizedBox(
        height: 400,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Field(autofocus: !touch, hint: tr('Search', 'Buscar'), icon: Ic.search, onChanged: (x) => setState(() => _q = x)),
          const SizedBox(height: Sp.sm),
          Expanded(
            child: EdgeFade(
              child: ListView(padding: const EdgeInsets.only(bottom: Sp.lg), children: [
                if (groups.every((g) => g.$3.isEmpty)) Padding(padding: const EdgeInsets.all(Sp.xl), child: Text(tr('Nothing by that name', 'Nada con ese nombre'), textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.md, color: C.muted))),
                for (final (title, icon, rows) in groups)
                  if (rows.isNotEmpty) ...[
                    Padding(padding: const EdgeInsets.fromLTRB(Sp.sm + 2, Sp.md, 0, Sp.xs), child: Text(title, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.muted))),
                    for (final (place, name, sub) in rows)
                      Hover(
                        onTap: () => Navigator.pop(context, place),
                        r: R.sm,
                        padding: EdgeInsets.symmetric(horizontal: Sp.sm + 2, vertical: touch ? Sp.md : Sp.sm),
                        builder: (h) => Row(children: [
                          Icon(icon, size: 16, color: h ? C.text2 : C.faint),
                          const SizedBox(width: Sp.md),
                          Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: h ? C.text : C.text2))),
                          if (sub.isNotEmpty) ...[
                            const SizedBox(width: Sp.md),
                            ConstrainedBox(constraints: const BoxConstraints(maxWidth: 120), child: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: C.faint))),
                          ],
                        ]),
                      ),
                  ],
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

Widget _card(BuildContext context, PostIt p) => PostItCard(p, key: ValueKey('post-${p.id}'), onOpen: () => openPostIt(context, p), onMenu: (at) => postItMenu(context, p, at));

class PostItStrip extends StatelessWidget {
  const PostItStrip({super.key, required this.place, this.padding = const EdgeInsets.only(top: Sp.lg), this.row = false});
  final String place;
  final EdgeInsets padding;

  final bool row;

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: AppState.instance, builder: (context, _) => _strip(context));

  Widget _strip(BuildContext context) {
    final list = AppState.instance.postItsOn(place);
    return AnimatedSize(
      duration: reduceMotion ? Duration.zero : Mo.panel,
      curve: Mo.settle,
      alignment: Alignment.topLeft,
      clipBehavior: Clip.none,
      child: list.isEmpty
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: padding,
              child: row
                  ? SizedBox(
                      height: kPost + Sp.sm,
                      child: ListView.separated(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, itemCount: list.length, separatorBuilder: (_, _) => const SizedBox(width: Sp.md), itemBuilder: (c, i) => Align(alignment: Alignment.topLeft, child: _card(c, list[i]))),
                    )
                  : SizedBox(width: double.infinity, child: Wrap(spacing: Sp.md, runSpacing: Sp.md, children: [for (final p in list) _card(context, p)])),
            ),
    );
  }
}

abstract final class PostItTray {
  static final open = ValueNotifier(false);

  static final moved = ValueNotifier(Offset.zero);
  static Offset _shown = Offset.zero;

  static void show(BuildContext context) {
    if (mSheets(context)) {
      showMSheet<void>(context, builder: (_) => const Padding(padding: EdgeInsets.fromLTRB(Sp.lg, Sp.xs, Sp.lg, Sp.lg), child: _TrayBody(sheet: true)));
    } else {
      open.value = !open.value;
    }
  }
}

const _trayW = kPost * 2 + Sp.lg * 3 + 2;

Offset _inside(BuildContext context, Offset at, double panel) {
  final s = MediaQuery.sizeOf(context);
  final left = min(0.0, _trayW + Sp.xl * 2 + panel - s.width);
  return Offset(at.dx.clamp(left, panel), at.dy.clamp(min(0.0, 110 - s.height * .48), 0));
}

class PostItLayer extends StatelessWidget {
  const PostItLayer({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        child,
        ValueListenableBuilder<bool>(
          valueListenable: PostItTray.open,
          builder: (context, on, _) {
            if (mSheets(context)) return const SizedBox.shrink();
            final win = MediaQuery.sizeOf(context).width;
            final studio = context.select<AppState, dynamic>((s) => s.setting('layout', 'studio')) == 'studio';
            final task = context.select<Nav, bool>((n) => n.openTask != null);
            final panel = !task || win < 900 ? 0.0 : (win > 1400 ? (studio ? 360.0 : 400.0) : (studio ? 330.0 : 360.0)) + Sp.sm;
            return AnimatedPositioned(
              duration: reduceMotion ? Duration.zero : Mo.panel,
              curve: Mo.settle,
              right: Sp.xl + panel,
              bottom: Sp.xl,
              width: _trayW,
              child: ValueListenableBuilder<Offset>(
                valueListenable: PostItTray.moved,
                builder: (_, at, tray) => Transform.translate(offset: PostItTray._shown = _inside(context, at, panel), child: tray),
                child: AnimatedSwitcher(
                duration: reduceMotion ? Duration.zero : Mo.panel,
                reverseDuration: reduceMotion ? Duration.zero : Mo.fast,
                switchInCurve: Mo.enter,
                switchOutCurve: Mo.exit,
                transitionBuilder: (w, a) => FadeTransition(opacity: a, child: AnimatedBuilder(animation: a, child: w, builder: (_, w) => Transform.translate(offset: Offset(0, 24 * (1 - a.value)), child: w))),
                child: on ? const _Tray() : const SizedBox.shrink(),
              )),
            );
          },
        ),
      ]);
}

class _Tray extends StatelessWidget {
  const _Tray();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String?>(
        valueListenable: PostItFx.held,
        builder: (context, held, child) {
          final p = held == null ? null : AppState.instance.postIts[held];
          final away = p != null && AppState.instance.placeName(p.on) == null;
          return IgnorePointer(ignoring: away, child: AnimatedOpacity(duration: reduceMotion ? Duration.zero : Mo.base, opacity: away ? .25 : 1, child: child));
        },
        child: DragTarget<PostIt>(
          onWillAcceptWithDetails: (d) => AppState.instance.placeName(d.data.on) != null,
          onAcceptWithDetails: (d) => stickAt(_root(context), d.data, null),
          builder: (_, cand, _) => AnimatedContainer(
            duration: reduceMotion ? Duration.zero : Mo.fast,
            padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.sm, Sp.lg, Sp.lg),
            decoration: BoxDecoration(
              color: C.s5,
              borderRadius: BorderRadius.circular(R.xl),
              border: Border.all(color: cand.isEmpty ? C.line : postTone(cand.first!.tone)),
              boxShadow: Sh.float,
            ),
            child: const Material(type: MaterialType.transparency, child: _TrayBody()),
          ),
        ),
      );
}

class _TrayBody extends StatelessWidget {
  const _TrayBody({this.sheet = false});
  final bool sheet;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    context.watch<Vault>();
    final list = s.loosePostIts;
    final head = Row(children: [
        Text(tr('Sticky notes', 'Post-its'), style: TextStyle(fontSize: sheet ? Fs.xl : Fs.base, fontWeight: FontWeight.w700, letterSpacing: -.2, color: C.text)),
        const SizedBox(width: Sp.sm),
        if (list.isNotEmpty) Text('${list.length}', style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)),
        const Spacer(),
        IconBtn(Ic.plus, tip: sheet ? tr('New', 'Nuevo') : tr('New  P', 'Nuevo  P'), onTap: () => newPostIt(context)),
        if (!sheet) IconBtn(Ic.x, tip: tr('Close', 'Cerrar'), onTap: () => PostItTray.open.value = false),
      ]);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (sheet) head else MouseRegion(
        cursor: SystemMouseCursors.move,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanUpdate: (d) => PostItTray.moved.value = PostItTray._shown += d.delta,
          onDoubleTap: () => PostItTray.moved.value = Offset.zero,
          child: head,
        ),
      ),
      const SizedBox(height: Sp.sm),
      if (list.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Sp.md),
          child: Text(
            sheet ? tr('Write one and stick it on a subject, an exam or a task.', 'Escribe uno y pégalo en una asignatura, un examen o una tarea.') : tr('Write one, then drag it onto a subject, an exam or a task.', 'Escribe uno y arrástralo a una asignatura, un examen o una tarea.'),
            style: TextStyle(fontSize: Fs.md, height: 1.4, color: C.muted),
          ),
        )
      else
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .52),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: Sp.sm),
            child: Wrap(spacing: Sp.lg, runSpacing: Sp.lg, children: [for (final p in list) _card(context, p)]),
          ),
        ),
      if (sheet && list.isNotEmpty) Padding(padding: const EdgeInsets.only(top: Sp.sm), child: Text(tr('Hold one to stick it somewhere.', 'Mantén pulsado uno para pegarlo.'), style: TextStyle(fontSize: Fs.sm, color: C.muted))),
    ]);
  }
}
