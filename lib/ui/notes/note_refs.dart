import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../../logic/note_refs.dart';
import '../common.dart' show haptic;
import '../dots.dart' show pigment;
import '../kit.dart';
import '../stats/brush.dart' show paintDab;
import 'note_md.dart' show CheckMark;
import 'ref_things.dart';

typedef SourceChange = void Function(String source, String? label);

class RefScope extends InheritedWidget {
  const RefScope({super.key, required this.source, required this.big, this.card = true, this.onSource, required super.child});
  final String source;
  final bool big;

  final bool card;
  final SourceChange? onSource;

  static RefScope? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<RefScope>();

  @override
  bool updateShouldNotify(RefScope old) => old.source != source || old.big != big || (old.onSource == null) != (onSource == null);
}

class RefSyntax extends md.InlineSyntax {
  RefSyntax() : super(refRe.pattern);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text('ref', match[1]!)
      ..attributes['kind'] = match[2]!
      ..attributes['id'] = refRawId(match[3]!)
      ..attributes['mark'] = match[4] ?? ''
      ..attributes['n'] = match[5] ?? '');
    return true;
  }
}

class RefBuilder extends MarkdownElementBuilder {
  @override
  Widget? visitElementAfterWithContext(BuildContext context, md.Element element, TextStyle? preferredStyle, TextStyle? parentStyle) =>
      Text.rich(TextSpan(children: [refSpan(element, parentStyle ?? preferredStyle ?? const TextStyle())]));
}

InlineSpan refSpan(md.Element e, TextStyle style) {
  final kind = e.attributes['kind']!, id = e.attributes['id']!, mark = e.attributes['mark'] ?? '';
  final n = int.tryParse(e.attributes['n'] ?? ''), form = refFormOf(mark);
  final child = switch (kind) {
    'timer' => NoteTimer(minutes: int.tryParse(id) ?? 25, style: style),
    'progress' => NoteProgress(percent: int.tryParse(id) ?? 0, index: n, style: style),
    _ => RefView(kind: kind, id: id, title: e.textContent, form: form, name: refNameOf(mark), index: n, style: style),
  };
  final drawn = form == RefForm.big || kind == 'book' && form != RefForm.text && Vault.instance.books.containsKey(id);
  return WidgetSpan(
    alignment: drawn ? PlaceholderAlignment.middle : PlaceholderAlignment.baseline,
    baseline: TextBaseline.alphabetic,
    style: style,
    child: MediaQuery.withNoTextScaling(child: child),
  );
}

bool openRef(BuildContext context, String href) {
  final m = RegExp(r'^tiqo-([a-z]+):([^#@]+)').firstMatch(href);
  if (m == null || !refKinds.contains(m[1])) return false;
  refThing(m[1]!, refRawId(m[2]!))?.open(context);
  return true;
}

String formLabel(RefForm f, String kind) => switch (f) {
      RefForm.small => tr('Small', 'Pequeño'),
      RefForm.big => tr('Large', 'Grande'),
      RefForm.text => tr('Just text', 'Solo texto'),
      RefForm.block => switch (kind) { 'book' => tr('Card', 'Tarjeta'), 'db' => tr('Live table', 'Tabla viva'), 'note' => tr('Whole note', 'Nota entera'), _ => tr('Full width', 'A lo ancho') },
    };

List<RefForm> formsOf(String kind) => [RefForm.small, RefForm.big, RefForm.text, if (refBlock(kind, '', '') != null) RefForm.block];

