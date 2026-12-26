import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/native/win_native.dart' show openExternal;
import '../../data/vault.dart';
import '../../logic/assistant.dart';
import '../common.dart';
import '../kit.dart';
import 'attach_menu.dart' show thingKind;
import '../tiqo/tiqo_know.dart' show withoutGaps;
import '../../logic/note_gaps.dart';
import '../notes/md_blocks.dart';
import '../notes/notes_view.dart' show mdStyle;
import 'chat_run.dart';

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

String withoutHalfMath(String t) {
  var fence = false, at = 0, open = -1;
  for (final l in t.split('\n')) {
    final s = l.trimLeft();
    if (open < 0 && (s.startsWith('```') || s.startsWith('~~~'))) {
      fence = !fence;
    } else if (!fence) {
      for (final m in r'$$'.allMatches(l)) {
        open = open < 0 ? at + m.start : -1;
      }
    }
    at += l.length + 1;
  }
  return open < 0 ? t : t.substring(0, open).trimRight();
}

class ChatMarkdown extends StatelessWidget {
  const ChatMarkdown(this.text, {super.key, this.live = false});
  final String text;
  final bool live;

  @override
  Widget build(BuildContext context) => SelectionArea(child: MarkdownBody(
        data: prepRich(withoutGaps(live ? withoutHalfMath(text) : text)),
        builders: {'pre': RichBlockBuilder(styleSheet: mdStyle(context)), 'math': InlineMathBuilder(), ...InkBuilder.both()},
        inlineSyntaxes: [InlineMathSyntax(), MarkSyntax()],
        styleSheet: mdStyle(context),
        imageBuilder: (uri, title, alt) => Text(alt?.isNotEmpty == true ? alt! : '$uri', style: TextStyle(color: C.faint, fontSize: Fs.sm)),
        onTapLink: (_, href, _) {
          final u = Uri.tryParse(href ?? '');
          if (u != null && (u.scheme == 'https' || u.scheme == 'http') && u.host.isNotEmpty) openExternal('$u');
        },
      ));
}

Color _paper(BuildContext context) => C.light && MediaQuery.sizeOf(context).width < 600 ? C.s4 : C.fill;

class Bleed extends StatelessWidget {
  const Bleed({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, c) => Transform.translate(offset: const Offset(-Sp.sm, 0), child: OverflowBox(fit: OverflowBoxFit.deferToChild, alignment: Alignment.centerLeft, minWidth: c.maxWidth + Sp.lg, maxWidth: c.maxWidth + Sp.lg, child: child)),
      );
}

const _line = SizedBox(height: Sp.xs + 2);

class StepList extends StatefulWidget {
  const StepList(this.steps, {super.key, this.live = false, this.onUndo});
  final List<ChatStep> steps;
  final bool live;
  final VoidCallback? onUndo;

  @override
  State<StepList> createState() => _StepListState();
}

class _StepListState extends State<StepList> {
  bool _open = false;

