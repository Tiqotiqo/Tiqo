import 'package:flutter/material.dart';

import '../../app/lang.dart';
import '../../data/app_state.dart';
import '../../logic/note_refs.dart';
import '../kit.dart';
import 'note_md.dart';
import 'note_refs.dart';
import 'ref_things.dart';

const _firstLook = {'sketch': RefForm.big, 'board': RefForm.big, 'db': RefForm.block, 'note': RefForm.text};

RefForm lastLook(String kind) {
  final saved = AppState.instance.setting<Map>('slashLook', const {})[kind];
  final f = RefForm.values.where((f) => f.name == saved).firstOrNull ?? _firstLook[kind] ?? RefForm.small;
  return formsOf(kind).contains(f) ? f : RefForm.small;
}

void keepLook(String kind, RefForm f) => AppState.instance.setSettingQuiet('slashLook', {...AppState.instance.setting<Map>('slashLook', const {}), kind: f.name});

class LookPicker extends StatelessWidget {
  const LookPicker({super.key, required this.thing, required this.selected, required this.name, required this.onHover, required this.onPick, required this.onName});
  final RefThing thing;
  final int selected;
  final RefName name;
  final ValueChanged<int> onHover;
  final ValueChanged<RefForm> onPick;
  final ValueChanged<RefName> onName;

  static const width = 316.0;
  static const _headH = 32.0, _nameH = 44.0;

  static double _rowH(RefForm f, String kind) => switch (f) { RefForm.block when kind == 'book' => 60, RefForm.small => 48, RefForm.text => 40, RefForm.big => 96, RefForm.block => 92 };
  static double heightFor(String kind) => _headH + _nameH + Sp.xs * 2 + 3 + formsOf(kind).fold(0.0, (h, f) => h + _rowH(f, kind));

  static List<RefName> namesOf(RefThing t) => [RefName.live, if (t.folder.isNotEmpty) RefName.folder, RefName.own];

  @override
  Widget build(BuildContext context) {
    final touch = touchUI(context), forms = formsOf(thing.kind);
    return TextFieldTapRegion(
      child: Material(
        type: MaterialType.transparency,
        child: Container(
          width: width,
          decoration: BoxDecoration(color: C.s5, borderRadius: BorderRadius.circular(R.md), border: Border.all(color: C.line), boxShadow: Sh.float),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              height: _headH,
              alignment: Alignment.bottomLeft,
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
              child: Text(tr('How should it look?', '¿Cómo quieres verlo?'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
            ),
            Padding(
              padding: const EdgeInsets.all(Sp.xs),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final (i, f) in forms.indexed)
                  Semantics(
                    button: true,
                    selected: i == selected,
                    label: formLabel(f, thing.kind),
                    excludeSemantics: true,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      onEnter: (_) => onHover(i),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onPick(f),
                        child: AnimatedContainer(
                          duration: Mo.fast,
                          height: _rowH(f, thing.kind),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(color: i == selected ? C.hover : C.hover.withValues(alpha: 0), borderRadius: BorderRadius.circular(R.sm)),
                          child: Row(children: [
                            SizedBox(width: 82, child: Text(formLabel(f, thing.kind), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: i == selected ? C.text : C.text2))),
                            Expanded(child: _sample(f)),
                            SizedBox(width: 18, child: i == selected && !touch ? Text('↵', textAlign: TextAlign.right, style: TextStyle(fontSize: Fs.xs, color: C.faint)) : null),
                          ]),
                        ),
                      ),
                    ),
                  ),
              ]),
            ),
            Container(height: 1, color: C.line),
            SizedBox(
              height: _nameH,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(children: [
                  for (final n in namesOf(thing))
                    Flexible(
                      flex: n == RefName.folder ? 1 : 0,
                      child: Semantics(
                        button: true,
                        selected: n == name,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => onName(n),
                            child: Container(
                              height: _nameH,
                              alignment: Alignment.centerLeft,
                              padding: const EdgeInsets.only(right: Sp.md),
                              child: Text(
                                switch (n) { RefName.live => tr('Its name', 'Su nombre'), RefName.folder => thing.folder, RefName.own => tr('Another…', 'Otro…') },
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: Fs.xs, fontWeight: n == name ? FontWeight.w600 : FontWeight.w500, color: n == name ? C.text : C.faint),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (!touch) ...[if (thing.folder.isEmpty) const Spacer(), Text('Tab', style: TextStyle(fontSize: Fs.xs, color: C.dim))],
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _sample(RefForm f) {
    final whole = f == RefForm.block ? refBlock(thing.kind, thing.id, thing.name) : null;
    return IgnorePointer(
      child: ExcludeFocus(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Sp.xs),
          child: whole != null
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(R.xs),
                  child: OverflowBox(
                    alignment: Alignment.topLeft,
                    maxHeight: double.infinity,
                    child: FittedBox(fit: BoxFit.fitWidth, alignment: Alignment.topLeft, child: SizedBox(width: 520, child: NoteMd(whole))),
                  ),
                )
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: RefView(kind: thing.kind, id: thing.id, title: thing.name, form: f, name: name == RefName.folder ? name : RefName.live, still: true, style: TextStyle(fontSize: Fs.md, color: C.text, height: 1.4)),
                ),
        ),
      ),
    );
  }
}
