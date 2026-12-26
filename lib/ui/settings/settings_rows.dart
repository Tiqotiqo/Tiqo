part of 'settings_view.dart';

class _Page extends StatelessWidget {
  const _Page({super.key, required this.scroll, required this.title, required this.sub, required this.child, this.preview, this.onBack, this.side = true, this.room = _text});
  final ScrollController scroll;
  final String title;
  final String sub;
  final Widget child;
  final Widget? preview;
  final VoidCallback? onBack;

  final bool side;

  final double room;

  static const _text = 680.0;
  static const _show = 336.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final beside = room == _text && c.maxWidth >= 960;
        final width = min(c.maxWidth, _text + _show + Sp.x2 + Sp.x2 * 2);
        final p = preview;
        final head = Padding(
          padding: const EdgeInsets.fromLTRB(Sp.x2, Sp.xl, Sp.x2, Sp.md),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (onBack != null) ...[IconBtn(Ic.chevronLeft, tip: tr('Back', 'Atrás'), size: 36, fill: C.s4, onTap: onBack), const SizedBox(width: Sp.md)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -1, height: 1.15)),
                const SizedBox(height: 3),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500)),
              ]),
            ),
          ]),
        );
        final list = EdgeFade(
          top: 28,
          bottom: 40,
          child: SingleChildScrollView(
            controller: scroll,
            padding: EdgeInsets.fromLTRB(Sp.x2, Sp.md, beside ? Sp.lg : Sp.x2, Sp.x3 * 2),
            child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: room),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (p != null && !beside && side) ...[Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: p)), const SizedBox(height: Sp.xl)],
                  child,
                ]),
              ),
            ),
          ),
        );
        return Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: beside ? width : min(c.maxWidth, room + Sp.x2 * 2),
            child: Entrance(
              offset: 6,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                head,
                Expanded(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: list),
                    if (beside)
                      SizedBox(
                        width: _show + Sp.x2,
                        child: p == null
                            ? null
                            : EdgeFade(
                                top: 20,
                                bottom: 28,
                                child: SingleChildScrollView(primary: false, padding: const EdgeInsets.fromLTRB(0, Sp.md, Sp.x2, Sp.xl), child: p),
                              ),
                      ),
                  ]),
                ),
              ]),
            ),
          ),
        );
      });
}