  Widget _row(ChatStep s) {
    final (icon, tint) = switch (s.kind) {
      'act' when s.tool == 'remember' => (Ic.magic, C.text2),
      'act' => (Ic.check, C.text2),
      'fail' => (Ic.x, C.late),
      'note' => (Ic.info, C.faint),
      _ => (_toolIcon(s.tool), C.faint),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 16, height: 20, child: Icon(icon, size: 14, color: tint)),
        const SizedBox(width: Sp.sm),
        Expanded(child: Text(s.text, style: TextStyle(fontSize: Fs.sm, height: 20 / Fs.sm, fontWeight: FontWeight.w500, color: s.kind == 'act' ? C.text2 : C.muted))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final looked = widget.steps.where((s) => s.kind == 'read' || (s.kind == 'fail' && s.tool.isNotEmpty)).toList();
    final shown = widget.steps.where((s) => !looked.contains(s)).toList();
    final reads = looked.where((s) => s.kind == 'read').length, fails = looked.length - reads;
    final sum = [
      if (reads > 0) reads == 1 ? looked.firstWhere((s) => s.kind == 'read').text : tr('Looked at $reads things', 'Ha mirado $reads cosas'),
      if (fails > 0) fails == 1 ? tr('1 step failed', '1 paso ha fallado') : tr('$fails steps failed', '$fails pasos han fallado'),
    ].join(' · ');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      if (looked.length == 1 && fails == 0)
        _row(looked.first)
      else if (looked.isNotEmpty) ...[
        Align(
          alignment: Alignment.centerLeft,
          child: Hover(
            onTap: () => setState(() => _open = !_open),
            r: R.xs,
            hoverColor: Colors.transparent,
            padding: const EdgeInsets.symmetric(vertical: 3),
            builder: (h) => Row(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(
                width: 16,
                height: 20,
                child: AnimatedRotation(turns: _open ? .25 : 0, duration: reduceMotion ? Duration.zero : Mo.fast, child: Icon(Ic.chevronRight, size: 14, color: h ? C.text : C.faint)),
              ),
              const SizedBox(width: Sp.sm),
              Flexible(child: Text(sum, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, height: 20 / Fs.sm, fontWeight: FontWeight.w500, color: h ? C.text : C.muted))),
            ]),
          ),
        ),
        AnimatedSize(
          duration: reduceMotion ? Duration.zero : Mo.panel,
          curve: Mo.settle,
          alignment: Alignment.topCenter,
          child: _open
              ? Padding(padding: const EdgeInsets.only(left: Sp.xl), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final s in looked) _row(s)]))
              : const SizedBox(width: double.infinity),
        ),
      ],
      for (final s in shown) Entrance(offset: 4, child: _row(s)),
      if (widget.onUndo != null)
        Padding(
          padding: const EdgeInsets.only(top: Sp.xs + 2),
          child: Align(alignment: Alignment.centerLeft, child: Btn(tr('Undo', 'Deshacer'), icon: Ic.rotateCcw, dense: true, onTap: widget.onUndo)),
        ),
    ]);
  }
}

IconData _toolIcon(String tool) {
  bool has(List<String> w) => w.any(tool.contains);
  if (has(['project'])) return Ic.fileText;
  if (has(['note'])) return Ic.notebook;
  if (has(['subject', 'study', 'exam', 'topic'])) return Ic.student;
  if (has(['calendar', 'free', 'event', 'week'])) return Ic.calendarDays;
  if (has(['card'])) return Ic.cards;
  if (has(['task', 'filter', 'overview'])) return Ic.listChecks;
  return Ic.search;
}

class FileChip extends StatelessWidget {
  FileChip(this.f, {super.key, this.onRemove, Color? color}) : color = color ?? C.s6;
  final ChatFile f;
  final VoidCallback? onRemove;
  final Color color;

  static final _cache = <String, Uint8List>{};

  @override
  Widget build(BuildContext context) {
    final id = f.blob, b64 = id == null ? null : Vault.instance.chatBlob(id);
    if (_cache.length > 40) _cache.clear();
    final bytes = b64 == null ? null : _cache.putIfAbsent(id!, () => b64Bytes(b64));
    final dot = f.name.lastIndexOf('.');
    final ext = dot > 0 && f.name.length - dot <= 6 ? f.name.substring(dot + 1).toUpperCase() : tr('File', 'Archivo');
    final thing = thingKind(f.mime), kb = f.size / 1024;
    final sub = f.note.isNotEmpty ? f.note : (thing != null ? thing.label : f.size == 0 ? ext : '$ext · ${kb < 1024 ? '${kb.ceil()} KB' : '${(kb / 1024).toStringAsFixed(1)} MB'}');
    return Tooltip(
      message: f.note.isEmpty ? f.name : '${f.name}\n${f.note}',
      child: Container(
        height: 44,
        constraints: const BoxConstraints(maxWidth: 232),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(R.md)),
        clipBehavior: Clip.antiAlias,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (bytes != null)
            Image.memory(bytes, width: 44, height: 44, cacheWidth: 132, fit: BoxFit.cover, gaplessPlayback: true, errorBuilder: (_, _, _) => SizedBox.square(dimension: 44, child: Icon(Ic.gallery, size: 16, color: C.muted)))
          else
            SizedBox.square(dimension: 40, child: Icon(thing?.icon ?? Ic.fileText, size: 17, color: C.muted)),
          SizedBox(width: bytes == null ? 0 : Sp.sm + 2),
          Flexible(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis, textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15), style: TextStyle(fontSize: Fs.xs, height: 1.3, fontWeight: FontWeight.w600, color: C.text)),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15), style: TextStyle(fontSize: Fs.xxs, height: 1.3, fontWeight: FontWeight.w500, color: C.faint)),
            ]),
          ),
          if (onRemove != null) Padding(padding: const EdgeInsets.only(left: 2, right: Sp.xs), child: SmallX(tip: tr('Remove', 'Quitar'), onTap: onRemove!)) else const SizedBox(width: Sp.md),
        ]),
      ),
    );
  }
}

