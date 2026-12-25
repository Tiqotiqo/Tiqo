import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app/native/win_native.dart';
import '../../logic/office.dart';
import '../kit.dart';
import 'file_kind.dart';

class FileFace extends StatefulWidget {
  const FileFace({super.key, required this.name, this.path, this.bytes, this.hot = false});
  final String name;
  final String? path;
  final Uint8List? bytes;
  final bool hot;

  @override
  State<FileFace> createState() => _FileFaceState();
}

final _heads = <String, String>{};

String _opening((String, Uint8List) p) {
  final l = switch (readPeek(p)) {
    PeekDoc(:final blocks) => [for (final b in blocks.where((b) => b.kind != DocKind.slide).take(12)) '${b.marker}${b.marker.isEmpty ? '' : ' '}${b.text}'],
    PeekSheets(:final sheets) => [for (final r in sheets.first.$2.take(14)) r.take(6).join('   ')],
    PeekText(:final markdown) => markdown.split('\n').take(16).toList(),
    _ => const <String>[],
  };
  final t = l.join('\n');
  return t.length > 1400 ? t.substring(0, 1400) : t;
}

class _FileFaceState extends State<FileFace> {
  Uint8List? _img;
  String? _head;
  PdfDocument? _doc;

  @override
  void initState() {
    super.initState();
    _head = _heads[widget.path];
    _load();
  }

  @override
  void didUpdateWidget(FileFace old) {
    super.didUpdateWidget(old);
    if (old.path == widget.path && old.name == widget.name) return;
    _img = null;
    _head = _heads[widget.path];
    _doc?.dispose();
    _doc = null;
    _load();
  }

  @override
  void dispose() {
    _doc?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final path = widget.path, kind = kindOf(widget.name);
    try {
      if (kind == 'pdf') {
        final d = widget.bytes != null
            ? await PdfDocument.openData(widget.bytes!, sourceName: 'face:${widget.name}:${widget.bytes!.length}')
            : (path == null ? null : await PdfDocument.openFile(path));
        if (!mounted || path != widget.path) {
          await d?.dispose();
          return;
        }
        setState(() => _doc = d);
        return;
      }
      final ext = fileExt(widget.name);
      if (kind == 'other' || kind == 'audio' || oldOffice.contains(ext) || (kind != 'img' && _head != null)) return;
      final b = widget.bytes ?? (path == null ? null : await readNativeFile(path));
      if (b == null || !mounted || path != widget.path) return;
      if (peekExts.contains(ext)) {
        if (b.length > 12 << 20) return;
        final t = await compute(_opening, (ext, b));
        if (!mounted || path != widget.path || t.isEmpty) return;
        if (path != null) _heads[path] = t;
        return setState(() => _head = t);
      }
      setState(() {
        if (kind == 'img') {
          _img = b;
        } else {
          _head = utf8.decode(b.sublist(0, min(b.length, 1400)), allowMalformed: true).split('\n').take(16).join('\n');
          if (path != null) {
            if (_heads.length > 120) _heads.remove(_heads.keys.first);
            _heads[path] = _head!;
          }
        }
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final (icon, c) = fileKind(widget.name);
    final Widget face;
    if (_img case final b?) {
      face = Image.memory(b, key: const ValueKey('img'), fit: BoxFit.cover, width: double.infinity, height: double.infinity, cacheWidth: 520, gaplessPlayback: true, errorBuilder: (_, _, _) => Center(child: Icon(icon, size: 26, color: c)));
    } else if (_doc case final d? when d.pages.isNotEmpty) {
      final p = d.pages.first;
      face = _Sheet(
        key: const ValueKey('pdf'),
        hot: widget.hot,
        color: Colors.white,
        child: OverflowBox(
          alignment: Alignment.topCenter,
          maxHeight: double.infinity,
          child: AspectRatio(aspectRatio: p.width / p.height, child: PdfPageView(document: d, pageNumber: 1, maximumDpi: 90, backgroundColor: Colors.white)),
        ),
      );
    } else if (_head case final t? when t.trim().isNotEmpty) {
      final mono = kindOf(widget.name) == 'code' || fileExt(widget.name) == 'csv';
      face = _Sheet(
        key: const ValueKey('text'),
        hot: widget.hot,
        color: C.s5,
        child: LayoutBuilder(builder: (_, box) {
          const k = .66;
          return Padding(
            padding: const EdgeInsets.fromLTRB(Sp.md, Sp.md, Sp.sm, 0),
            child: OverflowBox(
              alignment: Alignment.topLeft,
              minWidth: 0,
              maxWidth: box.maxWidth / k,
              maxHeight: double.infinity,
              child: Transform.scale(
                scale: k,
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: (box.maxWidth - Sp.md - Sp.sm) / k,
                  child: Text(t, softWrap: !mono, textScaler: TextScaler.noScaling, style: TextStyle(fontSize: Fs.xs, height: 1.5, color: C.muted, fontWeight: FontWeight.w500, fontFamily: mono ? 'GeistMono' : null)),
                ),
              ),
            ),
          );
        }),
      );
    } else {
      face = Center(key: const ValueKey('icon'), child: Icon(icon, size: 26, color: c));
    }
    return ExcludeSemantics(
      child: IgnorePointer(
        child: AnimatedSwitcher(duration: reduceMotion ? Duration.zero : Mo.slow, child: face),
      ),
    );
  }
}

class _Sheet extends StatelessWidget {
  const _Sheet({super.key, required this.child, required this.color, required this.hot});
  final Widget child;
  final Color color;
  final bool hot;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, c) => Align(
          alignment: Alignment.bottomCenter,
          child: AnimatedContainer(
            duration: Mo.slow,
            curve: Mo.settle,
            width: min(c.maxWidth * .78, 260),
            height: max(0, c.maxHeight - (hot ? 8 : 14)),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: color, borderRadius: const BorderRadius.vertical(top: Radius.circular(R.xs)), boxShadow: C.light ? kDepth : null),
            foregroundDecoration: color == Colors.white && !C.light ? BoxDecoration(color: Colors.black.withValues(alpha: hot ? .04 : .14)) : null,
            child: child,
          ),
        ),
      );
}
