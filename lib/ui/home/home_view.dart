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
import '../ascii/ascii_field.dart';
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
        } else if (k == 'bannerAscii') {
          s.setSetting('bannerAscii', !s.setting('bannerAscii', true));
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
        PopupMenuItem(
          value: 'bannerAscii',
          height: 38,
          child: Row(children: [
            const Icon(Ic.hash, size: 15, color: _muted),
            const SizedBox(width: 10),
            const Expanded(child: Text('Portada en ASCII', style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: kText))),
            Icon(s.setting('bannerAscii', true) ? IcF.circleCheck : Ic.circleDashed, size: 15, color: s.setting('bannerAscii', true) ? kText : _faint),
          ]),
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

class _Banner extends StatefulWidget {
  const _Banner();
  @override
  State<_Banner> createState() => _BannerState();
}

class _BannerState extends State<_Banner> {
  bool _h = false;
  String? _src;
  Uint8List? _bytes;
  ui.Image? _decoded;

  @override
  Widget build(BuildContext context) {
    final src = context.watch<Vault>().blob('banner');
    final ascii = context.select<AppState, bool>((s) => s.setting('bannerAscii', true));
    if (src != _src) {
      _src = src;
      _bytes = src == null ? null : base64Decode(src);
      _decoded = null;
      final b = _bytes;
      if (b != null) {
        ui.instantiateImageCodec(b, targetWidth: 1600).then((c) => c.getNextFrame()).then((f) {
          if (mounted && _bytes == b) setState(() => _decoded = f.image);
        }).catchError((_) {});
      }
    }
    _defaultBanner ??= Wallpaper.instance.renderSky(0, const Size(1800, 900));
    return LayoutBuilder(
      builder: (context, c) {
        final h = (c.maxWidth * .26).clamp(150.0, 250.0);
        return MouseRegion(
          onEnter: (_) => setState(() => _h = true),
          onExit: (_) => setState(() => _h = false),
          child: SizedBox(
            height: h,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(R.lg),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: C.s2),
                  if (ascii && _bytes != null && _decoded != null)
                    AsciiField(image: _decoded, cell: 11, backdrop: .62, ink: .55, stars: false)
                  else if (_bytes != null)
                    Image.memory(
                      _bytes!,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                    )
                  else
                    FutureBuilder<ui.Image?>(
                      future: _defaultBanner,
                      builder: (_, snap) => snap.data == null
                          ? const SizedBox.shrink()
                          : ascii
                              ? AsciiField(image: snap.data, cell: 11, backdrop: .62, ink: .55, stars: false)
                              : RawImage(image: snap.data, fit: BoxFit.cover, alignment: Alignment.topCenter),
                    ),
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(R.lg),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: .07),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 12,
                    bottom: 12,
                    child: AnimatedOpacity(
                      opacity: _h ? 1 : 0,
                      duration: const Duration(milliseconds: 160),
                      child: IgnorePointer(
                        ignoring: !_h,
                        child: GestureDetector(
                          onTap: () async {
                            final b = await _pickImage(context, 2000);
                            if (b != null) {
                              Vault.instance.setBlob('banner', base64Encode(b));
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: .6),
                              borderRadius: BorderRadius.circular(R.sm),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: .12),
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Ic.imagePlus,
                                  size: 14,
                                  color: Colors.white,
                                ),
                                SizedBox(width: 7),
                                Text(
                                  'Cambiar portada',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: Fs.sm,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Cards extends StatefulWidget {
  const _Cards();
  @override
  State<_Cards> createState() => _CardsState();
}

class _CardsState extends State<_Cards> {
  int? _over;

  void _move(int from, int to) {
    final l = Vault.instance.homeCards;
    if (from == to || from < 0 || from >= l.length) return;
    final c = l.removeAt(from);
    l.insert(to.clamp(0, l.length), c);
    Vault.instance.saveHomeCards(l);
  }

  double _estimate(Map<String, dynamic> c, double w) {
    var h = 50.0;
    if (c['img'] != null) h += (c['imgH'] as num? ?? 108).toDouble() + 4;
    final body = (c['body'] as String? ?? '').trim();
    if (body.isNotEmpty) h += min(4, (body.length * 6.6 / max(60, w - 28)).ceil() + '\n'.allMatches(body).length) * 18 + 6;
    if (c['link'] != null) h += 30;
    return h;
  }

  Widget _item(List<Map<String, dynamic>> cards, int i, double w) => DragTarget<int>(
        onWillAcceptWithDetails: (d) {
          if (d.data != i) setState(() => _over = i);
          return d.data != i;
        },
        onLeave: (_) => setState(() => _over = null),
        onAcceptWithDetails: (d) {
          setState(() => _over = null);
          _move(d.data, i);
        },
        builder: (_, __, ___) => Draggable<int>(
          data: i,
          feedback: Material(
            color: Colors.transparent,
            child: SizedBox(width: w, child: _Card(card: cards[i], index: i, dragging: true)),
          ),
          childWhenDragging: Opacity(opacity: .2, child: _Card(card: cards[i], index: i)),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.only(top: _over == i ? 10 : 0),
            child: Stack(clipBehavior: Clip.none, children: [
              _Card(card: cards[i], index: i),
              if (_over == i)
                Positioned(
                  left: 0,
                  right: 0,
                  top: -7,
                  child: Container(height: 2, decoration: BoxDecoration(color: Colors.white70, borderRadius: BorderRadius.circular(2))),
                ),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final cards = context.watch<Vault>().homeCards;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHead(
          tabs: [context.watch<AppState>().setting('homeCardsTitle', 'Tarjetas')],
          onTab: (_) => renameCards(context),
          trailing: cards.isEmpty ? null : _TextBtn(icon: Ic.plus, label: 'Nueva', onTap: () => _editCard(context, null)),
        ),
        const SizedBox(height: 12),
        if (cards.isEmpty)
          _EmptyCards(onTap: () => _editCard(context, null))
        else
          LayoutBuilder(builder: (context, c) {
            final cols = c.maxWidth > 640 ? 3 : (c.maxWidth > 380 ? 2 : 1);
            const gap = 12.0;
            final w = (c.maxWidth - gap * (cols - 1)) / cols;
            final hs = [for (final c in cards) _estimate(c, w) + gap];
            List<List<int>>? pack(double limit) {
              final out = <List<int>>[[]];
              var used = 0.0;
              for (var i = 0; i < hs.length; i++) {
                if (used + hs[i] > limit + .5 && out.last.isNotEmpty) {
                  out.add([]);
                  used = 0;
                }
                out.last.add(i);
                used += hs[i];
              }
              return out.length <= cols ? out : null;
            }

            var lo = hs.reduce(max), hi = hs.fold<double>(0, (a, b) => a + b);
            for (var it = 0; it < 30 && hi - lo > 1; it++) {
              final mid = (lo + hi) / 2;
              if (pack(mid) != null) {
                hi = mid;
              } else {
                lo = mid;
              }
            }
            final colItems = pack(hi) ?? [List.generate(cards.length, (i) => i)];
            while (colItems.length < cols) {
              colItems.add([]);
            }
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var k = 0; k < cols; k++) ...[
                if (k > 0) const SizedBox(width: gap),
                SizedBox(
                  width: w,
                  child: Column(children: [
                    for (final i in colItems[k]) Padding(padding: const EdgeInsets.only(bottom: gap), child: _item(cards, i, w)),
                  ]),
                ),
              ],
            ]);
          }),
      ],
    );
  }
}

class _EmptyCards extends StatefulWidget {
  const _EmptyCards({required this.onTap});
  final VoidCallback onTap;
  @override
  State<_EmptyCards> createState() => _EmptyCardsState();
}

class _EmptyCardsState extends State<_EmptyCards> {
  bool _h = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: Mo.fast,
            height: 110,
            decoration: BoxDecoration(
              color: _h ? _box : Colors.transparent,
              borderRadius: BorderRadius.circular(R.md),
              border: Border.all(color: _boxLine),
            ),
            child: const Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Ic.plus, size: 18, color: _muted),
                SizedBox(height: 8),
                Text('Crea tu primera tarjeta', style: TextStyle(color: kText, fontWeight: FontWeight.w500, fontSize: Fs.md)),
                SizedBox(height: 2),
                Text('Notas rápidas, accesos a una asignatura, nota o lista…', style: TextStyle(color: _faint, fontSize: Fs.sm)),
              ]),
            ),
          ),
        ),
      );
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
      return n == null ? null : (Ic.stickyNote, n.title.isEmpty ? 'Sin título' : n.title);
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

