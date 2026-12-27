import 'dart:math';

import 'package:flutter/foundation.dart' show LicenseRegistry;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solar_icons/solar_icons.dart';

import '../../app/icons.dart';
import '../../app/native/win_native.dart' show openExternal;
import '../../app/wallpaper.dart';
import '../../logic/neural/licences.dart';
import '../../logic/updates.dart';
import '../../mobile/m_kit.dart';
import '../common.dart';
import '../dots.dart' show pigment;
import '../focus/focus_scene.dart' show focusPaintings;
import '../kit.dart';
import '../stats/brush.dart';
import '../../app/lang.dart';
import 'wallpaper_section.dart' show ArtThumb;

class AboutHero extends StatefulWidget {
  const AboutHero({super.key});

  @override
  State<AboutHero> createState() => _AboutHeroState();
}

class _AboutHeroState extends State<AboutHero> {
  bool _busy = false;

  Future<void> _check() async {
    if (_busy) return;
    setState(() => _busy = true);
    final started = DateTime.now();
    UpdateInfo? info;
    var failed = false;
    try {
      info = await fetchLatest();
    } catch (_) {
      failed = updateFeed.isNotEmpty;
    }
    final wait = const Duration(milliseconds: 900) - DateTime.now().difference(started);
    if (wait > Duration.zero) await Future.delayed(wait);
    if (!mounted) return;
    setState(() => _busy = false);
    await showUpdateResult(context, info, failed: failed);
  }

  @override
  Widget build(BuildContext context) {
    const icon = 72.0;
    final head = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Tiqotiqo', style: TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -1, height: 1.15)),
      const SizedBox(height: Sp.sm),
      Wrap(spacing: 6, runSpacing: 6, children: [_Pill('$appVersion $appChannel'), const _Pill('GPL-3.0')]),
    ]);
    final update = _UpdateButton(busy: _busy, onTap: _check);
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 520;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: (wide ? 152 : 112) + icon / 2,
          child: Stack(children: [
            Positioned.fill(
              bottom: icon / 2,
              child: SqClip(r: R.md, child: RepaintBoundary(child: CustomPaint(painter: _SeaPainter(C.light)))),
            ),
            Positioned(
              left: Sp.md,
              bottom: 0,
              child: DecoratedBox(
                decoration: sqBox(color: C.s3, r: R.xl + 4),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: SqClip(r: R.xl, child: Image.asset('assets/brand/icon.png', width: icon, height: icon, filterQuality: FilterQuality.medium)),
                ),
              ),
            ),
          ]),
        ),
        const SizedBox(height: Sp.md),
        if (wide) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: head), const SizedBox(width: Sp.md), update]) else ...[head, const SizedBox(height: Sp.lg), update],
        const SizedBox(height: Sp.lg),
        Text(
          tr('Your day, in order: tasks, calendar, Focus, notes and studies in one place.', 'Tu día, en orden: tareas, calendario, Focus, notas y estudios en un solo sitio.'),
          style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w500, color: C.text2, height: 1.45),
        ),
        const SizedBox(height: Sp.xs),
        Text(
          tr('It grew out of the little app a student made to keep up with class. There\'s no company behind it, just people.', 'Nació de la pequeña app que un estudiante se hizo para llevar sus clases. Detrás no hay ninguna empresa, solo personas.'),
          style: TextStyle(fontSize: Fs.md, color: C.muted, height: 1.45),
        ),
      ]);
    });
  }
}

