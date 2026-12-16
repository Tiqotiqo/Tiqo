import '../pickers.dart';
import '../../mobile/m_kit.dart';
import '../../app/back_layer.dart';
import '../../app/dock.dart' show dockTabs;
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../mobile/m_widgets.dart' show HomeWidgets, WidgetGallery;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/sidebar.dart' show allEssentials;
import '../../app/theme.dart';
import '../../app/wallpaper.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../logic/reminders.dart';
import '../../app/nav.dart';
import '../../app/sidebar.dart' show destIcons;
import '../../data/vault.dart';
import '../../app/native/drag_zone.dart' show NativeWindow;
import '../../app/native/win_native.dart' show desktopName, hasNativeWindow, isDesktop, isLinuxDesktop, openExternal;
import '../../logic/backups.dart';
import '../../logic/system_notifications.dart';
import '../../app/desk/host.dart' show DeskIslandHost;
import '../ai/ai_cover.dart';
import '../home/home_view.dart' show shrinkImage;
import '../calendar/calendars_dialog.dart';
import '../common.dart';
import '../shortcuts_help.dart';
import '../kit.dart';
import '../lock.dart';
import '../tasks/task_extras.dart' show pickReminder;
import '../../logic/updates.dart';
import '../../app/lang.dart';
import 'about.dart';
import 'managers.dart';
import 'sync_panel.dart';

class _Sec {
  const _Sec(this.id, this.name, this.icon, this.sub);
  final String id;
  final String name;
  final IconData icon;
  final String sub;
}

class _MSecGroup extends StatelessWidget {
  const _MSecGroup({required this.secs, required this.onOpen});
  final List<_Sec> secs;
  final void Function(_Sec) onOpen;

