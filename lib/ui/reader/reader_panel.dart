import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/native/win_native.dart' show isDesktop;
import '../common.dart';
import '../kit.dart';
import 'read_marks.dart';
import 'reader_kit.dart';
import 'reader_skin.dart';

enum PanelTab { chapters, marks, find }

class ReaderPanel extends StatefulWidget {
  const ReaderPanel({super.key, required this.ctl, required this.tab, required this.marks, required this.pageAt, required this.onGo, required this.onErase, required this.onExport, this.onClose, this.query = '', this.onQuery, this.comic = false});
  final ReaderCtl ctl;

  final bool comic;
  final PanelTab tab;
  final List<ReadMark> Function() marks;
  final int Function(double at) pageAt;
  final void Function(String place, {int? length}) onGo;
  final ValueChanged<ReadMark> onErase;
  final VoidCallback onExport;
  final VoidCallback? onClose;
  final String query;
  final ValueChanged<String>? onQuery;

  @override
  State<ReaderPanel> createState() => _ReaderPanelState();
}

class _ReaderPanelState extends State<ReaderPanel> {
  late var _tab = widget.tab;
  late final _q = TextEditingController(text: widget.query);
  final _list = ScrollController();
  final _here = GlobalKey();
  Timer? _wait;
  List<FindHit>? _hits;
  bool _jump = false;
  bool _busy = false;
  int _ask = 0;
  int? _ink;

  @override
  void initState() {
    super.initState();
    if (widget.ctl.found case (final q, final l) when q == widget.query) {
      _hits = l;
    } else if (widget.query.trim().length > 1) {
      _busy = true;
      _search(widget.query);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _showHere());
  }

  void _showHere() {
    final c = _here.currentContext;
    if (c != null) Scrollable.ensureVisible(c, alignment: .35);
  }

  @override
  void dispose() {
    _wait?.cancel();
    _q.dispose();
    _list.dispose();
    super.dispose();
  }

  void _typed(String t) {
    widget.onQuery?.call(t);
    _jump = false;
    _wait?.cancel();
    if (t.trim().length < 2) {
      _ask++;
      return setState(() {
        _hits = null;
        _busy = false;
      });
    }
    setState(() => _busy = true);
    _wait = Timer(const Duration(milliseconds: 260), () => _search(t));
  }

  void _first() {
    if (_hits case [final h, ...]) widget.onGo(h.place, length: h.length);
  }

  Future<void> _search(String t) async {
    final mine = ++_ask;
    final r = await widget.ctl.find?.call(t) ?? const <FindHit>[];
    if (!mounted || mine != _ask) return;
    widget.ctl.found = (t, r);
    setState(() {
      _hits = r;
      _busy = false;
    });
    if (_jump) _first();
    _jump = false;
  }