class SmallX extends StatelessWidget {
  const SmallX({super.key, required this.tip, required this.onTap});
  final String tip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tip,
        child: Hover(onTap: onTap, r: R.xs, builder: (h) => SizedBox.square(dimension: 28, child: Icon(Ic.x, size: 13, color: h ? C.text : C.faint))),
      );
}

class ViewTag extends StatelessWidget {
  const ViewTag({super.key, required this.kind, required this.title, this.onRemove});
  final String kind, title;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tr('Tiqo can see this', 'Tiqo puede ver esto'),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Ic.eye, size: 14, color: C.teal),
          const SizedBox(width: Sp.xs + 2),
          Flexible(child: Text(title.isEmpty ? kind : title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.text2))),
          if (onRemove != null) SmallX(tip: tr('Don\'t show it', 'No enseñárselo'), onTap: onRemove!),
        ]),
      );
}

class ChatQuestion extends StatefulWidget {
  const ChatQuestion(this.m, {super.key, this.onEdit, this.first = false});
  final bool first;
  final ChatMsg m;
  final VoidCallback? onEdit;

  @override
  State<ChatQuestion> createState() => _ChatQuestionState();
}

class _ChatQuestionState extends State<ChatQuestion> {
  bool _over = false;

  @override
  Widget build(BuildContext context) {
    final m = widget.m, touch = touchUI(context);
    return MouseRegion(
      onEnter: (_) => setState(() => _over = true),
      onExit: (_) => setState(() => _over = false),
      child: Padding(
        padding: EdgeInsets.only(top: widget.first ? Sp.md : Sp.xl),
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          if (m.files.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: Sp.xs + 2),
              child: Wrap(alignment: WrapAlignment.end, spacing: Sp.xs + 2, runSpacing: Sp.xs + 2, children: [for (final f in m.files) FileChip(f, color: _paper(context))]),
            ),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            AnimatedOpacity(
              duration: Mo.fast,
              opacity: _over || touch ? 1 : 0,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (!touch) IconBtn(Ic.copy, size: 28, iconSize: 14, tip: tr('Copy', 'Copiar'), color: C.faint, onTap: () => copyText(context, m.text)),
                if (widget.onEdit != null) IconBtn(Ic.pencil, size: 28, iconSize: 14, tip: tr('Edit and ask again', 'Editar y volver a preguntar'), color: C.faint, onTap: widget.onEdit),
                const SizedBox(width: Sp.xs),
              ]),
            ),
            if (m.text.isNotEmpty)
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: Sp.lg - 2, vertical: Sp.sm + 2),
                    decoration: sqBox(color: C.s7, r: R.xl - 2),
                    child: _LongText(m),
                  ),
                ),
              ),
          ]),
          if (m.view != null) Padding(padding: const EdgeInsets.only(top: Sp.xs + 2), child: ViewTag(kind: m.view!.kind, title: m.view!.title)),
          const SizedBox(height: Sp.lg),
        ]),
      ),
    );
  }
}

class _LongText extends StatefulWidget {
  const _LongText(this.m);
  final ChatMsg m;

  @override
  State<_LongText> createState() => _LongTextState();
}

class _LongTextState extends State<_LongText> {
  static const _shown = 9, _most = 14;

  static final _opened = Expando<bool>();
  final _btn = GlobalKey();
  (String, double, TextScaler, TextStyle)? _for;
  double? _cut;

  bool get _open => _opened[widget.m] ?? false;