  @override
  Widget build(BuildContext context) {
    if (secs.isEmpty) return const SizedBox.shrink();
    return ClipRRect(
      borderRadius: BorderRadius.circular(M.radius),
      child: ColoredBox(
        color: M.card,
        child: Column(children: [
          for (final (i, x) in secs.indexed) ...[
            if (i > 0) const Padding(padding: EdgeInsets.only(left: 66, right: 16), child: SizedBox(height: 1, width: double.infinity, child: ColoredBox(color: M.sep))),
            MPress(
              onTap: () => onOpen(x),
              scale: 1,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(children: [
                  // Icono en un círculo, como las filas de ajustes de Revolut: da peso a la fila y alinea la columna.
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: C.s6, shape: BoxShape.circle),
                    child: Icon(x.icon, size: 18, color: C.text2),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(x.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.2)),
                      const SizedBox(height: 2),
                      Text(x.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: C.faint)),
                    ]),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Ic.chevronRight, size: 17, color: C.dim),
                ]),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

final _secs = [
  _Sec('apariencia', tr('Appearance', 'Apariencia'), Ic.palette, tr('Font, color, size and motion', 'Letra, color, tamaño y movimiento')),
  _Sec('fondo', tr('Background', 'Fondo'), Ic.appWindow, tr('Solid, invisible or with an image', 'Liso, invisible o con imagen')),
  _Sec('barra', tr('Sidebar', 'Barra lateral'), Ic.panelLeft, tr('Side, width and pinned shortcuts', 'Lado, ancho y accesos fijos')),
  _Sec('secciones', tr('Sections', 'Secciones'), Ic.squaresFour, tr('Turn on only what you use', 'Enciende solo lo que usas')),
  _Sec('tareas', tr('Tasks and calendar', 'Tareas y calendario'), Ic.listChecks, tr('How your tasks and week look', 'Cómo se ven tus tareas y tu semana')),
  _Sec('avisos', tr('Reminders', 'Recordatorios'), Ic.bell, tr('When and how Tiqotiqo reminds you', 'Cuándo y cómo te avisa Tiqotiqo')),
  _Sec('asistente', tr('Assistant', 'Asistente'), Ic.sparkle, tr('Chat cover and AI accounts', 'Portada del chat y cuentas de IA')),
  _Sec('organizar', tr('Organization', 'Organización'), Ic.hash, tr('Tags, templates and calendars', 'Etiquetas, plantillas y calendarios')),
  _Sec('datos', tr('Privacy and data', 'Privacidad y datos'), Ic.lockKey, tr('PIN, sync and backups', 'PIN, sincronizar y copias')),
  _Sec('widgets', 'Widgets', Ic.listPlus, tr('Your day on the home screen', 'Tu día en la pantalla de inicio')),
  _Sec('atajos', tr('Shortcuts', 'Atajos'), Ic.lightning, tr('Everything works from the keyboard', 'Todo se puede hacer con teclado')),
  _Sec('acerca', tr('About', 'Acerca de'), Ic.shieldCheck, tr('Tiqotiqo, private and offline', 'Tiqotiqo, privado y sin conexión')),
];

class _It {
  const _It(this.sec, this.title, {this.sub, this.control, this.block = false, this.onTap, this.group});
  final String sec;
  final String title;
  final String? sub;
  final Widget? control;
  final bool block;
  final VoidCallback? onTap;

  final String? group;
}

class SettingsView extends StatefulWidget {
  const SettingsView({super.key, this.onMenu, this.initial = ''});

  static String? debugSec;
  final VoidCallback? onMenu;
  final String initial;

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  static String? _keepSec;
  static double _keepOffset = 0;

  late String _sec = SettingsView.debugSec ?? (widget.initial.isNotEmpty ? widget.initial : (_keepSec ?? 'apariencia'));
  final _q = TextEditingController();
  late final ScrollController _scroll = ScrollController(initialScrollOffset: _sameSec ? _keepOffset : 0)
    ..addListener(() {
      if (_scroll.hasClients && _scroll.positions.length == 1) _keepOffset = _scroll.offset;
    });

  late final bool _sameSec;

  @override
  void initState() {
    super.initState();
    _sameSec = _keepSec == _sec;
    _keepSec = _sec;
  }

  @override
  void dispose() {
    _q.dispose();
    _scroll.dispose();
    super.dispose();
  }

  late bool _mHome = SettingsView.debugSec == null && widget.initial.isEmpty;

  static const _pcSecs = {'fondo', 'barra', 'atajos'};
  static final _pcOnly = {tr('Daily automatic backup', 'Copia automática cada día'), tr('Last backup', 'Última copia'), tr('Corners', 'Esquinas'), tr('Animate icons', 'Animar iconos'), tr('Desktop island', 'Isla de escritorio'), tr('Cards', 'Tarjetas'), tr('Counters in the bar', 'Contadores en la barra'), tr('Summary in Today', 'Resumen en Hoy'), tr('Capture box on Home', 'Caja para apuntar en el Inicio'), tr('Open at startup', 'Abrir al encender el ordenador'), tr('Keep running in the background when closed', 'Seguir en segundo plano al cerrar'), tr('Windows notifications', 'Avisos de Windows'), tr('Linux notifications', 'Avisos de Linux')};

  _It _dockItem(AppState s) {
    final tabs = dockTabs(s);
    final choices = [Dest.today, Dest.calendar, Dest.habits, Dest.notes, Dest.focus, Dest.upcoming, Dest.tasks, Dest.countdowns, Dest.matrix, Dest.stats, Dest.study, Dest.files, Dest.canvas, Dest.board, Dest.ai].where(destOn).toList();
    return _It('apariencia', tr('Bottom bar', 'Barra de abajo'), sub: tr('4 sections one tap away. The rest, under "More".', 'Las 4 secciones a un toque. El resto, en «Más».'), block: true, control: Wrap(spacing: 6, runSpacing: 6, children: [
      for (final d in choices)
        Pill(
          label: destShort(d),
          selected: tabs.contains(d),
          onTap: () {
            final next = [...tabs];
            if (next.contains(d)) {
              if (next.length <= 1) return;
              next.remove(d);
            } else {
              if (next.length >= 4) next.removeLast();
              next.add(d);
            }
            s.setSetting('mobileTabs4', next.map((x) => x.name).join(','));
          },
        ),
    ]));
  }

  Widget _mobile(BuildContext context, List<_It> items, List<_It> shown, bool searching, _Sec sec) {
    final secs = [for (final x in _secs) if (!onPhone || !_pcSecs.contains(x.id)) if (items.any((i) => i.sec == x.id)) x];
    final home = _mHome && !searching;
    final titleText = home ? tr('Settings', 'Ajustes') : (searching ? tr('Results', 'Resultados') : sec.name);
    final subText = home ? null : (searching ? tr('${shown.length} for "${_q.text.trim()}"', '${shown.length} con «${_q.text.trim()}»') : sec.sub);
    final head = Padding(
      padding: const EdgeInsets.fromLTRB(M.side, Sp.sm, M.side, Sp.sm),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (_mHome && !searching)
          MenuDots(onTap: widget.onMenu)
        else
          MRound(Ic.chevronLeft, tip: tr('Back', 'Atrás'), onTap: () => setState(() {
                _mHome = true;
                _q.clear();
              })),
        const SizedBox(width: Sp.md),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            layoutBuilder: (cur, prev) => Stack(alignment: Alignment.centerLeft, children: [...prev, ?cur]),
            child: Column(
              key: ValueKey('t_$titleText'),
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [const SizedBox(height: M.titleNudge), 
                Text(titleText, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, letterSpacing: -1, height: 1.1, color: C.text)),
                if (subText != null) ...[
                  const SizedBox(height: 2),
                  Text(subText, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: C.faint)),
                ],
              ],
            ),
          ),
        ),
      ]),
    );
    final search = Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(color: M.card, borderRadius: BorderRadius.circular(22)),
      child: Row(children: [
        const Icon(Ic.search, size: 19, color: C.faint),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            controller: _q,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: Fs.base, color: C.text),
            decoration: InputDecoration(isCollapsed: true, filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, hintText: tr('Search settings', 'Buscar ajustes'), hintStyle: TextStyle(fontSize: Fs.base, color: C.faint)),
          ),
        ),
      ]),
    );
    final pad = MediaQuery.paddingOf(context);
    final body = <Widget>[];
    if (home) {
      body.addAll([
        search,
        const SizedBox(height: Sp.lg),
        for (final (gi, g) in const [
          ['apariencia', 'secciones', 'tareas', 'avisos'],
          ['asistente', 'organizar', 'datos'],
          ['widgets', 'acerca'],
        ].indexed) ...[
          if (gi > 0) const SizedBox(height: Sp.lg),
          _MSecGroup(
            secs: [for (final id in g) ...secs.where((x) => x.id == id)],
            onOpen: (x) {
              _go(x.id);
              setState(() => _mHome = false);
            },
          ),
        ],
      ]);
    } else {
      body.addAll([
        if (searching) search,
        ..._mGroups(shown, searching),
        if (shown.isEmpty)
          Padding(
            padding: EdgeInsets.only(top: Sp.x3),
            child: EmptyState(icon: Ic.search, title: tr('Nothing here', 'Nada por aquí'), subtitle: tr('Try another word: "PIN", "week", "reminder"…', 'Prueba con otra palabra: «PIN», «semana», «aviso»…')),
          ),
      ]);
    }
    return ColoredBox(
      color: M.bg,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (!home)
          BackLayer(
            hideDock: false,
            onBack: () => setState(() {
              _mHome = true;
              _q.clear();
            }),
            child: const SizedBox.shrink(),
          ),
        head,
        Expanded(
          child: EdgeFade(
            top: 28,
            bottom: 40,
            child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            switchInCurve: const Cubic(0.23, 1, 0.32, 1),
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(position: Tween(begin: Offset(home ? -.04 : .04, 0), end: Offset.zero).animate(a), child: child),
            ),
            child: ListView(
              key: ValueKey(home ? '_home' : _sec),
              controller: home ? null : _scroll,
              padding: EdgeInsets.fromLTRB(M.side, home ? Sp.md : Sp.sm, M.side, pad.bottom + Sp.xl),
              children: body,
            ),
          ),
          ),
        ),
      ]),
    );
  }

  List<Widget> _mGroups(List<_It> shown, bool searching) {
    final out = <Widget>[];
    var cur = <Widget>[];
    String? label;
    void flush() {
      if (cur.isEmpty) return;
      if (out.isEmpty || (out.length == 1 && out.first is Padding && label == null)) {
        if (label != null) {
          out.add(Padding(
            padding: const EdgeInsets.fromLTRB(Sp.xs, 0, Sp.xs, Sp.sm),
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700, color: C.muted)),
          ));
        } else if (out.isNotEmpty) {
          out.add(const SizedBox(height: Sp.md));
        }
      } else {
        out.add(label != null ? MLabel(label) : const SizedBox(height: Sp.md));
      }
      final rows = <Widget>[];
      for (var i = 0; i < cur.length; i++) {
        if (i > 0) rows.add(const Padding(padding: EdgeInsets.only(left: Sp.lg), child: SizedBox(height: 1, width: double.infinity, child: ColoredBox(color: M.sep))));
        rows.add(Padding(padding: const EdgeInsets.symmetric(horizontal: Sp.lg), child: cur[i]));
      }
      out.add(ClipRRect(borderRadius: BorderRadius.circular(M.radius), child: ColoredBox(color: M.card, child: Column(children: rows))));
      cur = [];
    }

    String? lastSec;
    for (final it in shown) {
      final head = searching ? (it.sec != lastSec ? _secs.firstWhere((x) => x.id == it.sec, orElse: () => _secs.first).name : null) : it.group;
      lastSec = it.sec;
      if (head != null) {
        flush();
        if (head.length > 40) {
          label = null;
          out.add(Padding(padding: EdgeInsets.fromLTRB(Sp.xs, out.isEmpty ? 0 : Sp.lg, Sp.xs, 0), child: Text(head, style: const TextStyle(fontSize: Fs.sm, color: C.faint, height: 1.4))));
        } else {
          label = head;
        }
      }
      cur.add(_Row(it));
    }
    flush();
    return out;
  }

  void _go(String id) {
    setState(() {
      _sec = id;
      _keepSec = id;
      _q.clear();
    });
    _keepOffset = 0;
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  static String _fold(String s) => s
      .toLowerCase()
      .replaceAll(RegExp('[áà]'), 'a')
      .replaceAll(RegExp('[éè]'), 'e')
      .replaceAll(RegExp('[íì]'), 'i')
      .replaceAll(RegExp('[óò]'), 'o')
      .replaceAll(RegExp('[úùü]'), 'u');

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final w = context.watch<Wallpaper>();
    final items = _items(context, s, w);
    if (onPhone) {
      items.removeWhere((i) => _pcSecs.contains(i.sec) || _pcOnly.contains(i.title));
      items.insert(0, _dockItem(s));
    }
    final q = _fold(_q.text.trim());
    final searching = q.isNotEmpty;
    final shown = searching
        ? items.where((i) => _fold('${i.title} ${i.sub ?? ''} ${_secs.firstWhere((x) => x.id == i.sec).name}').contains(q)).toList()
        : items.where((i) => i.sec == _sec).toList();
    final sec = _secs.firstWhere((x) => x.id == _sec, orElse: () => _secs.first);

    return LayoutBuilder(builder: (context, c) {
      final two = c.maxWidth >= 760;
      if (!two) {
        bool pc(_It i) => !onPhone && (_pcSecs.contains(i.sec) || _pcOnly.contains(i.title));
        return _mobile(context, items.where((i) => !pc(i)).toList(), shown.where((i) => !pc(i)).toList(), searching, sec);
      }
      final page = _Page(
        scroll: _scroll,
        title: searching ? tr('Results', 'Resultados') : sec.name,
        sub: searching ? tr('${shown.length} settings for "${_q.text.trim()}"', '${shown.length} ajustes con «${_q.text.trim()}»') : sec.sub,
        items: shown,
        showSec: searching,
        onMenu: two ? null : widget.onMenu,
        top: two
            ? null
            : Padding(
                padding: const EdgeInsets.only(bottom: Sp.lg),
                child: SizedBox(
                  height: 32,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (final x in _secs) Padding(padding: const EdgeInsets.only(right: 6), child: Pill(label: x.name, selected: x.id == _sec && !searching, onTap: () => _go(x.id))),
                  ]),
                ),
              ),
      );
      if (!two) return page;
      return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 236,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Sp.md, Sp.lg, Sp.xs, Sp.lg),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Sp.sm, Sp.xs, Sp.sm, Sp.md + 2),
                child: Row(children: [
                  if (widget.onMenu != null) ...[MenuDots(onTap: widget.onMenu), const SizedBox(width: 4)],
                  Text(tr('Settings', 'Ajustes'), style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.2)),
                ]),
              ),
              Field(controller: _q, hint: tr('Search settings', 'Buscar ajustes'), icon: Ic.search, dense: true, onChanged: (_) => setState(() {})),
              const SizedBox(height: Sp.md),
              Expanded(
                child: ListView(children: [
                  for (final x in _secs)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Hover(
                        onTap: () => _go(x.id),
                        on: x.id == _sec && !searching,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        builder: (h) {
                          final on = x.id == _sec && !searching;
                          return SizedBox(
                            height: 34,
                            child: Row(children: [
                              Icon(x.icon, size: 16, color: on || h ? C.text : C.faint),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(x.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: on ? C.text : C.text2)),
                              ),
                            ]),
                          );
                        },
                      ),
                    ),
                ]),
              ),
            ]),
          ),
        ),
        Expanded(child: page),
      ]);
    });
  }

  List<_It> _items(BuildContext context, AppState s, Wallpaper w) {
    void setW(String k, Object v) => k.startsWith('bd') || k == 'hideTitle' || k == 'accentAuto' ? w.set(k, v) : s.setSetting(k, v);
    final shownEss = s.setting<List>('essentials', const ['today', 'upcoming', 'calendar', 'inbox', 'habits', 'focus']).cast<String>();

    return [
      _It('apariencia', tr('Language', 'Idioma'), sub: tr('Applies the next time you open Tiqotiqo.', 'Se aplica la próxima vez que abras Tiqotiqo.'), control: _Select<String>(
        value: s.setting<String>('lang', ''),
        items: [for (final (code, name) in Lang.options) (code, code.isEmpty ? tr('System', 'Sistema') : name)],
        onChanged: (v) {
          s.setSetting('lang', v);
          final es = v.isEmpty ? Lang.system == 'es' : v == 'es';
          toast(context, es ? 'Reinicia Tiqotiqo para cambiar el idioma' : 'Restart Tiqotiqo to change the language');
        },
      )),
      _It('apariencia', tr('Font', 'Letra'), sub: tr('Inter, round and clear, by default. Geist if you like it straighter, Nunito Bold for more body.', 'Inter, redonda y clara, por defecto. Geist si la prefieres más recta y Nunito gruesa si la quieres con más cuerpo.'), block: true, control: _Thumbs(children: [
        for (final (f, name) in [('Inter', 'Inter'), ('Geist', 'Geist'), ('NunitoHeavy', tr('Nunito Bold', 'Nunito gruesa'))])
          _Thumb(
            label: name,
            on: appFont == f,
            onTap: () => s.setSetting('font', f),
            child: Center(child: Text('Aa', style: TextStyle(fontFamily: f, fontSize: 30, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.5))),
          ),
      ])),
      _It('apariencia', tr('Text size', 'Tamaño de texto'), sub: tr('Scales all the text in the app.', 'Escala todo el texto de la app.'),
          control: _Slide(value: textScale, min: .85, max: 1.3, divisions: 9, fmt: (v) => '${(v * 100).round()} %', onChanged: (v) => s.setSetting('textScale', v))),
      _It('apariencia', tr('Accent color', 'Color de acento'), sub: tr('For the main action and selections. Your content brings the real color.', 'Para la acción principal y lo elegido. El color de verdad lo pone tu contenido.'), block: true, control: Opacity(
        opacity: w.active && w.useAutoAccent ? .4 : 1,
        child: ColorDots(
          value: s.accent.toARGB32(),
          colors: accents,
          onChanged: (c) {
            s.setSetting('accent', c);
            if (w.useAutoAccent) w.set('accentAuto', false);
          },
        ),
      )),
      _It('apariencia', tr('Corners', 'Esquinas'), sub: tr('How rounded the big cards are.', 'Lo redondeadas que son las tarjetas grandes.'),
          control: _Slide(value: s.setting('cornerRadius', 20.0), min: 6, max: 30, divisions: 12, fmt: (v) => '${v.round()}', onChanged: (v) => s.setSetting('cornerRadius', v))),
      _It('apariencia', tr('Reduce motion', 'Reducir movimiento'), sub: tr('No particles or sliding; fades are as short as possible.', 'Sin partículas ni desplazamientos; los fundidos duran lo mínimo.'),
          control: _Switch(s.reduceMotion, (v) => s.setSetting('reduceMotion', v))),
      _It('apariencia', tr('Mascot', 'Mascota'), sub: tr('Tiqo lives in the top left and cheers every task you complete.', 'Tiqo vive arriba a la izquierda y celebra cada tarea que completas.'),
          control: _Switch(s.setting('mascot', true), (v) => s.setSetting('mascot', v))),
      _It('apariencia', tr('Walking mascot', 'Mascota paseando'), sub: Nav.instance.wide ? tr('Walks along the bottom. Drag it and it sits where you drop it; double-click and it walks again.', 'Camina por abajo. Arrástralo y se sienta donde lo sueltes; doble clic y vuelve a pasear.') : tr('Walks along the bottom. Drag it and it sits where you drop it; double-tap and it walks again.', 'Camina por abajo. Arrástralo y se sienta donde lo sueltes; toca dos veces y vuelve a pasear.'),
          control: _Switch(s.setting('mascotWalk', true), (v) => s.setSetting('mascotWalk', v))),
      _It('apariencia', tr('Tiqo in the chat', 'Tiqo en el chat'), sub: tr('The mascot gives your AI assistant a face: it waves, thinks and answers.', 'La mascota pone cara a tu asistente de IA: saluda, piensa y te responde.'), control: _Switch(s.setting('mascotChat', false), (v) => s.setSetting('mascotChat', v))),
      _It('apariencia', tr('Animate icons', 'Animar iconos'), sub: tr('Each rail icon makes a small gesture on hover.', 'Cada icono del riel hace un gesto pequeño al pasar el ratón.'),
          control: _Switch(s.setting('iconMotion', true), (v) => s.setSetting('iconMotion', v))),
      if (DeskIslandHost.supported)
        _It('apariencia', tr('Desktop island', 'Isla de escritorio'), sub: tr('A thin bar at the top of the screen with Focus and your next task, even when Tiqotiqo is behind other windows.', 'Una barra fina arriba de la pantalla con el Focus y la siguiente tarea, aunque Tiqotiqo esté detrás.'),
            control: _Switch(s.setting('deskIsland', false), (v) => s.setSetting('deskIsland', v))),

      for (final (i, e) in optionalDests.entries.where((e) => !onPhone || e.key != Dest.home).indexed)
        _It('secciones', onPhone ? destShort(e.key) : (destIcons[e.key]?.$2 ?? e.key.name),
            sub: e.value,
            group: i == 0 ? tr('Turn off what you don\'t use: it leaves the bar, search, Home and your phone. Your data isn\'t deleted.', 'Apaga lo que no uses: se quita de la barra, el buscador, el Inicio y el móvil. Tus datos no se borran.') : null,
            control: _Switch(destOn(e.key), (v) => setDestOn(e.key, v))),
      _It('secciones', tr('Counters in the bar', 'Contadores en la barra'), sub: tr('The little dot on Today, Habits and Focus in the rail.', 'El puntito de Hoy, Hábitos y Focus en el riel.'), group: tr('Details', 'Detalles'),
          control: _Switch(s.setting('railBadges', true), (v) => s.setSetting('railBadges', v))),
      _It('secciones', tr('Summary in Today', 'Resumen en Hoy'), sub: tr('The four small cards at the top (done, next, habits, Focus).', 'Las cuatro tarjetitas de arriba (hechas, siguiente, hábitos, Focus).'),
          control: _Switch(s.setting('todaySummary', true), (v) => s.setSetting('todaySummary', v))),
      _It('secciones', tr('Habits in Today', 'Hábitos en Hoy'), sub: tr('The habit list below the day\'s tasks.', 'La lista de hábitos debajo de las tareas del día.'),
          control: _Switch(s.setting('todayHabits', true), (v) => s.setSetting('todayHabits', v))),
      _It('secciones', tr('Capture box on Home', 'Caja para apuntar en el Inicio'), control: _Switch(s.setting('homeQuickAdd', true), (v) => s.setSetting('homeQuickAdd', v))),

      _It('fondo', tr('Background', 'Fondo'), sub: tr('Solid dark, Invisible (shows your desktop blurred) or an image.', 'Oscuro liso, Invisible (deja ver tu escritorio difuminado) o una imagen.'), block: true, control: _Thumbs(children: [
        _Thumb(label: tr('Dark', 'Oscuro'), on: w.kind == 'solid', onTap: () => w.setKind('solid'), child: const _MiniApp()),
        if (systemGlassSupported && w.desktopPath != null)
          _Thumb(label: 'Invisible', on: w.kind == 'desktop', onTap: () => w.setKind('desktop'), child: const _MiniApp(glass: true)),
        if (systemGlassSupported)
          _Thumb(label: tr('Real glass', 'Cristal real'), on: w.kind == 'acrylic', onTap: () => w.setKind('acrylic'), child: const _MiniApp(glass: true, frosted: true)),
        for (final k in skies) _Thumb(label: k.name, on: w.kind == k.id, onTap: () => w.setKind(k.id), child: _SkyThumb(k.sky)),
        _Thumb(
          label: tr('Your image', 'Tu imagen'),
          on: w.kind == 'custom',
          onTap: () => _pickImage(context),
          child: w.kind == 'custom' && w.image != null
              ? RawImage(image: w.image, fit: BoxFit.cover)
              : const Center(child: Icon(Ic.imagePlus, size: 20, color: C.faint)),
        ),
      ])),
      _It('asistente', tr('Cover', 'Portada'), sub: Nav.instance.wide ? tr('Above the empty chat, fading down. "Live ASCII" breathes and follows the mouse.', 'Arriba del chat vacío, fundida hacia abajo. «ASCII vivo» respira y sigue al ratón.') : tr('Above the empty chat, fading down. "Live ASCII" breathes and follows your finger.', 'Arriba del chat vacío, fundida hacia abajo. «ASCII vivo» respira y sigue tu dedo.'), block: true, control: _Thumbs(children: [
        _Thumb(label: tr('None', 'Ninguna'), on: aiCoverKind(s) == 'none', onTap: () => s.setSetting('aiCover', 'none'), child: const ColoredBox(color: C.s1)),
        _Thumb(label: tr('Live ASCII', 'ASCII vivo'), on: aiCoverKind(s) == 'ascii', onTap: () => s.setSetting('aiCover', 'ascii'), child: const ColoredBox(color: C.s1, child: AiCover(kind: 'ascii'))),
        _Thumb(label: tr('Soft', 'Suave'), on: aiCoverKind(s) == 'soft', onTap: () => s.setSetting('aiCover', 'soft'), child: const ColoredBox(color: C.s1, child: AiCover(kind: 'soft'))),
        _Thumb(
          label: tr('Your photo', 'Tu foto'),
          on: aiCoverKind(s) == 'photo',
          onTap: () async {
            if (Vault.instance.blob('aiCover') != null && aiCoverKind(s) != 'photo') {
              s.setSetting('aiCover', 'photo');
              return;
            }
            try {
              final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
              final b = r?.files.single.bytes;
              if (b == null) return;
              Vault.instance.setBlob('aiCover', base64Encode(await shrinkImage(b, 1800)));
              s.setSetting('aiCover', 'photo');
            } catch (_) {
              if (context.mounted) toast(context, tr('Couldn\'t open that image', 'No se pudo abrir esa imagen'));
            }
          },
          child: Vault.instance.blob('aiCover') != null
              ? const ColoredBox(color: C.s1, child: AiCover(kind: 'photo'))
              : const Center(child: Icon(Ic.imagePlus, size: 20, color: C.faint)),
        ),
      ])),
      if (Vault.instance.blob('aiCover') != null)
        _It('asistente', tr('Change photo', 'Cambiar foto'), sub: tr('Pick another image for the cover.', 'Elige otra imagen para la portada.'), control: Btn(tr('Choose', 'Elegir'), icon: Ic.imagePlus, dense: true, onTap: () async {
          try {
            final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
            final b = r?.files.single.bytes;
            if (b == null) return;
            Vault.instance.setBlob('aiCover', base64Encode(await shrinkImage(b, 1800)));
            s.setSetting('aiCover', 'photo');
          } catch (_) {}
        })),
      _It('asistente', tr('Accounts', 'Cuentas'), sub: aiAccounts(s).isEmpty
          ? tr('Save several (provider, key and model) and switch between them from the message box.', 'Guarda varias (proveedor, clave y modelo) y cambia entre ellas desde la caja de escribir.')
          : tr('${aiAccounts(s).length} saved${activeAiAccount(s) == null ? '' : ' · in use: ${activeAiAccount(s)}'}', '${aiAccounts(s).length} guardadas${activeAiAccount(s) == null ? '' : ' · en uso: ${activeAiAccount(s)}'}'),
          control: Btn(tr('Open assistant', 'Abrir asistente'), icon: Ic.sparkle, dense: true, onTap: () => Nav.instance.go(Dest.ai))),

      _It('apariencia', tr('Cards', 'Tarjetas'), sub: tr('Separate panels with corners, or one continuous surface.', 'Paneles separados con esquinas, o una sola superficie continua.'), block: true, control: _Thumbs(children: [
        _Thumb(label: tr('With cards', 'Con tarjetas'), on: s.setting('frame', 'cards') == 'cards', onTap: () => s.setSetting('frame', 'cards'), child: const _MiniLayout(flat: false)),
        _Thumb(label: tr('Without cards', 'Sin tarjetas'), on: s.setting('frame', 'cards') == 'flat', onTap: () => s.setSetting('frame', 'flat'), child: const _MiniLayout(flat: true)),
      ])),
      _It('fondo', tr('Layout', 'Diseño'), sub: tr('Studio: cards over the frame. Invisible: everything over the background.', 'Estudio: tarjetas sobre el marco. Invisible: todo sobre el fondo.'),
          control: _Seg<String>(items: [('studio', tr('Studio', 'Estudio')), ('glass', 'Invisible')], value: s.setting('layout', 'studio'), onChanged: (v) => s.setSetting('layout', v))),
      if (w.kind == 'desktop')
        _It('fondo', tr('I changed my Windows wallpaper', 'He cambiado el fondo de Windows'), sub: tr('Reads your desktop again.', 'Vuelve a leer tu escritorio.'), control: Btn(tr('Read again', 'Volver a leer'), icon: Ic.refreshCw, dense: true, onTap: () => w.refreshDesktop())),
      if (w.active)
        _It('fondo', tr('Background color (chameleon)', 'Color del fondo (camaleón)'), sub: tr('The accent comes from your wallpaper.', 'El acento sale de tu fondo.'), control: _Switch(w.useAutoAccent, (v) => w.set('accentAuto', v))),
      if (w.hasImage) ...[
        _It('fondo', tr('Type', 'Tipo'), group: tr('Texture', 'Textura'), sub: tr('Fine dots or ASCII over the image.', 'Puntos finos o ASCII encima de la imagen.'),
            control: _Seg<int>(items: [for (var i = 0; i < textureNames.length; i++) (i, textureNames[i])], value: w.texture, onChanged: (v) => w.set('bdTexture:${w.kind}', v))),
        if (w.texture != 4) ...[
          _It('fondo', tr('Size', 'Tamaño'), control: _Slide(value: w.cell, min: 2, max: 14, divisions: 12, fmt: (v) => '${v.round()} px', onChanged: (v) => setW('bdCell:${w.kind}', v))),
          _It('fondo', tr('Thickness', 'Grosor'), control: _Slide(value: w.dot, min: .3, max: 1, onChanged: (v) => setW('bdDot', v))),
          _It('fondo', tr('Intensity', 'Intensidad'), control: _Slide(value: w.mix, min: 0, max: 1, onChanged: (v) => setW('bdMix', v))),
          _It('fondo', tr('Texture on the whole background', 'Textura en todo el fondo'), sub: tr('Also behind the sidebar.', 'También detrás de la barra lateral.'), control: _Switch(w.rootTexture, (v) => w.set('bdRootTexture', v))),
        ],
        _It('fondo', tr('Darken background', 'Oscurecer fondo'), group: tr('Light', 'Luz'), control: _Slide(value: w.rawBackDim, min: 0, max: .8, onChanged: (v) => setW('bdBackDim', v))),
        _It('fondo', tr('Darken panels', 'Oscurecer paneles'), control: _Slide(value: w.rawPanelDim, min: 0, max: .9, onChanged: (v) => setW('bdPanelDim', v))),
        _It('fondo', tr('Blur', 'Desenfoque'), control: _Slide(value: w.blur, min: 0, max: 30, fmt: (v) => '${v.round()}', onChanged: (v) => setW('bdBlur', v))),
      ],

      _It('barra', tr('Side', 'Lado'), sub: tr('Where the lists panel goes.', 'Dónde va el panel de listas.'),
          control: _Seg<String>(items: [('left', tr('Left', 'Izquierda')), ('right', tr('Right', 'Derecha'))], value: s.setting('sideSide', 'left'), onChanged: (v) => s.setSetting('sideSide', v))),
      _It('barra', tr('Width', 'Ancho'), control: _Slide(value: s.setting('sideWidth', 264.0), min: 210, max: 340, divisions: 13, fmt: (v) => '${v.round()}', onChanged: (v) => s.setSetting('sideWidth', v))),
      _It('barra', tr('Shortcut columns', 'Columnas de accesos'), sub: tr('How many pinned shortcuts fit per row.', 'Cuántos accesos fijos caben por fila.'),
          control: _Seg<int>(items: const [(2, '2'), (3, '3'), (4, '4')], value: s.setting('essCols', 3), onChanged: (v) => s.setSetting('essCols', v))),
      _It('barra', tr('Pinned shortcuts', 'Accesos fijos'), sub: tr('What you always keep at hand at the top of the panel.', 'Lo que tienes siempre a mano arriba del panel.'), block: true, control: Wrap(spacing: 6, runSpacing: 6, children: [
        for (final e in allEssentials)
          Pill(
            icon: e.icon,
            label: e.label,
            selected: shownEss.contains(e.id),
            onTap: () {
              final next = [...shownEss];
              next.contains(e.id) ? next.remove(e.id) : next.add(e.id);
              s.setSetting('essentials', next);
            },
          ),
      ])),
      _It('barra', tr('Counters', 'Contadores'), sub: tr('The number of tasks next to each list.', 'El número de tareas junto a cada lista.'), control: _Switch(s.setting('sideCounts', true), (v) => s.setSetting('sideCounts', v))),
      if (systemGlassSupported)
        _It('barra', tr('Hide the Windows title bar', 'Ocultar barra de título de Windows'), sub: tr('Tiqotiqo\'s own window buttons at the top.', 'Botones propios de la ventana arriba.'), control: _Switch(w.hideTitle, (v) => w.set('hideTitle', v))),

      _It('tareas', tr('Show completed', 'Mostrar completadas'), sub: tr('Done tasks stay at the end of the list.', 'Las tareas hechas se quedan al final de la lista.'), control: _Switch(s.showCompleted, (v) => s.setSetting('showCompleted', v))),
      _It('tareas', tr('Show task details', 'Mostrar detalles en las tareas'), sub: tr('Date, tags, subtasks…', 'Fecha, etiquetas, subtareas…'), control: _Switch(s.showDetails, (v) => s.setSetting('showDetails', v))),
      _It('tareas', tr('Week starts on', 'La semana empieza en'), group: tr('Calendar', 'Calendario'),
          control: _Select<int>(value: s.weekStart, items: [(1, tr('Monday', 'Lunes')), (6, tr('Saturday', 'Sábado')), (7, tr('Sunday', 'Domingo'))], onChanged: (v) => s.setSetting('weekStart', v))),
      _It('tareas', tr('24-hour format', 'Formato de 24 horas'), control: _Switch(s.use24h, (v) => s.setSetting('use24h', v))),
      _It('tareas', tr('Week numbers', 'Números de semana'), control: _Switch(s.weekNumbers, (v) => s.setSetting('weekNumbers', v))),
      _It('tareas', tr('Exams in the calendar', 'Exámenes en el calendario'), sub: tr('Your subjects\' exams show in the calendar with their color.', 'Los exámenes de tus asignaturas salen en el calendario con su color.'),
          control: _Switch(s.setting('examsInCalendar', true), (v) => s.setSetting('examsInCalendar', v))),
      _It('tareas', tr('Visible smart lists', 'Listas inteligentes visibles'), group: tr('Lists', 'Listas'), sub: tr('The ones that show in the panel.', 'Las que aparecen en el panel.'), block: true, control: Wrap(spacing: 6, runSpacing: 6, children: [
        for (final sm in SmartList.values)
          Pill(
            label: smartNames[sm]!,
            selected: !s.hiddenSmart.contains(sm.name),
            onTap: () {
              final h = [...s.hiddenSmart];
              h.contains(sm.name) ? h.remove(sm.name) : h.add(sm.name);
              s.setSetting('hiddenSmart', h);
            },
          ),
      ])),

      if (SystemNotifications.supported)
        _It('avisos', tr('System notifications', 'Avisos del sistema'), group: tr('On this phone', 'En este móvil'), sub: tr('They arrive even when Tiqotiqo is closed. If they fail, remove the battery restriction.', 'Llegan aunque Tiqotiqo esté cerrado. Si fallan, quita la restricción de batería.'),
            control: _Switch(s.setting('systemNotify', true), (v) {
              s.setSetting('systemNotify', v);
              SystemNotifications.schedule();
            })),
      if (hasNativeWindow) ...[
        _It('avisos', tr('$desktopName notifications', 'Avisos de $desktopName'), group: tr('On this computer', 'En este ordenador'), sub: tr('If Tiqotiqo is behind, minimized or in the tray, the reminder also shows in $desktopName.', 'Si Tiqotiqo está detrás, minimizado o en la bandeja, el aviso sale también en $desktopName.'),
            control: _Switch(s.setting('systemNotify', true), (v) => s.setSetting('systemNotify', v))),
        _It('avisos', tr('Keep running in the background when closed', 'Seguir en segundo plano al cerrar'), sub: isLinuxDesktop
                ? tr('Closing the window hides Tiqotiqo and reminders keep coming. Open it again from the app menu or its tray icon (if your desktop has one). To quit: icon › Quit, or Ctrl Q.', 'Cerrar la ventana esconde Tiqotiqo y los avisos siguen saltando. Vuelve a abrirlo desde el menú de aplicaciones o desde su icono en la bandeja (si tu escritorio la tiene). Para salir: icono › Salir, o Ctrl Q.')
                : tr('Closing the window leaves Tiqotiqo in the tray and reminders keep coming. To quit: right-click its icon › Quit.', 'Cerrar la ventana deja Tiqotiqo en la bandeja y los avisos siguen saltando. Para salir: clic derecho en su icono › Salir.'),
            control: _Switch(s.setting('keepTray', true), (v) {
              s.setSetting('keepTray', v);
              NativeWindow.keepInTray(v);
            })),
        _It('avisos', tr('Open at startup', 'Abrir al encender el ordenador'), sub: tr('Starts hidden in the tray, ready to remind you.', 'Arranca escondido en la bandeja, listo para avisarte.'),
            control: _Autostart()),
      ],
      _It('avisos', tr('Default reminder', 'Recordatorio por defecto'), sub: tr('For tasks with a time. You can pick several.', 'En las tareas con hora. Puedes elegir varios.'), control: Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(
          child: Btn(s.defaultReminders.isEmpty ? tr('None', 'Ninguno') : s.defaultReminders.map((m) => describeReminder(m)).join(', '), dense: true, onTap: () async {
            final m = await pickReminder(context, allDay: false);
            if (m == null) return;
            final cur = [...s.defaultReminders];
            cur.contains(m) ? cur.remove(m) : cur.add(m);
            s.setSetting('defaultReminders', cur..sort());
          }),
        ),
        if (s.defaultReminders.isNotEmpty) ...[const SizedBox(width: 4), IconBtn(Ic.x, size: 28, iconSize: 14, tip: tr('Remove', 'Quitar'), onTap: () => s.setSetting('defaultReminders', <int>[]))],
      ])),
      _It('avisos', tr('Reminder time', 'Hora del aviso'), sub: tr('For all-day tasks without a time.', 'Para las tareas sin hora, de todo el día.'), control: Btn(_hm(s.setting('allDayReminder', 9 * 60)), dense: true, onTap: () async {
        final v = s.setting('allDayReminder', 9 * 60);
        final t = await pickTimeSq(context: context, initialTime: TimeOfDay(hour: v ~/ 60, minute: v % 60));
        if (t != null) s.setSetting('allDayReminder', t.hour * 60 + t.minute);
      })),
      _It('avisos', tr('Daily summary', 'Resumen diario'), sub: tr('A reminder with what you have today.', 'Un aviso con lo que tienes para hoy.'), control: Row(mainAxisSize: MainAxisSize.min, children: [
        if (s.setting('dailyDigest', -1) >= 0) ...[
          Btn(_hm(s.setting('dailyDigest', -1)), dense: true, onTap: () async {
            final v = s.setting('dailyDigest', 8 * 60);
            final t = await pickTimeSq(context: context, initialTime: TimeOfDay(hour: v ~/ 60, minute: v % 60));
            if (t != null) s.setSetting('dailyDigest', t.hour * 60 + t.minute);
          }),
          const SizedBox(width: Sp.sm),
        ],
        _Switch(s.setting('dailyDigest', -1) >= 0, (v) => s.setSetting('dailyDigest', v ? 8 * 60 : -1)),
      ])),
      _It('avisos', tr('Sound and flash on reminders', 'Sonido y parpadeo al avisar'), control: _Switch(s.setting('reminderSound', true), (v) => s.setSetting('reminderSound', v))),

      _It('organizar', tr('Tags', 'Etiquetas'), sub: tr('${s.allTags.length} · rename, colors, merge and delete', '${s.allTags.length} · renombrar, colores, unir y borrar'), control: const _Chevron(),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TagsManager()))),
      _It('organizar', tr('Templates and filters', 'Plantillas y filtros'), sub: tr('${s.templates.length + s.listTemplates.length} templates · ${s.filters.length} filters', '${s.templates.length + s.listTemplates.length} plantillas · ${s.filters.length} filtros'), control: const _Chevron(),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TemplatesManager()))),
      _It('organizar', tr('External calendars', 'Calendarios externos'), sub: tr('${s.sources.length} connected · Google, Outlook, iCloud via .ics', '${s.sources.length} conectados · Google, Outlook, iCloud por .ics'), control: const _Chevron(), onTap: () => showCalendars(context)),

      _It('apariencia', tr('Open where I left off', 'Abrir donde lo dejé'), group: tr('On open', 'Al abrir'), sub: Nav.instance.wide ? tr('Your tabs and section from last time. The window remembers its size and position.', 'Las pestañas y la sección de la última vez. La ventana recuerda su tamaño y su sitio.') : tr('You go back to the section from last time.', 'Vuelves a la sección de la última vez.'),
          control: _Switch(s.setting('restoreNav', true), (v) => s.setSetting('restoreNav', v))),
      _It('datos', tr('Lock with PIN', 'Bloquear con PIN'), group: tr('Lock', 'Bloqueo'), sub: tr('On open and after a while away.', 'Al abrir y tras un rato fuera.'), control: _Switch(AppLock.instance.enabled, (v) async {
        if (!v) {
          AppLock.instance.setPin(null);
          setState(() {});
          return;
        }
        final pin = await _askPin(context);
        if (pin != null) AppLock.instance.setPin(pin);
        if (mounted) setState(() {});
      })),
      if (AppLock.instance.enabled)
        _It('datos', tr('Lock after', 'Bloquear tras'), control: _Select<int>(
          value: s.setting('lockAfter', 5),
          items: [(0, tr('On leave', 'Al salir')), (1, '1 min'), (5, '5 min'), (15, '15 min'), (60, tr('1 hour', '1 hora'))],
          onChanged: (v) => s.setSetting('lockAfter', v),
        )),

      _It('datos', tr('Sync between devices', 'Sincronizar entre dispositivos'), group: tr('Sync', 'Sincronizar'), sub: tr('The same on your phone, tablet and computer, through your own cloud.', 'Lo mismo en el móvil, la tablet y el ordenador, por tu propia nube.'), block: true, control: const SyncPanel()),
      if (AutoBackup.folder != null) ...[
        _It('datos', tr('Daily automatic backup', 'Copia automática cada día'), group: tr('Automatic backups', 'Copias automáticas'),
            sub: tr('When you open Tiqotiqo, once a day. The last ${AutoBackup.keep} are kept on your computer. To restore one: "Import backup".', 'Al abrir Tiqotiqo, una vez al día. Se guardan las ${AutoBackup.keep} últimas en tu ordenador. Para recuperar una: «Importar copia».'),
            control: _Switch(s.setting('autoBackup', true), (v) => s.setSetting('autoBackup', v))),
        _It('datos', tr('Last backup', 'Última copia'), sub: s.setting<String>('lastBackup', '').isEmpty ? tr('None yet', 'Aún ninguna') : s.setting<String>('lastBackup', ''),
            control: Row(mainAxisSize: MainAxisSize.min, children: [
              Btn(tr('Back up now', 'Hacer ahora'), icon: Ic.archive, dense: true, onTap: () async {
                final r = await AutoBackup.runNow();
                if (context.mounted) toast(context, r == null ? tr('Couldn\'t make the backup', 'No se pudo hacer la copia') : tr('Backup done', 'Copia hecha'));
                if (mounted) setState(() {});
              }),
              if (isDesktop) ...[
                const SizedBox(width: Sp.sm),
                Btn(tr('Open folder', 'Abrir carpeta'), icon: Ic.folder, dense: true, ghost: true, onTap: AutoBackup.openFolder),
              ],
            ])),
      ],
      _It('datos', tr('Export backup', 'Exportar copia'), group: tr('Full backup', 'Copia completa'), sub: tr('Everything in one JSON: tasks, habits, Focus, vault, studies, sketches, attachments and settings.', 'Todo en un JSON: tareas, hábitos, Focus, bóveda, estudios, lienzos, adjuntos y ajustes.'),
          control: Btn(tr('Export', 'Exportar'), icon: Ic.download, dense: true, onTap: () => _export(context))),
      _It('datos', tr('Import backup', 'Importar copia'), sub: tr('Merges the backup with what you already have.', 'Une la copia con lo que ya tienes.'), control: Btn(tr('Import', 'Importar'), icon: Ic.upload, dense: true, onTap: () => _import(context))),
      _It('datos', tr('Copy everything as JSON', 'Copiar todo como JSON'), control: Btn(tr('Copy', 'Copiar'), icon: Ic.clipboardCopy, dense: true, onTap: () {
        Clipboard.setData(ClipboardData(text: s.exportJson()));
        toast(context, tr('Copied', 'Copiado'));
      })),
      _It('datos', tr('Export tasks (CSV)', 'Exportar tareas (CSV)'), group: tr('Tasks', 'Tareas'), sub: tr('For Excel, Sheets or other apps.', 'Para Excel, Sheets u otras apps.'),
          control: Btn(tr('Export', 'Exportar'), icon: Ic.fileSpreadsheet, dense: true, onTap: () => _save(context, 'tiqo-tareas.csv', s.exportCsv(), 'csv'))),
      _It('datos', tr('Import CSV', 'Importar CSV'), sub: tr('Exports from TickTick, Todoist, Microsoft To Do or any table with a title.', 'Copias de TickTick, Todoist, Microsoft To Do o cualquier tabla con título.'),
          control: Btn(tr('Import', 'Importar'), icon: Ic.upload, dense: true, onTap: () => _importCsv(context))),
      _It('datos', tr('Weekly summary', 'Resumen de la semana'), sub: tr('What\'s done and what\'s pending, in Markdown.', 'Lo hecho y lo pendiente, en Markdown.'), control: Btn(tr('Copy', 'Copiar'), icon: Ic.calendarDays, dense: true, onTap: () {
        final today = dateOnly(DateTime.now());
        final from = addDays(today, -((today.weekday - s.weekStart) % 7));
        Clipboard.setData(ClipboardData(text: s.summary(from, addDays(today, 1))));
        toast(context, tr('Summary copied', 'Resumen copiado'));
      })),

      for (final g in shortcutGroups) _It('atajos', g.$1, block: true, control: _KeyGrid(rows: g.$2)),

      if (HomeWidgets.supported) _It('widgets', tr('Pick and add', 'Elige y añade'), sub: tr('This is how they\'ll look on your home screen. They update on their own as you use the app.', 'Así se verán en tu pantalla de inicio. Se actualizan solos al usar la app.'), block: true, control: Padding(padding: EdgeInsets.only(top: 14), child: WidgetGallery())),
      const _It('acerca', '', block: true, control: AboutHero()),
      _It('acerca', tr('Website', 'Página web'), group: 'Tiqotiqo', sub: 'tiqotiqo.github.io', control: const _Chevron(), onTap: () => openExternal(websiteUrl)),
      _It('acerca', tr('Code on GitHub', 'Código en GitHub'), sub: 'Tiqotiqo/Tiqo', control: const _Chevron(), onTap: () => openExternal(repoUrl)),
      _It('acerca', tr('Report a bug or suggest an improvement', 'Avisar de un fallo o pedir una mejora'), sub: tr('It\'s a beta: every report helps.', 'Es una beta: cada aviso ayuda.'), control: const _Chevron(), onTap: () => openExternal(issuesUrl)),
      _It('acerca', tr('Write to me', 'Escríbeme'), sub: contactEmail, control: const _Chevron(), onTap: () => openExternal('mailto:$contactEmail')),
      _It('acerca', tr('Buy me a coffee', 'Invítame a un café'), sub: 'Ko-fi', control: const _Chevron(), onTap: () => openExternal(supportUrl)),
      _It('acerca', tr('Private and offline', 'Privado y sin conexión'), group: tr('Privacy and license', 'Privacidad y licencia'), sub: tr('Everything is saved on this device. No accounts, no ads and no tracking.', 'Todo se guarda en este dispositivo. Sin cuentas, sin anuncios y sin rastreo.')),
      _It('acerca', tr('License', 'Licencia'), sub: tr('Free software under GPL-3.0: use it, study it, change it and share it.', 'Software libre GPL-3.0: úsalo, estúdialo, cámbialo y compártelo.'), control: const _Chevron(), onTap: () => openExternal('https://www.gnu.org/licenses/gpl-3.0.html')),
      _It('acerca', tr('Third-party licenses', 'Licencias de terceros'), control: const _Chevron(), onTap: () => showThirdParty(context)),
    ];
  }

  Future<void> _pickImage(BuildContext context) async {
    try {
      final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
      final bytes = r?.files.single.bytes;
      if (bytes == null) return;
      final ok = await Wallpaper.instance.setCustom(bytes);
      if (!ok && context.mounted) toast(context, tr('Couldn\'t open that image', 'No se pudo abrir esa imagen'));
    } catch (e) {
      if (context.mounted) toast(context, tr('Couldn\'t open: $e', 'No se pudo abrir: $e'));
    }
  }

  static String _hm(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

  Future<String?> _askPin(BuildContext context) async {
    final a = TextEditingController();
    final b = TextEditingController();
    String? out;
    await showSqDialog<void>(
      context,
      width: 380,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(Sp.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('New PIN', 'Nuevo PIN'), style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
          const SizedBox(height: Sp.xs + 2),
          Text(tr('4 to 8 digits.', 'De 4 a 8 cifras.'), style: TextStyle(color: C.muted, fontSize: Fs.md)),
          const SizedBox(height: Sp.lg),
          Field(controller: a, hint: 'PIN', autofocus: true, obscure: true),
          const SizedBox(height: Sp.sm),
          Field(controller: b, hint: tr('Repeat it', 'Repítelo'), obscure: true),
          const SizedBox(height: Sp.xl),
          dialogActions(ctx, ok: tr('Save PIN', 'Guardar PIN'), onOk: () {
            final ok = RegExp(r'^\d{4,8}$').hasMatch(a.text) && a.text == b.text;
            if (!ok) {
              toast(ctx, a.text == b.text ? tr('The PIN must be 4 to 8 digits', 'El PIN son de 4 a 8 cifras') : tr('The two PINs don\'t match', 'Los dos PIN no coinciden'));
              return;
            }
            out = a.text;
            Navigator.pop(ctx);
          }),
        ]),
      ),
    );
    a.dispose();
    b.dispose();
    return out;
  }

  Future<void> _save(BuildContext context, String name, String text, String ext) async {
    try {
      final r = await FilePicker.platform.saveFile(fileName: name, bytes: Uint8List.fromList(utf8.encode(text)), type: FileType.custom, allowedExtensions: [ext]);
      if (context.mounted && r != null) toast(context, tr('Saved', 'Guardado'));
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: text));
      if (context.mounted) toast(context, tr('Couldn\'t save; copied to the clipboard', 'No se pudo guardar; copiado al portapapeles'));
    }
  }

  Future<void> _importCsv(BuildContext context) async {
    try {
      final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['csv', 'txt'], withData: true);
      final bytes = r?.files.single.bytes;
      if (bytes == null) return;
      final n = AppState.instance.importCsv(utf8.decode(bytes, allowMalformed: true));
      if (context.mounted) toast(context, n == 0 ? tr('No tasks found in the file', 'No se encontraron tareas en el archivo') : tr('$n tasks imported', '$n tareas importadas'), undo: n > 0);
    } catch (e) {
      if (context.mounted) toast(context, tr('Couldn\'t import: $e', 'No se pudo importar: $e'));
    }
  }

  Future<void> _export(BuildContext context) async {
    final s = AppState.instance;
    final bytes = Uint8List.fromList(utf8.encode(s.exportJson()));
    final d = DateTime.now();
    final name = 'tiqo-${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}.json';
    try {
      final r = await FilePicker.platform.saveFile(fileName: name, bytes: bytes, type: FileType.custom, allowedExtensions: ['json']);
      if (context.mounted && r != null) toast(context, tr('Backup saved', 'Copia guardada'));
    } catch (e) {
      await Clipboard.setData(ClipboardData(text: s.exportJson()));
      if (context.mounted) toast(context, tr('Couldn\'t save; copied to the clipboard', 'No se pudo guardar; copiado al portapapeles'));
    }
  }

  Future<void> _import(BuildContext context) async {
    try {
      final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json'], withData: true);
      final bytes = r?.files.single.bytes;
      if (bytes == null) return;
      final n = AppState.instance.importJson(utf8.decode(bytes));
      if (context.mounted) toast(context, tr('$n items imported', '$n elementos importados'), undo: true);
    } catch (e) {
      if (context.mounted) toast(context, tr('Couldn\'t import: $e', 'No se pudo importar: $e'));
    }
  }
}

