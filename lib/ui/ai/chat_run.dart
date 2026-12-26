import 'package:flutter/foundation.dart';

import '../../app/lang.dart';
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../../logic/assistant.dart';
import '../../logic/net/net.dart';
import '../tiqo/tiqo_mind.dart' show tiqoAnswer;
import '../tiqo/tiqo_sense.dart';

class ChatRun extends ChangeNotifier {
  ChatRun._();
  static final instance = ChatRun._();

  final live = ValueNotifier<String>('');
  final trouble = ValueNotifier<String>('');
  ChatThread? thread;
  AgentTrace? trace;
  NetCancel? _cancel;

  ToolUndo? _undo;
  ChatMsg? _undoOf;

  bool get busy => thread != null;
  bool busyIn(ChatThread t) => thread == t;
  bool canUndo(ChatMsg m) => identical(_undoOf, m) && (_undo?.any ?? false) && _undo!.ready;

  bool undo() {
    final ok = _undo?.run() ?? false;
    _undo = null;
    _undoOf = null;
    notifyListeners();
    return ok;
  }

  void stop() => _cancel?.cancel();

  Future<void> start(ChatThread t, {ChatMsg? instead}) async {
    if (busy || t.msgs.isEmpty || t.msgs.last.role != 'user') return;
    final v = Vault.instance;
    thread = t;
    live.value = '';
    trouble.value = '';
    _undo = null;
    _undoOf = null;
    final tr0 = trace = AgentTrace()..addListener(notifyListeners);
    final cancel = _cancel = NetCancel();
    v.saveThread(t);
    notifyListeners();
    ChatMsg? out;
    try {
      if (aiReady(AppState.instance)) {
        await askAssistant(t.msgs, project: v.projectOf(t), trace: tr0, cancel: cancel, onDelta: (x) => live.value = x);
        final steps = [
          ...tr0.steps,
          if (cancel.cancelled) ChatStep('note', 'stop', tr('You stopped the answer', 'Has parado la respuesta')),
          if (tr0.cut) ChatStep('note', 'cut', tr('It ran out of room: ask it to go on', 'Se ha quedado sin sitio: pídele que siga')),
        ];
        final error = cancel.cancelled ? '' : tr0.error;
        if (tr0.said.isNotEmpty || error.isNotEmpty || tr0.steps.isNotEmpty) {
          out = ChatMsg('assistant', tr0.said, steps: steps, error: error);
        } else if (!cancel.cancelled) {
          out = ChatMsg('assistant', '', error: tr('Error: it sent back an empty answer.', 'Error: ha devuelto una respuesta vacía.'));
        }
      } else {
        out = _alone(t.msgs.last);
      }
    } catch (e) {
      tr0.undo.close();
      out = ChatMsg('assistant', tr0.said, steps: [...tr0.steps], error: 'Error: $e');
    }
    if (instead != null && instead.text.isNotEmpty && (out == null || out.text.isEmpty && !tr0.undo.any)) {
      trouble.value = out?.error ?? '';
      out = instead;
    }
    if (out != null) {
      t.msgs.add(out);
      if (tr0.undo.any) {
        _undo = tr0.undo;
        _undoOf = out;
      }
    }
    if (v.threads.containsKey(t.id) || v.thread == t) v.saveThread(t);
    thread = null;
    _cancel = null;
    live.value = '';
    notifyListeners();
  }

  ChatMsg _alone(ChatMsg q) {
    final a = q.files.isEmpty && q.mode.isEmpty ? tiqoChat(q.text) ?? tiqoAnswer(q.text) ?? findOrOpen(q.text) ?? tiqoUnsure(q.text) : null;
    if (a == null || a.addInstead && a.tasks.isEmpty) return ChatMsg('assistant', '', error: noAi);
    if (a.connect) return ChatMsg('assistant', a.text, error: noAi);
    return ChatMsg('assistant', [a.text, for (final t in a.tasks.take(12)) '- ${t.title}', for (final t in a.things) '- ${t.name}'].where((x) => x.isNotEmpty).join('\n'), steps: [for (final d in a.done) ChatStep('act', '', d)]);
  }

  static const noAi = 'no-ai';
}
