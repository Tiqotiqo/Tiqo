import 'package:flutter/material.dart';
import 'package:solar_icons/solar_icons.dart';
import 'package:flutter/services.dart';

import '../../app/icons.dart';
import '../../app/nav.dart';
import '../../app/sidebar.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../../logic/nlp.dart';
import '../../logic/plain.dart';
import '../ai/ask_tiqo.dart';
import '../files/file_kind.dart' show fileKind;
import '../files/files_view.dart' show FilesNav;
import '../common.dart';
import '../settings/settings_view.dart' show SettingsView;
import '../shortcuts_help.dart';
import '../kit.dart';
import '../postits/postits.dart';
import '../lists/list_dialogs.dart';
import '../notes/notes_view.dart';
import '../tasks/task_detail.dart';
import '../calendar/calendars_dialog.dart';
import '../canvas/canvas_view.dart' show CanvasNav;
import '../board/board_view.dart' show BoardNav;
import '../habits/habits_view.dart' show HabitNav;
import '../study/study_view.dart' show StudyNav;
import '../focus/focus_view.dart' show FocusController;
import '../lists/filter_dialog.dart';
import '../lock.dart';
import '../review/day_review.dart';
import '../review/week_review.dart';
import '../tasks/task_extras.dart' show resolveTaskLink;
import '../../app/lang.dart';
import '../database/db_view.dart' show openDbPage;
import '../library/library_view.dart' show bookLine, editBook;
import '../../app/split_view.dart' show toggleSplit;
import '../../app/look.dart';

class _Cmd {
  _Cmd(this.group, this.icon, this.label, this.run, {this.hint, this.color, this.also = ''});
  final String group;
  final IconData icon;
  final String label;
  final String? hint;
  final Color? color;
  final String also;
  final void Function(BuildContext) run;
}

String _lookName(LookMode m) => switch (m) {
      LookMode.light => tr('Light mode', 'Modo claro'),
      LookMode.dark => tr('Dark mode', 'Modo oscuro'),
      LookMode.system => tr('Follow the system', 'Seguir al sistema'),
    };

bool _paletteOpen = false;

Future<void> showCommandPalette(BuildContext context) async {
  if (_paletteOpen) return;
  _paletteOpen = true;
  try {
    await _openPalette(context);
  } finally {
    _paletteOpen = false;
  }
}

Future<void> _openPalette(BuildContext context) {
  return showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: tr('Close', 'Cerrar'),
    barrierColor: Colors.black.withValues(alpha: C.light ? .16 : .4),
    transitionDuration: Mo.slow,
    transitionBuilder: (ctx, a, _, child) {
      final v = CurvedAnimation(parent: a, curve: Mo.settle, reverseCurve: Mo.exit);
      return FadeTransition(
        opacity: a,
        child: ScaleTransition(scale: Tween(begin: .97, end: 1.0).animate(v), alignment: Nav.instance.wide ? Alignment.topCenter : Alignment.bottomCenter, child: child),
      );
    },
    pageBuilder: (ctx, _, __) => const _Palette(),
  );
}

class _Palette extends StatefulWidget {
  const _Palette();

  @override
  State<_Palette> createState() => _PaletteState();
}

class _PaletteState extends State<_Palette> {
  final _q = TextEditingController();
  final _scroll = ScrollController();
  int _index = 0;
  List<double> _tops = const [];
  static const _rowH = 40.0, _headH = 32.0;

  @override
  void dispose() {
    _q.dispose();
    _scroll.dispose();
    super.dispose();
  }

