import '../../mobile/m_kit.dart' show MenuDots;
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/nav.dart';
import '../../app/theme.dart';
import '../glyph.dart';
import '../../app/wallpaper.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../common.dart';
import '../focus/focus_view.dart';
import '../tasks/quick_add.dart';
import '../today/day_sentence.dart';
import '../ascii/ascii_field.dart';
import '../empty.dart';
import '../kit.dart';
import '../search/command_palette.dart';
import '../tasks/task_detail.dart';
import '../study/study_view.dart' show StudyNav;
import '../notes/notes_view.dart' show NoteNav;
import '../../app/sidebar.dart' show destIcons;
import '../../app/lang.dart';

part 'home_widgets.dart';
part 'home_dash.dart';

const _muted = C.muted;
const _faint = C.faint;
const _box = C.s3;
const _boxLine = C.line;

const _cardColors = C.palette;

Widget _dragOf<T extends Object>(
  BuildContext context, {
  required T data,
  required Widget feedback,
  required Widget child,
  Widget? childWhenDragging,
  VoidCallback? onDragStarted,
  DraggableCanceledCallback? onDraggableCanceled,
}) =>
    touchUI(context)
        ? LongPressDraggable<T>(
            data: data,
            feedback: feedback,
            childWhenDragging: childWhenDragging,
            onDragStarted: onDragStarted,
            onDraggableCanceled: onDraggableCanceled,
            hapticFeedbackOnStart: true,
            child: child,
          )
        : Draggable<T>(
            data: data,
            feedback: feedback,
            childWhenDragging: childWhenDragging,
            onDragStarted: onDragStarted,
            onDraggableCanceled: onDraggableCanceled,
            child: child,
          );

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
    if (context.mounted) toast(context, tr('Couldn\'t open that image', 'No se pudo abrir esa imagen'));
    return null;
  }
}

String bannerMode(AppState s) => s.setting<String>('bannerMode', s.setting('bannerAscii', true) ? 'both' : 'image');

double bannerHeight(AppState s) => s.setting<double>('bannerHeight', 136.0).clamp(72.0, 280.0);

Future<void> editBanner(BuildContext context) => showSqDialog<void>(
      context,
      width: 440,
      builder: (ctx) => Consumer2<AppState, Vault>(builder: (ctx, s, v, _) {
        final mode = bannerMode(s);
        final has = v.blob('banner') != null;
        return Padding(
          padding: const EdgeInsets.all(Sp.xl),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Cover', 'Portada'), style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text)),
            const SizedBox(height: Sp.lg),
            ClipRRect(borderRadius: BorderRadius.circular(R.md), child: const SizedBox(height: 96, child: _Banner(height: 96))),
            const SizedBox(height: Sp.lg),
            SegTabs<String>(
              items: [('image', tr('Image', 'Imagen'), Ic.imagePlus), ('ascii', 'ASCII', Ic.hash), ('both', tr('Both', 'Las dos'), Ic.layers)],
              value: mode,
              onChanged: (m) => s.setSetting('bannerMode', m),
            ),
            const SizedBox(height: Sp.sm),
            Text(
              switch (mode) {
                'image' => tr('The image as is.', 'La imagen tal cual.'),
                'ascii' => tr('Just characters that breathe and move with the mouse.', 'Solo caracteres que respiran y se mueven con el ratón.'),
                _ => tr('Your image drawn with living characters.', 'Tu imagen dibujada con caracteres vivos.'),
              },
              style: const TextStyle(fontSize: Fs.xs, color: C.faint),
            ),
            const SizedBox(height: Sp.lg),
            Row(children: [
              Expanded(
                child: Btn(has ? tr('Change image', 'Cambiar imagen') : tr('Choose image', 'Elegir imagen'), icon: Ic.imagePlus, onTap: () async {
                  final b = await _pickImage(ctx, 2000);
                  if (b != null) Vault.instance.setBlob('banner', base64Encode(b));
                }),
              ),
              if (has) ...[
                const SizedBox(width: Sp.sm),
                Btn('Original', icon: Ic.rotateCcw, onTap: () => Vault.instance.setBlob('banner', null)),
              ],
            ]),
            const SizedBox(height: Sp.lg),
            _Slide(
              label: tr('Height', 'Alto'),
              value: bannerHeight(s),
              min: 72,
              max: 280,
              text: '${bannerHeight(s).round()} px',
              onChanged: (x) => s.setSetting('bannerHeight', x.roundToDouble()),
            ),
            const SizedBox(height: Sp.sm),
            Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
              _Choice(tr('Greeting and date', 'Saludo y fecha'), s.setting('heroGreeting', true), () => s.setSetting('heroGreeting', !s.setting('heroGreeting', true))),
              _Choice(tr('Time', 'Hora'), s.setting('heroClock', true), () => s.setSetting('heroClock', !s.setting('heroClock', true))),
            ]),
            const SizedBox(height: Sp.xl),
            Align(alignment: Alignment.centerRight, child: Btn(tr('Done', 'Listo'), primary: true, onTap: () => Navigator.pop(ctx))),
          ]),
        );
      }),
    );