class _SecTab extends StatelessWidget {
  const _SecTab(this.sec, {required this.on, required this.onTap, this.hits});
  final _Sec sec;
  final bool on;
  final int? hits;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: AnimatedOpacity(
          duration: Mo.fast,
          opacity: hits == 0 ? .4 : 1,
          child: Hover(
            onTap: onTap,
            on: on,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            builder: (h) => SizedBox(
              height: MediaQuery.sizeOf(context).width < 600 ? Sp.x3 : 34,
              child: Row(children: [
                Icon(sec.icon, size: 16, color: on || h ? C.text : C.faint),
                const SizedBox(width: 10),
                Expanded(child: Text(sec.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: on ? FontWeight.w600 : FontWeight.w500, color: on ? C.text : C.text2))),
                if ((hits ?? 0) > 0) Text('$hits', style: TextStyle(fontSize: Fs.xs, color: C.muted, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        ),
      );
}

class _NoHits extends StatelessWidget {
  const _NoHits();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: Sp.x3),
        child: EmptyState(icon: Ic.search, title: tr('Nothing here', 'Nada por aquí'), subtitle: tr('Try another word: "PIN", "week", "reminder"…', 'Prueba con otra palabra: «PIN», «semana», «aviso»…')),
      );
}

Widget _card(BuildContext context, List<Widget> children) => ClipRRect(
      borderRadius: BorderRadius.circular(MediaQuery.sizeOf(context).width < 600 ? M.radius : R.lg),
      child: ColoredBox(
        color: MediaQuery.sizeOf(context).width < 600 ? M.card : C.s3,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      ),
    );

Widget _sep({double left = Sp.lg}) => Padding(padding: EdgeInsets.only(left: left, right: Sp.lg), child: SizedBox(height: 1, child: ColoredBox(color: C.lineSoft)));

class _Groups extends StatelessWidget {
  const _Groups({required this.items, required this.row, required this.first});
  final List<_It> items;
  final Widget Function(_It) row;

  final bool first;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 560;
        final groups = <(String?, List<_It>)>[];
        for (final it in items) {
          if (groups.isEmpty || (it.group != null && it.group != groups.last.$1)) groups.add((it.group, []));
          groups.last.$2.add(it);
        }
        if (items.firstOrNull?.control is _Keys) return _keys(context, groups, (c.maxWidth / 320).floor().clamp(1, 3));
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (gi, (name, list)) in groups.indexed) ...[
            if (name != null)
              Padding(
                padding: EdgeInsets.only(top: gi == 0 && first ? 0 : Sp.xl, bottom: Sp.sm),
                child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.muted)),
              )
            else if (gi > 0)
              const SizedBox(height: Sp.lg),
            if (wide && list.length > 3 && list.every((i) => i.icon != null)) _grid(list) else _card(context, _rows(list)),
          ],
        ]);
      });

  Widget _grid(List<_It> list) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < list.length; i += 2) ...[
          if (i > 0) const SizedBox(height: Sp.sm),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: _InCard(child: row(list[i]))),
              if (i + 1 < list.length) ...[const SizedBox(width: Sp.sm), Expanded(child: _InCard(child: row(list[i + 1])))],
            ]),
          ),
        ],
      ]);

  Widget _keys(BuildContext context, List<(String?, List<_It>)> groups, int n) {
    final cols = List.generate(n, (_) => <(String?, List<_It>)>[]), tall = List.filled(n, 0);
    for (final g in groups) {
      final i = tall.indexOf(tall.reduce(min));
      cols[i].add(g);
      tall[i] += g.$2.length + 2;
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (i, col) in cols.indexed) ...[
        if (i > 0) const SizedBox(width: Sp.lg),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (gi, (name, list)) in col.indexed) ...[
              Padding(
                padding: EdgeInsets.only(top: gi == 0 ? 0 : Sp.xl, bottom: Sp.sm),
                child: Text(name ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.muted)),
              ),
              _card(context, [for (final (k, it) in list.indexed) ...[if (k > 0) _sep(), row(it)]]),
            ],
          ]),
        ),
      ],
    ]);
  }

  List<Widget> _rows(List<_It> list) {
    final out = <Widget>[];
    for (final (i, it) in list.indexed) {
      if (i > 0) out.add(_sep(left: it.icon != null ? 48 : Sp.lg));
      out.add(row(it));
    }
    return out;
  }
}

class _InCard extends InheritedWidget {
  const _InCard({required super.child});

  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_InCard>() != null;

  @override
  bool updateShouldNotify(_InCard old) => false;
}

class _Keys extends StatelessWidget {
  const _Keys(this.keys);
  final String keys;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (final (i, k) in keys.split(' ').where((x) => x.isNotEmpty).indexed) ...[if (i > 0) const SizedBox(width: Sp.xs), Kbd(k)],
      ]);
}

class _Hits extends StatelessWidget {
  const _Hits({required this.items, required this.q, required this.onOpen});
  final List<_It> items;
  final String q;
  final void Function(_It) onOpen;

  List<TextSpan> _mark(String t) {
    final i = _SettingsViewState._fold(t).indexOf(_SettingsViewState._fold(q));
    if (i < 0) return [TextSpan(text: t)];
    return [
      TextSpan(text: t.substring(0, i)),
      TextSpan(text: t.substring(i, i + q.length), style: TextStyle(color: C.text, fontWeight: FontWeight.w700)),
      TextSpan(text: t.substring(i + q.length)),
    ];
  }

  @override
  Widget build(BuildContext context) => _card(context, [
        for (final (i, it) in items.indexed) ...[
          if (i > 0) _sep(left: 48),
          Hover(
            onTap: () => onOpen(it),
            r: 0,
            padding: const EdgeInsets.symmetric(horizontal: Sp.lg, vertical: Sp.md),
            builder: (h) => Row(children: [
              Icon(it.icon ?? _secs.firstWhere((x) => x.id == it.sec).icon, size: 18, color: h ? C.text : C.faint),
              const SizedBox(width: Sp.md + 2),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text.rich(TextSpan(children: _mark(it.title.isEmpty ? 'Tiqotiqo' : it.title)), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.text2)),
                  const SizedBox(height: 2),
                  Text([_secs.firstWhere((x) => x.id == it.sec).name, if (it.control is _Keys) ?it.group].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: C.faint)),
                ]),
              ),
              const SizedBox(width: Sp.md),
              if (it.control case final Widget it when it is _Switch || it is _Keys)
                it
              else ...[
                if (_valueOf(it.control) case final v?)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 140),
                    child: Text(v, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)),
                  ),
                const SizedBox(width: Sp.sm),
                const _Chevron(),
              ],
            ]),
          ),
        ],
      ]);
}