class _Page extends StatelessWidget {
  const _Page({required this.scroll, required this.title, required this.sub, required this.items, required this.showSec, this.onMenu, this.top});
  final ScrollController scroll;
  final String title;
  final String sub;
  final List<_It> items;
  final bool showSec;
  final VoidCallback? onMenu;
  final Widget? top;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    String? lastSec;
    for (var i = 0; i < items.length; i++) {
      final it = items[i];
      final head = showSec ? (it.sec != lastSec ? _secs.firstWhere((x) => x.id == it.sec).name : null) : it.group;
      lastSec = it.sec;
      if (head != null) {
        rows.add(Padding(
          padding: EdgeInsets.only(top: rows.isEmpty ? 0 : Sp.x2, bottom: Sp.xs),
          child: Text(head, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
        ));
      } else if (rows.isNotEmpty) {
        rows.add(const Divider(height: 1, thickness: 1, color: C.lineSoft));
      }
      rows.add(_Row(it));
    }
    if (items.isEmpty) {
      rows.add(Padding(
        padding: EdgeInsets.only(top: Sp.x3),
        child: EmptyState(icon: Ic.search, title: tr('Nothing here', 'Nada por aquí'), subtitle: tr('Try another word: "background", "PIN", "week"…', 'Prueba con otra palabra: «fondo», «PIN», «semana»…')),
      ));
    }
    Widget box(Widget child) => Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 820), child: child));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.xl + 4, Sp.xl, Sp.sm),
        child: box(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            if (onMenu != null) ...[MenuDots(onTap: onMenu), const SizedBox(width: 6)],
            Expanded(child: Text(title, style: const TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.5))),
          ]),
          const SizedBox(height: Sp.xs),
          Text(sub, style: const TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500)),
        ])),
      ),
      Expanded(
        child: EdgeFade(
          top: 28,
          bottom: 40,
          child: ListView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.lg, Sp.xl, Sp.x3 * 2),
            children: [
              box(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [?top, ...rows])),
            ],
          ),
        ),
      ),
    ]);
  }
}

