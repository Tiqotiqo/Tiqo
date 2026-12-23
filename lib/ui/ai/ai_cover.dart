import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../../logic/assistant.dart';
import '../ascii/ascii_field.dart';
import '../common.dart' show b64Bytes;
import '../../app/lang.dart';

String aiCoverKind(AppState s) {
  final k = s.setting('aiCover', 'ascii');
  return k == 'photo' && Vault.instance.blob('aiCover') == null ? 'soft' : k;
}

class AiCover extends StatelessWidget {
  const AiCover({super.key, this.kind, this.fadeTop = false});

  final String? kind;
  final bool fadeTop;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    context.watch<Vault>();
    final k = kind ?? aiCoverKind(s);
    if (k == 'none') return const SizedBox.shrink();
    final img = k == 'photo' ? Vault.instance.blob('aiCover') : null;
    final Widget art = img != null
        ? Image.memory(b64Bytes(img), fit: BoxFit.cover, gaplessPlayback: true)
        : k == 'ascii'
        ? AsciiField(tint: Color.lerp(const Color(0xFFD9D6CF), Tq.of(context).accent, .15)!, cell: kind == null ? 12 : 6, stars: kind == null, ink: .8)
        : CustomPaint(painter: _SoftPainter(Tq.of(context).accent));
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [for (var i = 0; i <= 12; i++) Colors.white.withValues(alpha: _alpha(i / 12))],
        stops: [for (var i = 0; i <= 12; i++) i / 12],
      ).createShader(r),
      child: SizedBox.expand(child: img != null ? Opacity(opacity: .85, child: art) : art),
    );
  }

  double _alpha(double t) => fadeTop ? _smooth((t / .3).clamp(0, 1)) * _smooth(((1 - t) / .55).clamp(0, 1)) : _smooth(1 - t);

  static double _smooth(double x) => x * x * (3 - 2 * x);
}

class _SoftPainter extends CustomPainter {
  _SoftPainter(this.accent);
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -.35),
          radius: 1.1,
          colors: [Color.alphaBlend(accent.withValues(alpha: .10), C.light ? C.s3 : const Color(0xFF2A2825)), (C.light ? C.s3 : const Color(0xFF161616)).withValues(alpha: 0)],
        ).createShader(r),
    );
    final dot = Paint();
    const step = 9.0;
    final c = Offset(size.width / 2, size.height * .3);
    final rx = size.width * .46, ry = size.height * .75;
    for (var y = step / 2; y < size.height; y += step) {
      for (var x = step / 2; x < size.width; x += step) {
        final dx = (x - c.dx) / rx, dy = (y - c.dy) / ry;
        final d = sqrt(dx * dx + dy * dy);
        final v = (1 - d).clamp(0.0, 1.0);
        if (v <= 0) continue;
        final n = (sin(x * 12.9898 + y * 78.233) * 43758.5453) % 1;
        if (n.abs() > v * .9) continue;
        dot.color = C.veil(.035 + v * .07);
        canvas.drawCircle(Offset(x, y), .9 + v * .5, dot);
      }
    }
  }

  @override
  bool shouldRepaint(_SoftPainter o) => o.accent != accent;
}

class AiAccount {
  AiAccount({required this.name, required this.provider, this.key = '', this.model = '', this.base = ''});
  String name;
  String provider;
  String key;
  String model;
  String base;

  Map<String, dynamic> toJson() => {'name': name, 'provider': provider, 'key': key, 'model': model, 'base': base};
  factory AiAccount.fromJson(Map j) => AiAccount(
    name: j['name'] as String? ?? tr('Account', 'Cuenta'),
    provider: j['provider'] as String? ?? 'anthropic',
    key: j['key'] as String? ?? '',
    model: j['model'] as String? ?? '',
    base: j['base'] as String? ?? '',
  );
}

List<AiAccount> aiAccounts(AppState s) {
  try {
    return [for (final e in jsonDecode(s.setting<String>('aiAccounts', '[]')) as List) AiAccount.fromJson(e as Map)];
  } catch (_) {
    return [];
  }
}

void saveAiAccounts(AppState s, List<AiAccount> l) => s.setSetting('aiAccounts', jsonEncode([for (final a in l) a.toJson()]));

AiAccount currentAiAccount(AppState s, String name) {
  final p = providerById(s.setting('aiProvider', 'anthropic'));
  return AiAccount(name: name, provider: p.id, key: s.setting<String>('aiKey:${p.id}', ''), model: s.setting<String>('aiModel:${p.id}', p.model), base: s.setting<String>('aiBase:${p.id}', p.base));
}

void useAiAccount(AppState s, AiAccount a) {
  s.setSetting('aiProvider', a.provider);
  s.setSetting('aiKey:${a.provider}', a.key);
  if (a.model.isNotEmpty) s.setSetting('aiModel:${a.provider}', a.model);
  if (a.base.isNotEmpty) s.setSetting('aiBase:${a.provider}', a.base);
  s.setSetting('aiAccount', a.name);
}

String? activeAiAccount(AppState s) {
  final name = s.setting<String>('aiAccount', '');
  final cur = currentAiAccount(s, name);
  for (final a in aiAccounts(s)) {
    if (a.name == name && a.provider == cur.provider && a.key == cur.key) return a.name;
  }
  return null;
}