void openLink(BuildContext context, Map link) {
  final nav = Nav.instance;
  final id = link['id'] as String?;
  switch (link['t']) {
    case 'dest':
      final d = Dest.values.where((x) => x.name == id).firstOrNull;
      if (d != null) nav.go(d);
    case 'note':
      NoteNav.instance.openNote(id);
      nav.go(Dest.notes);
    case 'subject':
      StudyNav.open = id;
      nav.go(Dest.study);
    case 'list':
      if (id != null) nav.select(Sel.list(id));
    case 'task':
      final t = AppState.instance.tasks[id];
      if (t != null) openTask(context, t);
  }
}

class _Card extends StatefulWidget {
  const _Card({required this.card, required this.index, this.dragging = false});
  final Map<String, dynamic> card;
  final int index;
  final bool dragging;
  @override
  State<_Card> createState() => _CardState();
}

class _CardState extends State<_Card> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final c = widget.card;
    final color = Color(c['color'] ?? _cardColors.first);
    final img = c['img'] as String?;
    final title = (c['title'] as String? ?? '').trim();
    final body = (c['body'] as String? ?? '').trim();
    final link = c['link'] as Map?;
    final info = linkInfo(link);
    return MouseRegion(
      cursor: info != null ? SystemMouseCursors.click : SystemMouseCursors.grab,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        onTap: () => info != null ? openLink(context, link!) : _editCard(context, widget.index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: _h || widget.dragging ? C.hover : _box,
            borderRadius: BorderRadius.circular(R.md),
            border: Border.all(color: _h || widget.dragging ? C.lineStrong : _boxLine),
            boxShadow: widget.dragging ? const [BoxShadow(color: Color(0x99000000), blurRadius: 30, offset: Offset(0, 12))] : kDepth,
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            if (img != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(R.sm),
                  child: SizedBox(
                    height: (c['imgH'] as num? ?? 108).toDouble(),
                    width: double.infinity,
                    child: Image.memory(
                      base64Decode(img),
                      fit: c['imgFit'] == 'contain' ? BoxFit.contain : BoxFit.cover,
                      alignment: Alignment(0, (c['imgY'] as num? ?? 0).toDouble()),
                      gaplessPlayback: true,
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 4, 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(title.isEmpty ? 'Sin título' : title,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: kText, fontSize: 14, fontWeight: FontWeight.w500)),
                  ),
                  AnimatedOpacity(
                    opacity: _h ? 1 : 0,
                    duration: const Duration(milliseconds: 120),
                    child: GestureDetector(
                      onTap: () => _editCard(context, widget.index),
                      child: const MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: Padding(padding: EdgeInsets.all(3), child: Icon(Ic.pencil, size: 13, color: _muted)),
                      ),
                    ),
                  ),
                ]),
                if (body.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(body, maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _muted, fontSize: Fs.sm, height: 1.45)),
                ],
                if (info != null) ...[
                  const SizedBox(height: 10),
                  Row(children: [
                    Icon(info.$1, size: 13, color: _h ? kText : _muted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(info.$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: _h ? kText : _muted, fontSize: 12, fontWeight: FontWeight.w500)),
                    ),
                    AnimatedSlide(
                      offset: _h ? Offset.zero : const Offset(-.4, 0),
                      duration: const Duration(milliseconds: 160),
                      child: Icon(Ic.chevronRight, size: 13, color: _h ? kText : _faint),
                    ),
                  ]),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