class _Row extends StatefulWidget {
  const _Row(this.it);
  final _It it;

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  bool _h = false;

  static bool _fitsBeside(BuildContext context, String title, double w) {
    final tp = TextPainter(
      text: TextSpan(text: title, style: DefaultTextStyle.of(context).style.merge(const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500))),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final ok = tp.width <= w * .6;
    tp.dispose();
    return ok;
  }

  @override
  Widget build(BuildContext context) {
    final it = widget.it;
    final text = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      AnimatedDefaultTextStyle(
        duration: Mo.fast,
        style: TextStyle(fontFamily: appFont, fontSize: Fs.md, fontWeight: FontWeight.w500, color: _h ? Colors.white : C.text, height: 1.3),
        child: it.title.split(' ').length <= 3 ? FitText(it.title, minScale: .85) : Text(it.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      ),
      if (it.sub != null) ...[
        const SizedBox(height: 3),
        Text(it.sub!, style: const TextStyle(fontSize: Fs.sm, color: C.faint, height: 1.4)),
      ],
    ]);
    final body = LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 600;
      final labelW = (c.maxWidth * .38).clamp(200.0, 280.0);
      Widget? control = it.control;
      if (it.title.isEmpty && control != null) return Padding(padding: const EdgeInsets.symmetric(vertical: Sp.lg), child: control);
      if (!wide || control == null) {
        final stack = control is _Slide || control is _Seg;
        if (stack && control is _Slide) control = control.stretched();
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: Sp.lg),
          child: stack
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [text, const SizedBox(height: Sp.md), control!])
              : it.block || control == null
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  text,
                  if (control != null) ...[const SizedBox(height: Sp.md), Align(alignment: Alignment.centerLeft, child: control)],
                ])
              : _fitsBeside(context, it.title, c.maxWidth * 1.4)
              ? Row(children: [
                  Expanded(child: text),
                  const SizedBox(width: Sp.md),
                  ConstrainedBox(constraints: BoxConstraints(maxWidth: c.maxWidth * .46), child: control),
                ])
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  text,
                  const SizedBox(height: Sp.sm),
                  Align(alignment: Alignment.centerLeft, child: control),
                ]),
        );
      }
      if (control is _KeyGrid) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: Sp.lg),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [text, const SizedBox(height: Sp.md), control]),
        );
      }
      final link = control is _Chevron;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Sp.lg),
        child: Row(crossAxisAlignment: it.block ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
          SizedBox(width: labelW, child: text),
          const SizedBox(width: Sp.x2),
          Expanded(child: Align(alignment: link ? Alignment.centerRight : Alignment.centerLeft, child: control)),
        ]),
      );
    });
    if (it.onTap == null) return body;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: it.onTap, child: body),
    );
  }
}