  double? _measure(BuildContext context, double w, TextStyle style) {
    final text = widget.m.text;
    if (text.length < 300 && '\n'.allMatches(text).length < _most) return null;
    final key = (text, w, MediaQuery.textScalerOf(context), DefaultTextStyle.of(context).style.merge(style));
    if (key == _for) return _cut;
    _for = key;
    final p = TextPainter(text: TextSpan(text: text, style: key.$4), textDirection: TextDirection.ltr, textScaler: key.$3)..layout(maxWidth: w);
    final lines = p.computeLineMetrics();
    _cut = lines.length <= _most ? null : p.height / lines.length * _shown;
    p.dispose();
    return _cut;
  }

  void _toggle() {
    final scroll = Scrollable.maybeOf(context)?.position, view = Scrollable.maybeOf(context)?.context;
    final top = view == null ? 0.0 : rectOf(view)?.top ?? 0.0;
    final hidden = _open && (rectOf(context)?.top ?? top) < top, was = _btn.currentContext == null ? null : rectOf(_btn.currentContext!)?.top;
    setState(() => _opened[widget.m] = !_open);
    if (!hidden || was == null || scroll == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _btn.currentContext == null) return;
      final now = rectOf(_btn.currentContext!)?.top ?? was;
      scroll.jumpTo((scroll.pixels + now - was).clamp(scroll.minScrollExtent, scroll.maxScrollExtent));
    });
  }

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(color: C.text, fontWeight: FontWeight.w500, fontSize: Fs.md, height: 1.45);
    return LayoutBuilder(builder: (context, box) {
      final cut = _measure(context, box.maxWidth, style);
      final text = SelectableText(widget.m.text, style: style);
      if (cut == null) return text;
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (_open)
          text
        else
          ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white, Color(0x00FFFFFF)], stops: [.6, 1]).createShader(r),
            child: ClipRect(child: SizedBox(height: cut, child: OverflowBox(alignment: Alignment.topLeft, minHeight: 0, maxHeight: double.infinity, child: text))),
          ),
        Transform.translate(
          offset: const Offset(-Sp.sm, 0),
          child: Hover(
            key: _btn,
            onTap: _toggle,
            r: R.sm,
            padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
            builder: (h) => SizedBox(
              height: touchUI(context) ? 40 : 28,
              child: Center(widthFactor: 1, child: Text(_open ? tr('Show less', 'Mostrar menos') : tr('Show more', 'Mostrar más'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: h ? C.text : C.text2))),
            ),
          ),
        ),
      ]);
    });
  }
}

void copyText(BuildContext context, String t) {
  Clipboard.setData(ClipboardData(text: t));
  toast(context, tr('Copied', 'Copiado'));
}

class ChatAnswer extends StatefulWidget {
  const ChatAnswer(this.m, {super.key, this.sources = const [], this.onSource, this.last = false, this.onRetry, this.onUndo, this.onNote, this.onCards, this.onTasks, required this.onConfig});
  final ChatMsg m;

  final List<(String, IconData)> sources;
  final ValueChanged<int>? onSource;
  final bool last;
  final VoidCallback? onRetry, onUndo, onNote, onCards, onTasks;
  final VoidCallback onConfig;

  @override
  State<ChatAnswer> createState() => _ChatAnswerState();
}

class _ChatAnswerState extends State<ChatAnswer> {
  bool _over = false;

