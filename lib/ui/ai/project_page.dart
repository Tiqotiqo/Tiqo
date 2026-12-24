import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../../logic/assistant.dart';
import '../../logic/epub.dart' show foldText;
import '../../logic/projects.dart';
import '../common.dart';
import '../dots.dart';
import '../glyph.dart';
import '../kit.dart';
import 'ai_parts.dart' show Bleed;
import 'chat_list.dart';
import 'chat_run.dart';
import 'project_edit.dart';
import 'project_folder.dart' show InsideFolder, countOf, subjectGlyph;
import 'project_know.dart';

class ProjectPage extends StatelessWidget {
  const ProjectPage(this.p, {super.key, required this.side, required this.composer, required this.onChat, this.bottom = 0});
  final Project p;
  final double side, bottom;
  final Widget composer;
  final ValueChanged<ChatThread> onChat;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final two = box.maxWidth >= 760, chats = projectChats(Vault.instance, p);
        final main = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (p.about.isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: Sp.xs, bottom: Sp.md), child: Text(p.about, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, height: 1.45, color: C.muted, fontWeight: FontWeight.w500))),
          composer,
          const SizedBox(height: Sp.xl),
          if (!two) ...[ProjectBrief(p), const SizedBox(height: Sp.xl)],
          _Label(tr('Chats', 'Chats'), count: chats.length, note: p.remembers && chats.length > 1 ? tr('Tiqo knows what each one is about', 'Tiqo sabe de qué va cada uno') : ''),
          const SizedBox(height: Sp.xs),
          if (chats.isEmpty)
            Text(
              tr('Ask above to start the first one. All of them share the files, the memory and the instructions.', 'Pregunta arriba y empieza el primero. Todos comparten los archivos, la memoria y las instrucciones.'),
              style: TextStyle(fontSize: Fs.md, height: 1.5, color: C.faint, fontWeight: FontWeight.w500),
            )
          else
            for (final t in chats) _ChatRow(t, key: ValueKey(t.id), onTap: () => onChat(t)),
        ]);
        if (!two) {
          return InsideFolder(p, out: side - Sp.md, child: EdgeFade(top: 12, bottom: 32, child: SingleChildScrollView(padding: EdgeInsets.fromLTRB(side, Sp.sm, side, Sp.x2 + bottom), child: main)));
        }
        final about = box.maxWidth >= 1000 ? 336.0 : 288.0;
        return Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 1560),
            child: InsideFolder(p, out: side - Sp.lg, child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: EdgeFade(top: 12, bottom: 32, child: SingleChildScrollView(padding: EdgeInsets.fromLTRB(side, Sp.sm, Sp.xl, Sp.x2), child: main))),
              SizedBox(
                width: about + side,
                child: EdgeFade(top: 12, bottom: 32, child: SingleChildScrollView(primary: false, padding: EdgeInsets.fromLTRB(0, Sp.sm, side, Sp.x2), child: ProjectSide(p, bare: true))),
              ),
            ])),
          ),
        );
      });
}

class _Label extends StatelessWidget {
  const _Label(this.text, {this.count, this.note = ''});
  final String text, note;
  final int? count;

  @override
  Widget build(BuildContext context) => Row(children: [
        Text(text, style: TextStyle(fontSize: Fs.base, height: 1.3, fontWeight: FontWeight.w600, color: C.text)),
        if ((count ?? 0) > 0) ...[const SizedBox(width: Sp.sm), Text('$count', style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint))],
        if (note.isNotEmpty) ...[const SizedBox(width: Sp.md), Expanded(child: Text(note, maxLines: 1, textAlign: TextAlign.right, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)))],
      ]);
}