String? _valueOf(Widget? c) => switch (c) {
      final _Select x => x.label,
      final _Seg x => x.label,
      final _Steps x => x.fmt == null ? '${(x.value * 100).round()} %' : x.fmt!(x.value),
      final _Slide x => x.fmt == null ? '${(x.value * 100).round()} %' : x.fmt!(x.value),
      final _Thumbs x => x.children.whereType<_Thumb>().where((t) => t.on).firstOrNull?.label,
      _ => null,
    };

final _spot = ValueNotifier<String?>(null);

class _Row extends StatelessWidget {
  const _Row(this.it, {super.key, this.flash = false});
  final _It it;
  final bool flash;

  static bool _fitsBeside(BuildContext context, String title, double w) {
    final tp = TextPainter(
      text: TextSpan(text: title, style: DefaultTextStyle.of(context).style.merge(const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500))),
      textDirection: ui.TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final ok = tp.width <= w;
    tp.dispose();
    return ok;
  }

  @override
  Widget build(BuildContext context) {
    final text = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(it.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.text, height: 1.3)),
      if (it.sub != null) ...[
        const SizedBox(height: 2),
        Text(it.sub!, maxLines: it.icon != null ? 2 : null, overflow: it.icon != null ? TextOverflow.ellipsis : null, style: TextStyle(fontSize: Fs.sm, color: C.faint, height: 1.4)),
      ],
    ]);
    final own = it.control;
    final Widget body;
    if (own is _Keys) {
      body = Padding(
        padding: const EdgeInsets.symmetric(horizontal: Sp.md + 2, vertical: Sp.sm - 1),
        child: Row(children: [
          Expanded(child: Text(it.title, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text2, height: 1.3))),
          const SizedBox(width: Sp.md),
          own,
        ]),
      );
    } else if (it.icon != null) {
      body = Padding(
        padding: const EdgeInsets.symmetric(horizontal: Sp.lg, vertical: Sp.md),
        child: Row(children: [
          Icon(it.icon, size: 18, color: C.muted),
          const SizedBox(width: Sp.md + 2),
          Expanded(child: text),
          if (own != null) ...[const SizedBox(width: Sp.md), own],
        ]),
      );
    } else {
      body = LayoutBuilder(builder: (context, c) {
      final inner = c.maxWidth - Sp.lg * 2;
      final wide = inner >= 480;
      Widget? control = it.control;
      const pad = EdgeInsets.symmetric(horizontal: Sp.lg, vertical: 14);
      if (it.bare) return control!;
      if (it.title.isEmpty && control != null) return Padding(padding: const EdgeInsets.all(Sp.lg), child: control);
      final long = control is _Slide || control is _Steps || control is _Seg;
      final stack = control != null && (it.block || (!wide && long) || (!wide && control is! _Switch && control is! _Chevron && !_fitsBeside(context, it.title, inner * .54)));
      if (stack) {
        if (control is _Slide) control = control.stretched();
        return Padding(
          padding: pad,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [text, const SizedBox(height: Sp.md), it.block ? control : Align(alignment: Alignment.centerLeft, child: control)]),
        );
      }
      return Padding(
        padding: pad,
        child: Row(children: [
          Expanded(child: text),
          if (it.tail != null) ...[const SizedBox(width: Sp.md), it.tail!],
          if (control != null) ...[
            const SizedBox(width: Sp.lg),
            ConstrainedBox(constraints: BoxConstraints(maxWidth: inner * (wide ? .52 : .46)), child: control),
          ],
        ]),
      );
    });
    }
    final control = it.control, card = _InCard.of(context);
    final tap = it.onTap ?? (control is _Switch ? () => control.onChanged(!control.value) : null);
    return MouseRegion(
      onEnter: it.spot == null ? null : (_) => _spot.value = it.spot,
      onExit: it.spot == null ? null : (_) {
        if (_spot.value == it.spot) _spot.value = null;
      },
      child: RepaintBoundary(
        child: AnimatedContainer(
          duration: flash ? Mo.fast : Mo.panel * 2,
          curve: Mo.ease,
          decoration: sqBox(color: flash ? C.s7 : (card ? C.s3 : C.s7.withValues(alpha: 0)), r: card ? R.md : 0),
          child: tap == null ? body : MergeSemantics(child: Semantics(button: control is! _Switch, child: Hover(onTap: tap, r: card ? R.md : 0, hoverColor: card ? C.hover : C.lineSoft, builder: (_) => body))),
        ),
      ),
    );
  }
}