  Widget _say(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.x2, Sp.xl, Sp.xl),
        child: Text(t, textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint, height: 1.45)),
      );

  Widget _index() => ValueListenableBuilder(
        valueListenable: widget.ctl.outline,
        builder: (_, items, _) {
          if (items.isEmpty) return _say(tr('This file has no table of contents.', 'Este archivo no trae índice.'));
          final at = widget.ctl.now.value?.at ?? 0;
          var here = 0;
          for (var i = 0; i < items.length; i++) {
            if (items[i].at <= at + .0001) here = i;
          }
          return SingleChildScrollView(
            controller: _list,
            padding: const EdgeInsets.fromLTRB(Sp.sm, 0, Sp.sm, Sp.xl),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, o) in items.indexed)
                Hover(
                  key: i == here ? _here : null,
                  onTap: () => widget.onGo(o.place),
                  r: R.md,
                  on: i == here,
                  padding: EdgeInsets.fromLTRB(Sp.md + o.depth * Sp.lg, touchUI(context) ? 12 : 8, Sp.md, touchUI(context) ? 12 : 8),
                  builder: (h) => Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                    Expanded(
                      child: Text(o.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: o.depth == 0 ? Fs.md : Fs.sm, fontWeight: i == here ? FontWeight.w600 : FontWeight.w500, height: 1.35, color: i == here || h ? C.text : (o.depth == 0 ? C.text2 : C.muted))),
                    ),
                    const SizedBox(width: Sp.md),
                    Text('${widget.pageAt(o.at)}', style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
                  ]),
                ),
            ]),
          );
        },
      );

  Widget _marks() {
    final all = widget.marks();
    if (all.isEmpty && widget.comic) return _say(tr('Save a page with the ribbon at the top and it shows up here.', 'Guarda una página con la cinta de arriba y sale aquí.'));
    if (all.isEmpty) return _say(touchUI(context) ? tr('Press and hold on the text to highlight it. What you save shows up here.', 'Mantén pulsado el texto para subrayarlo. Lo que guardes sale aquí.') : tr('Drag over the text to highlight it. What you save shows up here.', 'Arrastra sobre el texto para subrayarlo. Lo que guardes sale aquí.'));
    final inks = {for (final m in all) if (!m.flag) m.ink}.toList()..sort();
    if (!inks.contains(_ink)) _ink = null;
    final l = [for (final m in all) if (_ink == null || (!m.flag && m.ink == _ink)) m];
    final lines = all.where((m) => !m.flag).length, flags = all.length - lines;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(Sp.xl, 0, Sp.lg, Sp.xs),
        child: SizedBox(
          height: touchUI(context) ? 40 : 30,
          child: Row(children: [
            Expanded(
              child: Text(
                [if (lines > 0) lines == 1 ? tr('1 highlight', '1 subrayado') : tr('$lines highlights', '$lines subrayados'), if (flags > 0) flags == 1 ? tr('1 bookmark', '1 marcador') : tr('$flags bookmarks', '$flags marcadores')].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint),
              ),
            ),
            if (inks.length > 1)
              for (final i in inks)
                Semantics(
                  button: true,
                  selected: _ink == i,
                  label: tr('Only this color', 'Solo este color'),
                  child: Pressable(
                    onTap: () => setState(() => _ink = _ink == i ? null : i),
                    child: SizedBox(
                      width: touchUI(context) ? 36 : 26,
                      height: double.infinity,
                      child: Center(
                        child: AnimatedOpacity(
                          opacity: _ink == null || _ink == i ? 1 : .3,
                          duration: Mo.fast,
                          child: Container(width: 14, height: 14, decoration: BoxDecoration(shape: BoxShape.circle, color: markInks[i.clamp(0, markInks.length - 1)])),
                        ),
                      ),
                    ),
                  ),
                ),
          ]),
        ),
      ),
      Expanded(child: EdgeFade(top: 20, bottom: 32, child: _markList(l))),
      if (lines > 0)
        Padding(
          padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.xs, Sp.lg, Sp.lg),
          child: Btn(tr('All to the book\'s note', 'Todo a la nota del libro'), icon: Ic.notebook, onTap: widget.onExport),
        ),
    ]);
  }

  Widget _markList(List<ReadMark> l) {
    return ListView.builder(
      controller: _list,
      padding: const EdgeInsets.fromLTRB(Sp.sm, 0, Sp.sm, Sp.xl),
      itemCount: l.length,
      itemBuilder: (_, i) {
        final m = l[i];
        return Hover(
          onTap: () => widget.onGo(m.page > 0 ? '${m.page}' : '${m.block}:${m.char}'),
          r: R.md,
          padding: const EdgeInsets.fromLTRB(Sp.md, Sp.md, Sp.xs, Sp.md),
          builder: (h) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (m.flag) Padding(padding: EdgeInsets.only(top: 1), child: Icon(IcF.bookmark, size: 14, color: C.text2)) else Container(width: 4, height: 34, margin: const EdgeInsets.only(left: 5, right: 5, top: 2), decoration: BoxDecoration(color: m.color, borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: Sp.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.text.replaceAll(RegExp(r'\s+'), ' '), maxLines: m.flag ? 1 : 4, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, height: 1.4, color: m.flag ? C.muted : C.text2)),
                if (m.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(m.note, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, height: 1.4, color: C.text))),
                if (m.chapter.isNotEmpty || m.page > 0) Padding(padding: const EdgeInsets.only(top: 4), child: Text([if (m.chapter.isNotEmpty) m.chapter, if (m.page > 0) tr('Page ${m.page}', 'Página ${m.page}')].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint))),
              ]),
            ),
            AnimatedOpacity(opacity: h || touchUI(context) ? 1 : 0, duration: Mo.fast, child: IconBtn(Ic.trash2, size: 28, iconSize: 15, tip: tr('Remove', 'Quitar'), onTap: () => setState(() => widget.onErase(m)))),
          ]),
        );
      },
    );
  }

  Widget _finder() {
    final l = _hits;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(Sp.lg, 0, Sp.lg, Sp.sm), child: Field(controller: _q, autofocus: true, icon: Ic.search, hint: tr('A word or a phrase', 'Una palabra o una frase'), onChanged: _typed, onSubmit: (_) => _busy ? _jump = true : _first())),
      if (_busy && l == null)
        const Padding(padding: EdgeInsets.all(Sp.xl), child: Center(child: BlockLoader.page()))
      else if (l == null)
        _say(tr('Accents and capitals don\'t matter.', 'Dan igual las tildes y las mayúsculas.'))
      else if (l.isEmpty)
        _say(tr('It isn\'t in this book.', 'No sale en este libro.'))
      else ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(Sp.lg + Sp.xs, Sp.xs, Sp.lg, Sp.xs),
          child: Text(l.length >= 200 ? tr('The first 200', 'Las 200 primeras') : (l.length == 1 ? tr('1 match', '1 vez') : tr('${l.length} matches', '${l.length} veces')), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
        ),
        Expanded(
          child: EdgeFade(
            top: 20,
            bottom: 40,
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(Sp.sm, 0, Sp.sm, Sp.xl),
              itemCount: l.length,
              itemBuilder: (_, i) => Hover(
                onTap: () => widget.onGo(l[i].place, length: l[i].length),
                r: R.md,
                padding: const EdgeInsets.all(Sp.md),
                builder: (_) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text.rich(
                    TextSpan(style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, height: 1.4, color: C.muted), children: [TextSpan(text: l[i].before), TextSpan(text: l[i].found, style: TextStyle(color: C.text, fontWeight: FontWeight.w700)), TextSpan(text: l[i].after)]),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (l[i].where.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: Text(l[i].where, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint))),
                ]),
              ),
            ),
          ),
        ),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.lg, Sp.lg, Sp.md),
          child: Row(children: [
            Expanded(
              child: SegTabs<PanelTab>(
                value: _tab,
                onChanged: (t) => setState(() => _tab = t),
                items: [(PanelTab.chapters, tr('Contents', 'Índice'), null), (PanelTab.marks, widget.comic ? tr('Bookmarks', 'Marcadores') : tr('Highlights', 'Subrayado'), null), if (!widget.comic) (PanelTab.find, tr('Search', 'Buscar'), null)],
              ),
            ),
            if (widget.onClose != null) ...[const SizedBox(width: Sp.sm), IconBtn(Ic.x, size: 32, tip: tr('Close', 'Cerrar'), onTap: widget.onClose)],
          ]),
        ),
        Expanded(
          child: switch (_tab) {
            PanelTab.chapters => EdgeFade(top: 20, bottom: 40, child: _index()),
            PanelTab.marks => _marks(),
            PanelTab.find => _finder(),
          },
        ),
      ]);
}