class _SeaPainter extends CustomPainter {
  const _SeaPainter(this.light);
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, line = h * .6, all = Offset.zero & size;
    final air = Color.lerp(pigment(C.slate), pigment(C.sand), .3)!, sea = Color.lerp(pigment(C.slate), pigment(C.teal), .3)!, sun = pigment(C.sand);
    paintStrokes(canvas, size, air, 2, 11);
    canvas.saveLayer(all, Paint());
    canvas.save();
    canvas.translate(0, line - h * .12);
    paintStrokes(canvas, Size(w, h * .52), sea, 2, 4);
    canvas.restore();
    canvas.drawRect(all, Paint()
      ..blendMode = BlendMode.dstIn
      ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [(line - h * .1) / h, (line + h * .16) / h], colors: const [Color(0x00000000), Color(0xFF000000)]).createShader(all));
    canvas.restore();
    final rnd = Random(7);
    final warm = HSLColor.fromColor(sun).withLightness(light ? .74 : .72).withSaturation(.72).toColor();
    void dab(Offset at, double long, double thick, Color c, double tilt) {
      final v = Offset.fromDirection(tilt, max(0, long - thick) / 2);
      canvas.drawLine(at - v, at + v, Paint()
        ..color = c
        ..strokeWidth = thick
        ..strokeCap = StrokeCap.round);
    }

    for (var i = 0; i < 26; i++) {
      final k = rnd.nextDouble(), y = line + h * (.02 + k * .36);
      final tone = Color.lerp(i.isEven ? air : sea, Colors.white, light ? .5 : .18)!;
      dab(Offset(w * rnd.nextDouble(), y), 14 + 34 * k, 1.6 + 2 * k, tone.withValues(alpha: .5), (rnd.nextDouble() - .5) * .12);
    }
    final at = Offset(w * .78, h * .36), r = h * .135;
    canvas.drawCircle(at, r * .93, Paint()..color = warm);
    for (var i = 0; i < 46; i++) {
      final far = r * sqrt(rnd.nextDouble()) * .9, turn = rnd.nextDouble() * 2 * pi;
      final tone = HSLColor.fromColor(warm).withHue((HSLColor.fromColor(warm).hue + (rnd.nextDouble() - .5) * 22) % 360).withLightness((light ? .74 : .72) + (rnd.nextDouble() - .4) * .16).toColor();
      dab(at + Offset.fromDirection(turn, far), r * .5, r * .16, tone.withValues(alpha: .85), turn + pi / 2 + (rnd.nextDouble() - .5) * .5);
    }
    for (var i = 0; i < 24; i++) {
      final k = i / 23, y = line + h * (.03 + k * .35), open = r * (.35 + k * 1.15);
      final long = r * (.55 + rnd.nextDouble() * .75) * (1 - k * .35), off = (rnd.nextDouble() - .5) * 2 * open * .7;
      dab(Offset(at.dx + off, y), long, 1.8 + 2.4 * k + rnd.nextDouble(), Color.lerp(warm, sea, .1 + k * .3)!.withValues(alpha: .9 - k * .35), (rnd.nextDouble() - .5) * .1);
    }
  }

  @override
  bool shouldRepaint(_SeaPainter o) => o.light != light;
}

class ArtFold extends StatefulWidget {
  const ArtFold({super.key});

  @override
  State<ArtFold> createState() => _ArtFoldState();
}

class _ArtFoldState extends State<ArtFold> {
  bool _open = false;

  Widget _part(String title, String sub, Widget child) => Padding(
        padding: const EdgeInsets.only(top: Sp.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text)),
          Text(sub, style: TextStyle(fontSize: Fs.sm, height: 1.4, color: C.faint)),
          const SizedBox(height: Sp.md),
          child,
        ]),
      );

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
          expanded: _open,
          child: MPress(
            onTap: () => setState(() => _open = !_open),
            radius: R.sm,
            child: Row(children: [
              Icon(Ic.palette, size: 18, color: C.faint),
              const SizedBox(width: Sp.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('Paintings used', 'Cuadros usados'), style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text)),
                  Text(tr('${paintings.length + focusPaintings.length} works in the public domain', '${paintings.length + focusPaintings.length} obras de dominio público'), style: TextStyle(fontSize: Fs.sm, color: C.faint)),
                ]),
              ),
              AnimatedRotation(turns: _open ? .25 : 0, duration: reduceMotion ? Duration.zero : Mo.base, curve: Mo.enter, child: Icon(Ic.chevronRight, size: 16, color: C.faint)),
            ]),
          ),
        ),
        AnimatedSize(
          duration: reduceMotion ? Duration.zero : Mo.panel,
          curve: Mo.enter,
          alignment: Alignment.topCenter,
          child: !_open
              ? const SizedBox(width: double.infinity)
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (MediaQuery.sizeOf(context).width >= 600)
                    _part(tr('Backgrounds', 'Fondos'), tr('Old landscapes shared by the Cleveland Museum of Art. Tap one to hang it as your background.', 'Paisajes antiguos compartidos por el Cleveland Museum of Art. Pulsa uno y queda de fondo.'), const ArtCredits()),
                  _part('Focus', tr('They move while you concentrate. Shared by their museums.', 'Se mueven mientras te concentras. Compartidos por sus museos.'), const FocusCredits()),
                ]),
        ),
      ]);
}

class ArtCredits extends StatelessWidget {
  const ArtCredits({super.key});

  Future<void> _hang(BuildContext context, Painting p) async {
    final w = Wallpaper.instance, was = w.kind;
    if (was == p.kind) return;
    await w.setKind(p.kind);
    if (context.mounted) toast(context, tr('${p.name} is your background', '${p.name} está de fondo'), onUndo: () => w.setKind(was));
  }

