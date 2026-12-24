import '../../mobile/m_kit.dart' show MenuDots;
import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/nav.dart';
import '../../app/wallpaper.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../common.dart';
import 'start_card.dart';
import '../tasks/quick_add.dart';
import '../tasks/task_fx.dart';
import '../kit.dart';
import '../search/command_palette.dart';
import '../tasks/task_detail.dart';
import '../tasks/task_tile.dart' show StepDots;
import '../notes/notes_view.dart' show NoteNav, NoteCard;
import '../board/board_view.dart' show BoardNav, BoardPreview;
import '../calendar/calendar_view.dart' show showDayCard;
import '../calendar/calendars_dialog.dart' show showEvent;
import '../dots.dart' show DotCount, pigment;
import '../library/book_links.dart' show ReadingCard, readingNow;
import '../mascot.dart';
import '../today/day_strip.dart' show DayNumber, nowColor;
import '../motion/motion.dart' show StrikeText;
import '../ai/ask_tiqo.dart';
import '../ascii/ascii_field.dart' show AsciiMotion;
import '../../app/sidebar.dart' show destIcons;
import '../../app/lang.dart';

part 'home_dash.dart';
part 'home_now.dart';

Color get _muted => C.muted;
Color get _faint => C.faint;
Color get _box => C.s3;

Future<Uint8List> shrinkImage(Uint8List bytes, int maxW) async {
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    final f = await codec.getNextFrame();
    if (f.image.width <= maxW) return bytes;
    final c2 = await ui.instantiateImageCodec(bytes, targetWidth: maxW);
    final f2 = await c2.getNextFrame();
    final data = await f2.image.toByteData(format: ui.ImageByteFormat.png);
    return data == null ? bytes : data.buffer.asUint8List();
  } catch (_) {
    return bytes;
  }
}


/// Foto propia para la cabecera de Inicio (en vez del cielo de puntos).
const momentPhotoKey = 'momentPhoto';

Future<void> pickMomentPhoto() async {
  final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
  final bytes = r?.files.single.bytes;
  if (bytes == null) return;
  final small = await shrinkImage(bytes, 1400);
  Vault.instance.setBlob(momentPhotoKey, base64Encode(small));
}

class HomeView extends StatefulWidget {
  const HomeView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  static double debugScroll = 0;

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> {
  late final _scroll = ScrollController(initialScrollOffset: HomeView.debugScroll);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _HomeNow(onMenu: widget.onMenu, scroll: _scroll);
}


class _SearchPill extends StatefulWidget {
  @override
  State<_SearchPill> createState() => _SearchPillState();
}

class _SearchPillState extends State<_SearchPill> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        onTap: () => showCommandPalette(context),
        child: AnimatedContainer(
          duration: Mo.fast,
          height: 32,
          padding: EdgeInsets.symmetric(horizontal: MediaQuery.sizeOf(context).width < 600 ? 0 : 10),
          decoration: BoxDecoration(
            color: _h ? C.hover : _box,
            borderRadius: BorderRadius.circular(R.pill),
          ),
          child: LayoutBuilder(
            builder: (context, c) => c.maxWidth < 130
                ? Center(child: Icon(Ic.search, size: 14, color: _muted))
                : Row(
                    children: [
                      Icon(Ic.search, size: 14, color: _muted),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          tr('Search', 'Buscar'),
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          style: TextStyle(
                            color: _muted,
                            fontSize: Fs.sm,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      Text(
                        'Ctrl K',
                        style: TextStyle(
                          color: _faint,
                          fontSize: Fs.xs,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _Options extends StatelessWidget {
  const _Options();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    // Qué secciones enseña Inicio; lo demás vive en su pantalla.
    final opts = homeSections();
    return KMenu<String>(
      tip: tr('Home options', 'Opciones del inicio'),
      onSelected: (k) {
        if (k == 'dark') {
          Wallpaper.instance.toggleDark();
        } else if (k == 'photo') {
          pickMomentPhoto();
        } else if (k == 'photoOff') {
          Vault.instance.setBlob(momentPhotoKey, null);
        } else {
          s.setSetting(k, !s.setting(k, true));
        }
      },
      items: () => [
        for (final (k, label, icon) in opts) MenuOpt(k, label, icon: icon, selected: s.setting(k, true)),
        MenuOpt('photo', Vault.instance.blob(momentPhotoKey) == null ? tr('Header photo…', 'Foto en la cabecera…') : tr('Change header photo…', 'Cambiar foto de la cabecera…'), icon: Ic.imagePlus, divider: true),
        if (Vault.instance.blob(momentPhotoKey) != null) MenuOpt('photoOff', tr('Back to the dot sky', 'Volver al cielo de puntos'), icon: Ic.x),
        if (!Wallpaper.darkOnly) MenuOpt('dark', tr('Dark background', 'Fondo oscuro'), icon: Ic.moon, selected: Wallpaper.instance.kind == 'solid', divider: false),
      ],
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: _box,
          borderRadius: BorderRadius.circular(R.pill),
        ),
        child: Icon(Ic.slidersHorizontal, size: 14, color: _muted),
      ),
    );
  }
}




(IconData, String)? linkInfo(Map? link) {
  if (link == null) return null;
  final id = link['id'] as String?;
  switch (link['t']) {
    case 'dest':
      final d = Dest.values.where((x) => x.name == id).firstOrNull;
      final i = d == null ? null : destIcons[d];
      return i == null ? null : (i.$1, i.$2);
    case 'note':
      final n = Vault.instance.notes[id];
      return n == null ? null : (Ic.stickyNote, n.title.isEmpty ? tr('Untitled', 'Sin título') : n.title);
    case 'subject':
      final s = Vault.instance.subjects[id];
      return s == null ? null : (Ic.student, s.name);
    case 'list':
      final l = AppState.instance.lists[id];
      return l == null ? null : (Ic.list, l.name);
    case 'task':
      final t = AppState.instance.tasks[id];
      return t == null || t.inTrash ? null : (Ic.squareCheckBig, t.title);
  }
  return null;
}




