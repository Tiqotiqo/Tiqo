import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../logic/note_table.dart';
import '../kit.dart';
import 'note_md.dart';
import 'note_refs.dart' show SourceChange;
import 'notes_view.dart' show mdStyle;

final _blocky = RegExp(r'^\s*(([-+*]|\d+[.)])(\s|$)|#{1,6}(\s|$)|>|-{3,}|={3,}|```|~~~|\$\$|!\[\[)');

class NoteTable extends StatefulWidget {
  const NoteTable({super.key, required this.source, required this.data, required this.onSource, this.folder = '', this.trail = const {}});
  final String source;
  final NoteTableData data;
  final SourceChange onSource;
  final String folder;
  final Set<String> trail;

  @override
  State<NoteTable> createState() => _NoteTableState();
}

class _NoteTableState extends State<NoteTable> {
  late NoteTableData _t = widget.data;
  late String _own = widget.source;
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _across = ScrollController();
  (int, int)? _at;
  (int, int) _last = (0, 0);
  bool _hot = false;

  static const _minCol = 112.0;

  @override
  void initState() {
    super.initState();
    _focus.onKeyEvent = _key;
    _focus.addListener(() {
      if (!_focus.hasFocus && _at != null && mounted) setState(() => _at = null);
    });
  }

  @override
  void didUpdateWidget(NoteTable old) {
    super.didUpdateWidget(old);
    if (widget.source == _own) return;
    _own = widget.source;
    _t = widget.data;
    final at = _at;
    if (at == null) return;
    if (at.$1 >= _t.rows.length || at.$2 >= _t.cols) {
      _at = null;
    } else if (_text.text != _t.rows[at.$1][at.$2]) {
      _text.text = _t.rows[at.$1][at.$2];
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    _across.dispose();
    super.dispose();
  }

  void _emit([String? label]) {
    _own = _t.toString();
    widget.onSource(_own, label);
  }

  void _edit(int r, int c) {
    r = r.clamp(0, _t.rows.length - 1);
    c = c.clamp(0, _t.cols - 1);
    final s = _t.rows[r][c];
    setState(() {
      _at = _last = (r, c);
      _text.value = TextEditingValue(text: s, selection: TextSelection.collapsed(offset: s.length));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _at == null) return;
      _focus.requestFocus();
      final ctx = _focus.context;
      if (ctx != null) Scrollable.ensureVisible(ctx, duration: reduceMotion ? Duration.zero : Mo.base, curve: Mo.move, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
    });
  }

  void _step(int by) {
    final (r, c) = _at!;
    final i = r * _t.cols + c + by;
    if (i < 0) return;
    if (i >= _t.rows.length * _t.cols) {
      _t.addRow(_t.rows.length);
      _emit();
    }
    _edit(i ~/ _t.cols, i % _t.cols);
  }

  void _down() {
    final (r, c) = _at!;
    if (r == _t.rows.length - 1) {
      _t.addRow(r + 1);
      _emit();
    }
    _edit(r + 1, c);
  }

  KeyEventResult _key(FocusNode node, KeyEvent e) {
    final at = _at;
    if (at == null || e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey, hw = HardwareKeyboard.instance;
    final (r, c) = at;
    if (k == LogicalKeyboardKey.tab) {
      _step(hw.isShiftPressed ? -1 : 1);
    } else if ((k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter) && !hw.isShiftPressed) {
      _down();
    } else if (k == LogicalKeyboardKey.escape) {
      _focus.unfocus();
    } else if (hw.isAltPressed && k == LogicalKeyboardKey.arrowUp) {
      _moveRow(r, c, -1);
    } else if (hw.isAltPressed && k == LogicalKeyboardKey.arrowDown) {
      _moveRow(r, c, 1);
    } else if (hw.isAltPressed && k == LogicalKeyboardKey.arrowLeft) {
      _moveCol(r, c, -1);
    } else if (hw.isAltPressed && k == LogicalKeyboardKey.arrowRight) {
      _moveCol(r, c, 1);
    } else if (k == LogicalKeyboardKey.arrowUp && r > 0 && !_text.text.contains('\n')) {
      _edit(r - 1, c);
    } else if (k == LogicalKeyboardKey.arrowDown && r < _t.rows.length - 1 && !_text.text.contains('\n')) {
      _edit(r + 1, c);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _moveRow(int r, int c, int by) {
    if (!_t.canMoveRow(r, by)) return;
    _t.moveRow(r, by);
    _emit();
    _edit(r + by, c);
  }

  void _moveCol(int r, int c, int by) {
    if (!_t.canMoveCol(c, by)) return;
    _t.moveCol(c, by);
    _emit();
    _edit(r, c + by);
  }

  void _addRow(int at) {
    _t.addRow(at);
    _emit();
    _edit(at < 1 ? 1 : at, 0);
  }

  void _addCol(int at) {
    _t.addCol(at);
    _emit();
    _edit(0, at);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _across.hasClients && at == _t.cols - 1) _across.jumpTo(_across.position.maxScrollExtent);
    });
  }

  Future<void> _menu(Offset at, int r, int c) async {
    final t = _t;
    final pick = await menuAt<String>(context, at, [
      if (r > 0) MenuOpt('above', tr('Row above', 'Fila encima'), icon: Ic.plus),
      MenuOpt('below', tr('Row below', 'Fila debajo'), icon: Ic.plus),
      if (t.canMoveRow(r, -1)) MenuOpt('up', tr('Move row up', 'Subir fila'), icon: Ic.arrowUp, keys: 'Alt ↑'),
      if (t.canMoveRow(r, 1)) MenuOpt('down', tr('Move row down', 'Bajar fila'), icon: Ic.arrowDown, keys: 'Alt ↓'),
      MenuOpt('left', tr('Column before', 'Columna antes'), icon: Ic.plus, divider: true),
      MenuOpt('right', tr('Column after', 'Columna después'), icon: Ic.plus),
      if (t.canMoveCol(c, -1)) MenuOpt('back', tr('Move column left', 'Columna a la izquierda'), icon: Icons.arrow_back_rounded, keys: 'Alt ←'),
      if (t.canMoveCol(c, 1)) MenuOpt('on', tr('Move column right', 'Columna a la derecha'), icon: Icons.arrow_forward_rounded, keys: 'Alt →'),
      MenuOpt('align', tr('Align column', 'Alinear columna'), icon: Ic.alignLeft, children: [
        for (final (v, en, es, i) in [('left', 'Left', 'Izquierda', CellAlign.left), ('center', 'Center', 'Centro', CellAlign.center), ('right', 'Right', 'Derecha', CellAlign.right)])
          MenuOpt('align-$v', tr(en, es), selected: t.aligns[c] == i || (i == CellAlign.left && t.aligns[c] == CellAlign.none)),
      ]),
      if (t.canRemoveRow(r)) MenuOpt('delrow', tr('Delete row', 'Borrar fila'), icon: Ic.trash2, danger: true, divider: true),
      if (t.canRemoveCol(c)) MenuOpt('delcol', tr('Delete column', 'Borrar columna'), icon: Ic.trash2, danger: true, divider: !t.canRemoveRow(r)),
    ]);
    if (pick == null || !mounted || r >= _t.rows.length || c >= _t.cols) return;
    switch (pick) {
      case 'above':
        _addRow(r);
      case 'below':
        _addRow(r + 1);
      case 'up' || 'down':
        _moveRow(r, c, pick == 'up' ? -1 : 1);
      case 'left':
        _addCol(c);
      case 'right':
        _addCol(c + 1);
      case 'back' || 'on':
        _moveCol(r, c, pick == 'back' ? -1 : 1);
      case 'delrow':
        setState(() => _t.removeRow(r));
        _emit(tr('Row deleted', 'Fila borrada'));
      case 'delcol':
        setState(() => _t.removeCol(c));
        _emit(tr('Column deleted', 'Columna borrada'));
      default:
        setState(() => _t.aligns[c] = CellAlign.values.byName(pick.substring(6)));
        _emit();
    }
    _last = (_last.$1.clamp(0, _t.rows.length - 1), _last.$2.clamp(0, _t.cols - 1));
  }

  Widget _cell(BuildContext context, int r, int c, TextStyle style) {
    final here = _at == (r, c), text = _t.rows[r][c];
    final align = _t.aligns[c];
    final ta = switch (align) { CellAlign.center => TextAlign.center, CellAlign.right => TextAlign.right, _ => TextAlign.left };
    final child = here
        ? TextField(
            controller: _text,
            focusNode: _focus,
            maxLines: null,
            keyboardType: TextInputType.text,
            textInputAction: TextInputAction.next,
            onEditingComplete: () => _step(1),
            onChanged: (s) {
              _t.rows[r][c] = s;
              _emit();
            },
            textAlign: ta,
            style: style,
            strutStyle: StrutStyle.disabled,
            cursorColor: C.text,
            cursorWidth: 1.6,
            decoration: const InputDecoration(isCollapsed: true, filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, contentPadding: EdgeInsets.zero),
          )
        : text.trim().isEmpty
            ? Text(' ', style: style)
            : Align(
                alignment: switch (align) { CellAlign.center => Alignment.topCenter, CellAlign.right => Alignment.topRight, _ => Alignment.topLeft },
                heightFactor: 1,
                child: NoteMd(
                _blocky.hasMatch(text) ? '\u200B$text' : text,
                folder: widget.folder,
                trail: widget.trail,
                depth: 1,
                p: style,
                align: ta,
                onSource: (s, label) {
                  _t.rows[r][c] = s.replaceAll('\u200B', '');
                  _emit(label);
                },
              ));
    return MouseRegion(
      cursor: SystemMouseCursors.text,
      onEnter: (_) => _last = (r, c),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: here ? null : () => _edit(r, c),
        onSecondaryTapUp: (d) => _menu(d.globalPosition, r, c),
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(
            left: c == 0 ? -Sp.sm : 0,
            right: 0,
            top: 0,
            bottom: 0,
            child: AnimatedContainer(
              duration: Mo.fast,
              decoration: BoxDecoration(color: here ? C.hover : C.hover.withValues(alpha: 0), borderRadius: BorderRadius.circular(R.xs)),
            ),
          ),
          Padding(padding: EdgeInsets.fromLTRB(c == 0 ? 0 : Sp.sm, 9, Sp.sm, 9), child: child),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sheet = mdStyle(context), touch = touchUI(context);
    final open = _at != null;
    final bar = TextFieldTapRegion(
      child: Transform.translate(offset: const Offset(-Sp.sm, 0), child: Row(children: [
        _BarBtn(Ic.plus, tr('Row', 'Fila'), (_) => _addRow(_t.rows.length)),
        _BarBtn(Ic.plus, tr('Column', 'Columna'), (_) => _addCol(_t.cols)),
        _BarBtn(Ic.ellipsis, null, (at) => _menu(at, _last.$1, _last.$2), tip: tr('Row and column options', 'Opciones de fila y columna')),
      ])),
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hot = true),
      onExit: (_) => setState(() => _hot = false),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        LayoutBuilder(builder: (context, box) {
          final wide = _t.cols * _minCol;
          final table = Table(
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            border: TableBorder(horizontalInside: BorderSide(color: C.line)),
            children: [
              for (final (r, row) in _t.rows.indexed)
                TableRow(children: [for (var c = 0; c < row.length; c++) _cell(context, r, c, r == 0 ? sheet.tableHead! : sheet.tableBody!)]),
            ],
          );
          return wide > box.maxWidth
              ? SingleChildScrollView(controller: _across, scrollDirection: Axis.horizontal, child: SizedBox(width: wide, child: table))
              : table;
        }),
        if (touch)
          AnimatedSize(duration: reduceMotion ? Duration.zero : Mo.base, curve: Mo.settle, alignment: Alignment.topLeft, child: open ? bar : const SizedBox(width: double.infinity))
        else
          IgnorePointer(ignoring: !_hot && !open, child: AnimatedOpacity(opacity: _hot || open ? 1 : 0, duration: Mo.fast, child: bar)),
      ]),
    );
  }
}

class _BarBtn extends StatelessWidget {
  const _BarBtn(this.icon, this.label, this.onTap, {this.tip});
  final IconData icon;
  final String? label;
  final void Function(Offset at) onTap;
  final String? tip;

  @override
  Widget build(BuildContext context) {
    final touch = touchUI(context);
    return Semantics(
      button: true,
      label: tip ?? label,
      excludeSemantics: true,
      child: Hover(
        onTap: () {
          final box = context.findRenderObject()! as RenderBox;
          onTap(box.localToGlobal(Offset(0, box.size.height + 4)));
        },
        r: R.sm,
        padding: EdgeInsets.symmetric(horizontal: Sp.sm, vertical: touch ? 11 : 4),
        builder: (h) => Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: h ? C.text2 : C.faint),
          if (label != null) ...[
            const SizedBox(width: 5),
            Text(label!, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: h ? C.text2 : C.faint)),
          ],
        ]),
      ),
    );
  }
}