  @override
  Widget build(BuildContext context) {
    final kind = context.watch<Wallpaper>().kind;
    return LayoutBuilder(builder: (context, c) {
      final n = (c.maxWidth / 180).floor().clamp(2, 4), each = (c.maxWidth - Sp.md * (n - 1)) / n;
      return Wrap(spacing: Sp.md, runSpacing: Sp.lg, children: [
        for (final p in paintings)
          SizedBox(
            width: each,
            child: Semantics(
              button: true,
              selected: kind == p.kind,
              label: '${p.name}, ${p.author}',
              excludeSemantics: true,
              child: Pressable(
                onTap: () => _hang(context, p),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(height: each * .6, width: each, child: SqClip(r: R.sm, child: ArtThumb(p))),
                  const SizedBox(height: Sp.sm),
                  Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text2)),
                  Text(p.author, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: C.faint)),
                ]),
              ),
            ),
          ),
      ]);
    });
  }
}

class FocusCredits extends StatelessWidget {
  const FocusCredits({super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final n = (c.maxWidth / 300).floor().clamp(1, 2), each = (c.maxWidth - Sp.lg * (n - 1)) / n;
        return Wrap(spacing: Sp.lg, runSpacing: Sp.md, children: [
          for (final p in focusPaintings)
            SizedBox(
              width: each,
              child: MergeSemantics(
                child: Row(children: [
                  SizedBox(
                    width: 84,
                    height: 56,
                    child: SqClip(r: R.sm, child: Image.asset(p.asset, fit: BoxFit.cover, alignment: Alignment(p.focus.dx * 2 - 1, p.focus.dy * 2 - 1), cacheWidth: 240, filterQuality: FilterQuality.medium, gaplessPlayback: true, excludeFromSemantics: true)),
                  ),
                  const SizedBox(width: Sp.md),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text2)),
                      Text('${p.author}, ${p.year}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: C.muted)),
                      Text('CC0 · ${p.museum}', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: C.faint)),
                    ]),
                  ),
                ]),
              ),
            ),
        ]);
      });
}

class _Pill extends StatelessWidget {
  const _Pill(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: C.s6, borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: TextStyle(fontFamily: 'GeistMono', fontSize: Fs.xxs, color: C.text2)),
      );
}

class _UpdateButton extends StatelessWidget {
  const _UpdateButton({required this.busy, required this.onTap});
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Stack(alignment: Alignment.center, children: [
        Visibility.maintain(
          visible: !busy,
          child: Btn(tr('Check for updates', 'Buscar actualizaciones'), icon: Ic.refreshCw, pill: true, onTap: busy ? null : onTap),
        ),
        if (busy) ...[
          Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(color: C.s6, borderRadius: BorderRadius.circular(999)))),
          BlockLoader(label: tr('Checking for updates', 'Buscando actualizaciones')),
        ],
      ]);
}

Future<void> showUpdateResult(BuildContext context, UpdateInfo? info, {bool failed = false}) {
  final fresh = info != null && isNewer(info.version, appVersion);
  final (icon, color, title, body) = failed
      ? (SolarIconsOutline.cloudCross, C.amber, tr('Couldn\'t check', 'No he podido comprobarlo'), tr('Check your connection and try again in a while.', 'Revisa la conexión y vuelve a intentarlo en un rato.'))
      : fresh
          ? (Ic.sparkle, C.violet, tr('A new version is out', 'Hay una versión nueva'), tr('Tiqotiqo ${info.version} is available. You have $appVersion.', 'Tiqotiqo ${info.version} ya está disponible. Tú tienes la $appVersion.'))
          : (Ic.circleCheck, C.green, tr('You\'re up to date', 'Estás al día'), tr('You have the latest version ($appVersion $appChannel). We\'ll let you know here when there\'s a new one.', 'Tienes la última versión ($appVersion $appChannel). Te avisaremos aquí cuando salga otra.'));
  return showSqDialog<void>(
    context,
    width: 380,
    scroll: true,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.x2, Sp.xl, Sp.xl),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 520),
          curve: Mo.pop,
          builder: (_, v, child) => Transform.scale(scale: .6 + .4 * v, child: Opacity(opacity: v.clamp(0, 1), child: child)),
          child: Icon(icon, size: 52, color: color),
        ),
        const SizedBox(height: Sp.lg),
        Text(title, textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.3)),
        const SizedBox(height: Sp.sm),
        Text(body, textAlign: TextAlign.center, style: TextStyle(color: C.muted, fontSize: Fs.md, height: 1.45)),
        if (fresh && info.notes.trim().isNotEmpty) ...[
          const SizedBox(height: Sp.lg),
          Container(
            constraints: const BoxConstraints(maxHeight: 180),
            padding: const EdgeInsets.all(Sp.md),
            decoration: BoxDecoration(color: C.s3, borderRadius: BorderRadius.circular(14)),
            child: SingleChildScrollView(child: Text(info.notes.trim(), style: TextStyle(color: C.text2, fontSize: Fs.sm, height: 1.45))),
          ),
        ],
        const SizedBox(height: Sp.xl),
        if (fresh && info.url.isNotEmpty)
          Btn(tr('Download', 'Descargar'), icon: Ic.download, primary: true, pill: true, onTap: () {
            Navigator.pop(ctx);
            openExternal(info.url);
          })
        else
          Btn(tr('OK', 'Vale'), primary: true, pill: true, onTap: () => Navigator.pop(ctx)),
      ]),
    ),
  );
}