class _ChatRow extends StatelessWidget {
  const _ChatRow(this.t, {super.key, required this.onTap});
  final ChatThread t;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final touch = touchUI(context), said = chatLast(t);
    return Bleed(
      child: ChatDrag(t, child: Builder(
        builder: (bc) => Hover(
          onTap: onTap,
          onSecondary: (at) => chatMenu(bc, t, at),
          onLongPress: () => chatMenu(bc, t, rectOf(bc)!.centerLeft),
          r: R.md,
          padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: Sp.sm + 1),
          builder: (h) => Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  if (t.pinned) ...[Icon(IcF.pin, size: 13, color: C.faint), const SizedBox(width: Sp.xs + 2)],
                  Flexible(child: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, height: 1.4, fontWeight: FontWeight.w500, color: C.text))),
                ]),
                if (said.isNotEmpty) Text(said, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, height: 1.4, color: C.faint, fontWeight: FontWeight.w500)),
              ]),
            ),
            const SizedBox(width: Sp.md),
            if (ChatRun.instance.busyIn(t))
              BlockLoader(color: C.muted)
            else ...[
              if (h && !touch) IconBtn(t.pinned ? IcF.pin : Ic.pin, size: 26, iconSize: 14, color: C.muted, tip: t.pinned ? tr('Unpin', 'Dejar de fijar') : tr('Pin', 'Fijar'), onTap: () => Vault.instance.pinChat(t, !t.pinned)),
              if (h && !touch) Builder(builder: (ic) => IconBtn(Ic.ellipsis, size: 26, iconSize: 15, color: C.muted, tip: tr('More', 'Más'), onTap: () => chatMenu(bc, t, rectOf(ic)!.bottomLeft))),
              if (h && !touch) const SizedBox(width: Sp.xs),
              Text(fmtShortDay(t.updated, DateTime.now()), style: TextStyle(fontSize: Fs.xs, color: C.faint, fontWeight: FontWeight.w500)),
              if (touch) Builder(builder: (ic) => IconBtn(Ic.ellipsis, iconSize: 15, color: C.faint, tip: tr('More', 'Más'), onTap: () => chatMenu(bc, t, rectOf(ic)!.bottomLeft))),
            ],
          ]),
        ),
      )),
    );
  }
}

class KnowMeter extends StatelessWidget {
  const KnowMeter(this.p, {super.key});
  final Project p;

  static (KnowFit, String) read(Project p) {
    final s = AppState.instance, v = Vault.instance;
    final pr = providerById(s.setting('aiProvider', 'anthropic'));
    final model = modelName(s.setting<String>('aiModel:${pr.id}', pr.model));
    final fit = KnowFit(knowChars(v, p) + p.files.length * 60, ChatRoom.now.project);
    if (!aiReady(s)) return (fit, tr('Connect an AI to use it', 'Conecta una IA para usarlo'));
    return (fit, fit.whole ? tr('Fits whole in $model', 'Cabe entero en $model') : tr('Too much for $model at once: Tiqo reads the parts that match each question', 'Es mucho para $model de una vez: Tiqo lee las partes que tocan en cada pregunta'));
  }

  @override
  Widget build(BuildContext context) {
    final (fit, text) = read(p);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      DotTrack(fit.value.clamp(0.0, 1.0), color: fit.whole ? C.ink(pigment(Color(p.color))) : C.text2),
      const SizedBox(height: Sp.sm),
      Text(fit.whole ? '${(fit.value * 100).ceil().clamp(1, 100)} % · $text' : text, style: TextStyle(fontSize: Fs.xs, height: 1.45, color: C.muted, fontWeight: FontWeight.w500)),
    ]);
  }
}

class ProjectSide extends StatelessWidget {
  const ProjectSide(this.p, {super.key, this.chat, this.onChat, this.bare = false});
  final Project p;

  final bool bare;

  final ChatThread? chat;
  final ValueChanged<ChatThread>? onChat;

  @override
  Widget build(BuildContext context) {
    final line = Padding(padding: const EdgeInsets.symmetric(vertical: Sp.lg), child: SizedBox(height: 1, child: ColoredBox(color: C.line)));
    return Container(
      padding: bare ? const EdgeInsets.only(left: Sp.xl) : const EdgeInsets.all(Sp.lg),
      decoration: bare ? BoxDecoration(border: Border(left: BorderSide(color: C.line))) : sqBox(color: C.light ? C.s3 : C.s4, r: R.xl),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Files(p),
        line,
        _Memory(p),
        line,
        _Part(
          tr('Instructions', 'Instrucciones'),
          icon: p.rules.isEmpty ? Ic.plus : Ic.pencil,
          tip: tr('Edit the instructions', 'Editar las instrucciones'),
          onTap: () => editRules(context, p),
          child: p.rules.isEmpty
              ? Text(tr('How you want Tiqo to answer here', 'Cómo quieres que conteste Tiqo aquí'), style: TextStyle(fontSize: Fs.sm, height: 1.5, fontWeight: FontWeight.w500, color: C.faint))
              : FadedText(p.rules, onTap: () => editRules(context, p)),
        ),
        if (onChat != null) OtherChats(p, chat: chat, onChat: onChat!, top: line),
      ]),
    );
  }
}