Future<Map<String, dynamic>?> _pickLink(BuildContext context) async {
  final v = Vault.instance;
  final s = AppState.instance;
  final q = ValueNotifier('');
  final groups = <(String, IconData, List<(String, String, IconData)>)>[
    ('Apartados', Ic.squaresFour, [for (final e in destIcons.entries) if (e.key != Dest.home) ('dest', e.key.name, e.value.$1)]),
    ('Notas', Ic.stickyNote, [for (final n in v.notes.values) ('note', n.id, Ic.stickyNote)]),
    ('Asignaturas', Ic.student, [for (final x in v.subjects.values) ('subject', x.id, Ic.student)]),
    ('Listas', Ic.list, [for (final l in s.activeLists) ('list', l.id, Ic.list)]),
    ('Tareas', Ic.squareCheckBig, [for (final t in s.tasks.values) if (t.isOpen && !t.isNote) ('task', t.id, Ic.squareCheckBig)]),
  ];
  return showSqDialog<Map<String, dynamic>>(
    context,
    width: 440,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(18),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Enlazar con…', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: kText)),
        const SizedBox(height: 12),
        Field(hint: 'Buscar', icon: Ic.search, autofocus: true, onChanged: (t) => q.value = t.toLowerCase()),
        const SizedBox(height: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 380),
          child: ValueListenableBuilder<String>(
            valueListenable: q,
            builder: (_, query, __) {
              final rows = <Widget>[];
              for (final (name, _, items) in groups) {
                final found = [
                  for (final (t, id, icon) in items)
                    if ((linkInfo({'t': t, 'id': id})?.$2 ?? '').toLowerCase().contains(query)) (t, id, icon),
                ];
                if (found.isEmpty) continue;
                rows.add(Padding(
                  padding: const EdgeInsets.fromLTRB(6, 10, 6, 4),
                  child: Text(name, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: _faint)),
                ));
                for (final (t, id, icon) in found.take(query.isEmpty ? 6 : 20)) {
                  rows.add(_PickRow(icon: icon, label: linkInfo({'t': t, 'id': id})!.$2, onTap: () => Navigator.pop(ctx, {'t': t, 'id': id})));
                }
              }
              return ListView(shrinkWrap: true, children: rows);
            },
          ),
        ),
      ]),
    ),
  );
}