  List<_Cmd> _commands(BuildContext context) {
    final s = AppState.instance;
    final v = Vault.instance;
    final nav = Nav.instance;
    final q = _q.text.trim();
    final ql = plain(q);
    final out = <_Cmd>[];
    final linked = q.isEmpty ? null : resolveTaskLink(q);
    if (linked != null) {
      out.add(_Cmd(tr('Open', 'Abrir'), Ic.link, linked.title, (c) => openTask(Nav.instance.navigatorKey.currentContext ?? c, linked)));
    }
    if (q.isNotEmpty) {
      final p = parseQuick(q, DateTime.now(), listNames: [for (final l in s.activeLists) l.name]);
      out.add(_Cmd(tr('Create', 'Crear'), Ic.plus, tr('Task: ${p.title}', 'Tarea: ${p.title}'), (c) {
        s.addParsed(p, context: nav.sel);
        toast(c, tr('Task created', 'Tarea creada'), undo: true);
      }));
      out.add(_Cmd(tr('Create', 'Crear'), Ic.notebook, tr('Note: $q', 'Nota: $q'), (_) {
        final n = v.byTitle(q) ?? v.newNote(title: q);
        NoteNav.instance.openNote(n.id);
        nav.go(Dest.notes);
      }));
      out.add(_Cmd(tr('Create', 'Crear'), Ic.chatAi, tr('Ask Tiqo: $q', 'Pregúntale a Tiqo: $q'), (c) => askTiqo(c, prompt: q)));
    }
    bool hit(_Cmd c) => ql.isEmpty || plain('${c.label} ${c.also}').contains(ql);
    out.addAll([
      for (final e in destIcons.entries)
        if (destOn(e.key) && !(e.key == Dest.home && !nav.wide)) _Cmd(tr('Go to', 'Ir a'), e.value.$1, e.value.$2, (_) => nav.go(e.key)),
    ].where(hit));
    final base = <_Cmd>[
      for (final sm in SmartList.values)
        if (sm != SmartList.today) _Cmd(tr('Go to', 'Ir a'), smartIcons[sm]!, smartNames[sm]!, (_) => nav.select(Sel.smart(sm))),
      for (final l in s.activeLists) _Cmd(tr('Go to', 'Ir a'), Ic.list, tr('List: ${l.name}', 'Lista: ${l.name}'), (_) => nav.select(Sel.list(l.id)), color: l.colorValue),
      for (final f in s.filterList) _Cmd(tr('Go to', 'Ir a'), Ic.funnel, tr('Filter: ${f.name}', 'Filtro: ${f.name}'), (_) => nav.select(Sel.filter(f.id))),
      for (final t in s.allTags) _Cmd(tr('Go to', 'Ir a'), Ic.hash, tr('Tag: $t', 'Etiqueta: $t'), (_) => nav.select(Sel.tag(t)), color: tagColor(t)),
      _Cmd(tr('Actions', 'Acciones'), Ic.listPlus, tr('New list', 'Nueva lista'), (c) => newListDialog(c)),
      _Cmd(tr('Actions', 'Acciones'), Ic.stickyNote, tr('New sticky note', 'Post-it nuevo'), (c) => newPostIt(Nav.instance.navigatorKey.currentContext ?? c), hint: nav.wide ? 'P' : null, also: 'post-it postit sticky'),
      _Cmd(tr('Actions', 'Acciones'), Ic.funnel, tr('New filter', 'Nuevo filtro'), (c) => filterDialog(c)),
      _Cmd(tr('Actions', 'Acciones'), Ic.bookmark, tr('Add from template', 'Añadir desde plantilla'), (c) => insertTemplate(c, nav.sel)),
      _Cmd(tr('Actions', 'Acciones'), Ic.timer, tr('Start Focus', 'Empezar Focus'), (_) {
        nav.go(Dest.focus);
        FocusController.instance.start();
      }),
      _Cmd(tr('Actions', 'Acciones'), Ic.magic, tr('Plan today in free slots', 'Planificar hoy en los huecos libres'), (c) {
        final n = s.autoSchedule(DateTime.now());
        toast(c, n == 0 ? tr('Nothing to fit today', 'Nada que colocar hoy') : tr('$n tasks placed', '$n tareas colocadas'), undo: n > 0);
      }),
      for (final m in LookMode.values)
        if (m != Look.mode) _Cmd(tr('Actions', 'Acciones'), switch (m) { LookMode.light => Ic.sun, LookMode.dark => Ic.moon, _ => Ic.monitor }, _lookName(m), (_) => Look.set(m), hint: nav.wide && m == (C.light ? LookMode.dark : LookMode.light) ? tr('Ctrl Shift L', 'Ctrl Mayús L') : null, also: 'modo tema theme look color'),
      if (nav.wide)
        _Cmd(tr('Actions', 'Acciones'), Ic.split, nav.split == null ? tr('Split view: open a section on the side', 'Vista dividida: abrir una sección al lado') : tr('Close the side view', 'Cerrar la vista de al lado'),
            (c) => toggleSplit(c), hint: tr('Ctrl Shift \\', 'Ctrl Mayús \\')),
      if (nav.wide && nav.split != null) _Cmd(tr('Actions', 'Acciones'), Ic.arrowDownUp, tr('Swap sides', 'Cambiar de lado'), (_) => nav.swapSplit()),
      if (destOn(Dest.notes)) _Cmd(tr('Actions', 'Acciones'), Ic.sunrise, tr('Today\'s note', 'Nota de hoy'), (_) => openDailyNote()),
      _Cmd(tr('Actions', 'Acciones'), Ic.sun, tr('Daily review', 'Repaso del día'), (c) => showDayReview(c)),
      _Cmd(tr('Actions', 'Acciones'), Ic.calendarDays, tr('Weekly review', 'Repaso de la semana'), (c) => showWeekReview(c)),
      if (nav.wide) _Cmd(tr('Actions', 'Acciones'), SolarIconsOutline.keyboard, tr('Keyboard shortcuts', 'Atajos de teclado'), (c) => showShortcuts(c), hint: 'Ctrl /'),
      _Cmd(tr('Actions', 'Acciones'), Ic.calendarStar, tr('External calendars', 'Calendarios externos'), (c) => showCalendars(c)),
      if (AppLock.instance.enabled) _Cmd(tr('Actions', 'Acciones'), Ic.lockKey, tr('Lock', 'Bloquear'), (_) => AppLock.instance.lock(), hint: nav.wide ? 'Ctrl L' : null),
      _Cmd(tr('Actions', 'Acciones'), Ic.undo2, tr('Undo${s.undoLabel != null ? ': ${s.undoLabel}' : ''}', 'Deshacer${s.undoLabel != null ? ': ${s.undoLabel}' : ''}'), (_) => s.undo(), hint: nav.wide ? 'Ctrl Z' : null),
      _Cmd(tr('Actions', 'Acciones'), Ic.graph, tr('See the notes graph', 'Ver el grafo de notas'), (_) {
        NoteNav.instance.setMode('graph');
        nav.go(Dest.notes);
      }),
      if (nav.wide) _Cmd(tr('Actions', 'Acciones'), Ic.panelLeft, tr('Show or hide the side panel', 'Mostrar u ocultar el panel lateral'), (_) => nav.toggleSidebar()),
    ];
    out.addAll(base.where(hit).take(q.isEmpty ? 10 : 7));
    if (SettingsView.knows(q)) {
      out.add(_Cmd(tr('Go to', 'Ir a'), Ic.settings, tr('"$q" in Settings', '«$q» en Ajustes'), (_) {
        SettingsView.ask.value = q;
        nav.go(Dest.settings);
      }));
    }
    if (q.isNotEmpty) {
      for (final t in s.search(q).take(10)) {
        out.add(_Cmd(tr('Tasks', 'Tareas'), t.isOpen ? Ic.mRadioButtonUnchecked : IcF.circleCheck, t.title, (c) {
          nav.select(t.listId != null ? Sel.list(t.listId!) : const Sel.smart(SmartList.all));
          openTask(Nav.instance.navigatorKey.currentContext ?? c, t);
        }, hint: s.listOf(t)?.name ?? tr('Inbox', 'Bandeja'), color: s.colorOf(t)));
      }
      for (final k in v.sketches.values.where((k) => plain(k.title).contains(ql)).take(5)) {
        out.add(_Cmd(tr('Sketches', 'Lienzos'), Ic.sketch, k.title, (_) {
          CanvasNav.open = k.id;
          nav.go(Dest.home);
          nav.go(Dest.canvas);
        }));
      }
      if (destOn(Dest.habits)) {
        for (final h in s.activeHabits.where((h) => plain(h.name).contains(ql)).take(5)) {
          out.add(_Cmd(tr('Habits', 'Hábitos'), Ic.flame, '${h.emoji} ${h.name}'.trim(), (_) {
            nav.go(Dest.habits);
            HabitNav.open.value = h.id;
          }, color: Color(h.color)));
        }
      }
      if (destOn(Dest.board)) {
        for (final b in v.boards.values.where((b) => plain(b.title).contains(ql)).take(5)) {
          out.add(_Cmd(tr('Canvases', 'Tableros'), Ic.board, b.title, (_) {
            BoardNav.open = b.id;
            nav.go(Dest.home);
            nav.go(Dest.board);
          }));
        }
      }
      if (destOn(Dest.study)) {
        for (final sj in v.subjects.values.where((x) => plain(x.name).contains(ql)).take(5)) {
          out.add(_Cmd(tr('Subjects', 'Asignaturas'), Ic.student, '${sj.emoji} ${sj.name}'.trim(), (_) {
            StudyNav.open = sj.id;
            nav.go(Dest.home);
            nav.go(Dest.study);
          }, color: Color(sj.color)));
        }
      }
      if (destOn(Dest.data)) {
        for (final d in v.dbs.values.where((x) => plain(x.name).contains(ql)).take(5)) {
          out.add(_Cmd(tr('Databases', 'Bases de datos'), Ic.database, d.name, (_) => openDbPage(d.id)));
        }
      }
      if (destOn(Dest.files)) {
        for (final f in v.recentFiles.where((x) => x['path'] != null && plain('${x['name']}').contains(ql)).take(5)) {
          final (icon, color) = fileKind('${f['name']}');
          out.add(_Cmd(tr('Files', 'Archivos'), icon, '${f['name']}', (_) {
            FilesNav.open = f['path'] as String;
            nav.go(Dest.home);
            nav.go(Dest.files);
          }, color: color));
        }
      }
      if (destOn(Dest.library)) {
        for (final b in v.books.values.where((x) => plain('${x.title} ${x.author}').contains(ql)).take(5)) {
          out.add(_Cmd(tr('Library', 'Biblioteca'), Ic.book2, bookLine(b), (c) {
            nav.go(Dest.library);
            editBook(c, b);
          }));
        }
      }
      if (destOn(Dest.countdowns)) {
        for (final cd in s.countdowns.values.where((x) => plain(x.title).contains(ql)).take(5)) {
          out.add(_Cmd(tr('Countdowns', 'Cuentas atrás'), Ic.hourglass, '${cd.emoji} ${cd.title}'.trim(), (_) => nav.go(Dest.countdowns), color: Color(cd.color)));
        }
      }
      for (final n in v.notes.values.where((n) => plain('${n.title} ${n.body}').contains(ql)).take(8)) {
        out.add(_Cmd(tr('Notes', 'Notas'), Ic.stickyNote, n.title.isEmpty ? tr('Untitled', 'Sin título') : n.title, (_) {
          NoteNav.instance.openNote(n.id);
          nav.go(Dest.notes);
        }, hint: n.folder.isEmpty ? null : n.folder));
      }
    }
    return out;
  }