class TypePanel extends StatelessWidget {
  const TypePanel({super.key, required this.prefs, required this.pdf, required this.onChanged, this.onZoom, this.comic = false});
  final ReaderPrefs prefs;
  final bool pdf, comic;
  final ValueChanged<ReaderPrefs> onChanged;
  final ValueChanged<int>? onZoom;

  @override
  Widget build(BuildContext context) {
    final p = prefs;
    Widget label(String t) => Padding(padding: const EdgeInsets.only(top: Sp.lg, bottom: Sp.sm), child: Text(t, style: TextStyle(color: C.faint, fontSize: Fs.xs, fontWeight: FontWeight.w500)));
    Widget step(IconData i, String tip, VoidCallback? onTap) => Hover(
          onTap: onTap,
          r: R.pill,
          color: C.s7,
          scale: .95,
          builder: (_) => Semantics(button: true, label: tip, child: SizedBox(height: 40, width: 72, child: Icon(i, size: 18, color: onTap == null ? C.ghost : C.text))),
        );
    Widget flip(String t, bool on, ValueChanged<bool> set) => Row(children: [
          Expanded(child: Text(t, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text2))),
          Toggle(on, set),
        ]);
    return Padding(
      padding: const EdgeInsets.all(Sp.lg),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          for (final (i, t) in PaperTone.values.indexed) ...[
            if (i > 0) const SizedBox(width: Sp.sm),
            Expanded(child: _Sheet(tone: t, on: t == p.tone, onTap: () => onChanged(p.but(tone: t)))),
          ],
        ]),
        const SizedBox(height: Sp.md),
        Row(children: [
          Icon(Ic.moon, size: 17, color: C.muted),
          Expanded(
            child: Semantics(
              label: tr('Page brightness', 'Luz de la hoja'),
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(overlayShape: SliderComponentShape.noOverlay, showValueIndicator: ShowValueIndicator.never),
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.sm), child: Slider(value: 1 - p.dim, min: 1 - ReaderPrefs.maxDim, onChanged: (v) => onChanged(p.but(dim: 1 - v < .02 ? 0 : 1 - v)))),
              ),
            ),
          ),
          Icon(Ic.sun, size: 17, color: C.muted),
        ]),
        label(tr('How to read it', 'Cómo leerlo')),
        SegTabs<bool>(value: p.scroll, onChanged: (v) => onChanged(p.but(scroll: v)), items: [(false, tr('Open book', 'Libro abierto'), null), (true, tr('Top to bottom', 'Hacia abajo'), null)]),
        if (!p.scroll) ...[
          label(tr('Turning the page', 'Pasar página')),
          SegTabs<bool>(value: p.curl, onChanged: (v) => onChanged(p.but(curl: v)), items: [(true, tr('Turn', 'Hoja'), null), (false, tr('Slide', 'Deslizar'), null)]),
          if (comic) ...[
            label(tr('Direction', 'Sentido')),
            SegTabs<bool>(value: p.rtl, onChanged: (v) => onChanged(p.but(rtl: v)), items: [(false, tr('Left to right', 'De izquierda a derecha'), null), (true, tr('Manga', 'Manga'), null)]),
          ],
        ],
        if (pdf || comic) ...[
          label(tr('Zoom', 'Zoom')),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [step(Ic.minus, tr('Zoom out', 'Alejar'), () => onZoom?.call(-1)), step(Ic.plus, tr('Zoom in', 'Acercar'), () => onZoom?.call(1))]),
        ] else ...[
          label(tr('Size', 'Tamaño')),
          Row(children: [
            step(Ic.minus, tr('Smaller', 'Más pequeña'), p.size <= ReaderPrefs.minSize ? null : () => onChanged(p.but(size: p.size - 1))),
            Expanded(child: Text('${p.size.round()}', textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, fontFeatures: [FontFeature.tabularFigures()]))),
            step(Ic.plus, tr('Bigger', 'Más grande'), p.size >= ReaderPrefs.maxSize ? null : () => onChanged(p.but(size: p.size + 1))),
          ]),
          label(tr('Typeface', 'Letra')),
          Row(children: [
            for (final (i, (k, n)) in ReaderPrefs.fonts.indexed) ...[
              if (i > 0) const SizedBox(width: Sp.sm),
              Expanded(
                child: Hover(
                  onTap: () => onChanged(p.but(font: k)),
                  r: R.md,
                  color: p.font == k ? C.picked : C.s7,
                  scale: .96,
                  builder: (_) => SizedBox(
                    height: 58,
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text('Aa', textScaler: TextScaler.noScaling, style: p.but(font: k).face.copyWith(fontSize: 21, height: 1.15, fontWeight: FontWeight.w500, color: p.font == k ? C.text : C.text2)),
                      const SizedBox(height: 3),
                      Text(n, maxLines: 1, overflow: TextOverflow.ellipsis, textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15), style: TextStyle(fontSize: Fs.xxs, fontWeight: FontWeight.w500, height: 1.2, color: p.font == k ? C.text : C.muted)),
                    ]),
                  ),
                ),
              ),
            ],
          ]),
          label(tr('Line spacing', 'Espacio entre líneas')),
          SegTabs<int>(value: p.air, onChanged: (v) => onChanged(p.but(air: v)), items: [(0, tr('Tight', 'Junto'), null), (1, tr('Normal', 'Normal'), null), (2, tr('Airy', 'Amplio'), null)]),
          if (MediaQuery.sizeOf(context).width >= 600) ...[
            label(tr('Column', 'Columna')),
            SegTabs<int>(value: p.width, onChanged: (v) => onChanged(p.but(width: v)), items: [(0, tr('Narrow', 'Estrecha'), null), (1, tr('Normal', 'Normal'), null), (2, tr('Wide', 'Ancha'), null)]),
          ],
          const SizedBox(height: Sp.md),
          flip(tr('Justify the text', 'Justificar el texto'), p.justify, (v) => onChanged(p.but(justify: v))),
        ],
        if (!comic) ...[
          const SizedBox(height: Sp.md),
          flip(tr('Reading ruler', 'Regla de lectura'), p.ruler, (v) => onChanged(p.but(ruler: v))),
        ],
        if (isDesktop && !touchUI(context)) Padding(padding: const EdgeInsets.only(top: Sp.lg), child: Text(pdf || comic ? tr('Arrows and space move the page. Ctrl and the wheel, the zoom. V changes how you read it.', 'Flechas y espacio mueven la página. Ctrl y la rueda, el zoom. V cambia la forma de leerlo.') : tr('Arrows, space or the wheel turn the page, and so does pulling it by the edge. N changes the paper, R the ruler, V how you read it, G goes to a page.', 'Flechas, espacio o la rueda pasan página; también tirando de ella por el borde. N cambia el papel, R pone la regla, V cambia la forma de leerlo y G va a una página.'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint, height: 1.4))),
      ]),
    );
  }
}

class _Sheet extends StatelessWidget {
  const _Sheet({required this.tone, required this.on, required this.onTap});
  final PaperTone tone;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = ReaderSkin.of(tone);
    final name = toneName(tone);
    return Semantics(
      button: true,
      selected: on,
      label: name,
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        scale: .95,
        child: Column(children: [
          AnimatedContainer(
            duration: Mo.base,
            height: 58,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: s.page, borderRadius: BorderRadius.circular(R.md)),
            foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(R.md), border: Border.all(color: on ? C.text : C.lineStrong, width: on ? 2 : 1)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final (w, a) in const [(20.0, 1.0), (30.0, .55), (26.0, .55)]) Container(width: w, height: 3, margin: const EdgeInsets.symmetric(vertical: 2.5), decoration: BoxDecoration(color: s.ink.withValues(alpha: a), borderRadius: BorderRadius.circular(2))),
            ]),
          ),
          const SizedBox(height: 6),
          Text(name, maxLines: 1, style: TextStyle(fontSize: Fs.xs, fontWeight: on ? FontWeight.w600 : FontWeight.w500, color: on ? C.text : C.muted)),
        ]),
      ),
    );
  }
}
