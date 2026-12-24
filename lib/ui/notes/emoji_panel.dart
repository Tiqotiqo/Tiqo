import 'package:flutter/material.dart';

import '../../app/lang.dart';
import '../../data/app_state.dart';
import '../../logic/emojis.dart';
import '../kit.dart';
import 'tiqo_stickers.dart';

List<String> recentEmojis() => [for (final x in AppState.instance.setting<List<dynamic>>('emojiRecent', const [])) '$x'];

void usedEmoji(Emoji e) => AppState.instance.setSetting('emojiRecent', <String>{e.text, ...recentEmojis()}.take(16).toList());

class EmojiPanel extends StatefulWidget {
  const EmojiPanel({super.key, required this.items, required this.selected, required this.onPick, required this.onHover});
  final List<Emoji> items;
  final int selected;
  final ValueChanged<Emoji> onPick;
  final ValueChanged<int> onHover;

  static const cols = 8, cell = 40.0, maxRows = 4, foot = 34.0;
  static const width = cols * cell + Sp.sm * 2 + 2;
  static double heightFor(int n) => (n / cols).ceil().clamp(1, maxRows) * cell + Sp.sm * 2 + foot + 2;

  @override
  State<EmojiPanel> createState() => _EmojiPanelState();
}

class _EmojiPanelState extends State<EmojiPanel> {
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(EmojiPanel old) {
    super.didUpdateWidget(old);
    if (old.selected == widget.selected || !_scroll.hasClients) return;
    final top = widget.selected ~/ EmojiPanel.cols * EmojiPanel.cell, view = _scroll.position.viewportDimension - Sp.sm * 2, off = _scroll.offset;
    final to = top < off ? top : (top + EmojiPanel.cell > off + view ? top + EmojiPanel.cell - view : off);
    if (to != off) _scroll.jumpTo(to.clamp(0, _scroll.position.maxScrollExtent));
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items, on = items[widget.selected];
    return TextFieldTapRegion(
      child: Material(
        type: MaterialType.transparency,
        child: Container(
          width: EmojiPanel.width,
          height: EmojiPanel.heightFor(items.length),
          decoration: BoxDecoration(color: C.s5, borderRadius: BorderRadius.circular(R.md), border: Border.all(color: C.line), boxShadow: Sh.float),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: GridView.builder(
                controller: _scroll,
                padding: const EdgeInsets.all(Sp.sm),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: EmojiPanel.cols, mainAxisExtent: EmojiPanel.cell),
                itemCount: items.length,
                itemBuilder: (_, i) {
                  final e = items[i];
                  return Semantics(
                    button: true,
                    selected: i == widget.selected,
                    label: _name(e),
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      onHover: (_) => widget.onHover(i),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => widget.onPick(e),
                        child: AnimatedContainer(
                          duration: reduceMotion ? Duration.zero : Mo.fast,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: i == widget.selected ? C.picked : C.picked.withValues(alpha: 0), borderRadius: BorderRadius.circular(R.sm)),
                          child: ExcludeSemantics(child: e.sticker != null ? TiqoSticker(e.sticker!, size: 34) : Text(e.text, style: const TextStyle(fontSize: Fs.xl, height: 1.1))),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Container(
              height: EmojiPanel.foot,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.centerLeft,
              child: Text(_name(on), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.muted)),
            ),
          ]),
        ),
      ),
    );
  }

  static String _name(Emoji e) {
    if (e.sticker != null) return 'Tiqo ${e.text.substring(6, e.text.length - 1)}';
    final n = Lang.es ? e.es : e.en;
    return n[0].toUpperCase() + n.substring(1);
  }
}
