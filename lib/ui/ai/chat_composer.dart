import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:solar_icons/solar_icons.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/native/win_native.dart' show readNativeFile;
import '../../data/vault.dart';
import '../../logic/study_modes.dart';
import '../../logic/tiqo_context.dart';
import '../common.dart';
import '../kit.dart';
import '../tiqo/tiqo_files.dart' show pastedImage;
import '../voice/voice_ui.dart' show recordVoice;
import 'ai_parts.dart';
import 'chat_files.dart';

class ChatDraft extends ChangeNotifier {
  ChatDraft(this.key) {
    text.text = _saved = Vault.instance.draft(key);
    text.addListener(_keep);
  }

  final String key;
  static final _all = <String, ChatDraft>{};
  static ChatDraft of(String key) => _all.putIfAbsent(key, () => ChatDraft(key));

  Timer? _later;
  String _saved = '';
  List<ChatFile> _held = const [];

  void _keep() {
    if (editing != null || text.text == _saved) return;
    _saved = text.text;
    _later?.cancel();
    if (_saved.isEmpty) return Vault.instance.setDraft(key, '');
    _later = Timer(const Duration(milliseconds: 400), () => Vault.instance.setDraft(key, _saved));
  }

  final text = TextEditingController();
  final files = <ChatFile>[];
  int reading = 0;

  ChatMsg? editing;

  bool replaces = false;

  String hidden = '';

  bool get empty => text.text.trim().isEmpty && files.isEmpty;

  void edit(ChatMsg m, {bool replaces = false}) {
    if (editing == null) _held = [...files];
    editing = m;
    this.replaces = replaces;
    text.text = m.text;
    text.selection = TextSelection.collapsed(offset: m.text.length);
    files
      ..clear()
      ..addAll(m.files);
    notifyListeners();
  }

  void cancel() {
    text.text = _saved;
    text.selection = TextSelection.collapsed(offset: _saved.length);
    editing = null;
    files
      ..clear()
      ..addAll(_held);
    notifyListeners();
  }

  void clear() {
    editing = null;
    text.clear();
    files.clear();
    notifyListeners();
  }

  void attach(ChatFile f) {
    files.add(f);
    notifyListeners();
  }

  void hide(String title) {
    hidden = title;
    notifyListeners();
  }

  void drop(ChatFile f) {
    files.remove(f);
    notifyListeners();
  }

  Future<List<String>> add(List<(String, Future<Uint8List?> Function())> list) async {
    final bad = <String>[];
    reading += list.length;
    notifyListeners();
    for (final (name, read) in list) {
      if (files.length >= 10) {
        bad.add(tr('10 files at a time is the limit.', 'Como mucho, 10 archivos a la vez.'));
        reading = 0;
        break;
      }
      try {
        final b = await read();
        final (ok, err) = b == null ? (const <ChatFile>[], tr('I couldn\'t open "$name".', 'No he podido abrir «$name».')) : await readChatFile(name, b);
        files.addAll(ok);
        if (err != null) bad.add(err);
      } catch (_) {
        bad.add(tr('I couldn\'t open "$name".', 'No he podido abrir «$name».'));
      }
      if (reading > 0) reading--;
      notifyListeners();
    }
    notifyListeners();
    return bad;
  }

  @override
  void dispose() {
    _later?.cancel();
    text.dispose();
    super.dispose();
  }
}

class ChatComposer extends StatelessWidget {
  const ChatComposer({super.key, required this.draft, required this.focus, required this.busy, required this.onSend, required this.onStop, required this.onMode, required this.model, required this.onModel, this.view, this.hint, this.tall = false});
  final ChatDraft draft;
  final FocusNode focus;
  final bool busy, tall;
  final VoidCallback onSend, onStop;
  final void Function(StudyMode, StudyAim) onMode;
  final String model;
  final void Function(BuildContext) onModel;
  final TiqoView? view;
  final String? hint;

  Future<void> _add(BuildContext context, List<(String, Future<Uint8List?> Function())> list) async {
    final bad = await draft.add(list);
    if (bad.isNotEmpty && context.mounted) toast(context, bad.first);
    focus.requestFocus();
  }