Future<void> refMenu(BuildContext context, Offset at, RefThing t, {RefForm? now, RefName name = RefName.live, String shown = '', int? index}) async {
  final scope = RefScope.of(context), change = scope?.onSource, source = scope?.source ?? '';
  final roomy = scope?.card == true && !source.contains(RegExp(r'^\s*[>|]', multiLine: true));
  final r = await menuAt<Object>(context, at, [
    MenuOpt('open', tr('Open', 'Abrir'), icon: refKindOf(t.kind)?.icon ?? Ic.link),
    if (change != null) ...[
      for (final (i, f) in formsOf(t.kind).indexed)
        if (roomy || f == RefForm.small || f == RefForm.text)
          MenuOpt(f, formLabel(f, t.kind), icon: switch (f) { RefForm.small => Ic.minimize2, RefForm.big => Ic.maximize2, RefForm.text => Ic.alignLeft, RefForm.block => Ic.panelLeft }, selected: now == f, divider: i == 0),
      if (index != null)
        MenuOpt('name', tr('Name shown', 'Nombre a la vista'), icon: Ic.pencil, divider: true, children: [
          MenuOpt(RefName.live, t.name, selected: name == RefName.live),
          if (t.folder.isNotEmpty) MenuOpt(RefName.folder, t.folder, icon: Ic.folder, selected: name == RefName.folder),
          MenuOpt(RefName.own, tr('Write your own…', 'Escribir otro…'), icon: Ic.pencil, selected: name == RefName.own),
        ]),
    ],
  ], title: t.name, sub: [t.folder, t.fact].where((x) => x.isNotEmpty).join(' · '));
  if (r == null || !context.mounted) return;
  if (r == 'open') return t.open(context);
  String next = source;
  if (r is RefForm && r != now) {
    if (index != null) {
      next = withRefForm(source, index, r);
    } else {
      next = r == RefForm.block ? source : refLink(t.kind, t.id, t.name, form: r);
    }
  } else if (r is RefName && index != null) {
    var label = r == RefName.folder ? t.folder : t.name;
    if (r == RefName.own) {
      final typed = await askText(context, tr('Name shown', 'Nombre a la vista'), initial: name == RefName.own ? shown : t.name, ok: tr('Save', 'Guardar'));
      if (typed == null || typed.trim().isEmpty) return;
      label = typed.trim();
    }
    next = withRefName(source, index, r, label);
  }
  if (next != source) change!(next, null);
}

class RefBlockMenu extends StatelessWidget {
  const RefBlockMenu({super.key, required this.kind, required this.id, required this.child});
  final String kind, id;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (RefScope.of(context)?.onSource == null) return child;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onSecondaryTapUp: (d) {
        final t = refThing(kind, id);
        if (t != null) refMenu(context, d.globalPosition, t, now: RefForm.block);
      },
      child: child,
    );
  }
}

class RefView extends StatelessWidget {
  const RefView({super.key, required this.kind, required this.id, required this.title, required this.style, this.form, this.name = RefName.live, this.index, this.still = false});
  final String kind, id, title;
  final TextStyle style;
  final RefForm? form;
  final RefName name;
  final int? index;