class _PickRow extends StatefulWidget {
  const _PickRow({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  State<_PickRow> createState() => _PickRowState();
}

class _PickRowState extends State<_PickRow> {
  bool _h = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(color: _h ? _box : Colors.transparent, borderRadius: BorderRadius.circular(8)),
            child: Row(children: [
              Icon(widget.icon, size: 14, color: _h ? kText : _muted),
              const SizedBox(width: 10),
              Expanded(child: Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: _h ? kText : kText.withValues(alpha: .85), fontSize: Fs.md, fontWeight: FontWeight.w500))),
            ]),
          ),
        ),
      );
}

Future<void> _editCard(BuildContext context, int? index) async {
  final v = Vault.instance;
  final cards = v.homeCards;
  final card = index == null ? <String, dynamic>{'color': _cardColors.first} : Map<String, dynamic>.from(cards[index]);
  final title = TextEditingController(text: card['title'] ?? '');
  final body = TextEditingController(text: card['body'] ?? '');
  final res = await showSqDialog<String>(
    context,
    width: 460,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final info = linkInfo(card['link'] as Map?);
        return Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(index == null ? 'Nueva tarjeta' : 'Editar tarjeta', style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: kText)),
              const SizedBox(height: 14),
              if (card['img'] != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(R.sm),
                  child: SizedBox(
                    height: (card['imgH'] as num? ?? 108).toDouble(),
                    width: double.infinity,
                    child: Image.memory(
                      base64Decode(card['img']),
                      fit: card['imgFit'] == 'contain' ? BoxFit.contain : BoxFit.cover,
                      alignment: Alignment(0, (card['imgY'] as num? ?? 0).toDouble()),
                      gaplessPlayback: true,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                _Slide(
                  label: 'Altura',
                  value: (card['imgH'] as num? ?? 108).toDouble(),
                  min: 60,
                  max: 300,
                  text: '${(card['imgH'] as num? ?? 108).round()} px',
                  onChanged: (x) => set(() => card['imgH'] = x.roundToDouble()),
                ),
                if (card['imgFit'] != 'contain')
                  _Slide(
                    label: 'Posición',
                    value: (card['imgY'] as num? ?? 0).toDouble(),
                    min: -1,
                    max: 1,
                    text: (card['imgY'] as num? ?? 0) < -.33 ? 'Arriba' : ((card['imgY'] as num? ?? 0) > .33 ? 'Abajo' : 'Centro'),
                    onChanged: (x) => set(() => card['imgY'] = x),
                  ),
                Row(children: [
                  const SizedBox(width: 70, child: Text('Ajuste', style: TextStyle(color: _muted, fontSize: Fs.sm, fontWeight: FontWeight.w500))),
                  _Choice('Rellenar', card['imgFit'] != 'contain', () => set(() => card['imgFit'] = 'cover')),
                  const SizedBox(width: 6),
                  _Choice('Completa', card['imgFit'] == 'contain', () => set(() => card['imgFit'] = 'contain')),
                ]),
                const SizedBox(height: 12),
              ],
              Field(controller: title, hint: 'Título', autofocus: index == null),
              const SizedBox(height: 8),
              Field(controller: body, hint: 'Texto (opcional)', maxLines: 5),
              const SizedBox(height: 12),
              Container(
                height: 40,
                padding: const EdgeInsets.only(left: 12, right: 4),
                decoration: BoxDecoration(color: Colors.black.withValues(alpha: .25), borderRadius: BorderRadius.circular(R.sm), border: Border.all(color: _boxLine)),
                child: Row(children: [
                  Icon(info?.$1 ?? Ic.link, size: 14, color: info == null ? _faint : kText),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(info == null ? 'Sin enlace' : info.$2,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: info == null ? _faint : kText, fontSize: Fs.md, fontWeight: FontWeight.w500)),
                  ),
                  if (info != null) _TextBtn(label: 'Quitar', onTap: () => set(() => card.remove('link'))),
                  _TextBtn(
                    label: info == null ? 'Enlazar' : 'Cambiar',
                    onTap: () async {
                      final l = await _pickLink(ctx);
                      if (l != null) set(() => card['link'] = l);
                    },
                  ),
                ]),
              ),
              const SizedBox(height: 14),
              Row(children: [
                for (final c in _cardColors)
                  GestureDetector(
                    onTap: () => set(() => card['color'] = c),
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: Container(
                        width: 22,
                        height: 22,
                        margin: const EdgeInsets.only(right: 8),
                        decoration: BoxDecoration(
                          color: Color(c),
                          shape: BoxShape.circle,
                          border: Border.all(color: card['color'] == c ? Colors.white : Colors.transparent, width: 2),
                        ),
                      ),
                    ),
                  ),
                const Spacer(),
                _TextBtn(
                  icon: Ic.imagePlus,
                  label: card['img'] == null ? 'Imagen' : 'Quitar imagen',
                  onTap: () async {
                    if (card['img'] != null) {
                      set(() => card.remove('img'));
                      return;
                    }
                    final b = await _pickImage(ctx, 900);
                    if (b != null) set(() => card['img'] = base64Encode(b));
                  },
                ),
              ]),
              const SizedBox(height: 18),
              Row(children: [
                if (index != null) _TextBtn(icon: Ic.trash2, label: 'Borrar', onTap: () => Navigator.pop(ctx, 'delete')),
                const Spacer(),
                _TextBtn(label: 'Cancelar', onTap: () => Navigator.pop(ctx)),
                const SizedBox(width: 8),
                Btn('Guardar', primary: true, dense: true, onTap: () => Navigator.pop(ctx, 'save')),
              ]),
            ]),
          ),
        );
      },
    ),
  );
  if (res == 'delete' && index != null) {
    cards.removeAt(index);
    v.saveHomeCards(cards);
  } else if (res == 'save') {
    card['title'] = title.text.trim();
    card['body'] = body.text.trim();
    if (index == null) {
      cards.add(card);
    } else {
      cards[index] = card;
    }
    v.saveHomeCards(cards);
  }
}