class OtherChats extends StatelessWidget {
  const OtherChats(this.p, {super.key, this.chat, required this.onChat, this.top});
  final Project p;
  final ChatThread? chat;
  final ValueChanged<ChatThread> onChat;
  final Widget? top;

  @override
  Widget build(BuildContext context) {
    final list = [for (final t in projectChats(Vault.instance, p)) if (t != chat) t];
    if (list.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ?top,
      _Label(tr('Other chats', 'Otros chats'), count: list.length),
      const SizedBox(height: Sp.xs),
      for (final t in list.take(6))
        Bleed(
          child: Hover(
            onTap: () => onChat(t),
            r: R.sm,
            padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
            builder: (h) => SizedBox(
              height: touchUI(context) ? 44 : 32,
              child: Row(children: [
                Expanded(child: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: h ? C.text : C.text2))),
                const SizedBox(width: Sp.sm),
                Text(fmtShortDay(t.updated, DateTime.now()), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
              ]),
            ),
          ),
        ),
      if (list.length > 6) Padding(padding: const EdgeInsets.only(top: Sp.xs), child: Text(tr('and ${list.length - 6} more', 'y ${list.length - 6} más'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint))),
    ]);
  }
}

class FadedText extends StatelessWidget {
  const FadedText(this.text, {super.key, required this.onTap, this.lines = 7});
  final String text;
  final VoidCallback onTap;
  final int lines;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: Fs.sm, height: 1.5, fontWeight: FontWeight.w500, color: C.text2);
    return LayoutBuilder(builder: (context, box) {
      final paint = TextPainter(text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)), textDirection: Directionality.of(context), textScaler: MediaQuery.textScalerOf(context), maxLines: lines)..layout(maxWidth: box.maxWidth);
      final long = paint.didExceedMaxLines;
      paint.dispose();
      final body = Text(text, maxLines: lines, overflow: TextOverflow.clip, style: style);
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: !long
              ? body
              : ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white, Colors.white, Colors.transparent], stops: [0, .5, 1]).createShader(r),
                  child: body,
                ),
        ),
      );
    });
  }
}

class _Part extends StatelessWidget {
  const _Part(this.title, {required this.icon, required this.tip, required this.onTap, required this.child, this.menu});
  final String title, tip;
  final IconData icon;
  final VoidCallback? onTap;
  final ValueChanged<BuildContext>? menu;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: _Label(title)),
          Transform.translate(offset: const Offset(6, 0), child: Builder(builder: (bc) => IconBtn(icon, size: 28, iconSize: 15, color: C.muted, tip: tip, onTap: menu == null ? onTap : () => menu!(bc)))),
        ]),
        const SizedBox(height: Sp.xs),
        child,
      ]);
}

class _Memory extends StatelessWidget {
  const _Memory(this.p);
  final Project p;

  void _drop(BuildContext context, String m) {
    final v = Vault.instance, old = p.memory;
    p.memory = (p.memories..remove(m)).map((x) => '- $x').join('\n');
    v.saveProject(p);
    toast(context, tr('Forgotten', 'Olvidado'), onUndo: () => v.saveProject(p..memory = old));
  }

