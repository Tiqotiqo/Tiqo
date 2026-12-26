import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../kit.dart';

class NoteHistory extends ChangeNotifier {
  NoteHistory(this.body) : _now = _still(body.value) {
    body.addListener(_changed);
  }
  final TextEditingController body;
  TextEditingValue _now;
  final _back = <TextEditingValue>[], _next = <TextEditingValue>[];
  bool _busy = false, _sameTurn = false;
  int _way = 0, _typed = 0;
  DateTime _at = DateTime(0);

  bool get canUndo => _back.isNotEmpty;
  bool get canRedo => _next.isNotEmpty;

  static TextEditingValue _still(TextEditingValue v) => v.copyWith(composing: TextRange.empty);

  void _changed() {
    final v = _still(body.value);
    if (_busy) return;
    if (v.text == _now.text) {
      if (v.selection != _now.selection && !_sameTurn) _way = 0;
      _now = v;
      return;
    }
    if (!_joins(v)) {
      _back.add(_now);
      final most = (4000000 ~/ (v.text.length + 1)).clamp(20, 300);
      if (_back.length > most) _back.removeRange(0, _back.length - most);
    }
    _next.clear();
    _now = v;
    _sameTurn = true;
    scheduleMicrotask(() => _sameTurn = false);
    notifyListeners();
  }

  bool _joins(TextEditingValue v) {
    if (_sameTurn && _back.isNotEmpty) return true;
    final by = v.text.length - _now.text.length, at = DateTime.now(), way = by.abs() > 2 ? 0 : by.sign;
    final end = v.selection.isValid ? v.selection.baseOffset : 0;
    final last = by > 0 && end > 0 && end <= v.text.length ? v.text[end - 1] : '';
    final joins = way != 0 && way == _way && _back.isNotEmpty && at.difference(_at).inMilliseconds < 900 && last != '\n' && !(_typed > 24 && last == ' ');
    _way = way;
    _at = at;
    _typed = joins ? _typed + 1 : 0;
    return joins;
  }

  @visibleForTesting
  void runNextTurn() => _sameTurn = false;

  bool undo() => _go(_back, _next);
  bool redo() => _go(_next, _back);

  bool _go(List<TextEditingValue> from, List<TextEditingValue> to) {
    if (from.isEmpty) return false;
    to.add(_now);
    _now = from.removeLast();
    _way = 0;
    _busy = true;
    body.value = _now;
    _busy = false;
    notifyListeners();
    return true;
  }

  @override
  void dispose() {
    body.removeListener(_changed);
    super.dispose();
  }
}

class NoteSteps {
  const NoteSteps(this.history, this.undo, this.redo);
  final NoteHistory history;
  final bool Function() undo, redo;
}

class UndoRedoBtns extends StatelessWidget {
  const UndoRedoBtns(this.steps, {super.key});
  final ValueNotifier<NoteSteps?> steps;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<NoteSteps?>(
        valueListenable: steps,
        builder: (context, s, _) => s == null
            ? const SizedBox.shrink()
            : TextFieldTapRegion(
                child: ExcludeFocus(
                  child: ListenableBuilder(
                    listenable: s.history,
                    builder: (context, _) => Row(mainAxisSize: MainAxisSize.min, children: [
                      IconBtn(Ic.undo2, tip: tr('Undo (Ctrl Z)', 'Deshacer (Ctrl Z)'), iconSize: 16, size: 30, onTap: s.history.canUndo ? s.undo : null),
                      IconBtn(Ic.redo2, tip: tr('Redo (Ctrl Shift Z)', 'Rehacer (Ctrl Mayús Z)'), iconSize: 16, size: 30, onTap: s.history.canRedo ? s.redo : null),
                    ]),
                  ),
                ),
              ),
      );
}