class _Chevron extends StatelessWidget {
  const _Chevron();
  @override
  Widget build(BuildContext context) => const Icon(Ic.chevronRight, size: 16, color: C.faint);
}

class _Switch extends StatelessWidget {
  const _Switch(this.value, this.onChanged);
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Toggle(value, onChanged);
}

class _Slide extends StatelessWidget {
  const _Slide({required this.value, required this.min, required this.max, required this.onChanged, this.divisions, this.fmt, this.width = 250});
  final double width;

  _Slide stretched() => _Slide(value: value, min: min, max: max, onChanged: onChanged, divisions: divisions, fmt: fmt, width: double.infinity);
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final String Function(double)? fmt;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        child: Row(children: [
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(overlayShape: SliderComponentShape.noOverlay, showValueIndicator: ShowValueIndicator.never),
              child: Slider(value: value.clamp(min, max), min: min, max: max, divisions: divisions, onChanged: onChanged),
            ),
          ),
          const SizedBox(width: Sp.md),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 46),
            child: Text(fmt?.call(value) ?? (max <= 1 ? '${(value * 100).round()} %' : value.toStringAsFixed(1)),
                maxLines: 1, softWrap: false, textAlign: TextAlign.end, style: const TextStyle(fontSize: Fs.xs, color: C.muted, fontFeatures: [ui.FontFeature.tabularFigures()])),
          ),
        ]),
      );
}