  @override
  Widget build(BuildContext context) {
    final list = p.memories;
    return _Part(
      tr('Memory', 'Memoria'),
      icon: list.isEmpty ? Ic.plus : Ic.pencil,
      tip: tr('Edit the memory', 'Editar la memoria'),
      onTap: () => editMemory(context, p),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (list.isEmpty)
          Text(p.remembers ? tr('What you tell Tiqo and is worth keeping will show up here', 'Aquí saldrá lo que le cuentes a Tiqo y convenga guardar') : tr('Off: chats don\'t share what you tell them', 'Apagada: los chats no comparten lo que les cuentas'), style: TextStyle(fontSize: Fs.sm, height: 1.5, fontWeight: FontWeight.w500, color: C.faint))
        else
          for (final m in list.take(6))
            Hover(
              hoverColor: Colors.transparent,
              builder: (h) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 14, height: 20, child: Align(alignment: Alignment.centerLeft, child: Container(width: 5, height: 5, decoration: BoxDecoration(color: C.ink(pigment(Color(p.color))), shape: BoxShape.circle)))),
                  Expanded(child: Text(m, style: TextStyle(fontSize: Fs.sm, height: 20 / Fs.sm, fontWeight: FontWeight.w500, color: C.text2))),
                  Tooltip(
                    message: tr('Forget it', 'Olvidarlo'),
                    child: Hover(
                      onTap: () => _drop(context, m),
                      r: R.xs,
                      builder: (x) => SizedBox.square(dimension: 20, child: Icon(Ic.x, size: 12, color: x ? C.text : C.dim)),
                    ),
                  ),
                ]),
              ),
            ),
        if (list.length > 6) Padding(padding: const EdgeInsets.only(top: Sp.xs), child: Text(tr('and ${list.length - 6} more', 'y ${list.length - 6} más'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint))),
      ]),
    );
  }
}

class _Files extends StatelessWidget {
  const _Files(this.p);
  final Project p;

  @override
  Widget build(BuildContext context) => _Part(
        tr('Knowledge', 'Lo que sabe'),
        icon: Ic.plus,
        tip: tr('Add files or notes', 'Añadir archivos o notas'),
        onTap: null,
        menu: (bc) => knowMenu(bc, p),
        child: KnowList(p),
      );
}

class KnowList extends StatefulWidget {
  const KnowList(this.p, {super.key});
  final Project p;

  @override
  State<KnowList> createState() => _KnowListState();
}

class _KnowListState extends State<KnowList> {
  final _find = TextEditingController();

  @override
  void dispose() {
    _find.dispose();
    super.dispose();
  }

  static String _say(KnowSort k) => switch (k) {
        KnowSort.added => tr('Latest first', 'Últimos primero'),
        KnowSort.name => tr('Name', 'Nombre'),
        KnowSort.size => tr('Size', 'Tamaño'),
      };

