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

class _Banner extends StatefulWidget {
  const _Banner();
  @override
  State<_Banner> createState() => _BannerState();
}

class _BannerState extends State<_Banner> {
  bool _h = false;
  String? _src;
  Uint8List? _bytes;

  @override
  Widget build(BuildContext context) {
    final src = context.watch<Vault>().blob('banner');
    if (src != _src) {
      _src = src;
      _bytes = src == null ? null : base64Decode(src);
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
                  if (_bytes != null)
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