class _Seg<T> extends StatelessWidget {
  const _Seg({required this.items, required this.value, required this.onChanged});
  final List<(T, String)> items;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final longest = items.fold<int>(0, (m, e) => e.$2.length > m ? e.$2.length : m);
    final each = (longest * 7.5 + 26).clamp(40.0, 110.0);
    return SizedBox(
      width: each * items.length + 6,
      child: SegTabs<T>(dense: true, items: [for (final (v, l) in items) (v, l, null)], value: value, onChanged: onChanged),
    );
  }
}

class _Select<T> extends StatelessWidget {
  const _Select({required this.value, required this.items, required this.onChanged});
  final T value;
  final List<(T, String)> items;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final label = items.firstWhere((e) => e.$1 == value, orElse: () => items.first).$2;
    return Builder(builder: (bc) {
      return Hover(
        onTap: () async {
          final box = bc.findRenderObject() as RenderBox;
          final at = box.localToGlobal(Offset(0, box.size.height + 4));
          final v = await menuAt<T>(bc, at, [for (final (v, l) in items) MenuOpt(v, l, selected: v == value)]);
          if (v != null) onChanged(v);
        },
        color: C.s4,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        builder: (h) => SizedBox(
          height: 30,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text)),
            const SizedBox(width: 6),
            Icon(Ic.mExpandMoreRounded, size: 16, color: h ? C.text : C.faint),
          ]),
        ),
      );
    });
  }
}