class _Calendar extends StatefulWidget {
  const _Calendar({required this.day, required this.onDay});
  final DateTime day;
  final ValueChanged<DateTime> onDay;
  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> {
  late DateTime _anchor = widget.day;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final month = s.setting('homeCalMode', 'agenda') == 'month';
    final today = dateOnly(DateTime.now());
    final a = Tq.of(context).accent;

    final byDay = <DateTime, List<Task>>{};
    for (final t in s.tasks.values) {
      if (t.inTrash || t.isNote || t.due == null) continue;
      byDay.putIfAbsent(dateOnly(t.due!), () => []).add(t);
    }

    final String title;
    final Widget grid;
    if (month) {
      final first = DateTime(_anchor.year, _anchor.month, 1);
      final start = first.subtract(Duration(days: first.weekday - 1));
      title = toBeginningOfSentenceCase(
        DateFormat('MMMM y', 'es').format(first),
      );
      grid = Column(
        children: [
          Row(
            children: [
              for (final w in weekdayShort)
                Expanded(
                  child: Center(
                    child: Text(
                      w,
                      style: const TextStyle(
                        color: _faint,
                        fontSize: Fs.xs,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          for (var r = 0; r < 6; r++)
            Row(
              children: [
                for (var c = 0; c < 7; c++)
                  Expanded(
                    child: _DayCell(
                      day: start.add(Duration(days: r * 7 + c)),
                      inMonth:
                          start.add(Duration(days: r * 7 + c)).month ==
                          first.month,
                      today: today,
                      selected: widget.day,
                      tasks:
                          byDay[start.add(Duration(days: r * 7 + c))] ??
                          const [],
                      accent: a,
                      onTap: widget.onDay,
                    ),
                  ),
              ],
            ),
        ],
      );
    } else {
      final start = _anchor.subtract(Duration(days: _anchor.weekday - 1));
      final end = start.add(const Duration(days: 6));
      title = start.month == end.month
          ? '${start.day} – ${end.day} ${DateFormat('MMMM', 'es').format(end)}'
          : '${start.day} ${DateFormat('MMM', 'es').format(start)} – ${end.day} ${DateFormat('MMM', 'es').format(end)}';
      grid = _Agenda(
        byDay: byDay,
        onDay: (d) {
          s.setSetting('homeCalMode', 'month');
          setState(() => _anchor = d);
          widget.onDay(d);
        },
      );
    }

    void shift(int dir) => setState(
      () => _anchor = month
          ? DateTime(_anchor.year, _anchor.month + dir, 1)
          : _anchor.add(Duration(days: 7 * dir)),
    );

    final dayTasks = (byDay[widget.day] ?? const <Task>[]).toList()
      ..sort((x, y) {
        if (x.isOpen != y.isOpen) return x.isOpen ? -1 : 1;
        return x.due!.compareTo(y.due!);
      });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHead(
          tabs: const ['Agenda', 'Mes'],
          selected: month ? 1 : 0,
          onTab: (i) => s.setSetting('homeCalMode', i == 1 ? 'month' : 'agenda'),
          trailing: !month ? _TextBtn(label: 'Abrir calendario', icon: Ic.calendar, onTap: () => Nav.instance.go(Dest.calendar)) : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: kText,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: 8),
              _Mini(Ic.chevronLeft, () => shift(-1)),
              _Mini(Ic.chevronRight, () => shift(1)),
              const SizedBox(width: 4),
              _TextBtn(
                label: 'Hoy',
                onTap: () {
                  setState(() => _anchor = today);
                  widget.onDay(today);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        grid,
        if (month) ...[
        const SizedBox(height: 18),
        Row(
          children: [
            Text(
              fmtDay(widget.day, DateTime.now()),
              style: const TextStyle(
                color: kText,
                fontSize: Fs.md,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${dayTasks.where((t) => t.isOpen).length} pendientes',
              style: const TextStyle(color: _faint, fontSize: Fs.sm),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (dayTasks.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Text(
              'Nada para este día',
              style: TextStyle(color: _faint, fontSize: 13),
            ),
          )
        else
          for (final t in dayTasks.take(6)) _AgendaRow(t: t, today: today),
        ],
      ],
    );
  }
}

class _DayCell extends StatefulWidget {
  const _DayCell({
    required this.day,
    required this.inMonth,
    required this.today,
    required this.selected,
    required this.tasks,
    required this.accent,
    required this.onTap,
  });
  final DateTime day;
  final bool inMonth;
  final DateTime today;
  final DateTime selected;
  final List<Task> tasks;
  final Color accent;
  final ValueChanged<DateTime> onTap;
  @override
  State<_DayCell> createState() => _DayCellState();
}

class _DayCellState extends State<_DayCell> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final isToday = widget.day == widget.today;
    final sel = widget.day == widget.selected;
    final busy = widget.tasks.any((t) => t.isOpen);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onTap(widget.day),
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: AnimatedContainer(
            duration: Mo.fast,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isToday ? C.s5 : (sel || _h ? C.s4 : Colors.transparent),
              borderRadius: BorderRadius.circular(R.sm),
              border: Border.all(color: sel && !isToday ? C.lineStrong : Colors.transparent),
            ),
            child: Text(
              '${widget.day.day}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: isToday || busy ? FontWeight.w600 : FontWeight.w500,
                color: !widget.inMonth ? _faint.withValues(alpha: .45) : (isToday || busy ? kText : _faint),
                fontFeatures: const [ui.FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Side extends StatelessWidget {
  const _Side({required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final f = context.watch<FocusController>();
    final now = DateTime.now();
    final today = dateOnly(now);
    final todayOpen =
        s.tasks.values
            .where(
              (t) =>
                  t.isOpen &&
                  !t.isNote &&
                  t.due != null &&
                  !dateOnly(t.due!).isAfter(today),
            )
            .toList()
          ..sort((a, b) => a.due!.compareTo(b.due!));
    final overdue = todayOpen.where((t) => t.isLate(now)).length;
    final habits = s.habits.values
        .where((h) => !h.archived && h.scheduledOn(now))
        .toList();
    final habitsDone = habits.where((h) => h.doneOn(now)).length;
    final weekStart = today.subtract(Duration(days: today.weekday - 1));
    final doneWeek = s.tasks.values
        .where(
          (t) =>
              t.isDone &&
              t.completedAt != null &&
              !dateOnly(t.completedAt!).isBefore(weekStart),
        )
        .length;
    final focusToday = s.sessions.values
        .where((x) => dateOnly(x.start) == today)
        .fold<int>(0, (a, b) => a + b.minutes);
    final focusWeek = s.sessions.values
        .where((x) => !dateOnly(x.start).isBefore(weekStart))
        .fold<int>(0, (a, b) => a + b.minutes);
    final next =
        todayOpen
            .where(
              (t) =>
                  t.hasTime &&
                  t.due!.isAfter(now.subtract(const Duration(minutes: 5))),
            )
            .firstOrNull ??
        todayOpen.firstOrNull;

    String phrase() {
      if (todayOpen.isEmpty) {
        return 'No tienes nada pendiente para hoy. Buen momento para adelantar o descansar.';
      }
      if (overdue > 0) {
        return 'Tienes $overdue ${overdue == 1 ? 'tarea vencida' : 'tareas vencidas'}. Empieza por ahí y el resto irá solo.';
      }
      return 'Hoy tienes ${todayOpen.length} ${todayOpen.length == 1 ? 'tarea' : 'tareas'}. Ve una a una.';
    }

    Widget row(IconData icon, String label, String value, {Color? color}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            children: [
              Icon(icon, size: 15, color: color ?? _muted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color ?? C.text2,
                    fontSize: Fs.sm,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Text(
                value,
                style: TextStyle(
                  color: color ?? kText,
                  fontSize: Fs.sm,
                  fontWeight: FontWeight.w500,
                  fontFeatures: const [ui.FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        );

    String mins(int m) => m < 60
        ? '$m min'
        : '${m ~/ 60} h ${m % 60 == 0 ? '' : '${m % 60} min'}'.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Clock(),
        const SizedBox(height: 18),
        Text(
          phrase(),
          style: const TextStyle(color: _muted, fontSize: Fs.sm, height: 1.5),
        ),
        const SizedBox(height: 16),
        _SideBox(
          left: Text(
            mins(focusToday),
            style: const TextStyle(
              color: kText,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
          right: f.running ? 'Focus en marcha' : 'Focus hoy',
        ),
        const SizedBox(height: 8),
        _SideBox(
          onTap: next == null ? null : () => openTask(context, next),
          left: Row(
            children: [
              Expanded(
                child: Text(
                  next?.title ?? 'Nada pendiente',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: kText,
                    fontSize: Fs.md,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          right: next == null
              ? ''
              : (next.hasTime ? fmtTime(next.due!) : 'Siguiente'),
        ),
        const SizedBox(height: Sp.lg),
        row(Ic.squareCheckBig, 'Pendientes hoy', '${todayOpen.length}'),
        row(Ic.flame, 'Hábitos', '$habitsDone / ${habits.length}'),
        row(Ic.circleCheck, 'Hechas esta semana', '$doneWeek'),
        row(Ic.timer, 'Focus esta semana', mins(focusWeek)),
        if (overdue > 0)
          row(
            Ic.triangleAlert,
            'Vencidas',
            '$overdue',
            color: C.red,
          ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _OutlineBtn('Nueva tarea', icon: Ic.plus, () {
                Nav.instance.go(Dest.today);
                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => Nav.instance.quickAddFocus.requestFocus(),
                );
              }),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _OutlineBtn(
                f.running ? 'Pausar' : 'Focus',
                icon: f.running ? IcF.pause : IcF.play,
                primary: true,
                () {
                  if (f.running) {
                    f.pause();
                  } else {
                    if (next != null && f.taskId == null) f.setTask(next.id);
                    f.start();
                  }
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SideBox extends StatefulWidget {
  const _SideBox({required this.left, required this.right, this.onTap});
  final Widget left;
  final String right;
  final VoidCallback? onTap;
  @override
  State<_SideBox> createState() => _SideBoxState();
}

class _SideBoxState extends State<_SideBox> {
  bool _h = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
    onEnter: (_) => setState(() => _h = true),
    onExit: (_) => setState(() => _h = false),
    child: GestureDetector(
      onTap: widget.onTap,
      child: AnimatedContainer(
        duration: Mo.fast,
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: _h && widget.onTap != null ? Color.alphaBlend(C.hover, _box) : _box,
          borderRadius: BorderRadius.circular(R.sm),
          border: Border.all(color: _boxLine),
          boxShadow: kDepth,
        ),
        child: Row(
          children: [
            Expanded(child: widget.left),
            const SizedBox(width: 8),
            Text(
              widget.right,
              style: const TextStyle(color: _faint, fontSize: Fs.xs, fontWeight: FontWeight.w500, fontFeatures: [ui.FontFeature.tabularFigures()]),
            ),
          ],
        ),
      ),
    ),
  );
}

class _SectionHead extends StatelessWidget {
  const _SectionHead({
    required this.tabs,
    this.selected = 0,
    this.onTab,
    this.trailing,
  });
  final List<String> tabs;
  final int selected;
  final ValueChanged<int>? onTab;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    if (tabs.length == 1) {
      return SizedBox(
        height: 28,
        child: Row(children: [
          Tooltip(
            message: onTab == null ? '' : 'Doble clic para cambiar el nombre',
            child: GestureDetector(
              onDoubleTap: onTab == null ? null : () => onTab!(0),
              child: Text(tabs.first, style: const TextStyle(color: kText, fontSize: Fs.md, fontWeight: FontWeight.w600)),
            ),
          ),
          const Spacer(),
          ?trailing,
        ]),
      );
    }
    return Row(
      children: [
        for (var i = 0; i < tabs.length; i++)
          GestureDetector(
            onTap: onTab == null ? null : () => onTab!(i),
            child: MouseRegion(
              cursor: onTab == null
                  ? MouseCursor.defer
                  : SystemMouseCursors.click,
              child: AnimatedContainer(
                duration: Mo.fast,
                margin: const EdgeInsets.only(right: 4),
                height: 28,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: Sp.md),
                decoration: BoxDecoration(
                  color: i == selected ? C.s4 : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: i == selected ? C.line : Colors.transparent,
                  ),
                ),
                child: Text(
                  tabs[i],
                  style: TextStyle(
                    color: i == selected ? kText : _muted,
                    fontSize: Fs.sm,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        const Spacer(),
        if (trailing != null)
          Flexible(
            flex: 6,
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(fit: BoxFit.scaleDown, child: trailing!),
            ),
          ),
      ],
    );
  }
}

class _TextBtn extends StatefulWidget {
  const _TextBtn({this.icon, required this.label, required this.onTap});
  final IconData? icon;
  final String label;
  final VoidCallback onTap;
  @override
  State<_TextBtn> createState() => _TextBtnState();
}

class _TextBtnState extends State<_TextBtn> {
  bool _h = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    onEnter: (_) => setState(() => _h = true),
    onExit: (_) => setState(() => _h = false),
    child: GestureDetector(
      onTap: widget.onTap,
      child: AnimatedContainer(
        duration: Mo.fast,
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: _h ? _box : Colors.transparent,
          borderRadius: BorderRadius.circular(R.sm),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (widget.icon != null) ...[
              Icon(widget.icon, size: 14, color: _h ? kText : _muted),
              const SizedBox(width: 6),
            ],
            Text(
              widget.label,
              style: TextStyle(
                color: _h ? kText : _muted,
                fontSize: Fs.sm,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Mini extends StatelessWidget {
  const _Mini(this.icon, this.onTap);
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) =>
      IconBtn(icon, size: 26, iconSize: 13, onTap: onTap);
}

class _OutlineBtn extends StatefulWidget {
  const _OutlineBtn(this.label, this.onTap, {this.icon, this.primary = false});
  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool primary;
  @override
  State<_OutlineBtn> createState() => _OutlineBtnState();
}

class _OutlineBtnState extends State<_OutlineBtn> {
  bool _h = false;
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    final p = widget.primary;
    final fg = p ? C.onPrimary : kText;
    final bg = p ? (_h ? const Color(0xFFEDEDED) : C.primary) : (_h ? Color.alphaBlend(C.hover, _box) : _box);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        onTap: widget.onTap,
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        child: AnimatedOpacity(
          opacity: _down ? .85 : 1,
          duration: const Duration(milliseconds: 90),
          child: AnimatedContainer(
            duration: Mo.fast,
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: Sp.md),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(R.sm),
              border: p ? null : Border.all(color: _h ? C.lineStrong : C.line),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon, size: 14, color: p ? fg : (_h ? kText : _muted)),
                  const SizedBox(width: Sp.sm - 1),
                ],
                Flexible(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: fg, fontSize: Fs.sm, fontWeight: FontWeight.w600, height: 1.2),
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

Future<void> renameCards(BuildContext context) async {
  final s = AppState.instance;
  final ctrl = TextEditingController(text: s.setting('homeCardsTitle', 'Tarjetas'));
  final ok = await showSqDialog<bool>(
    context,
    width: 380,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Nombre de la sección', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: kText)),
        const SizedBox(height: 12),
        Field(controller: ctrl, autofocus: true, hint: 'Tarjetas', onSubmit: (_) => Navigator.pop(ctx, true)),
        const SizedBox(height: 16),
        Row(children: [
          const Spacer(),
          _TextBtn(label: 'Cancelar', onTap: () => Navigator.pop(ctx)),
          const SizedBox(width: 8),
          Btn('Guardar', primary: true, dense: true, onTap: () => Navigator.pop(ctx, true)),
        ]),
      ]),
    ),
  );
  if (ok == true) s.setSetting('homeCardsTitle', ctrl.text.trim().isEmpty ? 'Tarjetas' : ctrl.text.trim());
}

class _Slide extends StatelessWidget {
  const _Slide({required this.label, required this.value, required this.min, required this.max, required this.text, required this.onChanged});
  final String label;
  final double value;
  final double min;
  final double max;
  final String text;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 34,
        child: Row(children: [
          SizedBox(width: 70, child: Text(label, style: const TextStyle(color: _muted, fontSize: Fs.sm, fontWeight: FontWeight.w500))),
          Expanded(
            child: SliderTheme(
              data: SliderThemeData(
                trackHeight: 3,
                activeTrackColor: Colors.white70,
                inactiveTrackColor: Colors.white12,
                thumbColor: Colors.white,
                overlayShape: SliderComponentShape.noOverlay,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              ),
              child: Slider(value: value.clamp(min, max), min: min, max: max, onChanged: onChanged),
            ),
          ),
          SizedBox(width: 58, child: Text(text, textAlign: TextAlign.end, style: const TextStyle(color: _faint, fontSize: 12))),
        ]),
      );
}

class _Choice extends StatelessWidget {
  const _Choice(this.label, this.on, this.onTap);
  final String label;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: AnimatedContainer(
            duration: Mo.fast,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: on ? C.active : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: on ? C.lineStrong : _boxLine),
            ),
            child: Text(label, style: TextStyle(color: on ? kText : _muted, fontSize: Fs.sm, fontWeight: FontWeight.w500)),
          ),
        ),
      );
}
