import 'package:flutter/material.dart';
import 'package:solar_icons/solar_icons.dart';

import '../../app/icons.dart';
import '../../app/native/win_native.dart' show openExternal;
import '../../logic/updates.dart';
import '../../mobile/m_kit.dart';
import '../kit.dart';
import '../../app/lang.dart';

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
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        ClipRRect(borderRadius: BorderRadius.circular(18), child: Image.asset('assets/brand/icon.png', width: 64, height: 64, filterQuality: FilterQuality.medium)),
        const SizedBox(width: Sp.lg),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Tiqotiqo', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.4)),
            const SizedBox(height: 4),
            Wrap(spacing: 6, runSpacing: 6, children: [
              _Pill('$appVersion $appChannel'),
              const _Pill('GPL-3.0'),
            ]),
          ]),
        ),
      ]),
      const SizedBox(height: Sp.md),
      Text(tr('Tasks, calendar, habits, Focus, notes and studies in one place. No accounts, no ads and no tracking.', 'Tareas, calendario, hábitos, Focus, notas y estudios en un solo sitio. Sin cuentas, sin anuncios y sin rastreo.'),
          style: TextStyle(fontSize: Fs.sm, color: C.muted, height: 1.45)),
      const SizedBox(height: Sp.lg),
      _UpdateButton(busy: _busy, onTap: _check),
    ]);
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: C.s6, borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: const TextStyle(fontFamily: 'GeistMono', fontSize: Fs.xxs, color: C.text2)),
      );
}

class _UpdateButton extends StatelessWidget {
  const _UpdateButton({required this.busy, required this.onTap});
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MPress(
        onTap: busy ? null : onTap,
        radius: 999,
        haptic: true,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 46,
          decoration: BoxDecoration(color: busy ? C.s6 : C.primary, borderRadius: BorderRadius.circular(999)),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: Row(
              key: ValueKey(busy),
              mainAxisAlignment: MainAxisAlignment.center,
              children: busy
                  ? [
                      SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: C.text2)),
                      SizedBox(width: 10),
                      Text(tr('Checking…', 'Buscando…'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text2)),
                    ]
                  : [
                      Icon(Ic.refreshCw, size: 16, color: C.onPrimary),
                      SizedBox(width: 8),
                      Text(tr('Check for updates', 'Buscar actualizaciones'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.onPrimary)),
                    ],
            ),
          ),
        ),
      );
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
          curve: Curves.easeOutBack,
          builder: (_, v, child) => Transform.scale(scale: .6 + .4 * v, child: Opacity(opacity: v.clamp(0, 1), child: child)),
          child: Icon(icon, size: 52, color: color),
        ),
        const SizedBox(height: Sp.lg),
        Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.3)),
        const SizedBox(height: Sp.sm),
        Text(body, textAlign: TextAlign.center, style: const TextStyle(color: C.muted, fontSize: Fs.md, height: 1.45)),
        if (fresh && info.notes.trim().isNotEmpty) ...[
          const SizedBox(height: Sp.lg),
          Container(
            constraints: const BoxConstraints(maxHeight: 180),
            padding: const EdgeInsets.all(Sp.md),
            decoration: BoxDecoration(color: C.s3, borderRadius: BorderRadius.circular(14)),
            child: SingleChildScrollView(child: Text(info.notes.trim(), style: const TextStyle(color: C.text2, fontSize: Fs.sm, height: 1.45))),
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
                  Expanded(child: Text(name, style: const TextStyle(fontSize: Fs.md, color: C.text))),
                  Text(lic, style: const TextStyle(fontFamily: 'GeistMono', fontSize: Fs.xxs, color: C.faint)),
                  const SizedBox(width: 8),
                  const Icon(Ic.chevronRight, size: 14, color: C.dim),
                ]),
              ),
            ),
          const SizedBox(height: Sp.md),
          Btn(tr('Close', 'Cerrar'), pill: true, onTap: () => Navigator.pop(ctx)),
        ]),
      ),
    );
