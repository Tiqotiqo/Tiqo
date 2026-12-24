import '../pickers.dart';
import '../../mobile/m_kit.dart';
import '../../app/back_layer.dart';
import '../../app/dock.dart' show dockTabs;
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../mobile/m_widgets.dart' show HomeWidgets, WidgetGallery;
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/look.dart';
import '../../app/sidebar.dart' show allEssentials, panelViews;
import '../../app/theme.dart';
import '../../app/wallpaper.dart';
import 'wallpaper_section.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../logic/reminders.dart';
import '../../app/nav.dart';
import '../../app/sidebar.dart' show destIcons;
import '../../data/vault.dart';
import '../../app/native/drag_zone.dart' show NativeWindow;
import '../../app/native/glass.dart' show WindowGlass;
import '../../app/native/win_native.dart' show desktopName, hasNativeWindow, isDesktop, isLinuxDesktop, openExternal;
import '../../logic/backups.dart';
import '../../logic/live_cards.dart';
import '../../logic/system_notifications.dart';
import '../../app/desk/host.dart' show DeskIslandHost;
import '../ai/ai_cover.dart';
import '../home/home_view.dart' show shrinkImage;
import '../calendar/calendars_dialog.dart';
import '../common.dart';
import '../dots.dart';
import '../mascot.dart';
import '../shortcuts_help.dart';
import '../kit.dart';
import '../today/day_strip.dart' show DayNumber;
import '../lock.dart';
import '../tasks/task_extras.dart' show pickReminder;
import '../../logic/updates.dart';
import '../../app/lang.dart';
import 'about.dart';
import 'glass_row.dart';
import 'look_picker.dart';
import 'managers.dart';
import 'sync_panel.dart';
import '../../app/ui_scale.dart';

part 'settings_rows.dart';
part 'settings_preview.dart';

class _Sec {
  const _Sec(this.id, this.name, this.icon, this.sub);
  final String id;
  final String name;
  final IconData icon;
  final String sub;
}

const _secGroups = [
  ['apariencia', 'fondo', 'barra'],
  ['general', 'secciones', 'tareas', 'avisos'],
  ['asistente', 'organizar', 'datos'],
  ['widgets', 'atajos', 'acerca'],
];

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
            if (i > 0) Padding(padding: EdgeInsets.only(left: 54, right: 16), child: SizedBox(height: 1, width: double.infinity, child: ColoredBox(color: M.sep))),
            MPress(
              onTap: () => onOpen(x),
              scale: 1,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(children: [
                  SizedBox(width: 24, child: Icon(x.icon, size: 21, color: C.text2)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(x.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.2)),
                      const SizedBox(height: 2),
                      Text(_nowIn(x.id) ?? x.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, color: C.faint)),
                    ]),
                  ),
                  const SizedBox(width: 6),
                  Icon(Ic.chevronRight, size: 17, color: C.dim),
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
  _Sec('apariencia', tr('Appearance', 'Apariencia'), Ic.palette, tr('Light, dark, font, color and motion', 'Claro, oscuro, letra, color y movimiento')),
  _Sec('fondo', tr('Background', 'Fondo'), Ic.gallery, tr('Solid, invisible or with an image', 'Liso, invisible o con imagen')),
  _Sec('barra', tr('Sidebar', 'Barra lateral'), Ic.panelLeft, tr('Side, width and what it shows', 'Lado, ancho y qué enseña')),
  _Sec('general', tr('General', 'General'), Ic.settings2, tr('Language and what happens on open', 'Idioma y qué pasa al abrir')),
  _Sec('secciones', tr('Sections', 'Secciones'), Ic.squaresFour, tr('Turn off what you don\'t use. Your data isn\'t deleted.', 'Apaga lo que no uses. Tus datos no se borran.')),
  _Sec('tareas', tr('Tasks and calendar', 'Tareas y calendario'), Ic.listChecks, tr('How your tasks and week look', 'Cómo se ven tus tareas y tu semana')),
  _Sec('avisos', tr('Reminders', 'Recordatorios'), Ic.bell, tr('When and how Tiqotiqo reminds you', 'Cuándo y cómo te avisa Tiqotiqo')),
  _Sec('asistente', 'Tiqo', Ic.chatAi, tr('Chat cover and AI accounts', 'Portada del chat y cuentas de IA')),
  _Sec('organizar', tr('Organization', 'Organización'), Ic.hash, tr('Tags, templates and calendars', 'Etiquetas, plantillas y calendarios')),
  _Sec('datos', tr('Privacy and data', 'Privacidad y datos'), Ic.lockKey, tr('PIN, sync and backups', 'PIN, sincronizar y copias')),
  _Sec('widgets', 'Widgets', Ic.listPlus, tr('Your day on the home screen', 'Tu día en la pantalla de inicio')),
  _Sec('atajos', tr('Shortcuts', 'Atajos'), Ic.keyboard, tr('Everything works from the keyboard', 'Todo se puede hacer con teclado')),
  _Sec('acerca', tr('About', 'Acerca de'), Ic.info, tr('Tiqotiqo, private and offline', 'Tiqotiqo, privado y sin conexión')),
];

String? _nowIn(String id) {
  final s = AppState.instance;
  switch (id) {
    case 'apariencia':
      final look = switch (Look.mode) { LookMode.light => tr('Light', 'Claro'), LookMode.dark => tr('Dark', 'Oscuro'), LookMode.system => tr('System', 'Sistema') };
      return '$look · ${appFont == 'NunitoHeavy' ? tr('Nunito Bold', 'Nunito gruesa') : appFont} · ${(textScale * 100).round()} %';
    case 'general':
      final code = s.setting<String>('lang', '');
      return code.isEmpty ? tr('System language', 'Idioma del sistema') : Lang.options.firstWhere((o) => o.$1 == code, orElse: () => Lang.options.first).$2;
    case 'secciones':
      final all = optionalDests.keys.where((d) => !onPhone || d != Dest.home);
      return tr('${all.where(destOn).length} of ${all.length} on', '${all.where(destOn).length} de ${all.length} encendidas');
    case 'tareas':
      final day = switch (s.weekStart) { 6 => tr('Saturday', 'sábado'), 7 => tr('Sunday', 'domingo'), _ => tr('Monday', 'lunes') };
      return tr('Week from $day · ${s.use24h ? '24' : '12'} h', 'Semana desde el $day · ${s.use24h ? '24' : '12'} h');
    case 'avisos':
      final r = s.defaultReminders;
      final at = fmtMinutes(s.setting('allDayReminder', 9 * 60));
      return '${r.isEmpty ? tr('No default reminder', 'Sin recordatorio por defecto') : r.map((m) => describeReminder(m)).join(', ')} · ${tr('all-day at $at', 'todo el día a las $at')}';
    case 'asistente':
      return activeAiAccount(s) ?? tr('No AI connected', 'Sin IA conectada');
    case 'organizar':
      final n = s.allTags.length, k = s.sources.length;
      return tr('$n ${n == 1 ? 'tag' : 'tags'} · $k ${k == 1 ? 'calendar' : 'calendars'}', '$n ${n == 1 ? 'etiqueta' : 'etiquetas'} · $k ${k == 1 ? 'calendario' : 'calendarios'}');
    case 'datos':
      final sync = switch (s.setting<String>('syncMode', '')) { 'webdav' => tr('WebDAV sync', 'sincroniza por WebDAV'), 'folder' => tr('folder sync', 'sincroniza por carpeta'), _ => tr('not synced', 'sin sincronizar') };
      return '${AppLock.instance.enabled ? tr('With PIN', 'Con PIN') : tr('No PIN', 'Sin PIN')} · $sync';
  }
  return null;
}