  final bool still;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([AppState.instance, Vault.instance]),
        builder: (context, _) {
          final t = refThing(kind, id);
          if (t == null) return _Gone(kind: kind, title: title, big: form == RefForm.big, style: style);
          final auto = form == null && kind == 'book' && (RefScope.of(context)?.big ?? false);
          final f = auto ? RefForm.big : form ?? RefForm.small;
          final label = switch (name) { RefName.own => title, RefName.folder when t.folder.isNotEmpty => t.folder, _ => t.name };
          final face = switch (f) {
            RefForm.text => Text(label, style: style.copyWith(fontWeight: FontWeight.w600, decoration: TextDecoration.underline, decorationColor: C.dim)),
            RefForm.small => _small(context, t, label),
            _ => _big(context, t, label),
          };
          if (still) return IgnorePointer(child: face);
          final touch = touchUI(context);
          void menu(Offset at) => refMenu(context, at, t, now: f, name: name, shown: title, index: index);
          return Semantics(
            button: true,
            label: [label, t.fact].where((x) => x.isNotEmpty).join(', '),
            child: Tooltip(
              message: touch ? '' : [
                [refKindOf(kind)?.label ?? '', if (label != t.name) t.name else if (f == RefForm.text || kind == 'book') t.name, t.fact].where((x) => x.isNotEmpty).join(' · '),
                if (RefScope.of(context)?.onSource != null) tr('Right-click to change how it looks', 'Clic derecho para cambiar cómo se ve'),
              ].join('\n'),
              excludeFromSemantics: true,
              waitDuration: const Duration(milliseconds: 600),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => t.open(context),
                  onSecondaryTapUp: (d) => menu(d.globalPosition),
                  onLongPressStart: touch ? (d) => menu(d.globalPosition) : null,
                  child: face,
                ),
              ),
            ),
          );
        },
      );

  Widget _tick(RefThing t, Widget child) => Semantics(
        checked: t.part >= 1,
        label: t.name,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            final task = AppState.instance.tasks[t.id];
            if (task == null) return;
            haptic(task.isOpen);
            AppState.instance.setStage(task, task.isOpen ? 2 : 0);
          },
          child: child,
        ),
      );

  Widget _small(BuildContext context, RefThing t, String label) {
    if (kind == 'book') return Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: RefFace(t, width: 30, height: 38));
    final done = kind == 'task' && t.part >= 1;
    final art = kind == 'task'
        ? _tick(t, Padding(padding: const EdgeInsets.fromLTRB(1, 4, 7, 4), child: CheckMark(done, size: 16)))
        : Padding(padding: const EdgeInsets.only(left: 1, right: 6), child: t.pictured ? RefFace(t, width: 42, height: 28) : RefFace(t, width: 21, height: 21));
    return Text.rich(TextSpan(children: [
      WidgetSpan(alignment: PlaceholderAlignment.middle, child: art),
      TextSpan(text: label, style: style.copyWith(fontWeight: kind == 'task' ? null : FontWeight.w600, color: done ? C.faint : null, decoration: done ? TextDecoration.lineThrough : null, decorationColor: C.faint)),
      if (t.fact.isNotEmpty) TextSpan(text: '  ${t.fact}', style: style.copyWith(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: _late(t) ? pigment(C.red) : C.faint)),
    ]));
  }

  bool _late(RefThing t) {
    final due = kind == 'task' ? AppState.instance.tasks[t.id]?.due : null;
    return due != null && t.part < 1 && due.isBefore(DateUtils.dateOnly(DateTime.now()));
  }

  Widget _big(BuildContext context, RefThing t, String label) {
    if (kind == 'book') {
      return Padding(padding: const EdgeInsets.only(right: Sp.lg, top: Sp.xs, bottom: Sp.xs), child: RefFace(t, width: 92, height: 122));
    }
    final words = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text, height: 1.25)),
      if (t.folder.isNotEmpty && label != t.folder) Text(t.folder, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint, height: 1.5)),
      if (t.fact.isNotEmpty) Text(t.fact, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: _late(t) ? pigment(C.red) : C.text2, height: 1.6)),
    ]);
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, Sp.xs, Sp.md, Sp.xs),
      child: Container(
        width: 268,
        padding: EdgeInsets.all(t.pictured ? Sp.sm : Sp.md),
        decoration: BoxDecoration(color: C.fill, borderRadius: BorderRadius.circular(R.lg)),
        child: t.pictured
            ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                RefFace(t, width: 252, height: 142),
                Padding(padding: const EdgeInsets.fromLTRB(Sp.xs, Sp.sm, Sp.xs, 2), child: words),
              ])
            : Row(children: [
                kind == 'task' ? _tick(t, RefFace(t, width: 64, height: 64)) : RefFace(t, width: 64, height: 64),
                const SizedBox(width: Sp.md),
                Expanded(child: words),
              ]),
      ),
    );
  }
}

class _Gone extends StatelessWidget {
  const _Gone({required this.kind, required this.title, required this.big, required this.style});
  final String kind, title;
  final bool big;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final note = tr('no longer here', 'ya no está');
    if (big) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(0, Sp.xs, Sp.md, Sp.xs),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.md),
          decoration: BoxDecoration(color: C.fill, borderRadius: BorderRadius.circular(R.lg)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(refKindOf(kind)?.icon ?? Ic.link, size: 16, color: C.dim),
            const SizedBox(width: Sp.sm),
            Flexible(child: Text('$title · $note', style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint))),
          ]),
        ),
      );
    }
    return Tooltip(
      message: '${refKindOf(kind)?.label ?? ''} · $note',
      child: Text(title, style: style.copyWith(color: C.muted)),
    );
  }
}