  @override
  Widget build(BuildContext context) {
    final w = widget, m = w.m, touch = touchUI(context);
    final old = m.error.isEmpty && isAiNotice(m.text);
    final error = old ? m.text : m.error;
    final (said, done) = old ? ('', const <String>[]) : splitDone(m.text);
    final steps = [...m.steps, for (final d in done) d.startsWith('✗ ') ? ChatStep('fail', '', d.substring(2)) : ChatStep('act', '', d)];
    return MouseRegion(
      onEnter: (_) => setState(() => _over = true),
      onExit: (_) => setState(() => _over = false),
      child: Padding(
        padding: const EdgeInsets.only(top: Sp.xs),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (steps.isNotEmpty) ...[StepList(steps, onUndo: w.onUndo), if (said.isNotEmpty) const SizedBox(height: Sp.sm)],
          if (said.isNotEmpty) ChatMarkdown(said),
          if (error.isNotEmpty) ...[if (said.isNotEmpty || steps.isNotEmpty) const SizedBox(height: Sp.md), _Problem(error, onConfig: w.onConfig, onRetry: w.onRetry)],
          if (w.sources.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Sp.md),
              child: Wrap(spacing: Sp.xs + 2, runSpacing: Sp.xs + 2, children: [
                for (final (i, (name, icon)) in w.sources.indexed)
                  Tooltip(
                    message: tr('See what it says', 'Ver lo que pone'),
                    child: Hover(
                      onTap: () => w.onSource?.call(i),
                      r: R.sm,
                      color: _paper(context),
                      padding: const EdgeInsets.symmetric(horizontal: Sp.sm + 2),
                      builder: (h) => ConstrainedBox(
                        constraints: BoxConstraints(minHeight: touch ? 36 : 28, maxWidth: 240),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(icon, size: 14, color: h ? C.text : C.muted),
                          const SizedBox(width: Sp.xs + 2),
                          Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: h ? C.text : C.text2))),
                        ]),
                      ),
                    ),
                  ),
              ]),
            ),
          if (said.isNotEmpty)
            Transform.translate(
              offset: Offset(touch ? -13 : -7, 0),
              child: AnimatedOpacity(
                duration: Mo.fast,
                opacity: w.last || touch || _over ? 1 : 0,
                child: Padding(
                  padding: const EdgeInsets.only(top: Sp.xs),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconBtn(Ic.copy, size: 28, iconSize: 14, color: C.muted, tip: tr('Copy', 'Copiar'), onTap: () => copyText(context, said)),
                    if (w.onRetry != null && error.isEmpty) IconBtn(Ic.refreshCw, size: 28, iconSize: 14, color: C.muted, tip: tr('Ask again', 'Preguntar otra vez'), onTap: w.onRetry),
                    if (w.onNote != null) IconBtn(Ic.notebook, size: 28, iconSize: 14, color: C.muted, tip: tr('Save as a note', 'Guardar como nota'), onTap: w.onNote),
                    if (w.onCards != null) IconBtn(Ic.cards, size: 28, iconSize: 14, color: C.muted, tip: tr('Make cards', 'Hacer tarjetas'), onTap: w.onCards),
                    if (w.onTasks != null) IconBtn(Ic.listChecks, size: 28, iconSize: 14, color: C.muted, tip: tr('Make tasks', 'Hacer tareas'), onTap: w.onTasks),
                  ]),
                ),
              ),
            )
          else
            _line,
        ]),
      ),
    );
  }
}

class _Problem extends StatelessWidget {
  const _Problem(this.error, {required this.onConfig, this.onRetry});
  final String error;
  final VoidCallback onConfig;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final none = error == ChatRun.noAi, key = isNoKeyNotice(error);
    final text = none
        ? tr('For that I need an AI. On my own I can tell you about your day, exams and tasks.', 'Para eso necesito una IA. Por mi cuenta puedo contarte tu día, tus exámenes y tus tareas.')
        : (key ? tr('Tiqo needs your key to answer.', 'A Tiqo le falta tu clave para responder.') : error.replaceFirst(RegExp(r'^Error: '), ''));
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 16, height: 21, child: Icon(none || key ? Ic.link : Ic.triangleAlert, size: 15, color: none || key ? C.muted : C.late)),
      const SizedBox(width: Sp.sm),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SelectableText(text.isEmpty ? error : text[0].toUpperCase() + text.substring(1), style: TextStyle(fontSize: Fs.md, height: 1.5, fontWeight: FontWeight.w500, color: C.text2)),
          const SizedBox(height: Sp.sm + 2),
          Wrap(spacing: Sp.xs + 2, runSpacing: Sp.xs + 2, children: [
            if (none || key) Btn(none ? tr('Connect an AI', 'Conectar una IA') : tr('Add key', 'Añadir clave'), dense: true, onTap: onConfig),
            if (!none && !key && onRetry != null) Btn(tr('Try again', 'Reintentar'), icon: Ic.refreshCw, dense: true, onTap: onRetry),
          ]),
        ]),
      ),
    ]);
  }
}
