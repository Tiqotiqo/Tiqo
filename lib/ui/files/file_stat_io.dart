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