class _Thumbs extends StatelessWidget {
  const _Thumbs({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final n = children.length;
        if (n <= 4 && c.maxWidth < n * 128 + (n - 1) * Sp.md) {
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < n; i++) ...[if (i > 0) const SizedBox(width: Sp.sm + 2), Expanded(child: children[i])],
          ]);
        }
        return Wrap(spacing: Sp.md, runSpacing: Sp.md, children: children);
      });
}

class _Thumb extends StatefulWidget {
  const _Thumb({required this.label, required this.on, required this.onTap, required this.child});
  final String label;
  final bool on;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_Thumb> createState() => _ThumbState();
}

class _ThumbState extends State<_Thumb> {
  bool _h = false;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: Pressable(
        onTap: w.onTap,
        child: SizedBox(
          width: 128,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AnimatedContainer(
              duration: Mo.fast,
              height: MediaQuery.sizeOf(context).width < 600 ? 56 : 80,
              decoration: sqBox(color: C.s1, r: R.md, border: w.on ? C.text2 : (_h ? C.lineStrong : C.line), bw: w.on ? 1.5 : 1),
              child: Stack(fit: StackFit.expand, children: [
                Padding(padding: const EdgeInsets.all(1.5), child: SqClip(r: R.md - 1.5, child: w.child)),
                if (w.on)
                  Positioned(
                    right: 6,
                    top: 6,
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: const BoxDecoration(color: C.text, shape: BoxShape.circle),
                      child: const Icon(Ic.mCheckRounded, size: 11, color: C.onPrimary),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: Sp.sm),
            Text(w.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: w.on ? C.text : C.muted)),
          ]),
        ),
      ),
    );
  }
}