final _also = <String, String>{
  tr('Theme', 'Aspecto'): 'theme dark light mode night tema oscuro claro modo noche',
  tr('Font', 'Letra'): 'typeface type inter geist nunito fuente tipografia',
  tr('Text size', 'Tamaño de texto'): 'font bigger smaller letra grande pequeña',
  tr('Interface size', 'Tamaño de la interfaz'): 'zoom scale bigger escala grande ampliar',
  tr('Accent color', 'Color de acento'): 'highlight colour resaltar principal',
  tr('Accent strength', 'Fuerza del acento'): 'intensity colour intensidad color',
  tr('Corners', 'Esquinas'): 'rounded radius redondeadas bordes',
  tr('Cards', 'Tarjetas'): 'panels frame flat paneles marco',
  tr('Reduce motion', 'Reducir movimiento'): 'animations accessibility dizzy animaciones accesibilidad mareo efectos',
  tr('Animate icons', 'Animar iconos'): 'hover animation animacion',
  tr('Mascot', 'Mascota'): 'tiqo character pet personaje muñeco',
  tr('Walking mascot', 'Mascota paseando'): 'tiqo walk pet muñeco andar',
  tr('Tiqo speaks up', 'Tiqo te avisa'): 'tips suggestions bubble consejos sugerencias bocadillo',
  tr('Bottom bar', 'Barra de abajo'): 'tabs dock navigation pestañas menu',
  tr('Language', 'Idioma'): 'english spanish translate ingles español castellano traducir lengua',
  tr('Open where I left off', 'Abrir donde lo dejé'): 'restore session tabs restaurar sesion pestañas',
  tr('Open at startup', 'Abrir al encender el ordenador'): 'boot login autostart inicio arranque sesion',
  tr('Desktop island', 'Isla de escritorio'): 'widget floating bar timer flotante cronometro',
  tr('Summary in Today', 'Resumen en Hoy'): 'cards stats tarjetas cifras',
  tr('Where to start', 'Por dónde empezar'): 'next step suggestion siguiente paso sugerencia',
  tr('Habits in Today', 'Hábitos en Hoy'): 'streak racha rutina',
  tr('Capture box on Home', 'Caja para apuntar en el Inicio'): 'quick add write añadir rapido escribir',
  tr('Background', 'Fondo'): 'wallpaper image picture transparent pantalla imagen foto transparente',
  tr('Paintings', 'Cuadros'): 'art impressionism wallpaper arte pintura impresionismo paisaje',
  tr('Presence', 'Presencia'): 'opacity veil visible opacidad velo transparencia',
  tr('Window', 'Ventana'): 'transparent glass blur transparente cristal',
  tr('Layout', 'Diseño'): 'glass studio transparent cristal transparente disposicion',
  tr('Color from the background', 'Color sacado del fondo'): 'chameleon accent wallpaper camaleon acento',
  tr('Side', 'Lado'): 'left right position izquierda derecha posicion',
  tr('Width', 'Ancho'): 'size bigger tamaño grande',
  tr('Counters', 'Contadores'): 'numbers count badge numeros cuantas',
  tr('Views in the panel', 'Vistas del panel'): 'smart lists hide trash tomorrow listas inteligentes ocultar papelera mañana',
  tr('Pinned shortcuts', 'Accesos fijos'): 'favorites tiles favoritos atajos',
  tr('Dots on the icons', 'Puntos en los iconos'): 'badge counters notification contadores globo aviso',
  tr('Show completed', 'Mostrar completadas'): 'done finished hide hechas terminadas ocultar',
  tr('Show task details', 'Mostrar detalles en las tareas'): 'tags date compact etiquetas fecha compacto',
  tr('Week starts on', 'La semana empieza en'): 'monday sunday first day lunes domingo primer dia',
  tr('24-hour format', 'Formato de 24 horas'): 'am pm time clock hora reloj',
  tr('Week numbers', 'Números de semana'): 'calendar calendario',
  tr('Exams in the calendar', 'Exámenes en el calendario'): 'tests study subjects estudios asignaturas pruebas',
  tr('System notifications', 'Avisos del sistema'): 'alerts push notificaciones alertas',
  tr('Focus outside the app', 'Focus fuera de la app'): 'lock screen pomodoro timer pantalla bloqueo temporizador',
  tr('Class outside the app', 'Clase fuera de la app'): 'lock screen schedule pantalla bloqueo horario',
  tr('Keep running in the background when closed', 'Seguir en segundo plano al cerrar'): 'tray quit close bandeja salir minimizar',
  tr('Default reminder', 'Recordatorio por defecto'): 'notification alert before aviso notificacion antes',
  tr('All-day tasks', 'Tareas de todo el día'): 'reminder time notification hora aviso notificacion',
  tr('Daily summary', 'Resumen diario'): 'digest morning notification mañana aviso notificacion',
  tr('Sound and flash', 'Sonido y parpadeo'): 'mute silent noise silencio ruido silenciar',
  tr('Cover', 'Portada'): 'chat image header imagen cabecera',
  tr('Tiqo in the chat', 'Tiqo en el chat'): 'mascot assistant mascota asistente',
  tr('Accounts', 'Cuentas'): 'ai api key model openai claude gemini chatgpt ia clave modelo proveedor',
  tr('Tags', 'Etiquetas'): 'labels hashtag categories categorias',
  tr('Templates and filters', 'Plantillas y filtros'): 'saved views reuse vistas guardadas reutilizar',
  tr('External calendars', 'Calendarios externos'): 'google outlook icloud ics subscribe suscribir importar',
  tr('Lock with PIN', 'Bloquear con PIN'): 'password security privacy contraseña seguridad clave privacidad',
  tr('Lock after', 'Bloquear tras'): 'pin timeout minutes tiempo minutos',
  tr('Sync between devices', 'Sincronizar entre dispositivos'): 'cloud webdav nextcloud phone nube movil',
  tr('Daily automatic backup', 'Copia automática cada día'): 'backup save respaldo seguridad guardar',
  tr('Last days', 'Últimos días'): 'backup restore respaldo restaurar recuperar',
  tr('Save a copy', 'Guardar una copia'): 'backup export json respaldo exportar seguridad',
  tr('Recover from a copy', 'Recuperar desde una copia'): 'backup import restore json respaldo importar restaurar',
  tr('Copy everything as text', 'Copiar todo como texto'): 'export json clipboard exportar portapapeles',
  tr('Take tasks to a spreadsheet', 'Llevar las tareas a una hoja de cálculo'): 'export csv excel sheets exportar',
  tr('Bring tasks from another app', 'Traer tareas de otra app'): 'import csv todoist ticktick importar migrar pasar',
  tr('Weekly summary', 'Resumen de la semana'): 'report review informe revision markdown',
  tr('Report a bug or suggest an improvement', 'Avisar de un fallo o pedir una mejora'): 'help problem feedback issue ayuda error problema',
  tr('Write to me', 'Escríbeme'): 'contact email help contacto correo ayuda',
  tr('Buy me a coffee', 'Invítame a un café'): 'donate support donar apoyar',
  tr('License', 'Licencia'): 'gpl open source codigo abierto',
  tr('Private and offline', 'Privado y sin conexión'): 'privacy tracking internet privacidad rastreo datos',
};

class _It {
  const _It(this.sec, this.title, {this.sub, this.control, this.block = false, this.onTap, this.group, this.icon, this.spot, this.pc = false, this.tail, this.bare = false, this.off = false});
  final String sec;
  final String title;
  final String? sub;
  final Widget? control;
  final bool block;
  final VoidCallback? onTap;

  final String? group;
  final IconData? icon;

  final String? spot;

  final bool pc;

  final Widget? tail;

  final bool bare;

  final bool off;

  String get id => '$sec·$title';
}

class SettingsView extends StatefulWidget {
  const SettingsView({super.key, this.onMenu, this.initial = ''});

  static String? debugSec;

  static final ask = ValueNotifier<String?>(null);