  Future<void> _order(BuildContext context, KnowSort now) async {
    final r = rectOf(context);
    final got = await menuAt<KnowSort>(context, r?.bottomLeft ?? Offset.zero, [for (final k in KnowSort.values) MenuOpt(k, _say(k), selected: k == now)], title: tr('Sort by', 'Ordenar por'), anchor: r);
    if (got == null || !mounted) return;
    AppState.instance.setSetting('aiKnowSort', got.name);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final by = KnowSort.values.asNameMap()[AppState.instance.setting<String>('aiKnowSort', 'added')] ?? KnowSort.added;
    final search = p.files.length > 6, q = search ? foldText(_find.text.trim()) : '';
    final files = [for (final f in sortKnowledge(Vault.instance, p.files, by)) if (q.isEmpty || foldText(knowName(Vault.instance, f)).contains(q)) f];
    final v = Vault.instance, s = AppState.instance, subject = v.subjects[p.subjectId];
    final pr = providerById(s.setting('aiProvider', 'anthropic'));
    final sees = modelSees(pr, s.setting<String>('aiModel:${pr.id}', pr.model)) == true;
    final pics = p.files.where((f) => f.isImage).length;
    Widget row({required Widget icon, required String name, required String sub, VoidCallback? onTap, VoidCallback? onRemove, KnowFile? file, bool dead = false}) => Bleed(
          child: Builder(builder: (bc) => Hover(
            onTap: onTap,
            onSecondary: file == null ? null : (at) => knowFileMenu(bc, p, file, at),
            onLongPress: file == null ? null : () => knowFileMenu(bc, p, file, rectOf(bc)!.centerLeft),
            r: R.sm,
            padding: const EdgeInsets.only(left: Sp.sm, right: Sp.xs),
            builder: (h) => SizedBox(
              height: touchUI(context) ? 44 : 32,
              child: Row(children: [
                SizedBox(width: 16, child: icon),
                const SizedBox(width: Sp.sm + 2),
                Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: dead ? C.dim : (h ? C.text : C.text2)))),
                const SizedBox(width: Sp.sm),
                if (file != null && (file.pinned || (h && !touchUI(context))))
                  Tooltip(
                    message: file.pinned ? tr('Unpin', 'Dejar de fijar') : tr('Pin', 'Fijar'),
                    child: Hover(onTap: () => pinKnowledge(p, file), r: R.xs, builder: (x) => SizedBox.square(dimension: 24, child: Icon(Ic.pin, size: 13, color: x ? C.text : (file.pinned ? C.muted : C.faint)))),
                  ),
                if (onRemove != null && (h || touchUI(context)))
                  Tooltip(message: tr('Remove from the project', 'Quitar del proyecto'), child: Hover(onTap: onRemove, r: R.xs, builder: (x) => SizedBox.square(dimension: 24, child: Icon(Ic.x, size: 13, color: x ? C.text : C.faint))))
                else
                  Padding(padding: const EdgeInsets.only(right: Sp.xs), child: Text(sub, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint))),
              ]),
            ),
          )),
        );
    return ListenableBuilder(
      listenable: KnowLoad.instance,
      builder: (context, _) {
        final left = KnowLoad.instance.left(p.id);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (p.files.isEmpty && left == 0)
            Text(tr('Drop PDFs, books, slides or notes here and Tiqo will know them in every chat', 'Suelta aquí PDF, libros, diapositivas o notas y Tiqo se los sabrá en todos los chats'), style: TextStyle(fontSize: Fs.sm, height: 1.5, fontWeight: FontWeight.w500, color: C.faint))
          else ...[
            const SizedBox(height: Sp.xs),
            KnowMeter(p),
            const SizedBox(height: Sp.sm),
          ],
          if (search) Padding(padding: const EdgeInsets.only(bottom: Sp.xs), child: Field(controller: _find, dense: true, icon: Ic.search, hint: tr('Search files', 'Buscar archivos'), onChanged: (_) => setState(() {}))),
          if (p.files.length > 1)
            Align(
              alignment: Alignment.centerLeft,
              child: Transform.translate(
                offset: const Offset(-Sp.sm, 0),
                child: Tooltip(
                  message: tr('Sort by', 'Ordenar por'),
                  child: Builder(
                    builder: (bc) => Hover(
                      onTap: () => _order(bc, by),
                      r: R.sm,
                      padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
                      builder: (h) => SizedBox(
                        height: touchUI(context) ? 40 : 28,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(_say(by), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: h ? C.text : C.faint)),
                          const SizedBox(width: Sp.xs),
                          Icon(Ic.mExpandMoreRounded, size: 13, color: h ? C.text : C.faint),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (subject != null) row(icon: Glyph(subjectGlyph(subject), size: 15, color: C.ink(pigment(Color(subject.color)))), name: tr('${subject.name}: topics and exams', '${subject.name}: temas y exámenes'), sub: '', onRemove: () => v.saveProject(p..subjectId = '')),
          if (q.isNotEmpty && files.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: Sp.xs), child: Text(tr('Nothing with "${_find.text.trim()}"', 'Nada con «${_find.text.trim()}»'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint))),
          for (final f in files)
            row(
              file: f,
              icon: Icon(f.isNote ? Ic.notebook : (f.isImage ? Ic.gallery : Ic.fileText), size: 15, color: C.muted),
              name: knowName(v, f),
              dead: knowLost(v, f),
              sub: knowLost(v, f) ? tr('Missing', 'Ya no está') : (f.isImage ? tr('Image', 'Imagen') : sizeText(f.isNote ? knowText(v, f).length : f.chars)),
              onTap: () => openKnowledge(context, f),
              onRemove: () => dropKnowledge(context, p, f),
            ),
          if (left > 0)
            SizedBox(
              height: 32,
              child: Row(children: [BlockLoader(color: C.muted), const SizedBox(width: Sp.sm), Text(left == 1 ? tr('Reading…', 'Leyendo…') : tr('Reading $left…', 'Leyendo $left…'), style: TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500))]),
            ),
          if (pics > 0 && (!sees || pics > maxProjectImages))
            Padding(
              padding: const EdgeInsets.only(top: Sp.xs),
              child: Text(!sees ? tr('This model may not see images, so they stay out', 'Puede que este modelo no vea imágenes: se quedan fuera') : tr('Tiqo sees the first $maxProjectImages images', 'Tiqo ve las $maxProjectImages primeras imágenes'), style: TextStyle(fontSize: Fs.xs, height: 1.45, color: C.muted, fontWeight: FontWeight.w500)),
            ),
        ]);
      },
    );
  }
}