class HomeView extends StatefulWidget {
  const HomeView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  static double debugScroll = 0;

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> {
  DateTime _day = dateOnly(DateTime.now());
  late final _scroll = ScrollController(initialScrollOffset: HomeView.debugScroll);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final quickAdd = context.select<AppState, bool>((s) => s.setting('homeQuickAdd', true));
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth > 720;
        return SingleChildScrollView(
          controller: _scroll,
          padding: EdgeInsets.fromLTRB(wide ? 32 : 14, 22, wide ? 32 : 14, 48),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Header(onMenu: widget.onMenu),
                  const SizedBox(height: 16),
                  const _Hero(),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(Sp.xs, Sp.lg, Sp.xs, Sp.xs),
                    child: TodaySentence(greet: false),
                  ),
                  const SizedBox(height: 14),
                  if (quickAdd) ...[
                    QuickAdd(sel: const Sel.smart(SmartList.inbox), hint: tr('Jot something down: "Call Ana tomorrow 5pm #work"', 'Apunta algo: «Llamar a Ana mañana 17:00 #trabajo»')),
                    const SizedBox(height: 18),
                  ],
                  _Bento(day: _day, onDay: (d) => setState(() => _day = d)),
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
        if (onMenu != null) MenuDots(onTap: onMenu),
        Text(
          tr('Home', 'Inicio'),
          style: TextStyle(
            color: _muted,
            fontSize: Fs.md,
            fontWeight: FontWeight.w400,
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
              fontWeight: FontWeight.w400,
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
                            fontWeight: FontWeight.w400,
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
    return KMenu<String>(
      tip: tr('Home options', 'Opciones del inicio'),
      onSelected: (k) async {
        if (k == 'cover') {
          editBanner(context);
        } else if (k == 'dark') {
          Wallpaper.instance.toggleDark();
        } else if (k == 'newCard') {
          _editCard(context, null);
        } else if (k == 'rename') {
          renameCards(context);
        } else if (k == 'coverReset') {
          Vault.instance.setBlob('banner', null);
        } else if (k == 'heroGreeting' || k == 'heroClock') {
          s.setSetting(k, !s.setting(k, true));
        } else if (k == 'bannerAscii') {
          s.setSetting('bannerAscii', !s.setting('bannerAscii', true));
        } else if (homeTiles.containsKey(k)) {
          setHomeHidden(s, k, !homeHidden(s).contains(k));
        }
      },
      items: () => [
        for (final e in homeTiles.entries)
          if (e.key != 'cards' || Vault.instance.homeCards.isNotEmpty) MenuOpt(e.key, e.value.$1, icon: e.value.$2, selected: !homeHidden(s).contains(e.key)),
        if (!Wallpaper.darkOnly) MenuOpt('dark', tr('Dark background', 'Fondo oscuro'), icon: Ic.moon, selected: Wallpaper.instance.kind == 'solid', divider: true),
        MenuOpt('newCard', tr('New card', 'Nueva tarjeta'), icon: Ic.plus, divider: Wallpaper.darkOnly),
        if (Vault.instance.homeCards.isNotEmpty) MenuOpt('rename', tr('Rename cards', 'Renombrar tarjetas'), icon: Ic.pencil),
        MenuOpt('cover', tr('Cover…', 'Portada…'), icon: Ic.imagePlus, divider: true),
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
  const _Banner({this.height});
  final double? height;
  @override
  State<_Banner> createState() => _BannerState();
}

class _BannerState extends State<_Banner> {
  String? _src;
  Uint8List? _bytes;
  ui.Image? _decoded;

  @override
  Widget build(BuildContext context) {
    final src = context.watch<Vault>().blob('banner');
    final mode = context.select<AppState, String>(bannerMode);
    final ascii = mode != 'image';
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
    return LayoutBuilder(
      builder: (context, c) {
        final h = widget.height ?? (c.maxWidth * .26).clamp(150.0, 250.0);
        return GestureDetector(
          onSecondaryTap: widget.height == 96 ? null : () => editBanner(context),
          child: SizedBox(
            height: h,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(R.lg),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: C.s2),
                  if (mode == 'ascii')
                    AsciiField(tint: const Color(0xFFD9D6CF), cell: 11, ink: .7, stars: true)
                  else if (ascii && _bytes != null && _decoded != null)
                    AsciiField(image: _decoded, cell: 11, backdrop: .62, ink: .55, stars: false)
                  else if (_bytes != null)
                    Image.memory(
                      _bytes!,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                    )
                  else
                    CustomPaint(painter: _CardBanner(Tq.of(context).accent)),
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
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CardBanner extends CustomPainter {
  _CardBanner(this.accent);
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(r, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [C.s5, C.s2]).createShader(r));
    canvas.drawRect(
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(.75, -.9),
          radius: 1.1,
          colors: [accent.withValues(alpha: .20), accent.withValues(alpha: 0)],
        ).createShader(r),
    );
    const g = 18.0;
    final dot = Paint();
    for (var y = g / 2; y < size.height; y += g) {
      for (var x = g / 2; x < size.width; x += g) {
        final fx = x / size.width, fy = y / size.height;
        final a = (.05 + .07 * (1 - fy) * fx).clamp(0.0, .14);
        canvas.drawCircle(Offset(x, y), 1, dot..color = Colors.white.withValues(alpha: a));
      }
    }
  }

  @override
  bool shouldRepaint(_CardBanner o) => o.accent != accent;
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
        builder: (_, __, ___) => _dragOf<int>(
          context,
          data: i,
          feedback: Material(
            color: Colors.transparent,
            child: SizedBox(width: w, child: _Card(card: cards[i], index: i, dragging: true)),
          ),
          childWhenDragging: Opacity(opacity: .2, child: _Card(card: cards[i], index: i)),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Mo.enter,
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
    if (cards.isEmpty) return _EmptyCards(onTap: () => _editCard(context, null));
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth > 640 ? 3 : (c.maxWidth > 380 ? 2 : 1);
      const gap = 12.0;
      final w = (c.maxWidth - gap * (cols - 1)) / cols;
      return Masonry(cols: cols, gap: gap, children: [for (var i = 0; i < cards.length; i++) _item(cards, i, w)]);
    });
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
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Ic.plus, size: 18, color: _muted),
                SizedBox(height: 8),
                Text(tr('Create your first card', 'Crea tu primera tarjeta'), style: TextStyle(color: kText, fontWeight: FontWeight.w400, fontSize: Fs.md)),
                SizedBox(height: 2),
                Text(tr('Quick notes, shortcuts to a subject, note or list…', 'Notas rápidas, accesos a una asignatura, nota o lista…'), style: TextStyle(color: _faint, fontSize: Fs.sm)),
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
    final touch = touchUI(context);
    return MouseRegion(
      cursor: info != null ? SystemMouseCursors.click : SystemMouseCursors.grab,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        onTap: () => info != null ? openLink(context, link!) : _editCard(context, widget.index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Mo.enter,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: _h || widget.dragging ? C.hover : _box,
            borderRadius: BorderRadius.circular(R.md),
            border: Border.all(color: _h || widget.dragging ? C.lineStrong : _boxLine),
            boxShadow: widget.dragging ? Sh.lifted : kDepth,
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
                      b64Bytes(img),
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
                    child: Text(title.isEmpty ? tr('Untitled', 'Sin título') : title,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: kText, fontSize: Fs.md, fontWeight: FontWeight.w400)),
                  ),
                  AnimatedOpacity(
                    opacity: _h || touch ? 1 : 0,
                    duration: const Duration(milliseconds: 120),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _editCard(context, widget.index),
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: SizedBox(
                          width: touch ? 40 : 19,
                          height: touch ? 40 : 19,
                          child: const Center(child: Icon(Ic.pencil, size: 13, color: _muted)),
                        ),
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
                          style: TextStyle(color: _h ? kText : _muted, fontSize: Fs.xs, fontWeight: FontWeight.w400)),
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
    (tr('Sections', 'Apartados'), Ic.squaresFour, [for (final e in destIcons.entries) if (e.key != Dest.home) ('dest', e.key.name, e.value.$1)]),
    (tr('Notes', 'Notas'), Ic.stickyNote, [for (final n in v.notes.values) ('note', n.id, Ic.stickyNote)]),
    (tr('Subjects', 'Asignaturas'), Ic.student, [for (final x in v.subjects.values) ('subject', x.id, Ic.student)]),
    (tr('Lists', 'Listas'), Ic.list, [for (final l in s.activeLists) ('list', l.id, Ic.list)]),
    (tr('Tasks', 'Tareas'), Ic.squareCheckBig, [for (final t in s.tasks.values) if (t.isOpen && !t.isNote) ('task', t.id, Ic.squareCheckBig)]),
  ];
  final r = await showSqDialog<Map<String, dynamic>>(
    context,
    width: 440,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(18),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('Link to…', 'Enlazar con…'), style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: kText)),
        const SizedBox(height: 12),
        Field(hint: tr('Search', 'Buscar'), icon: Ic.search, autofocus: true, onChanged: (t) => q.value = t.toLowerCase()),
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
                  child: Text(name, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w400, color: _faint)),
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
  q.dispose();
  return r;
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
            height: touchUI(context) ? 44 : 36,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(color: _h ? _box : Colors.transparent, borderRadius: BorderRadius.circular(8)),
            child: Row(children: [
              Icon(widget.icon, size: 14, color: _h ? kText : _muted),
              const SizedBox(width: 10),
              Expanded(child: Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: _h ? kText : kText.withValues(alpha: .85), fontSize: Fs.md, fontWeight: FontWeight.w400))),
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
              Text(index == null ? tr('New card', 'Nueva tarjeta') : tr('Edit card', 'Editar tarjeta'), style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: kText)),
              const SizedBox(height: 14),
              if (card['img'] != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(R.sm),
                  child: SizedBox(
                    height: (card['imgH'] as num? ?? 108).toDouble(),
                    width: double.infinity,
                    child: Image.memory(
                      b64Bytes(card['img']),
                      fit: card['imgFit'] == 'contain' ? BoxFit.contain : BoxFit.cover,
                      alignment: Alignment(0, (card['imgY'] as num? ?? 0).toDouble()),
                      gaplessPlayback: true,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                _Slide(
                  label: tr('Height', 'Altura'),
                  value: (card['imgH'] as num? ?? 108).toDouble(),
                  min: 60,
                  max: 300,
                  text: '${(card['imgH'] as num? ?? 108).round()} px',
                  onChanged: (x) => set(() => card['imgH'] = x.roundToDouble()),
                ),
                if (card['imgFit'] != 'contain')
                  _Slide(
                    label: tr('Position', 'Posición'),
                    value: (card['imgY'] as num? ?? 0).toDouble(),
                    min: -1,
                    max: 1,
                    text: (card['imgY'] as num? ?? 0) < -.33 ? tr('Top', 'Arriba') : ((card['imgY'] as num? ?? 0) > .33 ? tr('Bottom', 'Abajo') : tr('Center', 'Centro')),
                    onChanged: (x) => set(() => card['imgY'] = x),
                  ),
                Row(children: [
                  SizedBox(width: 70, child: Text(tr('Fit', 'Ajuste'), style: TextStyle(color: _muted, fontSize: Fs.sm, fontWeight: FontWeight.w400))),
                  _Choice(tr('Fill', 'Rellenar'), card['imgFit'] != 'contain', () => set(() => card['imgFit'] = 'cover')),
                  const SizedBox(width: 6),
                  _Choice(tr('Full', 'Completa'), card['imgFit'] == 'contain', () => set(() => card['imgFit'] = 'contain')),
                ]),
                const SizedBox(height: 12),
              ],
              Field(controller: title, hint: tr('Title', 'Título'), autofocus: index == null),
              const SizedBox(height: 8),
              Field(controller: body, hint: tr('Text (optional)', 'Texto (opcional)'), maxLines: 5),
              const SizedBox(height: 12),
              Container(
                height: 40,
                padding: const EdgeInsets.only(left: 12, right: 4),
                decoration: BoxDecoration(color: Colors.black.withValues(alpha: .25), borderRadius: BorderRadius.circular(R.sm), border: Border.all(color: _boxLine)),
                child: Row(children: [
                  Icon(info?.$1 ?? Ic.link, size: 14, color: info == null ? _faint : kText),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(info == null ? tr('No link', 'Sin enlace') : info.$2,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: info == null ? _faint : kText, fontSize: Fs.md, fontWeight: FontWeight.w400)),
                  ),
                  if (info != null) _TextBtn(label: tr('Remove', 'Quitar'), onTap: () => set(() => card.remove('link'))),
                  _TextBtn(
                    label: info == null ? tr('Link', 'Enlazar') : tr('Change', 'Cambiar'),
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
                  label: card['img'] == null ? tr('Image', 'Imagen') : tr('Remove image', 'Quitar imagen'),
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
                if (index != null) _TextBtn(icon: Ic.trash2, label: tr('Delete', 'Borrar'), onTap: () => Navigator.pop(ctx, 'delete')),
                const Spacer(),
                _TextBtn(label: tr('Cancel', 'Cancelar'), onTap: () => Navigator.pop(ctx)),
                const SizedBox(width: 8),
                Btn(tr('Save', 'Guardar'), primary: true, dense: true, onTap: () => Navigator.pop(ctx, 'save')),
              ]),
            ]),
          ),
        );
      },
    ),
  );
  final t = title.text.trim(), b = body.text.trim();
  title.dispose();
  body.dispose();
  final ok = index != null && index < cards.length;
  if (res == 'delete' && ok) {
    cards.removeAt(index);
    v.saveHomeCards(cards);
  } else if (res == 'save') {
    card['title'] = t;
    card['body'] = b;
    if (ok) {
      cards[index] = card;
    } else {
      cards.add(card);
    }
    v.saveHomeCards(cards);
  }
}

