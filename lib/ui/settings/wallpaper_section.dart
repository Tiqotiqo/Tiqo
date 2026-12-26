import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/tokens.dart';
import '../../app/wallpaper.dart';

class ArtThumb extends StatelessWidget {
  const ArtThumb(this.art, {super.key});
  final Painting art;

  @override
  Widget build(BuildContext context) => Image.asset(art.asset, fit: BoxFit.cover, cacheWidth: 320, filterQuality: FilterQuality.medium, gaplessPlayback: true);
}

class FileThumb extends StatefulWidget {
  const FileThumb(this.path, {super.key});
  final String path;

  @override
  State<FileThumb> createState() => _FileThumbState();
}

class _FileThumbState extends State<FileThumb> {
  late Future<Uint8List?> _bytes = readFileBytes(widget.path);

  @override
  void didUpdateWidget(FileThumb old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) _bytes = readFileBytes(widget.path);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
        future: _bytes,
        builder: (_, snap) => snap.data == null
            ? _blank(snap.connectionState == ConnectionState.done)
            : Image.memory(
                snap.data!,
                fit: BoxFit.cover,
                cacheWidth: 320,
                gaplessPlayback: true,
                frameBuilder: (_, child, frame, now) => frame == null && !now ? _blank(false) : child,
                errorBuilder: (_, _, _) => _blank(true),
              ),
      );

  Widget _blank(bool failed) => ColoredBox(color: C.s3, child: failed ? Center(child: Icon(Ic.gallery, size: 20, color: C.faint)) : null);
}
