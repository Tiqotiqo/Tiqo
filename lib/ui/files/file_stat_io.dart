import 'dart:io';

typedef FileTimes = ({DateTime? created, DateTime? modified, DateTime? accessed});

Future<FileTimes?> statFile(String path) async {
  try {
    final s = await File(path).stat();
    if (s.type == FileSystemEntityType.notFound) return null;
    return (created: Platform.isWindows ? s.changed : null, modified: s.modified, accessed: s.accessed);
  } catch (_) {
    return null;
  }
}

Future<int?> fileLength(String path) async {
  try {
    return await File(path).length();
  } catch (_) {
    return null;
  }
}

Future<bool> canWrite(String path) async {
  try {
    await (await File(path).open(mode: FileMode.append)).close();
    return true;
  } catch (_) {
    return false;
  }
}

Future<bool> writeFile(String path, List<int> bytes) async {
  try {
    await File(path).writeAsBytes(bytes, flush: true);
    return true;
  } catch (_) {
    return false;
  }
}

Future<String?> tempFile(String name, List<int> bytes) async {
  try {
    final dir = await Directory.systemTemp.createTemp('tiqo-');
    final f = File('${dir.path}/${name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')}');
    await f.writeAsBytes(bytes, flush: true);
    return f.path;
  } catch (_) {
    return null;
  }
}

void dropTemp(String path) {
  try {
    File(path).parent.deleteSync(recursive: true);
  } catch (_) {}
}