class _Steps extends StatefulWidget {
  const _Steps({required this.value, required this.values, required this.onChanged, this.fmt, this.enabled = true});
  final double value;
  final List<double> values;
  final ValueChanged<double> onChanged;
  final String Function(double)? fmt;
  final bool enabled;

  @override
  State<_Steps> createState() => _StepsState();
}

class _StepsState extends State<_Steps> {
  int? _drag;

  int get _at {
    final v = widget.value;
    var best = 0;
    for (var i = 1; i < widget.values.length; i++) {
      if ((widget.values[i] - v).abs() < (widget.values[best] - v).abs()) best = i;
    }
    return best;
  }

  void _set(int i) {
    final n = i.clamp(0, widget.values.length - 1);
    if (widget.values[n] == widget.value) return;
    haptic();
    widget.onChanged(widget.values[n]);
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.values.length;
    final i = _drag ?? _at;
    const pitch = 14.0;
    final shown = _drag == null ? widget.value : widget.values[i];
    final label = widget.fmt?.call(shown) ?? '${(shown * 100).round()} %';
    int at(double x) => (x / pitch).floor().clamp(0, n - 1);
    final dots = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (d) => _set(at(d.localPosition.dx)),
      onHorizontalDragStart: (d) => setState(() => _drag = at(d.localPosition.dx)),
      onHorizontalDragUpdate: (d) => setState(() => _drag = at(d.localPosition.dx)),
      onHorizontalDragEnd: (_) {
        final to = _drag;
        setState(() => _drag = null);
        if (to != null) _set(to);
      },
      onHorizontalDragCancel: () => setState(() => _drag = null),
      child: SizedBox(
        height: 32,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var k = 0; k < n; k++)
            SizedBox(
              width: pitch,
              child: Center(
                child: AnimatedContainer(
                  duration: Mo.base,
                  curve: Mo.enter,
                  width: k == i ? 11 : 5,
                  height: k == i ? 11 : 5,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: k == i ? C.text : (k < i ? C.muted : C.ghost)),
                ),
              ),
            ),
        ]),
      ),
    );
    return Semantics(
      slider: true,
      value: label,
      child: AnimatedOpacity(
        duration: Mo.fast,
        opacity: widget.enabled ? 1 : .35,
        child: IgnorePointer(
          ignoring: !widget.enabled,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
              IconBtn(Ic.minus, size: 28, iconSize: 14, tip: tr('Less', 'Menos'), onTap: i == 0 ? null : () => _set(_at - 1)),
              MouseRegion(cursor: SystemMouseCursors.click, child: dots),
              IconBtn(Ic.plus, size: 28, iconSize: 14, tip: tr('More', 'Más'), onTap: i == n - 1 ? null : () => _set(_at + 1)),
            ]))),
            const SizedBox(width: Sp.xs),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 48),
              child: Text(label, maxLines: 1, softWrap: false, textAlign: TextAlign.end, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text2, fontFeatures: [ui.FontFeature.tabularFigures()])),
            ),
          ]),
        ),
      ),
    );
  }
}

String _strengthName(double v) => v <= .1
    ? tr('Hint', 'Toque')
    : v < .4
        ? tr('Soft', 'Suave')
        : v < .6
            ? tr('Half', 'Medio')
            : v < .9
                ? tr('Lively', 'Vivo')
                : tr('Full', 'Entero');

class _TagDots extends StatelessWidget {
  const _TagDots(this.s);
  final AppState s;

  @override
  Widget build(BuildContext context) {
    final tags = s.allTags;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (final t in tags.take(6)) Container(width: 7, height: 7, margin: const EdgeInsets.only(right: 4), decoration: BoxDecoration(color: tagColor(t), shape: BoxShape.circle)),
      const SizedBox(width: Sp.xs),
      _Tally(tags.length),
    ]);
  }
}

class _Tally extends StatelessWidget {
  const _Tally(this.n);
  final int n;