  Future<void> _pick(BuildContext context) async {
    final r = await FilePicker.platform.pickFiles(withData: true, allowMultiple: true, type: FileType.custom, allowedExtensions: chatExts);
    if (r == null || !context.mounted) return;
    await _add(context, [for (final f in r.files) (f.name, () async => f.bytes)]);
  }

  Future<void> _paste(BuildContext context) async {
    final t = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    if (!context.mounted) return;
    if (t.isEmpty) {
      final f = await pastedImage();
      if (f != null && context.mounted) await _add(context, [(f.name, () async => f.bytes)]);
      return;
    }
    final paths = [for (final l in t.trim().split('\n')) l.trim()];
    if (!kIsWeb && paths.length <= 10 && paths.every((p) => p.startsWith('file://'))) {
      return _add(context, [for (final p in paths) (Uri.parse(p).pathSegments.last, () => readNativeFile(Uri.parse(p).toFilePath()))]);
    }
    if (t.length > 6000) {
      return draft.attach(pastedText(t));
    }
    final v = draft.text.value, s = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
    draft.text.value = TextEditingValue(text: v.text.replaceRange(s.start, s.end, t), selection: TextSelection.collapsed(offset: s.start + t.length));
  }

  Future<void> _voice(BuildContext context) async {
    final r = await recordVoice(context, title: tr('Talk to Tiqo', 'Habla con Tiqo'), transcribeFirst: true);
    final said = r?.transcript?.trim() ?? '';
    if (said.isEmpty) return;
    final old = draft.text.text.trimRight();
    draft.text.text = old.isEmpty ? said : '$old $said';
    draft.text.selection = TextSelection.collapsed(offset: draft.text.text.length);
    focus.requestFocus();
  }

  static Future<void> pickMode(BuildContext context, void Function(StudyMode, StudyAim) onMode) async {
    final v = Vault.instance, now = DateTime.now();
    final box = context.findRenderObject()! as RenderBox;
    final at = box.localToGlobal(Offset.zero);
    final m = await menuAt<StudyMode>(context, at, [
      for (final m in StudyMode.main) MenuOpt(m, m.title, icon: modeIcon(m.id)),
    ], title: tr('Study with Tiqo', 'Estudiar con Tiqo'), anchor: at & box.size);
    if (m == null || !context.mounted) return;
    final best = bestAim(m, v, now);
    final aims = allAims(v);
    if (best == null || aims.isEmpty) {
      toast(context, tr('Add a subject or a note first', 'Añade antes una asignatura o una nota'));
      return;
    }
    final rest = [for (final a in aims) if (a.view.title != best.view.title && (m.id != 'plan' || a.color != null)) a].take(14);
    final a = await menuAt<StudyAim>(context, at, [
      MenuOpt(best, best.name, icon: best.color == null ? Ic.notebook : Ic.student, selected: true),
      for (final (i, a) in rest.indexed) MenuOpt(a, a.name, icon: a.color == null ? Ic.notebook : Ic.student, divider: i == 0),
    ], title: m.title, anchor: at & box.size);
    if (a != null) onMode(m, a);
  }

