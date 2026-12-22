import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../../logic/study_modes.dart';
import '../common.dart';
import '../kit.dart';
import '../mascot.dart';
import '../tiqo/tiqo_mind.dart' show inDays, lateTasks, nextExam, openOn, tiqoStarters;
import '../../data/models.dart' show calDays, dateOnly;
import 'chat_composer.dart' show modeIcon;

/// Preguntas que salen de lo que tienes, no de una lista fija.
List<String> tiqoIdeas(DateTime now) {
  final late = lateTasks(now).length;
  return [
    tr('What do I have today?', '¿Qué tengo hoy?'),
    if (late > 0) late == 1 ? tr('Find a day for my overdue task', 'Busca un día para mi tarea vencida') : tr('Spread my $late overdue tasks over this week', 'Reparte mis $late tareas vencidas por esta semana') else tr('Plan my week', 'Organízame la semana'),
  ];
}

/// Antes de la primera pregunta: tu día en una línea y por dónde empezar.
class ChatStart extends StatelessWidget {
  const ChatStart({super.key, required this.ai, required this.plan, required this.compact, required this.onAsk, required this.onMode, required this.onConnect, this.composer});
  final bool ai, plan, compact;
  final ValueChanged<String> onAsk;
  final void Function(StudyMode, StudyAim) onMode;
  final ValueChanged<String> onConnect;
  final Widget? composer;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now(), s = AppState.instance;
    final open = openOn(dateOnly(now)).length, exam = nextExam(now);
    final day = [
      open == 0 ? tr('Nothing due today', 'Hoy no tienes nada pendiente') : tr('$open ${open == 1 ? 'task' : 'tasks'} today', '$open ${open == 1 ? 'tarea' : 'tareas'} hoy'),
      if (exam != null) tr('${exam.$1.name} exam ${inDays(calDays(now, exam.$2.date))}', 'examen de ${exam.$1.name} ${inDays(calDays(now, exam.$2.date))}'),
    ].join(' · ');
    final modes = [for (final m in StudyMode.main) if (bestAim(m, Vault.instance, now) case final StudyAim a) (m, a)];
    const label = TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint);
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 560;
      final study = [for (final (i, (m, a)) in modes.indexed) Entrance(delay: Duration(milliseconds: 40 * i), offset: 6, child: _Mode(m, a, onTap: () => onMode(m, a)))];
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (s.setting('mascotChat', false) && s.setting('mascot', true)) const Align(alignment: Alignment.centerLeft, child: Padding(padding: EdgeInsets.only(bottom: Sp.sm), child: Mascot(mood: TiqoMood.wave, size: 64))),
        Text(greeting(now), style: TextStyle(fontSize: compact ? Fs.x2 : Fs.x3, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -1, height: 1.15)),
        const SizedBox(height: Sp.xs + 2),
        Text(day, style: const TextStyle(fontSize: Fs.base, height: 1.4, color: C.muted, fontWeight: FontWeight.w500)),
        const SizedBox(height: Sp.xl),
        if (composer != null) ...[composer!, const SizedBox(height: Sp.xl)],
        if (ai) ...[
          if (study.isNotEmpty) ...[
            Text(tr('Study', 'Estudiar'), style: label),
            const SizedBox(height: Sp.xs),
            if (wide)
              for (var i = 0; i < study.length; i += 2) Row(children: [Expanded(child: study[i]), const SizedBox(width: Sp.lg), Expanded(child: i + 1 < study.length ? study[i + 1] : const SizedBox())])
            else
              ...study,
            const SizedBox(height: Sp.lg),
          ],
          Text(tr('Get organized', 'Organizarte'), style: label),
          const SizedBox(height: Sp.xs),
          for (final t in tiqoIdeas(now)) _Ask(t, onTap: () => onAsk(t)),
        ] else ...[
          Text(tr('Without an AI, Tiqo already knows', 'Sin IA, Tiqo ya sabe'), style: label),
          const SizedBox(height: Sp.xs),
          for (final t in tiqoStarters(now).take(3)) _Ask(t, onTap: () => onAsk(t)),
          const SizedBox(height: Sp.lg),
          Text(tr('Connect one to study with him', 'Conecta una para estudiar con él'), style: label),
          const SizedBox(height: Sp.xs),
          if (plan) _Way(Ic.sparkle, tr('With your ChatGPT plan', 'Con tu plan de ChatGPT'), tr('You sign in, no keys', 'Entras y ya, sin claves'), onTap: () => onConnect('chatgpt')),
          _Way(Ic.lock, tr('With an API key', 'Con una clave de API'), tr('Claude, GPT, Gemini… you pay what you use', 'Claude, GPT, Gemini… pagas lo que uses'), onTap: () => onConnect('anthropic')),
          _Way(Ic.shieldCheck, tr('On this computer', 'En tu ordenador'), tr('Free and offline, with Ollama', 'Gratis y sin conexión, con Ollama'), onTap: () => onConnect('ollama')),
        ],
      ]);
    });
  }
}

/// El fondo al pasar sobresale; el dibujo y el texto se quedan en línea con lo de arriba.
class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.title, this.sub = '', this.tint, required this.onTap, this.go = Icons.arrow_upward_rounded});
  final IconData icon, go;
  final String title, sub;
  final Color? tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Bleed(
        child: Hover(
          onTap: onTap,
          r: R.md,
          padding: EdgeInsets.symmetric(horizontal: Sp.sm, vertical: touchUI(context) ? Sp.md : Sp.sm + 1),
          builder: (h) => Row(children: [
            Icon(icon, size: 18, color: tint ?? (h ? C.text : C.muted)),
            const SizedBox(width: Sp.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, maxLines: sub.isEmpty ? 2 : 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, height: 1.35, fontWeight: FontWeight.w500, color: h || sub.isNotEmpty ? C.text : C.text2)),
                if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, height: 1.4, fontWeight: FontWeight.w500, color: C.faint)),
              ]),
            ),
            const SizedBox(width: Sp.sm),
            Icon(go, size: 15, color: h ? C.text2 : C.ghost),
          ]),
        ),
      );
}

class _Bleed extends StatelessWidget {
  const _Bleed({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, c) => Transform.translate(offset: const Offset(-Sp.sm, 0), child: OverflowBox(fit: OverflowBoxFit.deferToChild, alignment: Alignment.centerLeft, minWidth: c.maxWidth + Sp.lg, maxWidth: c.maxWidth + Sp.lg, child: child)),
      );
}

class _Mode extends StatelessWidget {
  const _Mode(this.m, this.a, {required this.onTap});
  final StudyMode m;
  final StudyAim a;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Row(
        icon: modeIcon(m.id),
        tint: a.color == null ? null : Color(a.color!),
        title: '${m.title} · ${a.name}',
        sub: a.detail.isEmpty ? tr('Note', 'Nota') : a.detail,
        onTap: onTap,
      );
}

class _Ask extends StatelessWidget {
  const _Ask(this.t, {required this.onTap});
  final String t;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Row(icon: Ic.chatText, title: t, onTap: onTap);
}

class _Way extends StatelessWidget {
  const _Way(this.icon, this.title, this.sub, {required this.onTap});
  final IconData icon;
  final String title, sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Row(icon: icon, title: title, sub: sub, onTap: onTap, go: Ic.chevronRight);
}