  static bool knows(String q) {
    final f = _SettingsViewState._fold(q.trim());
    return f.length > 2 && (_secs.any((x) => _SettingsViewState._fold(x.name).contains(f)) || _also.entries.any((e) => _SettingsViewState._fold('${e.key} ${e.value}').contains(f)));
  }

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
    SettingsView.ask.addListener(_asked);
    _q.text = SettingsView.ask.value ?? '';
    SettingsView.ask.value = null;
  }

  void _asked() {
    final q = SettingsView.ask.value;
    if (q == null || !mounted) return;
    setState(() => _q.text = q);
    SettingsView.ask.value = null;
  }

  @override
  void dispose() {
    SettingsView.ask.removeListener(_asked);
    _flashOff?.cancel();
    _spot.value = null;
    _q.dispose();
    _scroll.dispose();
    super.dispose();
  }

  late bool _mHome = SettingsView.debugSec == null && widget.initial.isEmpty;

  static const _pcSecs = {'fondo', 'barra', 'atajos'};

  String? _sub;
  String? _flash;
  Timer? _flashOff;
  final _keys = <String, GlobalKey>{};

  void _openSub(String id) => setState(() => _sub = id);

  void _back() => setState(() {
        if (_sub != null) {
          _sub = null;
        } else {
          _mHome = true;
          _q.clear();
        }
      });

  void _land(_It it) {
    FocusManager.instance.primaryFocus?.unfocus();
    _go(it.sec);
    setState(() {
      _mHome = false;
      _flash = it.id;
    });
    _flashOff?.cancel();
    _flashOff = Timer(const Duration(milliseconds: 1900), () {
      if (mounted) setState(() => _flash = null);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _keys[it.id]?.currentContext;
      if (c != null && c.mounted) Scrollable.ensureVisible(c, alignment: .35, duration: reduceMotion ? Duration.zero : Mo.panel, curve: Mo.move);
    });
  }

  Widget _rowOf(_It it) => _Row(it, key: _keys.putIfAbsent(it.id, GlobalKey.new), flash: _flash == it.id);

  _It _dockItem(AppState s) {
    final tabs = dockTabs(s);
    final choices = [Dest.today, Dest.calendar, Dest.habits, Dest.notes, Dest.focus, Dest.upcoming, Dest.tasks, Dest.countdowns, Dest.matrix, Dest.stats, Dest.study, Dest.library, Dest.data, Dest.files, Dest.canvas, Dest.board, Dest.ai].where(destOn).toList();
    return _It('apariencia', tr('Bottom bar', 'Barra de abajo'), group: tr('Bottom bar', 'Barra de abajo'), sub: tr('4 sections one tap away. The rest, under "More".', 'Las 4 secciones a un toque. El resto, en «Más».'), block: true, control: Wrap(spacing: 6, runSpacing: 6, children: [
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
    final titleText = home
        ? tr('Settings', 'Ajustes')
        : searching
            ? tr('Results', 'Resultados')
            : _sub != null
                ? _subTitle(_sub!)
                : sec.name;
    final subText = home ? null : (searching ? tr('${shown.length} for "${_q.text.trim()}"', '${shown.length} con «${_q.text.trim()}»') : (_sub != null ? _subHint(_sub!) : sec.sub));
    final head = Padding(
      padding: const EdgeInsets.fromLTRB(M.side, Sp.sm, M.side, Sp.sm),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (home) MenuDots(onTap: widget.onMenu) else MRound(Ic.chevronLeft, tip: tr('Back', 'Atrás'), onTap: _back),
        const SizedBox(width: Sp.md),
        Expanded(
          child: AnimatedSwitcher(
            duration: Mo.page,
            layoutBuilder: (cur, prev) => Stack(alignment: Alignment.centerLeft, children: [...prev, ?cur]),
            child: Column(
              key: ValueKey('t_$titleText'),
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: M.titleNudge),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(titleText, maxLines: 1, softWrap: false, style: TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, letterSpacing: -1, height: 1.1, color: C.text)),
                ),
                if (subText != null) ...[
                  const SizedBox(height: 2),
                  Text(subText, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, color: C.faint)),
                ],
              ],
            ),
          ),
        ),
      ]),
    );
    final search = Container(
      height: 44,
      margin: const EdgeInsets.fromLTRB(M.side, Sp.sm, M.side, Sp.xs),
      padding: const EdgeInsets.only(left: 14, right: Sp.xs),
      decoration: BoxDecoration(color: M.card, borderRadius: BorderRadius.circular(22)),
      child: Row(children: [
        Icon(Ic.search, size: 19, color: C.faint),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            controller: _q,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => shown.isEmpty || !searching ? null : _land(shown.first),
            textInputAction: TextInputAction.search,
            style: TextStyle(fontSize: Fs.base, color: C.text),
            decoration: InputDecoration(isCollapsed: true, filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, hintText: tr('Search settings', 'Buscar ajustes'), hintStyle: TextStyle(fontSize: Fs.base, color: C.faint)),
          ),
        ),
        if (_q.text.isNotEmpty) IconBtn(Ic.x, size: 36, iconSize: 16, tip: tr('Clear', 'Borrar'), onTap: () => setState(_q.clear)),
      ]),
    );
    final pad = MediaQuery.paddingOf(context);
    final preview = home || searching || _sub != null ? null : _previewFor(sec.id, phone: true);
    final body = <Widget>[
      if (home)
        for (final (gi, g) in const [
          ['apariencia', 'general', 'secciones', 'tareas', 'avisos'],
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
        ]
      else if (searching)
        shown.isEmpty ? const _NoHits() : _Hits(items: shown, q: _q.text.trim(), onOpen: _land)
      else if (_sub != null)
        _subBody(_sub!)
      else ...[
        if (preview != null) ...[preview, const SizedBox(height: Sp.sm)],
        _Groups(items: shown, row: _rowOf, first: preview == null),
        _asNew(AppState.instance, Wallpaper.instance),
      ],
    ];
    return ColoredBox(
      color: M.bg,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (!home) BackLayer(hideDock: false, onBack: _back, child: const SizedBox.shrink()),
        head,
        if (home || searching) search,
        Expanded(
          child: EdgeFade(
            top: 28,
            bottom: 40,
            child: AnimatedSwitcher(
              duration: Mo.slow,
              switchInCurve: Mo.enter,
              layoutBuilder: (cur, prev) => Stack(alignment: Alignment.topCenter, children: [...prev, ?cur]),
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(position: Tween(begin: Offset(home ? -.04 : .04, 0), end: Offset.zero).animate(a), child: child),
              ),
              child: SingleChildScrollView(
                key: ValueKey(home ? '_home' : (searching ? '_q' : '$_sec$_sub')),
                controller: home || searching || _sub != null ? null : _scroll,
                padding: EdgeInsets.fromLTRB(M.side, Sp.sm, M.side, pad.bottom + Sp.xl),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: body),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  String _subTitle(String id) => id == 'tags' ? tr('Tags', 'Etiquetas') : tr('Templates and filters', 'Plantillas y filtros');
  String _subHint(String id) {
    final s = AppState.instance;
    if (id == 'tags') return s.allTags.isEmpty ? tr('You don\'t have any yet', 'Aún no tienes ninguna') : tr('${s.allTags.length} in use', '${s.allTags.length} en uso');
    return tr('${s.templates.length + s.listTemplates.length} templates · ${s.filters.length} filters', '${s.templates.length + s.listTemplates.length} plantillas · ${s.filters.length} filtros');
  }

  Widget _subBody(String id) => id == 'tags' ? const TagsManager() : const TemplatesManager();

  void _go(String id) {
    setState(() {
      _sec = id;
      _keepSec = id;
      _sub = null;
      _q.clear();
    });
    _keepOffset = 0;
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  static List<_It> _find(List<_It> items, String q) {
    final words = q.split(RegExp(r'\s+'));
    final name = <_It>[], rest = <_It>[];
    for (final i in items) {
      final title = _fold(i.title);
      final all = '$title ${_fold('${i.sub ?? ''} ${i.group ?? ''} ${_also[i.title] ?? ''} ${_secs.firstWhere((x) => x.id == i.sec).name}')}';
      if (words.every(title.contains)) {
        name.add(i);
      } else if (words.every(all.contains)) {
        rest.add(i);
      }
    }
    return [...name, ...rest];
  }

  static const _factory = {
    'apariencia': ['font', 'textScale', 'accent', 'accentOwn', 'accentStrength', 'cornerRadius', 'frame', 'reduceMotion', 'iconMotion', 'mascot', 'mascotWalk', 'mascotTips', 'mobileTabs4'],
    'fondo': ['bdShow', 'bdSoft', 'bdDot', 'bdMix', 'bdRootTexture', 'bdBackDim', 'bdPanelDim', 'bdBlur', 'accentAuto', 'layout'],
    'barra': ['sideSide', 'sideWidth', 'sideCounts', 'hiddenSmart', 'essCols', 'essentials', 'railBadges'],
    'secciones': ['offDests', 'todaySummary', 'startCard', 'todayHabits', 'homeQuickAdd'],
    'tareas': ['showCompleted', 'showDetails', 'weekStart', 'use24h', 'weekNumbers', 'examsInCalendar'],
    'avisos': ['systemNotify', 'liveFocus', 'liveClass', 'keepTray', 'defaultReminders', 'allDayReminder', 'dailyDigest', 'reminderSound'],
    'asistente': ['aiCover', 'mascotChat'],
  };

  List<String> _touched(AppState s, Wallpaper w) => [
        for (final k in [...?_factory[_sec], if (_sec == 'fondo') ...['bdTexture:${w.kind}', 'bdCell:${w.kind}']])
          if (s.setting<Object?>(k, null) != null) k,
      ];

  Widget _asNew(AppState s, Wallpaper w) {
    final keys = _touched(s, w);
    final scaled = _sec == 'apariencia' && UiScale.supported && UiScale.read(s) != 1;
    if (keys.isEmpty && !scaled) return const SizedBox.shrink();
    void put(Map<String, Object?> to, double k) {
      for (final e in to.entries) {
        s.setSetting(e.key, e.value);
      }
      if (scaled) UiScale.set(s, k);
      if (_sec == 'avisos') {
        if (hasNativeWindow) NativeWindow.keepInTray(s.setting('keepTray', true));
        if (SystemNotifications.supported) SystemNotifications.schedule();
      }
      if (to.keys.any((k) => k.startsWith('bd') || k == 'accentAuto')) w.refreshDesktop();
    }

    return Padding(
      padding: const EdgeInsets.only(top: Sp.lg),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Btn(tr('Back to how it came', 'Volver a como venía'), icon: Ic.rotateCcw, ghost: true, dense: true, onTap: () {
          final was = {for (final k in keys) k: s.setting<Object?>(k, null)}, size = UiScale.read(s);
          put({for (final k in keys) k: null}, 1);
          toast(context, tr('This section is as it came', 'Este apartado está como venía'), onUndo: () => put(was, size));
        }),
      ),
    );
  }

  static String _fold(String s) => s
      .toLowerCase()
      .replaceAll(RegExp('[áà]'), 'a')
      .replaceAll(RegExp('[éè]'), 'e')
      .replaceAll(RegExp('[íì]'), 'i')
      .replaceAll(RegExp('[óò]'), 'o')
      .replaceAll(RegExp('[úùü]'), 'u')
      .replaceAll('ñ', 'n');

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final w = context.watch<Wallpaper>();
    final items = _items(context, s, w)..removeWhere((i) => i.off);
    if (onPhone) {
      items.removeWhere((i) => _pcSecs.contains(i.sec) || i.pc);
      items.add(_dockItem(s));
    }
    final q = _fold(_q.text.trim());
    final searching = q.isNotEmpty;
    final shown = searching
        ? _find(items, q)
        : items.where((i) => i.sec == _sec).toList();
    final sec = _secs.firstWhere((x) => x.id == _sec, orElse: () => _secs.first);

    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < 760) {
        bool pc(_It i) => !onPhone && (_pcSecs.contains(i.sec) || i.pc);
        return _mobile(context, items.where((i) => !pc(i)).toList(), shown.where((i) => !pc(i)).toList(), searching, sec);
      }
      final secs = [for (final x in _secs) if (items.any((i) => i.sec == x.id)) x.id];
      return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 236,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Sp.md, Sp.lg, Sp.xs, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Sp.sm, Sp.xs, Sp.sm, Sp.md + 2),
                child: Row(children: [
                  if (widget.onMenu != null) ...[MenuDots(onTap: widget.onMenu), const SizedBox(width: 4)],
                  Text(tr('Settings', 'Ajustes'), style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.2)),
                ]),
              ),
              CallbackShortcuts(
                bindings: {
                  if (searching) const SingleActivator(LogicalKeyboardKey.escape): () => setState(_q.clear),
                },
                child: Field(controller: _q, hint: tr('Search settings', 'Buscar ajustes'), icon: Ic.search, dense: true, onChanged: (_) => setState(() {}), onSubmit: (_) => shown.isEmpty || !searching ? null : _land(shown.first)),
              ),
              const SizedBox(height: Sp.md),
              Expanded(
                child: EdgeFade(
                  top: 20,
                  bottom: 28,
                  child: ListView(padding: const EdgeInsets.only(bottom: Sp.xl), children: [
                    for (final (gi, g) in _secGroups.indexed) ...[
                      if (gi > 0) const SizedBox(height: Sp.md + 2),
                      for (final x in _secs.where((x) => g.contains(x.id) && secs.contains(x.id)))
                        _SecTab(
                          x,
                          on: x.id == _sec && !searching,
                          hits: searching ? shown.where((i) => i.sec == x.id).length : null,
                          onTap: () => _go(x.id),
                        ),
                    ],
                  ]),
                ),
              ),
            ]),
          ),
        ),
        Expanded(
          child: _Page(
            key: ValueKey(searching ? '_q' : '$_sec$_sub'),
            scroll: _scroll,
            title: searching ? tr('Results', 'Resultados') : (_sub != null ? _subTitle(_sub!) : sec.name),
            sub: searching ? tr('${shown.length} for "${_q.text.trim()}"', '${shown.length} con «${_q.text.trim()}»') : (_sub != null ? _subHint(_sub!) : sec.sub),
            onBack: _sub == null || searching ? null : _back,
            preview: searching || _sub != null ? null : _previewFor(sec.id),
            side: !const {'atajos', 'organizar', 'datos', 'acerca'}.contains(sec.id),
            child: searching
                ? (shown.isEmpty ? const _NoHits() : _Hits(items: shown, q: _q.text.trim(), onOpen: _land))
                : _sub != null
                    ? _subBody(_sub!)
                    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_Groups(items: shown, row: _rowOf, first: true), _asNew(s, w)]),
          ),
        ),
      ]);
    });
  }

  List<_It> _items(BuildContext context, AppState s, Wallpaper w) {
    void setW(String k, Object v) => k.startsWith('bd') || k == 'hideTitle' || k == 'accentAuto' ? w.set(k, v) : s.setSetting(k, v);
    final studio = s.setting('layout', 'studio') == 'studio', tiqo = s.setting('mascot', true);
    final shownEss = s.setting<List>('essentials', const ['today', 'upcoming', 'calendar', 'inbox', 'habits', 'focus']).cast<String>();

    return [
      _It('apariencia', tr('Theme', 'Aspecto'), group: tr('Light and dark', 'Claro y oscuro'), sub: tr('System follows your device through the day.', 'Sistema cambia con tu dispositivo a lo largo del día.'), block: true, control: const LookPicker()),
      _It('apariencia', tr('Font', 'Letra'), group: tr('Text and size', 'Letra y tamaño'), spot: 'texto', sub: tr('Inter, round and clear, by default. Geist if you like it straighter, Nunito Bold for more body.', 'Inter, redonda y clara, por defecto. Geist si la prefieres más recta y Nunito gruesa si la quieres con más cuerpo.'), block: true, control: _Thumbs(children: [
        for (final (f, name) in [('Inter', 'Inter'), ('Geist', 'Geist'), ('NunitoHeavy', tr('Nunito Bold', 'Nunito gruesa'))])
          _Thumb(
            label: name,
            on: appFont == f,
            onTap: () => s.setSetting('font', f),
            child: Center(child: Text('Aa', style: TextStyle(fontFamily: f, fontSize: 30, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.5))),
          ),
      ])),
      _It('apariencia', tr('Text size', 'Tamaño de texto'), spot: 'texto', sub: tr('Only the letters.', 'Solo la letra.'),
          control: _Steps(value: textScale, values: const [.85, .9, .95, 1, 1.05, 1.1, 1.15, 1.2, 1.25, 1.3], onChanged: (v) => s.setSetting('textScale', v))),
      if (UiScale.supported)
        _It('apariencia', tr('Interface size', 'Tamaño de la interfaz'), spot: 'todo', sub: tr('Everything at once: text, icons, panels and gaps. Only on this device.', 'Todo a la vez: letra, iconos, paneles y huecos. Solo en este dispositivo.'),
            control: _Steps(value: UiScale.read(s), values: UiScale.steps, onChanged: (v) => UiScale.set(s, v))),
      _It('apariencia', tr('Accent color', 'Color de acento'), group: tr('Color', 'Color'), spot: 'acento', sub: tr('Today, what you pick and what is running. Your content brings the rest of the color.', 'Hoy, lo elegido y lo que está en marcha. El resto del color lo pone tu contenido.'), block: true, control: Opacity(
        opacity: w.active && w.useAutoAccent ? .4 : 1,
        child: ColorDots(
          value: s.accent.toARGB32(),
          colors: accents,
          onChanged: (c) {
            s.setSetting('accentOwn', accents.contains(c) ? null : true);
            s.setSetting('accent', c);
            if (w.useAutoAccent) w.set('accentAuto', false);
          },
        ),
      )),
      _It('apariencia', tr('Accent strength', 'Fuerza del acento'), spot: 'acento', sub: s.accent.toARGB32() == defaultAccent && !(w.active && w.useAutoAccent)
              ? tr('Pick a color above to use it.', 'Elige un color arriba para usarla.')
              : tr('From a hint of color to the full color.', 'De un toque de color al color entero.'),
          control: _Steps(value: accentStrength, values: const [0, .25, .5, .75, 1], fmt: _strengthName, enabled: s.accent.toARGB32() != defaultAccent || (w.active && w.useAutoAccent), onChanged: (v) => s.setSetting('accentStrength', v))),
      _It('apariencia', tr('Corners', 'Esquinas'), group: tr('Shape', 'Forma'), spot: 'esquinas', pc: true, off: studio && s.setting('frame', 'cards') == 'flat', sub: tr('How rounded the big cards are.', 'Lo redondeadas que son las tarjetas grandes.'),
          control: _Slide(value: s.setting<num>('cornerRadius', 20.0).toDouble().clamp(R.md, 26.0), min: R.md, max: 26, divisions: 14, fmt: (v) => '${v.round()}', onChanged: (v) => s.setSetting('cornerRadius', v))),
      _It('apariencia', tr('Cards', 'Tarjetas'), spot: 'esquinas', pc: true, off: !studio, sub: tr('Separate panels with corners, or one continuous surface.', 'Paneles separados con esquinas, o una sola superficie continua.'), block: true, control: _Thumbs(children: [
        _Thumb(label: tr('With cards', 'Con tarjetas'), on: s.setting('frame', 'cards') == 'cards', onTap: () => s.setSetting('frame', 'cards'), child: const _MiniLayout(flat: false)),
        _Thumb(label: tr('Without cards', 'Sin tarjetas'), on: s.setting('frame', 'cards') == 'flat', onTap: () => s.setSetting('frame', 'flat'), child: const _MiniLayout(flat: true)),
      ])),
      _It('apariencia', tr('Reduce motion', 'Reducir movimiento'), group: tr('Motion and mascot', 'Movimiento y mascota'), sub: tr('No particles or sliding; fades are as short as possible.', 'Sin partículas ni desplazamientos; los fundidos duran lo mínimo.'),
          control: _Switch(s.reduceMotion, (v) => s.setSetting('reduceMotion', v))),
      _It('apariencia', tr('Animate icons', 'Animar iconos'), pc: true, off: s.reduceMotion, sub: tr('Each icon in the bar makes a small gesture on hover.', 'Cada icono de la barra hace un gesto pequeño al pasar el ratón.'),
          control: _Switch(s.setting('iconMotion', true), (v) => s.setSetting('iconMotion', v))),
      _It('apariencia', tr('Mascot', 'Mascota'), spot: 'tiqo', sub: tr('Tiqo lives in the top left and cheers every task you complete.', 'Tiqo vive arriba a la izquierda y celebra cada tarea que completas.'),
          control: _Switch(s.setting('mascot', true), (v) => s.setSetting('mascot', v))),
      _It('apariencia', tr('Walking mascot', 'Mascota paseando'), spot: 'tiqo', off: !tiqo, sub: Nav.instance.wide ? tr('Walks along the bottom. Drag it and it sits where you drop it; double-click and it walks again.', 'Camina por abajo. Arrástralo y se sienta donde lo sueltes; doble clic y vuelve a pasear.') : tr('Walks along the bottom. Drag it and it sits where you drop it; double-tap and it walks again.', 'Camina por abajo. Arrástralo y se sienta donde lo sueltes; toca dos veces y vuelve a pasear.'),
          control: _Switch(s.setting('mascotWalk', true), (v) => s.setSetting('mascotWalk', v))),
      _It('apariencia', tr('Tiqo speaks up', 'Tiqo te avisa'), spot: 'tiqo', off: !tiqo, sub: tr('Now and then he offers to sort something out: overdue tasks, a close exam or cards to review. Each thing once a day at most.', 'De vez en cuando se ofrece a resolver algo: lo vencido, un examen cercano o tarjetas de repaso. Cada cosa, como mucho una vez al día.'),
          control: _Switch(s.setting('mascotTips', true), (v) => s.setSetting('mascotTips', v))),

      _It('general', tr('Language', 'Idioma'), sub: tr('Applies the next time you open Tiqotiqo.', 'Se aplica la próxima vez que abras Tiqotiqo.'), control: _Select<String>(
        value: s.setting<String>('lang', ''),
        items: [for (final (code, name) in Lang.options) (code, code.isEmpty ? tr('System', 'Sistema') : name)],
        onChanged: (v) {
          s.setSetting('lang', v);
          final es = v.isEmpty ? Lang.system == 'es' : v == 'es';
          toast(context, es ? 'Reinicia Tiqotiqo para cambiar el idioma' : 'Restart Tiqotiqo to change the language');
        },
      )),
      _It('general', tr('Open where I left off', 'Abrir donde lo dejé'), group: tr('On open', 'Al abrir'), sub: Nav.instance.wide ? tr('Your tabs and section from last time. The window remembers its size and position.', 'Las pestañas y la sección de la última vez. La ventana recuerda su tamaño y su sitio.') : tr('You go back to the section from last time.', 'Vuelves a la sección de la última vez.'),
          control: _Switch(s.setting('restoreNav', true), (v) => s.setSetting('restoreNav', v))),
      if (hasNativeWindow)
        _It('general', tr('Open at startup', 'Abrir al encender el ordenador'), pc: true, sub: tr('Starts hidden in the tray, ready to remind you.', 'Arranca escondido en la bandeja, listo para avisarte.'),
            control: _Autostart()),
      if (DeskIslandHost.supported)
        _It('general', tr('Desktop island', 'Isla de escritorio'), group: tr('Outside the window', 'Fuera de la ventana'), pc: true, sub: tr('A thin bar at the top of the screen with Focus and your next task, even when Tiqotiqo is behind other windows.', 'Una barra fina arriba de la pantalla con el Focus y la siguiente tarea, aunque Tiqotiqo esté detrás.'),
            control: _Switch(s.setting('deskIsland', false), (v) => s.setSetting('deskIsland', v))),

      for (final (i, e) in optionalDests.entries.where((e) => !onPhone || e.key != Dest.home).indexed)
        _It('secciones', onPhone ? destShort(e.key) : (destIcons[e.key]?.$2 ?? e.key.name), icon: destIcons[e.key]?.$1, spot: e.key.name,
            sub: e.value,
            group: i == 0 ? tr('What you use', 'Lo que usas') : null,
            control: _Switch(destOn(e.key), (v) => setDestOn(e.key, v))),
      _It('secciones', tr('Summary in Today', 'Resumen en Hoy'), pc: true, group: tr('In Today and Home', 'En Hoy y en el Inicio'), sub: tr('The four small cards at the top (done, next, habits, Focus).', 'Las cuatro tarjetitas de arriba (hechas, siguiente, hábitos, Focus).'),
          control: _Switch(s.setting('todaySummary', true), (v) => s.setSetting('todaySummary', v))),
      _It('secciones', tr('Where to start', 'Por dónde empezar'), group: tr('In Today and Home', 'En Hoy y en el Inicio'), sub: tr('A card in Today with the next step, one tap from starting.', 'Una tarjeta en Hoy con el siguiente paso, a un toque de empezar.'),
          control: _Switch(s.setting('startCard', true), (v) => s.setSetting('startCard', v))),
      if (destOn(Dest.habits)) _It('secciones', tr('Habits in Today', 'Hábitos en Hoy'), sub: tr('The habit list below the day\'s tasks.', 'La lista de hábitos debajo de las tareas del día.'),
          control: _Switch(s.setting('todayHabits', true), (v) => s.setSetting('todayHabits', v))),
      _It('secciones', tr('Capture box on Home', 'Caja para apuntar en el Inicio'), pc: true, off: !destOn(Dest.home), sub: tr('Write a task or an idea without leaving Home.', 'Escribe una tarea o una idea sin salir del Inicio.'), control: _Switch(s.setting('homeQuickAdd', true), (v) => s.setSetting('homeQuickAdd', v))),

      _It('fondo', tr('Background', 'Fondo'), sub: tr('Solid, your desktop or an image of your own.', 'Liso, tu escritorio o una imagen tuya.'), block: true, control: _Thumbs(children: [
        _Thumb(label: tr('Solid', 'Liso'), on: w.kind == 'solid', onTap: () => w.setKind('solid'), child: const _MiniApp()),
        if (systemGlassSupported && w.desktopPath != null)
          _Thumb(label: 'Invisible', on: w.kind == 'desktop', onTap: () => w.setKind('desktop'), child: const _MiniApp(glass: true)),
        if (systemGlassSupported)
          _Thumb(label: tr('Real glass', 'Cristal real'), on: w.kind == 'acrylic', onTap: () => w.setKind('acrylic'), child: const _MiniApp(glass: true, frosted: true)),
        if (!systemGlassSupported && w.desktopPath != null)
          _Thumb(label: tr('My desktop', 'Mi escritorio'), on: w.kind == 'desktop', onTap: () => w.setKind('desktop'), child: FileThumb(w.desktopPath!)),
        for (final k in skies) _Thumb(label: k.name, on: w.kind == k.id, onTap: () => w.setKind(k.id), child: _SkyThumb(k.sky)),
        _Thumb(
          label: tr('Your image', 'Tu imagen'),
          on: w.kind == 'custom',
          onTap: () => w.kind != 'custom' && w.hasCustom ? w.setKind('custom') : _pickImage(context),
          child: w.kind == 'custom' && w.image != null
              ? RawImage(image: w.image, fit: BoxFit.cover)
              : Center(child: Icon(Ic.imagePlus, size: 20, color: C.faint)),
        ),
      ])),
      _It('fondo', tr('Paintings', 'Cuadros'), sub: tr('Old landscapes in the public domain. The veil adjusts by itself so you can always read.', 'Paisajes antiguos de dominio público. El velo se ajusta solo para que siempre se lea.'), block: true, control: _Thumbs(children: [
        for (final p in paintings) _Thumb(label: '${p.name} · ${p.author}', on: w.kind == p.kind, onTap: () => w.setKind(p.kind), child: ArtThumb(p)),
      ])),
      if (w.picture && w.hasImage) ...[
        _It('fondo', tr('Presence', 'Presencia'), sub: tr('How much of the picture shows through. It stops where the text would be hard to read.', 'Cuánto se deja ver la imagen. Se para donde costaría leer el texto.'), control: _Slide(value: w.show, min: 0, max: 1, onChanged: (v) => setW('bdShow', v))),
        _It('fondo', tr('Blur', 'Difuminado'), sub: tr('A softer picture makes reading easier.', 'Con la imagen más suave se lee mejor.'), control: _Slide(value: w.soft, min: 0, max: 30, fmt: (v) => '${v.round()}', onChanged: (v) => setW('bdSoft', v))),
      ],
      _It('asistente', tr('Cover', 'Portada'), spot: 'portada', group: tr('In the chat', 'En el chat'), sub: Nav.instance.wide ? tr('Above the empty chat, fading down. "Live ASCII" breathes and follows the mouse.', 'Arriba del chat vacío, fundida hacia abajo. «ASCII vivo» respira y sigue al ratón.') : tr('Above the empty chat, fading down. "Live ASCII" breathes and follows your finger.', 'Arriba del chat vacío, fundida hacia abajo. «ASCII vivo» respira y sigue tu dedo.'), block: true, control: _Thumbs(children: [
        _Thumb(label: tr('None', 'Ninguna'), on: aiCoverKind(s) == 'none', onTap: () => s.setSetting('aiCover', 'none'), child: ColoredBox(color: C.s1)),
        _Thumb(label: tr('Live ASCII', 'ASCII vivo'), on: aiCoverKind(s) == 'ascii', onTap: () => s.setSetting('aiCover', 'ascii'), child: ColoredBox(color: C.s1, child: AiCover(kind: 'ascii'))),
        _Thumb(label: tr('Soft', 'Suave'), on: aiCoverKind(s) == 'soft', onTap: () => s.setSetting('aiCover', 'soft'), child: ColoredBox(color: C.s1, child: AiCover(kind: 'soft'))),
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
              ? ColoredBox(color: C.s1, child: AiCover(kind: 'photo'))
              : Center(child: Icon(Ic.imagePlus, size: 20, color: C.faint)),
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
      _It('asistente', tr('Tiqo in the chat', 'Tiqo en el chat'), spot: 'cara', off: !tiqo, sub: tr('The mascot gives your AI assistant a face: it waves, thinks and answers.', 'La mascota pone cara a tu asistente de IA: saluda, piensa y te responde.'), control: _Switch(s.setting('mascotChat', MediaQuery.sizeOf(context).width < 600), (v) => s.setSetting('mascotChat', v))),
      _It('asistente', tr('Accounts', 'Cuentas'), group: tr('Connection', 'Conexión'), sub: aiAccounts(s).isEmpty
          ? tr('Save several (provider, key and model) and switch between them from the message box.', 'Guarda varias (proveedor, clave y modelo) y cambia entre ellas desde la caja de escribir.')
          : tr('${aiAccounts(s).length} saved${activeAiAccount(s) == null ? '' : ' · in use: ${activeAiAccount(s)}'}', '${aiAccounts(s).length} guardadas${activeAiAccount(s) == null ? '' : ' · en uso: ${activeAiAccount(s)}'}'),
          control: Btn(tr('Open Tiqo', 'Abrir Tiqo'), icon: Ic.chatAi, dense: true, onTap: () => Nav.instance.go(Dest.ai))),

      if (WindowGlass.supported.value) _It('fondo', tr('Window', 'Ventana'), sub: tr('Let your desktop show through.', 'Deja ver el escritorio que hay detrás.'), bare: true, control: const GlassRow()),
      _It('fondo', tr('Layout', 'Diseño'), sub: tr('Studio: cards over the frame. Invisible: everything over the background.', 'Estudio: tarjetas sobre el marco. Invisible: todo sobre el fondo.'),
          control: _Seg<String>(items: [('studio', tr('Studio', 'Estudio')), ('glass', 'Invisible')], value: s.setting('layout', 'studio'), onChanged: (v) => s.setSetting('layout', v))),
      if (w.kind == 'desktop' && systemGlassSupported)
        _It('fondo', tr('I changed my Windows wallpaper', 'He cambiado el fondo de Windows'), sub: tr('Reads your desktop again.', 'Vuelve a leer tu escritorio.'), control: Btn(tr('Read again', 'Volver a leer'), icon: Ic.refreshCw, dense: true, onTap: () => w.refreshDesktop())),
      if (w.active)
        _It('fondo', tr('Color from the background', 'Color sacado del fondo'), sub: tr('The accent color matches your picture on its own.', 'El color de acento se ajusta solo a tu imagen.'), control: _Switch(w.useAutoAccent, (v) => w.set('accentAuto', v))),
      if (w.hasImage) ...[
        _It('fondo', tr('Type', 'Tipo'), group: tr('Texture', 'Textura'), sub: tr('Fine dots or ASCII over the image.', 'Puntos finos o ASCII encima de la imagen.'),
            control: _Seg<int>(items: [for (var i = 0; i < textureNames.length; i++) (i, textureNames[i])], value: w.texture, onChanged: (v) => w.set('bdTexture:${w.kind}', v))),
        if (w.texture != 4) ...[
          _It('fondo', tr('Size', 'Tamaño'), control: _Slide(value: w.cell, min: 2, max: 14, divisions: 12, fmt: (v) => '${v.round()} px', onChanged: (v) => setW('bdCell:${w.kind}', v))),
          _It('fondo', tr('Thickness', 'Grosor'), control: _Slide(value: w.dot, min: .3, max: 1, onChanged: (v) => setW('bdDot', v))),
          _It('fondo', tr('Intensity', 'Intensidad'), control: _Slide(value: w.mix, min: 0, max: 1, onChanged: (v) => setW('bdMix', v))),
          _It('fondo', tr('Texture on the whole background', 'Textura en todo el fondo'), sub: tr('Also behind the sidebar.', 'También detrás de la barra lateral.'), control: _Switch(w.rootTexture, (v) => w.set('bdRootTexture', v))),
        ],
        if (!w.picture) ...[
        _It('fondo', tr('Darken background', 'Oscurecer fondo'), group: tr('Light', 'Luz'), control: _Slide(value: w.rawBackDim, min: 0, max: .8, onChanged: (v) => setW('bdBackDim', v))),
        _It('fondo', tr('Darken panels', 'Oscurecer paneles'), control: _Slide(value: w.rawPanelDim, min: 0, max: .9, onChanged: (v) => setW('bdPanelDim', v))),
        _It('fondo', tr('Blur', 'Desenfoque'), control: _Slide(value: w.blur, min: 0, max: 30, fmt: (v) => '${v.round()}', onChanged: (v) => setW('bdBlur', v))),
        ],
      ],

      _It('barra', tr('Side', 'Lado'), group: tr('Lists panel', 'Panel de listas'), spot: 'lado', sub: tr('Where the lists panel goes.', 'Dónde va el panel de listas.'),
          control: _Seg<String>(items: [('left', tr('Left', 'Izquierda')), ('right', tr('Right', 'Derecha'))], value: s.setting('sideSide', 'left'), onChanged: (v) => s.setSetting('sideSide', v))),
      _It('barra', tr('Width', 'Ancho'), spot: 'lado', sub: tr('More room for long list names.', 'Más sitio para los nombres largos.'), control: _Slide(value: s.setting<num>('sideWidth', 264.0).toDouble(), min: 210, max: 340, divisions: 13, fmt: (v) => '${v.round()}', onChanged: (v) => s.setSetting('sideWidth', v))),
      _It('barra', tr('Counters', 'Contadores'), spot: 'cuentas', sub: tr('The number of tasks next to each list and tag.', 'El número de tareas junto a cada lista y etiqueta.'), control: _Switch(s.setting('sideCounts', true), (v) => s.setSetting('sideCounts', v))),
      _It('barra', tr('Views in the panel', 'Vistas del panel'), sub: tr('The ones you turn off stop showing. Nothing is deleted.', 'Las que apagues dejan de salir. No se borra nada.'), block: true, control: Wrap(spacing: 6, runSpacing: 6, children: [
        for (final sm in panelViews(s))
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
      if (!studio) _It('barra', tr('Shortcut columns', 'Columnas de accesos'), group: tr('Shortcuts', 'Accesos'), spot: 'accesos', sub: tr('How many pinned shortcuts fit per row.', 'Cuántos accesos fijos caben por fila.'),
          control: _Seg<int>(items: const [(2, '2'), (3, '3'), (4, '4')], value: s.setting('essCols', 3), onChanged: (v) => s.setSetting('essCols', v))),
      if (!studio) _It('barra', tr('Pinned shortcuts', 'Accesos fijos'), spot: 'accesos', sub: tr('What you always keep at hand at the top of the panel.', 'Lo que tienes siempre a mano arriba del panel.'), block: true, control: Wrap(spacing: 6, runSpacing: 6, children: [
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
      _It('barra', tr('Dots on the icons', 'Puntos en los iconos'), group: tr('Icon bar', 'Barra de iconos'), sub: tr('A little dot on Today, Habits and Focus when something is waiting there.', 'Un puntito en Hoy, Hábitos y Focus cuando hay algo esperándote.'),
          control: _Switch(s.setting('railBadges', true), (v) => s.setSetting('railBadges', v))),
      if (systemGlassSupported)
        _It('barra', tr('Hide the Windows title bar', 'Ocultar barra de título de Windows'), sub: tr('Tiqotiqo\'s own window buttons at the top.', 'Botones propios de la ventana arriba.'), control: _Switch(w.hideTitle, (v) => w.set('hideTitle', v))),

      _It('tareas', tr('Show completed', 'Mostrar completadas'), group: tr('Tasks', 'Tareas'), spot: 'hechas', sub: tr('Done tasks stay at the end of the list.', 'Las tareas hechas se quedan al final de la lista.'), control: _Switch(s.showCompleted, (v) => s.setSetting('showCompleted', v))),
      _It('tareas', tr('Show task details', 'Mostrar detalles en las tareas'), spot: 'detalles', sub: tr('Date, tags, subtasks…', 'Fecha, etiquetas, subtareas…'), control: _Switch(s.showDetails, (v) => s.setSetting('showDetails', v))),
      _It('tareas', tr('Week starts on', 'La semana empieza en'), spot: 'semana', group: tr('Calendar', 'Calendario'),
          control: _Select<int>(value: s.weekStart, items: [(1, tr('Monday', 'Lunes')), (6, tr('Saturday', 'Sábado')), (7, tr('Sunday', 'Domingo'))], onChanged: (v) => s.setSetting('weekStart', v))),
      _It('tareas', tr('24-hour format', 'Formato de 24 horas'), spot: 'hora', sub: tr('17:30 instead of 5:30 PM.', '17:30 en vez de 5:30 PM.'), control: _Switch(s.use24h, (v) => s.setSetting('use24h', v))),
      _It('tareas', tr('Week numbers', 'Números de semana'), spot: 'numero', sub: tr('Which week of the year each row is, in the month view.', 'Qué semana del año es cada fila, en la vista de mes.'), control: _Switch(s.weekNumbers, (v) => s.setSetting('weekNumbers', v))),
      _It('tareas', tr('Exams in the calendar', 'Exámenes en el calendario'), spot: 'examen', sub: tr('Your subjects\' exams show in the calendar with their color.', 'Los exámenes de tus asignaturas salen en el calendario con su color.'),
          control: _Switch(s.setting('examsInCalendar', true), (v) => s.setSetting('examsInCalendar', v))),

      if (SystemNotifications.supported)
        _It('avisos', tr('System notifications', 'Avisos del sistema'), group: tr('On this phone', 'En este móvil'), sub: tr('They arrive even when Tiqotiqo is closed. If they fail, remove the battery restriction.', 'Llegan aunque Tiqotiqo esté cerrado. Si fallan, quita la restricción de batería.'),
            control: _Switch(s.setting('systemNotify', true), (v) {
              s.setSetting('systemNotify', v);
              SystemNotifications.schedule();
            })),
      if (LiveCards.supported && s.setting('systemNotify', true)) ...[
        _It('avisos', tr('Focus outside the app', 'Focus fuera de la app'), sub: tr('While it runs, the time stays on your lock screen, with pause and finish.', 'Mientras corre, el tiempo sigue en la pantalla de bloqueo, con pausa y terminar.'),
            control: _Switch(s.setting('liveFocus', true), (v) => s.setSetting('liveFocus', v))),
        _It('avisos', tr('Class outside the app', 'Clase fuera de la app'), sub: tr('The class you\'re in or the next one, with its room and time.', 'La clase que tienes o la siguiente, con su aula y su hora.'),
            control: _Switch(s.setting('liveClass', true), (v) => s.setSetting('liveClass', v))),
      ],
      if (hasNativeWindow) ...[
        _It('avisos', tr('$desktopName notifications', 'Avisos de $desktopName'), pc: true, group: tr('On this computer', 'En este ordenador'), sub: tr('If Tiqotiqo is behind, minimized or in the tray, the reminder also shows in $desktopName.', 'Si Tiqotiqo está detrás, minimizado o en la bandeja, el aviso sale también en $desktopName.'),
            control: _Switch(s.setting('systemNotify', true), (v) => s.setSetting('systemNotify', v))),
        _It('avisos', tr('Keep running in the background when closed', 'Seguir en segundo plano al cerrar'), pc: true, sub: isLinuxDesktop
                ? tr('Closing the window hides Tiqotiqo and reminders keep coming. Open it again from the app menu or its tray icon (if your desktop has one). To quit: icon › Quit, or Ctrl Q.', 'Cerrar la ventana esconde Tiqotiqo y los avisos siguen saltando. Vuelve a abrirlo desde el menú de aplicaciones o desde su icono en la bandeja (si tu escritorio la tiene). Para salir: icono › Salir, o Ctrl Q.')
                : tr('Closing the window leaves Tiqotiqo in the tray and reminders keep coming. To quit: right-click its icon › Quit.', 'Cerrar la ventana deja Tiqotiqo en la bandeja y los avisos siguen saltando. Para salir: clic derecho en su icono › Salir.'),
            control: _Switch(s.setting('keepTray', true), (v) {
              s.setSetting('keepTray', v);
              NativeWindow.keepInTray(v);
            })),
      ],
      _It('avisos', tr('Default reminder', 'Recordatorio por defecto'), group: tr('Times', 'Horas'), spot: 'tarea', sub: tr('For tasks with a time. You can pick several.', 'En las tareas con hora. Puedes elegir varios.'), control: Row(mainAxisSize: MainAxisSize.min, children: [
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
      _It('avisos', tr('All-day tasks', 'Tareas de todo el día'), spot: 'dia', sub: tr('What time to remind you when a task has no time.', 'A qué hora te aviso si la tarea no tiene hora.'), control: Btn(fmtMinutes(s.setting('allDayReminder', 9 * 60)), dense: true, onTap: () async {
        final v = s.setting('allDayReminder', 9 * 60);
        final t = await pickTimeSq(context: context, initialTime: TimeOfDay(hour: v ~/ 60, minute: v % 60));
        if (t != null) s.setSetting('allDayReminder', t.hour * 60 + t.minute);
      })),
      _It('avisos', tr('Daily summary', 'Resumen diario'), spot: 'resumen', sub: tr('A reminder with what you have today.', 'Un aviso con lo que tienes para hoy.'), control: Row(mainAxisSize: MainAxisSize.min, children: [
        if (s.setting('dailyDigest', -1) >= 0) ...[
          Btn(fmtMinutes(s.setting('dailyDigest', -1)), dense: true, onTap: () async {
            final v = s.setting('dailyDigest', 8 * 60);
            final t = await pickTimeSq(context: context, initialTime: TimeOfDay(hour: v ~/ 60, minute: v % 60));
            if (t != null) s.setSetting('dailyDigest', t.hour * 60 + t.minute);
          }),
          const SizedBox(width: Sp.sm),
        ],
        _Switch(s.setting('dailyDigest', -1) >= 0, (v) => s.setSetting('dailyDigest', v ? 8 * 60 : -1)),
      ])),
      _It('avisos', tr('Sound and flash', 'Sonido y parpadeo'), pc: true, sub: tr('A short sound, and the window calls for you if it\'s behind.', 'Un sonido corto, y la ventana te llama si está detrás.'), control: _Switch(s.setting('reminderSound', true), (v) => s.setSetting('reminderSound', v))),

      _It('organizar', tr('Tags', 'Etiquetas'), sub: tr('Rename, colors, merge and delete', 'Renombrar, colores, unir y borrar'), tail: _TagDots(s), control: const _Chevron(), onTap: () => _openSub('tags')),
      _It('organizar', tr('Templates and filters', 'Plantillas y filtros'), sub: tr('Tasks and lists to reuse, and saved views', 'Tareas y listas para reutilizar, y vistas guardadas'), tail: _Tally(s.templates.length + s.listTemplates.length + s.filters.length), control: const _Chevron(), onTap: () => _openSub('templates')),
      _It('organizar', tr('External calendars', 'Calendarios externos'), sub: tr('See Google, Outlook or iCloud here, with their link', 'Ver aquí Google, Outlook o iCloud, con su enlace'), tail: _Tally(s.sources.length), control: const _Chevron(), onTap: () => showCalendars(context)),

      _It('datos', tr('Lock with PIN', 'Bloquear con PIN'), group: tr('Lock', 'Bloqueo'), sub: tr('On open and after a while away.', 'Al abrir y tras un rato fuera.'), control: _Switch(AppLock.instance.enabled, (v) async {
        if (!v) {
          AppLock.instance.setPin(null);
          setState(() {});
          return;
        }
        final pin = await askNewPin(context);
        if (pin != null) AppLock.instance.setPin(pin);
        if (mounted) setState(() {});
      })),
      if (AppLock.instance.enabled)
        _It('datos', tr('Lock after', 'Bloquear tras'), sub: tr('How long you can be away before it asks for the PIN.', 'Cuánto puedes estar fuera antes de que pida el PIN.'), control: _Select<int>(
          value: s.setting('lockAfter', 5),
          items: [(0, tr('On leave', 'Al salir')), (1, '1 min'), (5, '5 min'), (15, '15 min'), (60, tr('1 hour', '1 hora'))],
          onChanged: (v) => s.setSetting('lockAfter', v),
        )),

      _It('datos', tr('Sync between devices', 'Sincronizar entre dispositivos'), group: tr('Sync', 'Sincronizar'), sub: tr('The same on your phone, tablet and computer, through your own cloud.', 'Lo mismo en el móvil, la tablet y el ordenador, por tu propia nube.'), block: true, control: const SyncPanel()),
      if (AutoBackup.folder != null) ...[
        _It('datos', tr('Daily automatic backup', 'Copia automática cada día'), pc: true, group: tr('Automatic backups', 'Copias automáticas'),
            sub: tr('When you open Tiqotiqo, once a day. The last ${AutoBackup.keep} are kept on your computer. ', 'Al abrir Tiqotiqo, una vez al día. Se guardan las ${AutoBackup.keep} últimas en tu ordenador.'),
            control: _Switch(s.setting('autoBackup', true), (v) => s.setSetting('autoBackup', v))),
        _It('datos', tr('Last days', 'Últimos días'), pc: true, sub: tr('Each dot is a day; lit, there is a copy.', 'Cada punto es un día; encendido, hay copia.'), block: true, control: const BackupStrip()),
      ],
      _It('datos', tr('Save a copy', 'Guardar una copia'), group: tr('Full backup', 'Copia completa'), sub: tr('Everything in one file: tasks, habits, notes, studies, sketches, attachments and settings.', 'Todo en un archivo: tareas, hábitos, notas, estudios, lienzos, adjuntos y ajustes.'),
          control: Btn(tr('Save', 'Guardar'), icon: Ic.download, dense: true, onTap: () => _export(context))),
      _It('datos', tr('Recover from a copy', 'Recuperar desde una copia'), sub: tr('Joins a saved copy with what you have. It asks first.', 'Une una copia guardada con lo que tienes. Pregunta antes.'), control: Btn(tr('Choose', 'Elegir'), icon: Ic.upload, dense: true, onTap: () => _import(context))),
      _It('datos', tr('Copy everything as text', 'Copiar todo como texto'), sub: tr('The same copy, in JSON, to paste wherever you want.', 'La misma copia, en JSON, para pegarla donde quieras.'), control: Btn(tr('Copy', 'Copiar'), icon: Ic.clipboardCopy, dense: true, onTap: () {
        Clipboard.setData(ClipboardData(text: s.exportJson()));
        toast(context, tr('Copied', 'Copiado'));
      })),
      _It('datos', tr('Take tasks to a spreadsheet', 'Llevar las tareas a una hoja de cálculo'), group: tr('Tasks', 'Tareas'), sub: tr('A CSV file for Excel, Sheets or other apps.', 'Un archivo CSV para Excel, Sheets u otras apps.'),
          control: Btn(tr('Export', 'Exportar'), icon: Ic.fileSpreadsheet, dense: true, onTap: () => _save(context, 'tiqo-tareas.csv', s.exportCsv(), 'csv'))),
      _It('datos', tr('Bring tasks from another app', 'Traer tareas de otra app'), sub: tr('The CSV file from TickTick, Todoist, Microsoft To Do or any table with a title column.', 'El archivo CSV de TickTick, Todoist, Microsoft To Do o cualquier tabla con una columna de título.'),
          control: Btn(tr('Import', 'Importar'), icon: Ic.upload, dense: true, onTap: () => _importCsv(context))),
      _It('datos', tr('Weekly summary', 'Resumen de la semana'), sub: tr('What\'s done and what\'s pending, ready to paste.', 'Lo hecho y lo pendiente, listo para pegar.'), control: Btn(tr('Copy', 'Copiar'), icon: Ic.calendarDays, dense: true, onTap: () {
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
      if (!context.mounted) return;
      final ok = await confirmSq(
        context,
        tr('Recover from this copy?', '¿Recuperar desde esta copia?'),
        AutoBackup.folder != null
            ? tr('It joins what you have now. If something is in both, the copy wins, settings included. A backup of today is saved first.', 'Se une con lo que tienes ahora. Si algo está en los dos sitios, gana lo de la copia, también en los ajustes. Antes se guarda una copia de cómo está hoy.')
            : tr('It joins what you have now. If something is in both, the copy wins, settings included. Notes can\'t be undone.', 'Se une con lo que tienes ahora. Si algo está en los dos sitios, gana lo de la copia, también en los ajustes. En las notas no se puede deshacer.'),
        ok: tr('Recover', 'Recuperar'),
      );
      if (!ok) return;
      if (AutoBackup.folder != null && await AutoBackup.beforeImport() == null) {
        if (context.mounted) toast(context, tr('Couldn\'t save today\'s backup, so nothing was changed', 'No se pudo guardar la copia de hoy, así que no se ha cambiado nada'));
        return;
      }
      final n = AppState.instance.importJson(utf8.decode(bytes));
      if (context.mounted) toast(context, tr('$n items imported', '$n elementos importados'), undo: true);
    } catch (e) {
      if (context.mounted) toast(context, tr('Couldn\'t import: $e', 'No se pudo importar: $e'));
    }
  }
}

