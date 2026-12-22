import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../common.dart';
import '../kit.dart';

/// Lo que Tiqo ha hecho, aparte de lo que ha dicho.
(String, List<String>) splitDone(String text) {
  final said = <String>[], done = <String>[];
  for (final l in text.split('\n')) {
    if (l.startsWith('> ✓ ')) {
      done.add(l.substring(4).trim());
    } else if (l.startsWith('> ✗ ')) {
      done.add('✗ ${l.substring(4).trim()}');
    } else {
      said.add(l);
    }
  }
  return (said.join('\n').trim(), done);
}

/// Preguntas que salen de lo que tienes, no de una lista fija.
List<(IconData, String)> tiqoIdeas(AppState s, Vault v, DateTime now) {
  final today = dateOnly(now);
  final late = s.tasks.values.where((t) => t.isOpen && t.deletedAt == null && !t.template && t.due != null && dateOnly(t.due!).isBefore(today)).length;
  final note = (v.notes.values.where((n) => n.title.trim().isNotEmpty).toList()..sort((a, b) => b.updated.compareTo(a.updated))).firstOrNull;
  return [
    (Ic.sun, tr('What do I have today?', '¿Qué tengo hoy?')),
    if (late > 0)
      (Ic.calendar, late == 1 ? tr('Find a day for my overdue task', 'Busca un día para mi tarea vencida') : tr('Spread my $late overdue tasks over this week', 'Reparte mis $late tareas vencidas por esta semana'))
    else
      (Ic.calendar, tr('Plan my week', 'Organízame la semana')),
    if (note != null) (Ic.notebook, tr('Summarize "${note.title}"', 'Resume «${note.title}»')),
    (Ic.student, tr('Make me a study plan for my next exam', 'Hazme un plan para estudiar mi próximo examen')),
  ];
}

class IdeaList extends StatelessWidget {
  const IdeaList({super.key, required this.ideas, required this.onPick});
  final List<(IconData, String)> ideas;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        for (final (i, (icon, text)) in ideas.indexed)
          Entrance(
            delay: Duration(milliseconds: 40 * i),
            offset: 6,
            child: Hover(
              onTap: () => onPick(text),
              r: R.md,
              padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.sm + 2),
              builder: (h) => Row(children: [
                Icon(icon, size: 16, color: h ? C.text : C.faint),
                const SizedBox(width: Sp.md),
                Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: h ? C.text : C.muted))),
                AnimatedOpacity(duration: Mo.fast, opacity: h ? 1 : 0, child: const Icon(Icons.arrow_upward_rounded, size: 15, color: C.muted)),
              ]),
            ),
          ),
      ]);
}

/// Sin conectar: las tres maneras de darle voz a Tiqo, cada una en una línea.
class ConnectCard extends StatelessWidget {
  const ConnectCard({super.key, required this.plan, required this.onPick});
  final bool plan;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final ways = [
      if (plan) ('chatgpt', Ic.sparkle, tr('With your ChatGPT plan', 'Con tu plan de ChatGPT'), tr('Sign in, no keys', 'Entras y ya, sin claves')),
      ('anthropic', Ic.lock, tr('With an API key', 'Con una clave de API'), tr('Claude, GPT, Gemini… you pay what you use', 'Claude, GPT, Gemini… pagas lo que uses')),
      ('ollama', Ic.shieldCheck, tr('On this computer', 'En tu ordenador'), tr('Free and offline, with Ollama', 'Gratis y sin conexión, con Ollama')),
    ];
    final phone = MediaQuery.sizeOf(context).width < 600;
    return ClipRRect(
      borderRadius: BorderRadius.circular(R.xl),
      child: ColoredBox(
        color: phone ? const Color(0xFF191919) : C.s3,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md + 2, Sp.lg, Sp.sm),
            child: Text(tr('Tiqo needs an AI to talk', 'Tiqo necesita una IA para hablar'), style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text)),
          ),
          for (final (id, icon, title, sub) in ways)
            Hover(
              onTap: () => onPick(id),
              r: 0,
              padding: const EdgeInsets.symmetric(horizontal: Sp.lg, vertical: Sp.sm + 2),
              builder: (h) => Row(children: [
                Icon(icon, size: 18, color: h ? C.text : C.muted),
                const SizedBox(width: Sp.md + 2),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.text)),
                    Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, color: C.faint, height: 1.4)),
                  ]),
                ),
                Icon(Ic.chevronRight, size: 16, color: h ? C.text : C.dim),
              ]),
            ),
          const SizedBox(height: Sp.xs + 2),
        ]),
      ),
    );
  }
}

/// Resultado de las herramientas: una fila por cosa hecha.
class DoneList extends StatelessWidget {
  const DoneList(this.done, {super.key, this.onUndo});
  final List<String> done;
  final VoidCallback? onUndo;

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(maxWidth: 520),
        padding: const EdgeInsets.symmetric(horizontal: Sp.md + 2, vertical: Sp.sm + 2),
        decoration: BoxDecoration(color: MediaQuery.sizeOf(context).width < 600 ? const Color(0xFF191919) : C.s3, borderRadius: BorderRadius.circular(R.lg)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          for (final (i, d) in done.indexed)
            Entrance(
              delay: Duration(milliseconds: 60 * i),
              offset: 4,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 18,
                    height: 18,
                    margin: const EdgeInsets.only(top: 1),
                    decoration: BoxDecoration(shape: BoxShape.circle, color: d.startsWith('✗ ') ? C.late.withValues(alpha: .18) : C.picked),
                    child: Icon(d.startsWith('✗ ') ? Ic.x : Ic.mCheck, size: 11, color: d.startsWith('✗ ') ? C.late : C.text),
                  ),
                  const SizedBox(width: Sp.sm + 2),
                  Expanded(child: Text(d.startsWith('✗ ') ? d.substring(2) : d, style: const TextStyle(fontSize: Fs.sm, color: C.text2, height: 1.45, fontWeight: FontWeight.w500))),
                ]),
              ),
            ),
          if (onUndo != null)
            Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(top: Sp.xs), child: Btn(tr('Undo', 'Deshacer'), icon: Ic.rotateCcw, dense: true, onTap: onUndo))),
        ]),
      );
}

class AnswerTools extends StatelessWidget {
  const AnswerTools({super.key, required this.text, this.onRetry});
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Transform.translate(
        offset: const Offset(-7, 0),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          IconBtn(Ic.copy, size: 28, iconSize: 14, tip: tr('Copy', 'Copiar'), onTap: () {
            Clipboard.setData(ClipboardData(text: text));
            toast(context, tr('Copied', 'Copiado'));
          }),
          if (onRetry != null) IconBtn(Ic.refreshCw, size: 28, iconSize: 14, tip: tr('Ask again', 'Preguntar otra vez'), onTap: onRetry),
        ]),
      );
}