class NoteTimers extends ChangeNotifier {
  NoteTimers._();
  static final instance = NoteTimers._();
  final _ends = <int, DateTime>{};
  Timer? _tick;

  int? left(int minutes) {
    final e = _ends[minutes];
    return e == null ? null : max(0, (e.difference(DateTime.now()).inMilliseconds / 1000).ceil());
  }

  void toggle(int minutes) {
    _ends.containsKey(minutes) ? _ends.remove(minutes) : _ends[minutes] = DateTime.now().add(Duration(minutes: minutes));
    _run();
    notifyListeners();
  }

  void _run() {
    _tick?.cancel();
    _tick = null;
    if (_ends.isEmpty) return;
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      for (final m in _ends.keys.toList()) {
        if (left(m) != 0) continue;
        _ends.remove(m);
        haptic(true);
        SystemSound.play(SystemSoundType.alert);
      }
      if (_ends.isEmpty) _run();
      notifyListeners();
    });
  }
}

class NoteTimer extends StatelessWidget {
  const NoteTimer({super.key, required this.minutes, required this.style});
  final int minutes;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: NoteTimers.instance,
        builder: (context, _) {
          final left = NoteTimers.instance.left(minutes), on = left != null;
          final text = on ? '${left ~/ 60}:${'${left % 60}'.padLeft(2, '0')}' : '$minutes min';
          return Semantics(
            button: true,
            label: on ? tr('Timer, $text left. Tap to stop', 'Temporizador, quedan $text. Toca para pararlo') : tr('Start a $minutes minute timer', 'Empezar un temporizador de $minutes minutos'),
            excludeSemantics: true,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  haptic();
                  NoteTimers.instance.toggle(minutes);
                },
                child: Text.rich(TextSpan(children: [
                  WidgetSpan(alignment: PlaceholderAlignment.middle, child: Padding(padding: const EdgeInsets.only(right: 5), child: Icon(on ? Ic.x : Ic.timer, size: 15, color: on ? C.text2 : C.faint))),
                  TextSpan(text: text, style: style.copyWith(fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()])),
                ])),
              ),
            ),
          );
        },
      );
}

class NoteProgress extends StatelessWidget {
  const NoteProgress({super.key, required this.percent, required this.style, this.index});
  final int percent;
  final int? index;
  final TextStyle style;

  static const width = 132.0;

  @override
  Widget build(BuildContext context) {
    final p = percent.clamp(0, 100), scope = RefScope.of(context), i = index;
    final can = scope?.onSource != null && i != null;
    void set(double x) {
      final to = ((x / width * 20).round() * 5).clamp(0, 100);
      if (to == p) return;
      haptic();
      scope!.onSource!(withRefId(scope.source, i!, '$to', '$to %'), null);
    }

    return Semantics(
      slider: can,
      value: '$p %',
      increasedValue: can ? '${min(100, p + 5)} %' : null,
      decreasedValue: can ? '${max(0, p - 5)} %' : null,
      onIncrease: can ? () => set((p + 5) / 100 * width) : null,
      onDecrease: can ? () => set((p - 5) / 100 * width) : null,
      excludeSemantics: true,
      child: Text.rich(TextSpan(children: [
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: MouseRegion(
            cursor: can ? SystemMouseCursors.click : MouseCursor.defer,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: can ? (d) => set(d.localPosition.dx) : null,
              child: Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: SizedBox(width: width, height: 10, child: CustomPaint(painter: _BarPainter(p / 100, Color.lerp(pigment(C.amber), pigment(C.green), p / 100)!, C.light)))),
            ),
          ),
        ),
        TextSpan(text: '  $p %', style: style.copyWith(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text2, fontFeatures: const [FontFeature.tabularFigures()])),
      ])),
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.part, this.tone, this.light);
  final double part;
  final Color tone;
  final bool light;

  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.height / 2)), Paint()..color = C.s7);
    if (part > 0) paintDab(canvas, Rect.fromLTWH(0, 0, max(s.height, s.width * part), s.height), tone, 11, across: true, radius: s.height / 2);
  }

  @override
  bool shouldRepaint(_BarPainter o) => o.part != part || o.tone != tone || o.light != light;
}