  @override
  Widget build(BuildContext context) => Text('$n', style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted, fontFeatures: [ui.FontFeature.tabularFigures()]));
}

class BackupStrip extends StatefulWidget {
  const BackupStrip({super.key});

  @override
  State<BackupStrip> createState() => _BackupStripState();
}

class _BackupStripState extends State<BackupStrip> {
  List<(String, DateTime, int)> _all = const [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l = await AutoBackup.list();
    if (mounted) setState(() => _all = l);
  }

  Future<void> _now() async {
    setState(() => _busy = true);
    final r = await AutoBackup.runNow();
    await _load();
    if (!mounted) return;
    setState(() => _busy = false);
    toast(context, r == null ? tr('Couldn\'t make the backup', 'No se pudo hacer la copia') : tr('Backup done', 'Copia hecha'), bad: r == null);
  }

  Future<void> _restore() async {
    final now = DateTime.now();
    final pick = await pickOneSq<int>(context, tr('Restore a copy', 'Recuperar una copia'), [
      for (final (i, b) in _all.indexed) PickOpt(i, '${fmtDay(b.$2, now)} · ${fmtTime(b.$2)}', sub: b.$3 >= 1 << 20 ? '${(b.$3 / (1 << 20)).toStringAsFixed(1)} MB' : '${max(1, b.$3 >> 10)} KB', icon: Ic.archive),
    ]);
    if (pick == null || !mounted) return;
    final ok = await confirmSq(context, tr('Restore this copy?', '¿Recuperar esta copia?'), tr('It joins what you have now. If something is in both, the copy wins, settings included. How it is right now is saved first.', 'Se une con lo que tienes ahora. Si algo está en los dos sitios, gana lo de la copia, también en los ajustes. Antes se guarda cómo está ahora mismo.'), ok: tr('Restore', 'Recuperar'));
    if (!ok || !mounted) return;
    try {
      final bytes = await readFileBytes(_all[pick].$1);
      if (await AutoBackup.beforeImport() == null) throw const FormatException();
      final n = AppState.instance.importJson(utf8.decode(bytes!));
      if (mounted) toast(context, tr('$n items restored', '$n elementos recuperados'), undo: true);
    } catch (_) {
      if (mounted) toast(context, tr('That copy can\'t be read', 'Esa copia no se puede leer'), bad: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(DateTime.now());
    final has = {for (final b in _all) dateOnly(b.$2)};
    return Wrap(spacing: Sp.xl, runSpacing: Sp.md, crossAxisAlignment: WrapCrossAlignment.center, children: [
      Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 6; i >= 0; i--)
          Tooltip(
            message: fmtDay(addDays(today, -i), today),
            child: SizedBox(
              width: 26,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                AnimatedContainer(duration: Mo.base, width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, color: has.contains(addDays(today, -i)) ? C.text : C.s7)),
                const SizedBox(height: 6),
                Text(DateFormat('EEEEE', Lang.code).format(addDays(today, -i)).toUpperCase(), style: TextStyle(fontSize: Fs.micro, color: i == 0 ? C.text : C.dim, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
      ]),
      Row(mainAxisSize: MainAxisSize.min, children: [
        Btn(_busy ? tr('Backing up…', 'Copiando…') : tr('Back up now', 'Hacer ahora'), icon: Ic.archive, dense: true, onTap: _busy ? null : _now),
        const SizedBox(width: Sp.xs),
        Btn(tr('Restore…', 'Recuperar…'), icon: Ic.rotateCcw, dense: true, ghost: true, onTap: _all.isEmpty ? null : _restore),
        if (isDesktop) ...[const SizedBox(width: Sp.xs), IconBtn(Ic.folder, size: 28, iconSize: 15, tip: tr('Open folder', 'Abrir carpeta'), onTap: AutoBackup.openFolder)],
      ]),
    ]);
  }
}

class _Chevron extends StatelessWidget {
  const _Chevron();
  @override
  Widget build(BuildContext context) => Icon(Ic.chevronRight, size: 16, color: C.faint);
}

class _Out extends StatelessWidget {
  const _Out();
  @override
  Widget build(BuildContext context) => Icon(Ic.arrowUpRight, size: 16, color: C.faint);
}

class _Switch extends StatelessWidget {
  const _Switch(this.value, this.onChanged);
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Toggle(value, onChanged);
}

class _Slide extends StatelessWidget {
  const _Slide({required this.value, required this.min, required this.max, required this.onChanged, this.divisions, this.fmt, this.width = 250});
  final double width;

  _Slide stretched() => _Slide(value: value, min: min, max: max, onChanged: onChanged, divisions: divisions, fmt: fmt, width: double.infinity);
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final String Function(double)? fmt;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        child: Row(children: [
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(overlayShape: SliderComponentShape.noOverlay, showValueIndicator: ShowValueIndicator.never),
              child: Slider(value: value.clamp(min, max), min: min, max: max, divisions: divisions, onChanged: onChanged),
            ),
          ),
          const SizedBox(width: Sp.md),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 46),
            child: Text(fmt?.call(value) ?? (max <= 1 ? '${(value * 100).round()} %' : value.toStringAsFixed(1)),
                maxLines: 1, softWrap: false, textAlign: TextAlign.end, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text2, fontFeatures: [ui.FontFeature.tabularFigures()])),
          ),
        ]),
      );
}

