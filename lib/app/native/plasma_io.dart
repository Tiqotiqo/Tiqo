import 'dart:io';

const _name = 'plasma-org.kde.plasma.desktop-appletsrc';

String get _dir {
  final env = Platform.environment;
  final base = env['XDG_CONFIG_HOME'] ?? '';
  return base.isNotEmpty ? base : '${env['HOME']}/.config';
}

String? plasmaWallpaper({String? config}) {
  if (config == null && !Platform.isLinux) return null;
  try {
    final f = File(config ?? '$_dir/$_name');
    if (!f.existsSync()) return null;
    final groups = <String, Map<String, String>>{};
    var cur = '';
    for (final l in f.readAsLinesSync()) {
      if (l.startsWith('[')) {
        cur = l.trim();
      } else if (l.contains('=')) {
        final i = l.indexOf('=');
        (groups[cur] ??= {})[l.substring(0, i)] = l.substring(i + 1);
      }
    }
    final desks = [
      for (final e in groups.entries)
        if (RegExp(r'^\[Containments\]\[\d+\]$').hasMatch(e.key) && e.value['wallpaperplugin'] != null) e,
    ]..sort((a, b) => (int.tryParse(a.value['lastScreen'] ?? '') ?? 99).compareTo(int.tryParse(b.value['lastScreen'] ?? '') ?? 99));
    for (final d in desks) {
      final img = groups['${d.key}[Wallpaper][${d.value['wallpaperplugin']}][General]']?['Image'];
      final path = img == null ? null : _file(img);
      if (path != null) return path;
    }
  } catch (_) {}
  return null;
}

final _readable = RegExp(r'\.(jpe?g|png|webp|bmp|gif)$', caseSensitive: false);

String? _file(String image) {
  final path = image.startsWith('file:') ? Uri.parse(image).toFilePath() : image;
  if (File(path).existsSync()) return path;
  final dir = Directory('$path/contents/images');
  if (!dir.existsSync()) return null;
  final all = dir.listSync().whereType<File>().where((f) => _readable.hasMatch(f.path)).toList()..sort((a, b) => b.lengthSync().compareTo(a.lengthSync()));
  return all.isEmpty ? null : all.first.path;
}

Stream<void> plasmaChanges() {
  if (!Platform.isLinux) return const Stream.empty();
  try {
    return Directory(_dir).watch().where((e) => e.path.endsWith(_name) || (e is FileSystemMoveEvent && (e.destination ?? '').endsWith(_name)));
  } catch (_) {
    return const Stream.empty();
  }
}