const thirdParty = [
  ('Flutter', 'BSD-3-Clause', 'https://github.com/flutter/flutter/blob/master/LICENSE'),
  ('markdraw', 'MIT', 'https://github.com/sjhorn/markdraw'),
  ('Excalidraw', 'MIT', 'https://github.com/excalidraw/excalidraw/blob/master/LICENSE'),
  ('Inter', 'SIL OFL 1.1', 'https://github.com/rsms/inter'),
  ('Geist', 'SIL OFL 1.1', 'https://github.com/vercel/geist-font/blob/main/OFL.txt'),
  ('Nunito', 'SIL OFL 1.1', 'https://github.com/googlefonts/nunito/blob/main/OFL.txt'),
  ('Solar Icons', 'CC BY 4.0', 'https://www.figma.com/community/file/1166831539721848736'),
];

Future<void> showThirdParty(BuildContext context) => showSqDialog<void>(
      context,
      width: 420,
      scroll: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(Sp.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Third-party licenses', 'Licencias de terceros'), style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.3)),
          const SizedBox(height: Sp.sm),
          Text(tr('Tiqotiqo is built on this free work. Thank you.', 'Tiqotiqo se apoya en este trabajo libre. Gracias.'), style: TextStyle(color: C.muted, fontSize: Fs.sm)),
          const SizedBox(height: Sp.md),
          for (final (name, lic, url) in thirdParty)
            MPress(
              onTap: () => openExternal(url),
              radius: 12,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                child: Row(children: [
                  Expanded(child: Text(name, style: TextStyle(fontSize: Fs.md, color: C.text))),
                  Text(lic, style: TextStyle(fontFamily: 'GeistMono', fontSize: Fs.xxs, color: C.faint)),
                  const SizedBox(width: 8),
                  Icon(Ic.chevronRight, size: 14, color: C.dim),
                ]),
              ),
            ),
          const _Packages(),
          const SizedBox(height: Sp.md),
          Btn(tr('Close', 'Cerrar'), pill: true, onTap: () => Navigator.pop(ctx)),
        ]),
      ),
    );

class _Packages extends StatefulWidget {
  const _Packages();

  @override
  State<_Packages> createState() => _PackagesState();
}

class _PackagesState extends State<_Packages> {
  Map<String, List<String>>? _all;
  bool _asked = false;
  String? _open;

  Future<void> _load() async {
    setState(() => _asked = true);
    final all = <String, List<String>>{};
    addVoiceLicences();
    await for (final l in LicenseRegistry.licenses) {
      final text = l.paragraphs.map((p) => p.text).join('\n\n');
      for (final p in l.packages) {
        (all[p] ??= []).add(text);
      }
    }
    if (mounted) setState(() => _all = {for (final k in all.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()))) k: all[k]!});
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    if (all == null) {
      return Padding(
        padding: const EdgeInsets.only(top: Sp.sm),
        child: Btn(_asked ? tr('Gathering them…', 'Reuniéndolas…') : tr('See every package', 'Ver todos los paquetes'), ghost: true, icon: Ic.license, onTap: _asked ? null : _load),
      );
    }
    return Container(
      height: 300,
      margin: const EdgeInsets.only(top: Sp.sm),
      decoration: BoxDecoration(color: C.s3, borderRadius: BorderRadius.circular(R.md)),
      clipBehavior: Clip.antiAlias,
      child: ListView(primary: false, padding: const EdgeInsets.symmetric(vertical: Sp.xs), children: [
        for (final e in all.entries) ...[
          Hover(
            r: 0,
            onTap: () => setState(() => _open = _open == e.key ? null : e.key),
            padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.sm),
            builder: (_) => Row(children: [
              Expanded(child: Text(e.key, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, color: C.text2))),
              Icon(_open == e.key ? Ic.chevronDown : Ic.chevronRight, size: 14, color: C.faint),
            ]),
          ),
          if (_open == e.key)
            Padding(
              padding: const EdgeInsets.fromLTRB(Sp.md, Sp.xs, Sp.md, Sp.md),
              child: SelectableText(e.value.join('\n\n—\n\n'), style: TextStyle(fontFamily: 'GeistMono', fontSize: Fs.xxs, color: C.muted, height: 1.5)),
            ),
        ],
      ]),
    );
  }
}