class _Seg<T> extends StatelessWidget {
  const _Seg({required this.items, required this.value, required this.onChanged});
  final List<(T, String)> items;
  final T value;
  final ValueChanged<T> onChanged;

  String get label => items.firstWhere((e) => e.$1 == value, orElse: () => items.first).$2;

  @override
  Widget build(BuildContext context) {
    final longest = items.fold<int>(0, (m, e) => e.$2.length > m ? e.$2.length : m);
    final each = (longest * 7.5 + 26).clamp(40.0, 110.0);
    return SizedBox(
      width: each * items.length + 6,
      child: SegTabs<T>(dense: true, items: [for (final (v, l) in items) (v, l, null)], value: value, onChanged: onChanged),
    );
  }
}

class _Select<T> extends StatelessWidget {
  const _Select({required this.value, required this.items, required this.onChanged});
  final T value;
  final List<(T, String)> items;
  final ValueChanged<T> onChanged;

  String get label => items.firstWhere((e) => e.$1 == value, orElse: () => items.first).$2;

  @override
  Widget build(BuildContext context) {
    return Builder(builder: (bc) {
      return Hover(
        onTap: () async {
          final box = bc.findRenderObject() as RenderBox;
          final at = box.localToGlobal(Offset(0, box.size.height + 4));
          final v = await menuAt<T>(bc, at, [for (final (v, l) in items) MenuOpt(v, l, selected: v == value)]);
          if (v != null) onChanged(v);
        },
        color: C.s4,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        builder: (h) => SizedBox(
          height: 30,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text)),
            const SizedBox(width: 6),
            Icon(Ic.mExpandMoreRounded, size: 16, color: h ? C.text : C.faint),
          ]),
        ),
      );
    });
  }
}

class _Thumbs extends StatelessWidget {
  const _Thumbs({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final n = children.length;
        if (n <= 4 && c.maxWidth < n * 128 + (n - 1) * Sp.md) {
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < n; i++) ...[if (i > 0) const SizedBox(width: Sp.sm + 2), Expanded(child: children[i])],
          ]);
        }
        return Wrap(spacing: Sp.md, runSpacing: Sp.md, children: children);
      });
}

class _Thumb extends StatefulWidget {
  const _Thumb({required this.label, required this.on, required this.onTap, required this.child});
  final String label;
  final bool on;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_Thumb> createState() => _ThumbState();
}

class _ThumbState extends State<_Thumb> {
  bool _h = false;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: Pressable(
        onTap: w.onTap,
        child: SizedBox(
          width: 128,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AnimatedContainer(
              duration: Mo.fast,
              height: MediaQuery.sizeOf(context).width < 600 ? 56 : 80,
              decoration: sqBox(color: C.s1, r: R.md, border: w.on ? C.text2 : (_h ? C.lineStrong : C.line), bw: w.on ? 1.5 : 1),
              child: Stack(fit: StackFit.expand, children: [
                Padding(padding: const EdgeInsets.all(1.5), child: SqClip(r: R.md - 1.5, child: w.child)),
                if (w.on)
                  Positioned(
                    right: 6,
                    top: 6,
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(color: C.text, shape: BoxShape.circle),
                      child: Icon(Ic.mCheckRounded, size: 11, color: C.onPrimary),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: Sp.sm),
            Text(w.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: w.on ? C.text : C.muted)),
          ]),
        ),
      ),
    );
  }
}