String sizeText(int chars) {
  final n = (chars / 1800).ceil();
  return n <= 1 ? tr('1 page', '1 página') : tr('${fmtCount(n)} pages', '${fmtCount(n)} páginas');
}

class ProjectBrief extends StatelessWidget {
  const ProjectBrief(this.p, {super.key, this.inSheet = false});
  final bool inSheet;
  final Project p;

  void _files(BuildContext context) => showSqDialog<void>(
        context,
        scroll: true,
        builder: (ctx) => ListenableBuilder(
          listenable: Vault.instance,
          builder: (ctx, _) => SqAlert(
            title: tr('Knowledge', 'Lo que sabe'),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              KnowList(p),
              const SizedBox(height: Sp.lg),
              Builder(builder: (bc) => Btn(tr('Add', 'Añadir'), icon: Ic.plus, pill: true, primary: true, onTap: () => knowMenu(bc, p))),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: KnowLoad.instance,
        builder: (context, _) {
          final phone = MediaQuery.sizeOf(context).width < 600;
          final n = p.files.length, m = p.memories.length, left = KnowLoad.instance.left(p.id);
          final (fit, _) = KnowMeter.read(p);
          Widget row(IconData icon, String name, String sub, VoidCallback onTap) => Hover(
                onTap: onTap,
                r: R.md,
                padding: const EdgeInsets.symmetric(horizontal: Sp.md),
                builder: (h) => ConstrainedBox(
                  constraints: BoxConstraints(minHeight: touchUI(context) ? 48 : 40),
                  child: Row(children: [
                    Icon(icon, size: 18, color: C.muted),
                    const SizedBox(width: Sp.md),
                    ConstrainedBox(constraints: const BoxConstraints(maxWidth: 190), child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.text))),
                    const SizedBox(width: Sp.md),
                    Expanded(child: Text(sub, maxLines: 1, textAlign: TextAlign.right, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint))),
                    const SizedBox(width: Sp.xs + 2),
                    Icon(Ic.chevronRight, size: 14, color: C.dim),
                  ]),
                ),
              );
          return Container(
            padding: const EdgeInsets.all(Sp.xs),
            decoration: sqBox(color: C.light && (inSheet || !phone) ? C.s3 : C.s4, r: R.lg),
            child: Column(children: [
              row(Ic.fileText, tr('Knowledge', 'Lo que sabe'), left > 0 ? tr('Reading…', 'Leyendo…') : (n == 0 ? tr('Add files or notes', 'Añade archivos o notas') : '${countOf(n, 'file', 'files', 'archivo', 'archivos')}${fit.whole ? '' : tr(' · in parts', ' · por partes')}'), () => _files(context)),
              row(Ic.magic, tr('Memory', 'Memoria'), m == 0 ? (p.remembers ? tr('Empty', 'Vacía') : tr('Off', 'Apagada')) : countOf(m, 'thing', 'things', 'cosa', 'cosas'), () => editMemory(context, p)),
              row(Ic.slidersHorizontal, tr('Instructions', 'Instrucciones'), p.rules.isEmpty ? tr('None', 'Ninguna') : p.rules.split('\n').first, () => editRules(context, p)),
            ]),
          );
        },
      );
}

Future<void> projectSheet(BuildContext context, Project p, {ChatThread? chat, required ValueChanged<ChatThread> onChat}) => showSqDialog<void>(
      context,
      scroll: true,
      builder: (ctx) => ListenableBuilder(
        listenable: Vault.instance,
        builder: (ctx, _) => SqAlert(
          title: p.name,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ProjectBrief(p, inSheet: true),
            OtherChats(
              p,
              chat: chat,
              top: const SizedBox(height: Sp.xl),
              onChat: (t) {
                Navigator.pop(ctx);
                onChat(t);
              },
            ),
          ]),
        ),
      ),
    );