class _Calendar extends StatefulWidget {
  const _Calendar({required this.day, required this.onDay, this.monthOnly = false});
  final DateTime day;
  final bool monthOnly;
  final ValueChanged<DateTime> onDay;
  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> {
  late DateTime _anchor = widget.day;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final month = widget.monthOnly || s.setting('homeCalMode', 'agenda') == 'month';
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
      final start = DateTime(first.year, first.month, first.day - (first.weekday - 1));
      title = toBeginningOfSentenceCase(
        DateFormat('MMMM y', Lang.code).format(first),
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
                        fontWeight: FontWeight.w400,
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
                      day: DateTime(start.year, start.month, start.day + r * 7 + c),
                      inMonth:
                          DateTime(start.year, start.month, start.day + r * 7 + c).month ==
                          first.month,
                      today: today,
                      selected: widget.day,
                      tasks:
                          byDay[DateTime(start.year, start.month, start.day + r * 7 + c)] ??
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
      final start = addDays(_anchor, -(_anchor.weekday - 1));
      final end = addDays(start, 6);
      title = start.month == end.month
          ? '${start.day} – ${end.day} ${DateFormat('MMMM', Lang.code).format(end)}'
          : '${start.day} ${DateFormat('MMM', Lang.code).format(start)} – ${end.day} ${DateFormat('MMM', Lang.code).format(end)}';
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
          : addDays(_anchor, 7 * dir),
    );

    final dayTasks = (byDay[widget.day] ?? const <Task>[]).toList()
      ..sort((x, y) {
        if (x.shownOpen != y.shownOpen) return x.shownOpen ? -1 : 1;
        return x.due!.compareTo(y.due!);
      });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.monthOnly)
          SizedBox(
            height: touchUI(context) ? 40 : 28,
            child: Row(children: [
              Text(title, style: const TextStyle(color: kText, fontSize: Fs.sm, fontWeight: FontWeight.w600)),
              const Spacer(),
              _Mini(Ic.chevronLeft, () => shift(-1)),
              _Mini(Ic.chevronRight, () => shift(1)),
              const SizedBox(width: 4),
              _TextBtn(
                label: tr('Today', 'Hoy'),
                onTap: () {
                  setState(() => _anchor = today);
                  widget.onDay(today);
                },
              ),
            ]),
          )
        else
        _SectionHead(
          tabs: ['Agenda', tr('Month', 'Mes')],
          selected: month ? 1 : 0,
          onTab: (i) => s.setSetting('homeCalMode', i == 1 ? 'month' : 'agenda'),
          trailing: !month ? _TextBtn(label: tr('Open calendar', 'Abrir calendario'), icon: Ic.calendar, onTap: () => Nav.instance.go(Dest.calendar)) : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: kText,
                  fontSize: Fs.sm,
                  fontWeight: FontWeight.w400,
                ),
              ),
              const SizedBox(width: 8),
              _Mini(Ic.chevronLeft, () => shift(-1)),
              _Mini(Ic.chevronRight, () => shift(1)),
              const SizedBox(width: 4),
              _TextBtn(
                label: tr('Today', 'Hoy'),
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
                fontWeight: FontWeight.w400,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              tr('${dayTasks.where((t) => t.isOpen).length} pending', '${dayTasks.where((t) => t.isOpen).length} pendientes'),
              style: const TextStyle(color: _faint, fontSize: Fs.sm),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (dayTasks.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Text(
              tr('Nothing for this day', 'Nada para este día'),
              style: TextStyle(color: _faint, fontSize: Fs.sm),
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
                fontSize: Fs.sm,
                fontWeight: isToday || busy ? FontWeight.w600 : FontWeight.w400,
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
            message: onTab == null ? '' : tr('Double-click to rename', 'Doble clic para cambiar el nombre'),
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
                    fontWeight: FontWeight.w400,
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
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: AnimatedContainer(
        duration: Mo.fast,
        height: touchUI(context) ? 40 : 28,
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
                fontWeight: FontWeight.w400,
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
      IconBtn(icon, size: touchUI(context) ? 40 : 26, iconSize: 13, onTap: onTap);
}

Future<void> renameCards(BuildContext context) async {
  final s = AppState.instance;
  final ctrl = TextEditingController(text: s.setting('homeCardsTitle', tr('Cards', 'Tarjetas')));
  final ok = await showSqDialog<bool>(
    context,
    width: 380,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('Section name', 'Nombre de la sección'), style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: kText)),
        const SizedBox(height: 12),
        Field(controller: ctrl, autofocus: true, hint: tr('Cards', 'Tarjetas'), onSubmit: (_) => Navigator.pop(ctx, true)),
        const SizedBox(height: 16),
        Row(children: [
          const Spacer(),
          _TextBtn(label: tr('Cancel', 'Cancelar'), onTap: () => Navigator.pop(ctx)),
          const SizedBox(width: 8),
          Btn(tr('Save', 'Guardar'), primary: true, dense: true, onTap: () => Navigator.pop(ctx, true)),
        ]),
      ]),
    ),
  );
  if (ok == true) s.setSetting('homeCardsTitle', ctrl.text.trim().isEmpty ? tr('Cards', 'Tarjetas') : ctrl.text.trim());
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
          SizedBox(width: 70, child: Text(label, style: const TextStyle(color: _muted, fontSize: Fs.sm, fontWeight: FontWeight.w400))),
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
          SizedBox(width: 58, child: Text(text, textAlign: TextAlign.end, style: const TextStyle(color: _faint, fontSize: Fs.xs))),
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
            constraints: BoxConstraints(minHeight: touchUI(context) ? 40 : 0),
            alignment: touchUI(context) ? Alignment.center : null,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: on ? C.active : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: on ? C.lineStrong : _boxLine),
            ),
            child: Text(label, style: TextStyle(color: on ? kText : _muted, fontSize: Fs.sm, fontWeight: FontWeight.w400)),
          ),
        ),
      );
}