class _MiniApp extends StatelessWidget {
  const _MiniApp({this.glass = false, this.bare = false});
  final bool bare;
  final bool glass;

  @override
  Widget build(BuildContext context) {
    Color tone(double o) => glass ? Colors.white.withValues(alpha: o) : C.veil(o);
    Widget bar(double w, [double o = .22]) => Container(width: w, height: 4, decoration: BoxDecoration(color: tone(o), borderRadius: BorderRadius.circular(2)));
    return Stack(fit: StackFit.expand, children: [
      if (glass)
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF3A3F55), Color(0xFF6B5A4A)],
            ),
          ),
        )
      else
        ColoredBox(color: C.bg),
      if (glass) ColoredBox(color: const Color(0xFF0B0B0D).withValues(alpha: .55)),
      if (!bare) Padding(
        padding: const EdgeInsets.all(6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(width: 10, child: Column(children: [for (var i = 0; i < 4; i++) Padding(padding: const EdgeInsets.only(bottom: 5), child: Container(width: 5, height: 5, decoration: BoxDecoration(color: tone(i == 0 ? .5 : .18), shape: BoxShape.circle)))])),
          const SizedBox(width: 4),
          Expanded(
            child: Container(
              decoration: BoxDecoration(color: glass ? Colors.white.withValues(alpha: .05) : C.s2, borderRadius: BorderRadius.circular(5), border: Border.all(color: C.line)),
              padding: const EdgeInsets.all(7),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                bar(34, .5),
                const SizedBox(height: 7),
                bar(56),
                const SizedBox(height: 4),
                bar(44),
                const SizedBox(height: 4),
                bar(50),
              ]),
            ),
          ),
        ]),
      ),
    ]);
  }
}

final Map<int, ui.Image> _thumbs = {};

class _SkyThumb extends StatefulWidget {
  const _SkyThumb(this.kind);
  final int kind;

  @override
  State<_SkyThumb> createState() => _SkyThumbState();
}

class _SkyThumbState extends State<_SkyThumb> {
  @override
  void initState() {
    super.initState();
    if (_thumbs[widget.kind] == null) _draw();
  }

  Future<void> _draw() async {
    final img = await Wallpaper.instance.renderSky(widget.kind, const Size(256, 160));
    if (img == null) return;
    _thumbs[widget.kind] = img;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final img = _thumbs[widget.kind];
    return img == null ? ColoredBox(color: C.s3) : RawImage(image: img, fit: BoxFit.cover);
  }
}

class _MiniLayout extends StatelessWidget {
  const _MiniLayout({required this.flat});
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final g = flat ? 0.0 : 3.0;
    final r = flat ? 0.0 : 4.0;
    Widget lines(int n) => Padding(
          padding: const EdgeInsets.all(6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < n; i++)
              Container(
                margin: const EdgeInsets.only(bottom: 4),
                width: i == 0 ? 22 : 14 + (i * 7) % 18,
                height: 3,
                decoration: BoxDecoration(color: C.veil(i == 0 ? .35 : .16), borderRadius: BorderRadius.circular(2)),
              ),
          ]),
        );
    BoxDecoration box(Color c) => BoxDecoration(
          color: c,
          borderRadius: BorderRadius.circular(r),
          border: flat ? null : Border.all(color: C.active),
        );
    return Container(
      color: kBackdrop,
      padding: EdgeInsets.fromLTRB(0, g + 2, g, g),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(width: 12),
        Expanded(flex: 3, child: Container(decoration: box(flat ? C.s3 : C.s1), child: lines(4))),
        SizedBox(width: g),
        Expanded(flex: 6, child: Container(decoration: box(C.s2), child: lines(5))),
        SizedBox(width: g),
        Expanded(flex: 3, child: Container(decoration: box(flat ? C.s3 : C.s1), child: lines(3))),
      ]),
    );
  }
}

class _Autostart extends StatefulWidget {
  const _Autostart();

  @override
  State<_Autostart> createState() => _AutostartState();
}

class _AutostartState extends State<_Autostart> {
  bool _on = false;

  @override
  void initState() {
    super.initState();
    NativeWindow.autostart().then((v) {
      if (mounted) setState(() => _on = v);
    });
  }

  @override
  Widget build(BuildContext context) => Toggle(_on, (v) async {
        setState(() => _on = v);
        final real = await NativeWindow.autostart(v);
        if (mounted) setState(() => _on = real);
      });
}