  @override
  Widget build(BuildContext context) {
    final touch = touchUI(context), side = touch ? 40.0 : 32.0;
    return ListenableBuilder(
      listenable: Listenable.merge([draft, draft.text]),
      builder: (context, _) {
        final seen = view != null && view!.title != draft.hidden;
        final can = !draft.empty && draft.reading == 0;
        return Container(
          padding: const EdgeInsets.all(Sp.sm),
          decoration: sqBox(color: C.s4, r: R.xl, border: C.light ? C.line : null, shadow: C.light ? const [BoxShadow(color: Color(0x14111118), blurRadius: 16, offset: Offset(0, 4), spreadRadius: -4)] : null),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (draft.editing != null)
              Padding(
                padding: const EdgeInsets.only(left: Sp.sm),
                child: Row(children: [
                  Icon(Ic.pencil, size: 13, color: C.faint),
                  const SizedBox(width: Sp.xs + 2),
                  Expanded(child: Text(draft.replaces ? tr('Editing: what came after will be replaced', 'Corrigiendo: lo de después se sustituye') : tr('Editing your question', 'Corrigiendo tu pregunta'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint))),
                  SmallX(tip: tr('Cancel', 'Cancelar'), onTap: draft.cancel),
                ]),
              ),
            if (seen)
              Padding(
                padding: const EdgeInsets.only(left: Sp.sm),
                child: Align(alignment: Alignment.centerLeft, child: ViewTag(kind: view!.kind, title: view!.title, onRemove: () => draft.hide(view!.title))),
              ),
            if (draft.files.isNotEmpty || draft.reading > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: Sp.xs),
                child: Wrap(spacing: Sp.xs + 2, runSpacing: Sp.xs + 2, children: [
                  for (final f in draft.files) FileChip(f, onRemove: () => draft.drop(f)),
                  if (draft.reading > 0)
                    SizedBox(
                      height: 44,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const SizedBox(width: Sp.sm),
                        BlockLoader(color: C.faint),
                        const SizedBox(width: Sp.sm),
                        Text(tr('Reading…', 'Leyendo…'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
                      ]),
                    ),
                ]),
              ),
            CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.enter): onSend,
                const SingleActivator(LogicalKeyboardKey.keyV, control: true): () => _paste(context),
                const SingleActivator(LogicalKeyboardKey.keyV, meta: true): () => _paste(context),
                if (draft.editing != null) const SingleActivator(LogicalKeyboardKey.escape): draft.cancel,
              },
              child: TextField(
                controller: draft.text,
                focusNode: focus,
                minLines: tall ? 2 : 1,
                maxLines: 8,
                keyboardType: TextInputType.multiline,
                textCapitalization: TextCapitalization.sentences,
                scrollPadding: const EdgeInsets.only(bottom: 120),
                style: TextStyle(color: C.text, fontSize: Fs.base, fontWeight: FontWeight.w500, height: 1.45),
                cursorColor: C.text,
                decoration: InputDecoration(
                  hintText: hint ?? tr('Ask or request anything…', 'Pregunta o pide algo…'),
                  hintMaxLines: 1,
                  hintStyle: TextStyle(color: C.faint),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  isDense: true,
                  contentPadding: const EdgeInsets.fromLTRB(Sp.sm, Sp.sm, Sp.sm, Sp.md),
                ),
              ),
            ),
            Row(children: [
              IconBtn(Ic.paperclip, size: side, iconSize: 17, color: C.muted, tip: tr('Attach files', 'Adjuntar archivos'), onTap: () => _pick(context)),
              Builder(builder: (bc) => IconBtn(Ic.student, size: side, iconSize: 17, color: C.muted, tip: tr('Study with Tiqo', 'Estudiar con Tiqo'), onTap: busy ? null : () => pickMode(bc, onMode))),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Builder(
                    builder: (bc) => Hover(
                      onTap: () => onModel(bc),
                      r: R.sm,
                      padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
                      builder: (h) => SizedBox(
                        height: side,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Flexible(child: Text(model, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: h ? C.text : C.faint, fontWeight: FontWeight.w500))),
                          const SizedBox(width: Sp.xs),
                          Icon(Ic.mExpandMoreRounded, size: 14, color: h ? C.text : C.faint),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
              IconBtn(SolarIconsOutline.microphone, size: side, iconSize: 17, color: C.muted, tip: tr('Talk', 'Hablar'), onTap: () => _voice(context)),
              const SizedBox(width: Sp.xs),
              Tooltip(
                message: busy ? tr('Stop the answer', 'Parar la respuesta') : tr('Send · Shift + Enter: new line', 'Enviar · Mayús + Intro: salto de línea'),
                child: Hover(
                  onTap: busy ? onStop : (can ? onSend : null),
                  r: R.pill,
                  color: busy ? C.s7 : (can ? C.primary : C.s6),
                  hoverColor: const Color(0x14000000),
                  builder: (h) => SizedBox.square(
                    dimension: side,
                    child: Center(
                      child: busy ? Icon(Icons.stop_rounded, size: 18, color: C.text) : Icon(Icons.arrow_upward_rounded, size: 18, color: can ? C.onPrimary : C.dim),
                    ),
                  ),
                ),
              ),
            ]),
          ]),
        );
      },
    );
  }
}

IconData modeIcon(String id) => switch (id) {
      'explain' => Ic.student,
      'quiz' => Ic.cards,
      'summary' => Ic.notebook,
      _ => Ic.calendarDays,
    };
