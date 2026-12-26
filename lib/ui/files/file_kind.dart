import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/native/win_native.dart' show isDesktop;
import '../dots.dart' show pigment;
import '../../logic/office.dart' show officeExts;
import '../kit.dart';
import 'file_stat.dart';

const imgExts = {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'};
const rareImages = {'tif', 'tiff', 'ico', 'psd', 'tga'};
const audioExts = {'mp3', 'm4a', 'aac', 'wav', 'ogg', 'oga', 'opus', 'flac'};
const videoExts = {'mp4', 'mkv', 'webm', 'mov', 'avi', 'm4v'};
const bookExts = {'epub', 'mobi', 'azw', 'azw3', 'fb2', 'cbz', 'cbr'};
const oldOffice = {'doc', 'xls', 'ppt'};
const docExts = {'md', 'markdown', 'txt', 'log', 'csv', ...officeExts, ...oldOffice};
const textExts = {'txt', 'log', 'csv', 'tsv', 'json', 'yaml', 'yml', 'xml', 'html', 'css', 'js', 'ts', 'dart', 'py', 'java', 'c', 'cpp', 'h', 'cs', 'go', 'rs', 'kt', 'swift', 'sh', 'ps1', 'ini', 'toml', 'sql'};

String fileExt(String n) => n.contains('.') ? n.split('.').last.toLowerCase() : '';

String fileName(String path) => path.split(RegExp(r'[\\/]')).last;

(IconData, Color) fileKind(String name) {
  final (icon, color) = _kind(name);
  return (icon, pigment(color));
}

(IconData, Color) _kind(String name) {
  final e = fileExt(name);
  if (e == 'pdf') return (Ic.pdf, C.red);
  if (imgExts.contains(e) || rareImages.contains(e)) return (Ic.imagePlus, C.green);
  if (e == 'md' || e == 'markdown') return (Ic.notebook, C.slate);
  if (const {'csv', 'tsv', 'xlsx', 'xls', 'ods'}.contains(e)) return (Ic.fileSpreadsheet, C.green);
  if (e == 'txt' || e == 'log' || e == 'rtf') return (Ic.alignLeft, C.slate);
  if (const {'docx', 'doc', 'odt'}.contains(e)) return (Ic.fileText, C.blue);
  if (const {'pptx', 'ppt', 'odp'}.contains(e)) return (Ic.board, C.sand);
  if (audioExts.contains(e)) return (Ic.music, C.violet);
  if (const {'zip', 'rar', '7z', 'gz', 'tar'}.contains(e)) return (Ic.archive, C.sand);
  if (bookExts.contains(e)) return (Ic.book, C.rose);
  if (textExts.contains(e) || e == 'ipynb') return (Ic.code, C.blue);
  return (Ic.file, C.muted);
}

String fmtSize(int b) => b < 1024 ? '$b B' : b < 1 << 20 ? '${(b / 1024).toStringAsFixed(0)} KB' : '${(b / (1 << 20)).toStringAsFixed(1).replaceFirst('.', tr('.', ','))} MB';

String kindOf(String name) {
  final e = fileExt(name);
  if (e == 'pdf') return 'pdf';
  if (imgExts.contains(e) || rareImages.contains(e)) return 'img';
  if (audioExts.contains(e)) return 'audio';
  if (docExts.contains(e)) return 'doc';
  if (textExts.contains(e) || e == 'ipynb') return 'code';
  return 'other';
}

abstract final class FileThere {
  static final known = <String, bool>{};

  static Future<bool> check(String path) async {
    if (!isDesktop) return known[path] = false;
    return known[path] = await statFile(path) != null;
  }
}

class MissingCheck extends StatefulWidget {
  const MissingCheck({super.key, required this.path, required this.builder});
  final String? path;
  final Widget Function(BuildContext context, bool missing) builder;

  @override
  State<MissingCheck> createState() => _MissingCheckState();
}

class _MissingCheckState extends State<MissingCheck> {
  @override
  void initState() {
    super.initState();
    _look();
  }

  @override
  void didUpdateWidget(MissingCheck old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) _look();
  }

  Future<void> _look() async {
    final p = widget.path;
    if (p == null) return;
    final was = FileThere.known[p];
    final is_ = await FileThere.check(p);
    if (mounted && was != is_) setState(() {});
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, widget.path != null && FileThere.known[widget.path] == false);
}