class _MiniApp extends StatelessWidget {
  const _MiniApp({this.glass = false, this.frosted = false});
  final bool glass;
  final bool frosted;

  @override
  Widget build(BuildContext context) {
    Widget bar(double w, [double o = .22]) => Container(width: w, height: 4, decoration: BoxDecoration(color: Colors.white.withValues(alpha: o), borderRadius: BorderRadius.circular(2)));
    return Stack(fit: StackFit.expand, children: [
      if (glass)
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: frosted ? const [Color(0xFF3A3F55), Color(0xFF6B5A4A)] : const [Color(0xFF2F3A44), Color(0xFF4F4436), Color(0xFF26302A)],
            ),
          ),
        )
      else
        const ColoredBox(color: C.bg),
      if (glass) ColoredBox(color: const Color(0xFF0B0B0D).withValues(alpha: frosted ? .55 : .7)),
      Padding(
        padding: const EdgeInsets.all(6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(width: 10, child: Column(children: [for (var i = 0; i < 4; i++) Padding(padding: const EdgeInsets.only(bottom: 5), child: Container(width: 5, height: 5, decoration: BoxDecoration(color: Colors.white.withValues(alpha: i == 0 ? .5 : .18), shape: BoxShape.circle)))])),
          const SizedBox(width: 4),
          Expanded(
            child: Container(
              decoration: BoxDecoration(color: glass ? Colors.white.withValues(alpha: .05) : C.s2, borderRadius: BorderRadius.circular(5), border: Border.all(color: C.line)),
              padding: const EdgeInsets.all(7),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                bar(34, .5),
                const SizedBox(height: 7),
                bar(56),
                const SizedBox(height: 4),
                bar(44),
                const SizedBox(height: 4),
                bar(50),
              ]),
            ),
          ),
        ]),
      ),
    ]);
  }
}

final Map<int, Future<ui.Image?>> _thumbs = {};

class _SkyThumb extends StatelessWidget {
  const _SkyThumb(this.kind);
  final int kind;

  @override
  Widget build(BuildContext context) {
    final f = _thumbs.putIfAbsent(kind, () => Wallpaper.instance.renderSky(kind, const Size(256, 160)));
    return FutureBuilder<ui.Image?>(
      future: f,
      builder: (_, snap) => snap.data == null ? const ColoredBox(color: C.s3) : RawImage(image: snap.data, fit: BoxFit.cover),
    );
  }
}

class _MiniLayout extends StatelessWidget {
  const _MiniLayout({required this.flat});
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final g = flat ? 0.0 : 3.0;
    final r = flat ? 0.0 : 4.0;
    Widget lines(int n) => Padding(
          padding: const EdgeInsets.all(6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < n; i++)
              Container(
                margin: const EdgeInsets.only(bottom: 4),
                width: i == 0 ? 22 : 14 + (i * 7) % 18,
                height: 3,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: i == 0 ? .35 : .16), borderRadius: BorderRadius.circular(2)),
              ),
          ]),
        );
    BoxDecoration box(Color c) => BoxDecoration(
          color: c,
          borderRadius: BorderRadius.circular(r),
          border: flat ? null : Border.all(color: C.active),
        );
    return Container(
      color: kBackdrop,
      padding: EdgeInsets.fromLTRB(0, g + 2, g, g),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(width: 12),
        Expanded(flex: 3, child: Container(decoration: box(flat ? C.s3 : C.s1), child: lines(4))),
        SizedBox(width: g),
        Expanded(flex: 6, child: Container(decoration: box(C.s2), child: lines(5))),
        SizedBox(width: g),
        Expanded(flex: 3, child: Container(decoration: box(flat ? C.s3 : C.s1), child: lines(3))),
      ]),
    );
  }
}

class _Autostart extends StatefulWidget {
  const _Autostart();

  @override
  State<_Autostart> createState() => _AutostartState();
}

class _AutostartState extends State<_Autostart> {
  bool _on = false;

  @override
  void initState() {
    super.initState();
    NativeWindow.autostart().then((v) {
      if (mounted) setState(() => _on = v);
    });
  }

  @override
  Widget build(BuildContext context) => Toggle(_on, (v) async {
        setState(() => _on = v);
        final real = await NativeWindow.autostart(v);
        if (mounted) setState(() => _on = real);
      });
}

class _KeyGrid extends StatelessWidget {
  const _KeyGrid({required this.rows});
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final cols = c.maxWidth >= 560 ? 2 : 1;
        final per = (rows.length / cols).ceil();
        Widget cell((String, String) r, bool top) => Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: Sp.md),
              decoration: BoxDecoration(border: top ? null : const Border(top: BorderSide(color: C.lineSoft))),
              child: Row(children: [
                Expanded(child: Text(r.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: C.text2))),
                for (final (i, part) in r.$1.split(' ').where((x) => x.isNotEmpty).indexed) ...[if (i > 0) const SizedBox(width: 4), Kbd(part)],
              ]),
            );
        Widget column(List<(String, String)> xs) => Container(
              decoration: BoxDecoration(color: C.s4, borderRadius: BorderRadius.circular(R.md), border: Border.all(color: C.line)),
              child: Column(children: [for (var i = 0; i < xs.length; i++) cell(xs[i], i == 0)]),
            );
        if (cols == 1) return column(rows);
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: column(rows.sublist(0, per))),
          const SizedBox(width: Sp.md),
          Expanded(child: rows.length > per ? column(rows.sublist(per)) : const SizedBox()),
        ]);
      });
}
