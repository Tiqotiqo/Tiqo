import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' show FontFeature, PointMode;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/nav.dart';
import '../../app/native/win_native.dart' show openExternal;
import '../../data/vault.dart';
import '../common.dart';
import '../kit.dart';
import '../notes/notes_view.dart' show mdStyle, NoteNav;
import '../files/files_view.dart' show fileKind;

abstract final class BoardNav {
  static String? open;
}

const _presets = {
  '1': Color(0xFFED756E),
  '2': Color(0xFFF1944F),
  '3': Color(0xFFEBBD57),
  '4': Color(0xFF62C37A),
  '5': Color(0xFF49C7C0),
  '6': Color(0xFFAA95E8),
};

Color? _color(Object? v) {
  if (v is! String || v.isEmpty) return null;
  if (_presets.containsKey(v)) return _presets[v];
  final h = v.replaceAll('#', '');
  final n = int.tryParse(h.length == 6 ? 'FF$h' : h, radix: 16);
  return n == null ? null : Color(n);
}

String _id() {
  final r = Random();
  return List.generate(16, (_) => r.nextInt(16).toRadixString(16)).join();
}

String _wiki(String t) => t.replaceAllMapped(RegExp(r'\[\[([^\]|]+)(\|([^\]]+))?\]\]'), (m) => '[${m[3] ?? m[1]}](tiqo:${Uri.encodeComponent(m[1]!)})');

const _imgExt = {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'};
bool _isImage(String f) => _imgExt.contains(f.split('.').last.toLowerCase());

class BoardView extends StatefulWidget {
  const BoardView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  State<BoardView> createState() => _BoardViewState();
}

class _BoardViewState extends State<BoardView> {
  String? _open;

  @override
  void initState() {
    super.initState();
    _open = BoardNav.open;
    BoardNav.open = null;
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final b = _open == null ? null : v.boards[_open];
    return AnimatedSwitcher(
      duration: Mo.page,
      child: b != null
          ? BoardEditor(key: ValueKey(b.id), board: b, onBack: () => setState(() => _open = null))
          : _Gallery(key: const ValueKey('gallery'), onMenu: widget.onMenu, onOpen: (id) => setState(() => _open = id)),
    );
  }
}

class _Gallery extends StatelessWidget {
  const _Gallery({super.key, this.onMenu, required this.onOpen});
  final VoidCallback? onMenu;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final items = v.boards.values.toList()
      ..sort((a, b) => a.pinned != b.pinned ? (a.pinned ? -1 : 1) : b.updated.compareTo(a.updated));
    void create() => onOpen(v.newBoard().id);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PageHead(
        title: 'Canvas',
        sub: items.isEmpty ? 'Tarjetas, notas e imágenes unidas en un tablero libre' : '${items.length} ${items.length == 1 ? 'tablero' : 'tableros'}',
        onMenu: onMenu,
      ),
      Expanded(
        child: GridView.builder(
                padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.sm, Sp.xl, Sp.xl),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 320, mainAxisSpacing: Sp.lg, crossAxisSpacing: Sp.lg, childAspectRatio: 1.15),
                itemCount: items.length + 1,
                itemBuilder: (context, i) => i == 0
                    ? NewTile(label: 'Nuevo canvas', sub: 'Doble clic dentro para escribir', onTap: create)
                    : Entrance(
                        delay: Duration(milliseconds: min(i, 8) * 30),
                        child: _BoardCard(board: items[i - 1], onTap: () => onOpen(items[i - 1].id)),
                      ),
              ),
      ),
    ]);
  }
}

class _BoardCard extends StatelessWidget {
  const _BoardCard({required this.board, required this.onTap});
  final Board board;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final n = board.nodes.length;
    return Hover(
      onTap: onTap,
      onSecondaryTap: () async {
        final box = context.findRenderObject() as RenderBox;
        final r = await menuAt<String>(context, box.localToGlobal(box.size.center(Offset.zero)), [
          MenuOpt('pin', board.pinned ? 'Desfijar' : 'Fijar', icon: board.pinned ? IcF.pin : Ic.pin),
          const MenuOpt('del', 'Borrar', icon: Ic.trash2, danger: true, divider: true),
        ]);
        if (r == 'pin') {
          board.pinned = !board.pinned;
          Vault.instance.saveBoard(board);
        } else if (r == 'del' && context.mounted) {
          Vault.instance.deleteBoard(board);
          toast(context, 'Canvas borrado');
        }
      },
      r: R.lg,
      color: C.s3,
      hoverColor: C.hover,
      scale: .98,
      depth: true,
      padding: const EdgeInsets.all(Sp.sm),
      builder: (h) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(R.md - 2),
            child: CustomPaint(painter: _Preview(board.nodes, board.edges), child: const SizedBox.expand()),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Sp.xs + 2, Sp.md, Sp.xs, Sp.xs),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              if (board.pinned) const Padding(padding: EdgeInsets.only(right: 6), child: Icon(IcF.pin, size: 12, color: C.text2)),
              Expanded(child: Text(board.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, color: C.text, fontSize: Fs.md))),
            ]),
            const SizedBox(height: 2),
            Text('$n ${n == 1 ? 'tarjeta' : 'tarjetas'} · ${DateFormat('d MMM', 'es').format(board.updated)}',
                style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
          ]),
        ),
      ]),
    );
  }
}
