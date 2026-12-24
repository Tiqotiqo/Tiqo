import 'dart:io';

import '../app/native/win_native.dart' show openExternal;
import '../data/app_state.dart';

abstract final class AutoBackup {
  static const keep = 7;

  static String? get folder {
    final d = AppState.dataDir;
    if (d == null) return null;
    return '${Directory(d).parent.path}${Platform.pathSeparator}backups';
  }

  static Future<void> openFolder() async {
    final f = folder;
    if (f == null) return;
    await Directory(f).create(recursive: true);
    await openExternal(f);
  }

  static String _day(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static Future<void> runIfDue() async {
    final s = AppState.instance;
    if (!s.setting('autoBackup', true)) return;
    if (s.setting<String>('lastBackup', '') == _day(DateTime.now())) return;
    await runNow();
  }

  static Future<String?> runNow() => _write('');

  static Future<String?> beforeImport() => _write('antes-');

  static Future<String?> _write(String mark) async {
    final dir = folder;
    if (dir == null) return null;
    try {
      final s = AppState.instance;
      final now = DateTime.now();
      await Directory(dir).create(recursive: true);
      final f = File('$dir${Platform.pathSeparator}tiqo-$mark${_day(now)}.json');
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(s.exportJson(), flush: true);
      if (await f.exists()) await f.delete();
      await tmp.rename(f.path);
      if (mark.isEmpty) s.setSettingQuiet('lastBackup', _day(now));
      final all = await list();
      for (final old in all.skip(keep)) {
        try {
          await File(old.$1).delete();
        } catch (_) {}
      }
      return f.path;
    } catch (_) {
      return null;
    }
  }

  static Future<List<(String, DateTime, int)>> list() async {
    final dir = folder;
    if (dir == null || !await Directory(dir).exists()) return const [];
    final out = <(String, DateTime, int)>[];
    await for (final e in Directory(dir).list()) {
      if (e is! File || !e.path.endsWith('.json')) continue;
      final st = await e.stat();
      out.add((e.path, st.modified, st.size));
    }
    out.sort((a, b) => b.$2.compareTo(a.$2));
    return out;
  }
}
