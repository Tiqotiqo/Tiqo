import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../app/wallpaper.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../common.dart';
import '../focus/focus_view.dart';
import '../kit.dart';
import '../search/command_palette.dart';
import '../tasks/task_detail.dart';
import '../study/study_view.dart' show StudyNav;
import '../notes/notes_view.dart' show NoteNav;
import '../../app/sidebar.dart' show destIcons;

part 'home_widgets.dart';

const _muted = C.muted;
const _faint = C.faint;
const _box = C.s3;
const _boxLine = C.line;

const _cardColors = C.palette;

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

Future<Uint8List?> _pickImage(BuildContext context, int maxW) async {
  try {
    final r = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    final b = r?.files.single.bytes;
    if (b == null) return null;
    return shrinkImage(b, maxW);
  } catch (e) {
    if (context.mounted) toast(context, 'No se pudo abrir esa imagen');
    return null;
  }
}

Future<ui.Image?>? _defaultBanner;

class HomeView extends StatefulWidget {
  const HomeView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> {
  DateTime _day = dateOnly(DateTime.now());

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    context.watch<Vault>();
    final showLinks = s.setting('homeLinks', true);
    final showCards = s.setting('homeCards', true) && Vault.instance.homeCards.isNotEmpty;
    final showCal = s.setting('homeCal', true);
    final showSum = s.setting('homeSum', true);
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth > 720;
        final side = _Side(day: _day);
        final main = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showLinks) const _Links(),
            if (showLinks && (showCards || showCal)) const SizedBox(height: 30),
            if (showCards) const _Cards(),
            if (showCards && showCal) const SizedBox(height: 30),
            if (showCal)
              _Calendar(day: _day, onDay: (d) => setState(() => _day = d)),
            if (!showLinks && !showCards && !showCal)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(
                  child: Text(
                    'Todo oculto. Actívalo desde el botón de opciones.',
                    style: TextStyle(color: _faint),
                  ),
                ),
              ),
          ],
        );
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(wide ? 36 : 16, 26, wide ? 36 : 16, 48),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Header(onMenu: widget.onMenu),
                  const SizedBox(height: 18),
                  const _Banner(),
                  const SizedBox(height: 26),
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: main),
                        if (showSum) ...[
                          const SizedBox(width: 32),
                          SizedBox(width: 280, child: side),
                        ],
                      ],
                    )
                  else ...[
                    if (showSum) ...[side, const SizedBox(height: 30)],
                    main,
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({this.onMenu});
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Row(
      children: [
        if (onMenu != null) IconBtn(Ic.menu, onTap: onMenu),
        const Text(
          'Inicio',
          style: TextStyle(
            color: _muted,
            fontSize: Fs.md,
            fontWeight: FontWeight.w500,
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 8),
          child: Text('/', style: TextStyle(color: _faint, fontSize: Fs.md)),
        ),
        Expanded(
          child: Text(
            greeting(now),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: kText,
              fontSize: Fs.md,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        SizedBox(width: MediaQuery.sizeOf(context).width < 600 ? 32 : (MediaQuery.sizeOf(context).width * .32).clamp(150.0, 210.0), child: _SearchPill()),
        const SizedBox(width: 8),
        const _Options(),
      ],
    );
  }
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
            borderRadius: BorderRadius.circular(R.sm),
            border: Border.all(color: _boxLine),
          ),
          child: LayoutBuilder(
            builder: (context, c) => c.maxWidth < 130
                ? const Center(child: Icon(Ic.search, size: 14, color: _muted))
                : const Row(
                    children: [
                      Icon(Ic.search, size: 14, color: _muted),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Buscar',
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          style: TextStyle(
                            color: _muted,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      Text(
                        'Ctrl K',
                        style: TextStyle(
                          fontFamily: 'GeistMono',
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
    PopupMenuItem<String> check(String key, String label, IconData icon) =>
        PopupMenuItem(
          value: key,
          height: 38,
          child: Row(
            children: [
              Icon(icon, size: 15, color: _muted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: Fs.md,
                    fontWeight: FontWeight.w500,
                    color: kText,
                  ),
                ),
              ),
              Icon(
                s.setting(key, true) ? IcF.circleCheck : Ic.circleDashed,
                size: 15,
                color: s.setting(key, true) ? kText : _faint,
              ),
            ],
          ),
        );
    return PopupMenuButton<String>(
      tooltip: 'Opciones del inicio',
      color: C.s5,
      elevation: 12,
      offset: const Offset(0, 40),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(R.md),
        side: const BorderSide(color: _boxLine),
      ),
      onSelected: (k) async {
        if (k == 'cover') {
          final b = await _pickImage(context, 2000);
          if (b != null) Vault.instance.setBlob('banner', base64Encode(b));
        } else if (k == 'dark') {
          Wallpaper.instance.toggleDark();
        } else if (k == 'newCard') {
          _editCard(context, null);
        } else if (k == 'rename') {
          renameCards(context);
        } else if (k == 'coverReset') {
          Vault.instance.setBlob('banner', null);
        } else {
          s.setSetting(k, !s.setting(k, true));
        }
      },
      itemBuilder: (_) => [
        check('homeLinks', 'Accesos', Ic.squaresFour),
        check('homeCards', 'Tarjetas', Ic.stickyNote),
        check('homeCal', 'Calendario', Ic.calendar),
        check('homeSum', 'Resumen del día', Ic.alignLeft),
        const PopupMenuDivider(height: 8),
        if (!Wallpaper.darkOnly)
        PopupMenuItem(
          value: 'dark',
          height: 38,
          child: Row(
            children: [
              const Icon(Ic.moon, size: 15, color: _muted),
              const SizedBox(width: 10),
              const Expanded(child: Text('Fondo oscuro', style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: kText))),
              Icon(Wallpaper.instance.kind == 'solid' ? IcF.circleCheck : Ic.circleDashed, size: 15, color: Wallpaper.instance.kind == 'solid' ? kText : _faint),
            ],
          ),
        ),
        const PopupMenuItem(
          value: 'newCard',
          height: 38,
          child: Row(children: [
            Icon(Ic.plus, size: 15, color: _muted),
            SizedBox(width: 10),
            Text('Nueva tarjeta', style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: kText)),
          ]),
        ),
        if (Vault.instance.homeCards.isNotEmpty)
        const PopupMenuItem(
          value: 'rename',
          height: 38,
          child: Row(children: [
            Icon(Ic.pencil, size: 15, color: _muted),
            SizedBox(width: 10),
            Text('Renombrar tarjetas', style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: kText)),
          ]),
        ),
        const PopupMenuDivider(height: 8),
        const PopupMenuItem(
          value: 'cover',
          height: 38,
          child: Row(
            children: [
              Icon(Ic.imagePlus, size: 15, color: _muted),
              SizedBox(width: 10),
              Text(
                'Cambiar portada',
                style: TextStyle(
                  fontSize: Fs.md,
                  fontWeight: FontWeight.w500,
                  color: kText,
                ),
              ),
            ],
          ),
        ),
        if (Vault.instance.blob('banner') != null)
          const PopupMenuItem(
            value: 'coverReset',
            height: 38,
            child: Row(
              children: [
                Icon(Ic.rotateCcw, size: 15, color: _muted),
                SizedBox(width: 10),
                Text(
                  'Portada original',
                  style: TextStyle(
                    fontSize: Fs.md,
                    fontWeight: FontWeight.w500,
                    color: kText,
                  ),
                ),
              ],
            ),
          ),
      ],
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: _box,
          borderRadius: BorderRadius.circular(R.sm),
          border: Border.all(color: _boxLine),
        ),
        child: const Icon(Ic.slidersHorizontal, size: 14, color: _muted),
      ),
    );
  }
}