  void _run(BuildContext context, _Cmd c) {
    Navigator.of(context).pop();
    c.run(Nav.instance.navigatorKey.currentContext ?? context);
  }

  void _move(int d, int n) {
    if (n == 0) return;
    setState(() => _index = (_index + d) % n);
    if (!_scroll.hasClients || _index >= _tops.length) return;
    final p = _scroll.position, y = _tops[_index];
    final to = y - _headH < p.pixels ? y - _headH : (y + _rowH + Sp.sm > p.pixels + p.viewportDimension ? y + _rowH + Sp.sm - p.viewportDimension : p.pixels);
    if (to != p.pixels) _scroll.animateTo(to.clamp(0, p.maxScrollExtent), duration: Mo.fast, curve: Mo.ease);
  }

  Widget _label(String text, String q, bool on) {
    final base = TextStyle(color: on ? C.text : C.text2, fontWeight: FontWeight.w500, fontSize: Fs.md);
    final i = q.isEmpty ? -1 : plain(text).indexOf(plain(q));
    if (i < 0) return Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: base);
    return Text.rich(
      TextSpan(style: base.copyWith(color: on ? C.text2 : C.faint), children: [
        TextSpan(text: text.substring(0, i)),
        TextSpan(text: text.substring(i, i + q.length), style: TextStyle(color: C.text, fontWeight: FontWeight.w700)),
        TextSpan(text: text.substring(i + q.length)),
      ]),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cmds = _commands(context);
    final q = _q.text.trim();
    if (_index >= cmds.length) _index = cmds.isEmpty ? 0 : cmds.length - 1;
    final rows = <Widget>[];
    String? group;
    final tops = <double>[];
    var y = 0.0;
    for (var i = 0; i < cmds.length; i++) {
      final c = cmds[i];
      if (c.group != group) {
        group = c.group;
        y += _headH;
        rows.add(Container(
          height: _headH,
          alignment: Alignment.bottomLeft,
          padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, 6),
          child: Text(group, maxLines: 1, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint)),
        ));
      }
      tops.add(y);
      y += _rowH;
      final on = i == _index;
      rows.add(MouseRegion(
        onEnter: (_) => setState(() => _index = i),
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => _run(context, c),
          child: AnimatedContainer(
            duration: Mo.fast,
            height: _rowH,
            padding: const EdgeInsets.symmetric(horizontal: Sp.md),
            decoration: sqBox(color: on ? C.active : Colors.transparent, r: R.sm),
            child: Row(children: [
              Icon(c.icon, size: 16, color: c.color == null ? (on ? C.text : C.faint) : C.tone(c.color!)),
              const SizedBox(width: Sp.md),
              Expanded(
                child: Row(children: [
              Flexible(child: _label(c.label, q, on)),
              if (c.hint != null) ...[
                Text('  ·  ', style: TextStyle(color: C.dim, fontSize: Fs.xs)),
                Flexible(
                  flex: 0,
                  child: Text(c.hint!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.faint, fontSize: Fs.xs, fontWeight: FontWeight.w500)),
                ),
              ],
                ]),
              ),
              if (Nav.instance.wide) AnimatedOpacity(
                opacity: on ? 1 : 0,
                duration: Mo.fast,
                child: Padding(padding: EdgeInsets.only(left: Sp.sm), child: Text(c.group == tr('Create', 'Crear') ? tr('Create  ↵', 'Crear  ↵') : tr('Open  ↵', 'Abrir  ↵'), style: TextStyle(color: C.faint, fontSize: Fs.xs, fontWeight: FontWeight.w500))),
              ),
            ]),
          ),
        ),
      ));
    }
    _tops = tops;
    final phone = !Nav.instance.wide;
    return Align(
      alignment: phone ? Alignment.bottomCenter : const Alignment(0, -.55),
      child: Padding(
        padding: phone ? EdgeInsets.fromLTRB(10, MediaQuery.paddingOf(context).top + 10, 10, MediaQuery.viewInsetsOf(context).bottom + MediaQuery.viewPaddingOf(context).bottom * (MediaQuery.viewInsetsOf(context).bottom > 0 ? 0 : 1) + 10) : const EdgeInsets.all(Sp.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620, maxHeight: 540),
          child: Material(
            color: Colors.transparent,
            child: Container(
              decoration: sqBox(
                color: C.s5,
                r: R.xl,
                border: C.line,
                shadow: Sh.modal,
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (Nav.instance.wide)
                CallbackShortcuts(
                  bindings: {
                    const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(1, cmds.length),
                    const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-1, cmds.length),
                  },
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(Sp.xl - 4, Sp.xs, Sp.xl - 4, Sp.xs),
                    child: Row(children: [
                      Icon(Ic.search, color: C.muted, size: 16),
                      const SizedBox(width: Sp.md),
                      Expanded(
                        child: TextField(
                          controller: _q,
                          autofocus: true,
                          cursorColor: C.text,
                          style: TextStyle(fontSize: Fs.lg, color: C.text, fontWeight: FontWeight.w500),
                          onChanged: (_) => setState(() => _index = 0),
                          onSubmitted: (_) {
                            if (cmds.isNotEmpty) _run(context, cmds[_index]);
                          },
                          decoration: InputDecoration(
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            hintText: Nav.instance.wide ? tr('Search, create a task or jump anywhere…', 'Busca, crea una tarea o salta a cualquier sitio…') : tr('Search or create…', 'Buscar o crear…'),
                            hintStyle: TextStyle(color: C.faint, fontWeight: FontWeight.w500),
                            contentPadding: const EdgeInsets.symmetric(vertical: Sp.lg),
                          ),
                        ),
                      ),
                    ]),
                  ),
                ),
                if (Nav.instance.wide) Divider(height: 1, thickness: 1, color: C.lineSoft),
                Flexible(
                  child: cmds.isEmpty
                      ? Padding(
                          padding: EdgeInsets.all(Sp.x2),
                          child: Text(tr('Nothing with that name.', 'Nada con ese nombre.'), textAlign: TextAlign.center, style: TextStyle(color: C.faint, fontSize: Fs.sm)),
                        )
                      : EdgeFade(child: ListView(controller: _scroll, shrinkWrap: true, padding: const EdgeInsets.fromLTRB(Sp.sm, 0, Sp.sm, Sp.sm), children: rows)),
                ),
                if (Nav.instance.wide) Divider(height: 1, thickness: 1, color: C.lineSoft),
                if (Nav.instance.wide) Padding(
                  padding: EdgeInsets.fromLTRB(Sp.xl - 4, Sp.md, Sp.xl - 4, Sp.md),
                  child: Row(children: [
                    Kbd('esc'),
                    Text(tr('  to exit', '  para salir'), style: TextStyle(color: C.faint, fontSize: Fs.xs)),
                    SizedBox(width: Sp.lg),
                    Expanded(
                      child: Text(tr('Try "tomorrow 6pm #home"', 'Prueba "mañana 18:00 #casa"'),
                          maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(color: C.dim, fontSize: Fs.xs)),
                    ),
                    SizedBox(width: Sp.lg),
                    Kbd('↑'),
                    SizedBox(width: 4),
                    Kbd('↓'),
                    Text(tr('  to move', '  para moverte'), style: TextStyle(color: C.faint, fontSize: Fs.xs)),
                  ]),
                ),
                if (!Nav.instance.wide) Divider(height: 1, thickness: 1, color: C.lineSoft),
                if (!Nav.instance.wide)
                CallbackShortcuts(
                  bindings: {
                    const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(1, cmds.length),
                    const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-1, cmds.length),
                  },
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(Sp.xl - 4, Sp.xs, Sp.xl - 4, Sp.xs),
                    child: Row(children: [
                      Icon(Ic.search, color: C.muted, size: 16),
                      const SizedBox(width: Sp.md),
                      Expanded(
                        child: TextField(
                          controller: _q,
                          autofocus: true,
                          cursorColor: C.text,
                          style: TextStyle(fontSize: Fs.lg, color: C.text, fontWeight: FontWeight.w500),
                          onChanged: (_) => setState(() => _index = 0),
                          onSubmitted: (_) {
                            if (cmds.isNotEmpty) _run(context, cmds[_index]);
                          },
                          decoration: InputDecoration(
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            hintText: Nav.instance.wide ? tr('Search, create a task or jump anywhere…', 'Busca, crea una tarea o salta a cualquier sitio…') : tr('Search or create…', 'Buscar o crear…'),
                            hintStyle: TextStyle(color: C.faint, fontWeight: FontWeight.w500),
                            contentPadding: const EdgeInsets.symmetric(vertical: Sp.lg),
                          ),
                        ),
                      ),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
