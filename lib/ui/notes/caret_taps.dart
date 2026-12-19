import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Flutter da por doble toque dos toques separados hasta 100 px, y recolocar el cursor deprisa
/// seleccionaba una palabra. Aquí el segundo toque solo cuenta como doble si cae junto al primero.
class CaretTaps extends StatefulWidget {
  const CaretTaps({super.key, required this.child});
  final Widget child;

  static const near = 28.0;

  @override
  State<CaretTaps> createState() => _CaretTapsState();
}

class _CaretTapsState extends State<CaretTaps> {
  Offset? _lastUp;
  Duration _lastUpAt = Duration.zero;
  PointerDownEvent? _down;
  bool _far = false;

  void _onDown(PointerDownEvent e) {
    if (e.kind != PointerDeviceKind.touch) return;
    final last = _lastUp;
    _down = e;
    _far = last != null && e.timeStamp - _lastUpAt < kDoubleTapTimeout && (e.position - last).distance > CaretTaps.near;
  }

  void _onUp(PointerUpEvent e) {
    final down = _down;
    _down = null;
    if (down == null || down.pointer != e.pointer) return;
    _lastUp = e.position;
    _lastUpAt = e.timeStamp;
    final tap = (e.position - down.position).distance < kTouchSlop && e.timeStamp - down.timeStamp < kLongPressTimeout;
    if (_far && tap) scheduleMicrotask(() => _placeCaret(e.position));
  }

  void _placeCaret(Offset at) {
    if (!mounted) return;
    final field = _editable(context);
    if (field == null || field.textEditingValue.selection.isCollapsed) return;
    final caret = TextSelection.fromPosition(field.renderEditable.getPositionForPoint(at));
    field.userUpdateTextEditingValue(field.textEditingValue.copyWith(selection: caret), SelectionChangedCause.tap);
    field.hideToolbar(false);
  }

  static EditableTextState? _editable(BuildContext context) {
    EditableTextState? found;
    void visit(Element e) {
      if (found != null) return;
      if (e is StatefulElement && e.state is EditableTextState) {
        found = e.state as EditableTextState;
      } else {
        e.visitChildren(visit);
      }
    }

    context.visitChildElements(visit);
    return found;
  }

  @override
  Widget build(BuildContext context) => Listener(onPointerDown: _onDown, onPointerUp: _onUp, child: widget.child);
}
