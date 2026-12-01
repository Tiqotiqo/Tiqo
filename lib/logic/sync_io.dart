import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';

import '../data/app_state.dart';
import '../data/sync_clock.dart';
import '../data/vault.dart';
import 'net/net.dart';

abstract class _Transport {
  Future<void> ensure();
  Future<Map<String, int>> list(String dir);
  Future<Uint8List?> read(String path);
  Future<bool> write(String path, Uint8List bytes);
}

class _Folder implements _Transport {
  _Folder(this.root);
  final String root;

  String _p(String rel) => '$root${Platform.pathSeparator}tiqo-sync${Platform.pathSeparator}${rel.replaceAll('/', Platform.pathSeparator)}';

  @override
  Future<void> ensure() async {
    await Directory(_p('devices')).create(recursive: true);
    await Directory(_p('files')).create(recursive: true);
  }

  @override
  Future<Map<String, int>> list(String dir) async {
    final d = Directory(_p(dir));
    if (!await d.exists()) return {};
    final out = <String, int>{};
    await for (final e in d.list()) {
      if (e is! File) continue;
      final name = e.path.split(Platform.pathSeparator).last;
      if (name.endsWith('.tmp')) continue;
      out[name] = (await e.stat()).modified.millisecondsSinceEpoch;
    }
    return out;
  }

  @override
  Future<Uint8List?> read(String path) async {
    final f = File(_p(path));
    return await f.exists() ? f.readAsBytes() : null;
  }

  @override
  Future<bool> write(String path, Uint8List bytes) async {
    final f = File(_p(path));
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    if (await f.exists()) await f.delete();
    await tmp.rename(f.path);
    return true;
  }
}

class _Dav implements _Transport {
  _Dav(String url, this.user, this.pass) : base = url.endsWith('/') ? url : '$url/';
  final String base;
  final String user;
  final String pass;

  String _u(String rel) => '${base}tiqo-sync/$rel';

  @override
  Future<void> ensure() async {
    for (final d in ['', 'devices/', 'files/']) {
      final (code, _) = await davRequest('MKCOL', _u(d), user: user, pass: pass);
      if (code == 0) throw const SocketException('Sin conexión con el servidor WebDAV');
      if (code == 401 || code == 403) throw const HttpException('Usuario o contraseña de WebDAV no válidos');
    }
  }

  @override
  Future<Map<String, int>> list(String dir) async {
    final (code, body) = await davRequest('PROPFIND', _u('$dir/'), user: user, pass: pass, headers: {'Depth': '1', 'Content-Type': 'application/xml'},
        body: Uint8List.fromList(utf8.encode('<?xml version="1.0"?><d:propfind xmlns:d="DAV:"><d:prop><d:getlastmodified/><d:getetag/></d:prop></d:propfind>')));
    if (code != 207 || body == null) return {};
    final xml = utf8.decode(body, allowMalformed: true);
    final out = <String, int>{};
    for (final m in RegExp(r'<(?:\w+:)?response\b[^>]*>(.*?)</(?:\w+:)?response>', dotAll: true).allMatches(xml)) {
      final r = m.group(1)!;
      final href = RegExp(r'<(?:\w+:)?href>([^<]+)</').firstMatch(r)?.group(1);
      if (href == null || href.endsWith('/')) continue;
      final name = Uri.decodeComponent(href.split('/').last);
      final tag = RegExp(r'<(?:\w+:)?getetag>([^<]*)</').firstMatch(r)?.group(1) ?? '';
      final mod = RegExp(r'<(?:\w+:)?getlastmodified>([^<]+)</').firstMatch(r)?.group(1) ?? '';
      out[name] = Object.hash(tag, mod);
    }
    return out;
  }

  @override
  Future<Uint8List?> read(String path) async {
    final (code, body) = await davRequest('GET', _u(path), user: user, pass: pass);
    return code >= 200 && code < 300 ? body : null;
  }

  @override
  Future<bool> write(String path, Uint8List bytes) async {
    final (code, _) = await davRequest('PUT', _u(path), user: user, pass: pass, body: bytes, headers: {'Content-Type': 'application/octet-stream'});
    return code >= 200 && code < 300;
  }
}

class Sync {
  Sync._();

  static const stores = ['tasks', 'lists', 'habits', 'focus', 'countdowns', 'filters', 'calsources', 'calevents', 'notes', 'subjects', 'sketches', 'boards', 'vaultmisc'];

  static final status = ValueNotifier<String>('');
  static bool get supported => true;
  static Timer? _timer;
  static Timer? _soon;
  static bool _running = false;
  static bool _again = false;
  static final Map<String, int> _seen = {};

  static AppState get _s => AppState.instance;

  static String get mode => _s.setting<String>('syncMode', '');
  static bool get on => mode.isNotEmpty;

  static String get deviceId {
    var id = _s.setting<String>('syncDevice', '');
    if (id.isEmpty) {
      id = const Uuid().v4();
      _s.setSettingQuiet('syncDevice', id);
    }
    return id;
  }

  static _Transport? _transport() => switch (mode) {
        'folder' when _s.setting<String>('syncDir', '').isNotEmpty => _Folder(_s.setting<String>('syncDir', '')),
        'webdav' when _s.setting<String>('syncUrl', '').isNotEmpty => _Dav(_s.setting<String>('syncUrl', ''), _s.setting<String>('syncUser', ''), _s.setting<String>('syncPass', '')),
        _ => null,
      };

  static AppLifecycleListener? _life;

  static void start() {
    _timer?.cancel();
    _life ??= AppLifecycleListener(onPause: () {
      if (on) run();
    }, onResume: () {
      if (on) run();
    });
    _s.removeListener(_changed);
    Vault.instance.removeListener(_changed);
    if (!on) return;
    _timer = Timer.periodic(const Duration(minutes: 3), (_) => run());
    _s.addListener(_changed);
    Vault.instance.addListener(_changed);
    Future.delayed(const Duration(seconds: 3), run);
  }

  static bool _reloading = false;

  static void _changed() {
    if (SyncClock.applying || _reloading || !on) return;
    _soon?.cancel();
    _soon = Timer(const Duration(seconds: 20), run);
  }

  static void _bootstrap() {
    if (_s.setting('syncBoot', false)) return;
    SyncClock.applying = true;
    try {
      for (final st in stores) {
        final b = Hive.box<String>(st);
        for (final k in b.keys) {
          final key = '$st/$k';
          if (SyncClock.localOnly.contains(key)) continue;
          if (SyncClock.get(key) == 0) SyncClock.set(key, 1);
        }
      }
    } finally {
      SyncClock.applying = false;
    }
    _s.setSettingQuiet('syncBoot', true);
  }

  static bool _skip(String store, String raw) => store == 'calevents' && RegExp(r'"calendar":"[^"]+').hasMatch(raw);

  static Future<String?> run() async {
    if (!on) return null;
    if (_running) {
      _again = true;
      return null;
    }
    final t = _transport();
    if (t == null) return 'Falta configurar la sincronización.';
    _running = true;
    status.value = 'Sincronizando…';
    String? error;
    try {
      _bootstrap();
      await t.ensure();
      final me = deviceId;
      final devices = await t.list('devices');
      var applied = 0;
      for (final e in devices.entries) {
        if (e.key == '$me.json' || !e.key.endsWith('.json')) continue;
        if (_seen[e.key] == e.value) continue;
        final raw = await t.read('devices/${e.key}');
        if (raw == null) continue;
        final decoded = await Isolate.run(() => jsonDecode(utf8.decode(raw)));
        if (decoded is Map) applied += _merge(decoded);
        _seen[e.key] = e.value;
      }
      final files = await t.list('files');
      final fbox = Hive.box<Uint8List>('attachments');
      for (final name in files.keys) {
        if (fbox.containsKey(name)) continue;
        final b = await t.read('files/$name');
        if (b != null) await fbox.put(name, b);
      }
      for (final k in fbox.keys) {
        final id = '$k';
        if (files.containsKey(id)) continue;
        final b = fbox.get(k);
        if (b != null) await t.write('files/$id', b);
      }
      if (applied > 0) {
        _reloading = true;
        try {
          _s.reloadFromDisk();
          Vault.instance.reloadFromDisk();
        } finally {
          _reloading = false;
        }
      }
      var top = 0;
      for (final k in SyncClock.keys) {
        final v = SyncClock.get(k).abs();
        if (v > top) top = v;
      }
      if (top != _s.setting<int>('syncWrote', 0) || !devices.containsKey('$me.json')) {
        final snap = _snapshot();
        final bytes = await Isolate.run(() => Uint8List.fromList(utf8.encode(jsonEncode(snap))));
        final ok = await t.write('devices/$me.json', bytes);
        if (!ok) throw const HttpException('No se pudo subir la copia de este dispositivo');
        _s.setSettingQuiet('syncWrote', top);
      }
      final now = DateTime.now();
      _s.setSettingQuiet('syncLast', now.toIso8601String());
      status.value = applied > 0 ? 'Al día · $applied cambios traídos' : 'Al día';
    } catch (e) {
      error = e is SocketException
          ? 'Sin conexión: ${e.message}'
          : e is HttpException
              ? e.message
              : e is FileSystemException
                  ? 'No se puede escribir en la carpeta: ${e.osError?.message ?? e.message}'
                  : 'Error al sincronizar: $e';
      status.value = error;
    } finally {
      _running = false;
      if (_again) {
        _again = false;
        Future.delayed(const Duration(seconds: 2), run);
      }
    }
    return error;
  }

  static Map<String, dynamic> _snapshot() {
    final rec = <String, List<Object?>>{};
    for (final st in stores) {
      final b = Hive.box<String>(st);
      for (final k in b.keys) {
        final key = '$st/$k';
        if (SyncClock.localOnly.contains(key)) continue;
        final raw = b.get(k);
        if (raw == null || _skip(st, raw)) continue;
        rec[key] = [SyncClock.get(key).abs().clamp(1, 1 << 53), raw];
      }
    }
    for (final key in SyncClock.keys) {
      final v = SyncClock.get(key);
      if (v < 0 && !rec.containsKey(key)) rec[key] = [-v, null];
    }
    return {'app': 'tiqo-sync', 'v': 1, 'device': deviceId, 'name': _s.setting<String>('syncName', Platform.localHostname), 'at': DateTime.now().millisecondsSinceEpoch, 'records': rec};
  }

  static int _merge(Map j) {
    if (j['app'] != 'tiqo-sync') return 0;
    final rec = j['records'];
    if (rec is! Map) return 0;
    var n = 0;
    SyncClock.applying = true;
    try {
      for (final e in rec.entries) {
        final key = '${e.key}';
        final slash = key.indexOf('/');
        if (slash < 0 || SyncClock.localOnly.contains(key)) continue;
        final store = key.substring(0, slash);
        if (!stores.contains(store)) continue;
        final id = key.substring(slash + 1);
        final v = e.value;
        if (v is! List || v.length < 2 || v[0] is! num) continue;
        final remote = (v[0] as num).toInt();
        final local = SyncClock.get(key).abs();
        if (remote <= local) continue;
        final b = Hive.box<String>(store);
        final raw = v[1];
        if (raw == null) {
          if (b.containsKey(id)) b.delete(id);
          SyncClock.set(key, -remote);
        } else if (raw is String) {
          if (_skip(store, raw)) continue;
          b.put(id, raw);
          SyncClock.set(key, remote);
        } else {
          continue;
        }
        n++;
      }
    } finally {
      SyncClock.applying = false;
    }
    return n;
  }

  static Future<String?> test() async {
    final t = _transport();
    if (t == null) return 'Falta configurar la sincronización.';
    try {
      await t.ensure();
      final ok = await t.write('devices/.prueba', Uint8List.fromList(utf8.encode('ok')));
      return ok ? null : 'No se pudo escribir en el destino.';
    } catch (e) {
      return '$e';
    }
  }
}

import 'package:flutter/widgets.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';

import '../data/app_state.dart';
import '../data/sync_clock.dart';
import '../data/vault.dart';
import 'net/net.dart';

abstract class _Transport {
  Future<void> ensure();
  Future<Map<String, int>> list(String dir);
  Future<Uint8List?> read(String path);
  Future<bool> write(String path, Uint8List bytes);
}

class _Folder implements _Transport {
  _Folder(this.root);
  final String root;

  String _p(String rel) => '$root${Platform.pathSeparator}tiqo-sync${Platform.pathSeparator}${rel.replaceAll('/', Platform.pathSeparator)}';

  @override
  Future<void> ensure() async {
    await Directory(_p('devices')).create(recursive: true);
    await Directory(_p('files')).create(recursive: true);
  }

  @override
  Future<Map<String, int>> list(String dir) async {
    final d = Directory(_p(dir));
    if (!await d.exists()) return {};
    final out = <String, int>{};
    await for (final e in d.list()) {
      if (e is! File) continue;
      final name = e.path.split(Platform.pathSeparator).last;
      if (name.endsWith('.tmp')) continue;
      out[name] = (await e.stat()).modified.millisecondsSinceEpoch;
    }
    return out;
  }

  @override
  Future<Uint8List?> read(String path) async {
    final f = File(_p(path));
    return await f.exists() ? f.readAsBytes() : null;
  }

  @override
  Future<bool> write(String path, Uint8List bytes) async {
    final f = File(_p(path));
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    if (await f.exists()) await f.delete();
    await tmp.rename(f.path);
    return true;
  }
}

class _Dav implements _Transport {
  _Dav(String url, this.user, this.pass) : base = url.endsWith('/') ? url : '$url/';
  final String base;
  final String user;
  final String pass;

  String _u(String rel) => '${base}tiqo-sync/$rel';

  @override
  Future<void> ensure() async {
    for (final d in ['', 'devices/', 'files/']) {
      final (code, _) = await davRequest('MKCOL', _u(d), user: user, pass: pass);
      if (code == 0) throw const SocketException('Sin conexión con el servidor WebDAV');
      if (code == 401 || code == 403) throw const HttpException('Usuario o contraseña de WebDAV no válidos');
    }
  }

  @override
  Future<Map<String, int>> list(String dir) async {
    final (code, body) = await davRequest('PROPFIND', _u('$dir/'), user: user, pass: pass, headers: {'Depth': '1', 'Content-Type': 'application/xml'},
        body: Uint8List.fromList(utf8.encode('<?xml version="1.0"?><d:propfind xmlns:d="DAV:"><d:prop><d:getlastmodified/><d:getetag/></d:prop></d:propfind>')));
    if (code != 207 || body == null) return {};
    final xml = utf8.decode(body, allowMalformed: true);
    final out = <String, int>{};
    for (final m in RegExp(r'<(?:\w+:)?response\b[^>]*>(.*?)</(?:\w+:)?response>', dotAll: true).allMatches(xml)) {
      final r = m.group(1)!;
      final href = RegExp(r'<(?:\w+:)?href>([^<]+)</').firstMatch(r)?.group(1);
      if (href == null || href.endsWith('/')) continue;
      final name = Uri.decodeComponent(href.split('/').last);
      final tag = RegExp(r'<(?:\w+:)?getetag>([^<]*)</').firstMatch(r)?.group(1) ?? '';
      final mod = RegExp(r'<(?:\w+:)?getlastmodified>([^<]+)</').firstMatch(r)?.group(1) ?? '';
      out[name] = Object.hash(tag, mod);
    }
    return out;
  }

  @override
  Future<Uint8List?> read(String path) async {
    final (code, body) = await davRequest('GET', _u(path), user: user, pass: pass);
    return code >= 200 && code < 300 ? body : null;
  }

  @override
  Future<bool> write(String path, Uint8List bytes) async {
    final (code, _) = await davRequest('PUT', _u(path), user: user, pass: pass, body: bytes, headers: {'Content-Type': 'application/octet-stream'});
    return code >= 200 && code < 300;
  }
}

class Sync {
  Sync._();

  static const stores = ['tasks', 'lists', 'habits', 'focus', 'countdowns', 'filters', 'calsources', 'calevents', 'notes', 'subjects', 'sketches', 'boards', 'vaultmisc'];

  static final status = ValueNotifier<String>('');
  static bool get supported => true;
  static Timer? _timer;
  static Timer? _soon;
  static bool _running = false;
  static bool _again = false;
  static final Map<String, int> _seen = {};

  static AppState get _s => AppState.instance;

  static String get mode => _s.setting<String>('syncMode', '');
  static bool get on => mode.isNotEmpty;

  static String get deviceId {
    var id = _s.setting<String>('syncDevice', '');
    if (id.isEmpty) {
      id = const Uuid().v4();
      _s.setSettingQuiet('syncDevice', id);
    }
    return id;
  }

  static _Transport? _transport() => switch (mode) {
        'folder' when _s.setting<String>('syncDir', '').isNotEmpty => _Folder(_s.setting<String>('syncDir', '')),
        'webdav' when _s.setting<String>('syncUrl', '').isNotEmpty => _Dav(_s.setting<String>('syncUrl', ''), _s.setting<String>('syncUser', ''), _s.setting<String>('syncPass', '')),
        _ => null,
      };

  static AppLifecycleListener? _life;

  static void start() {
    _timer?.cancel();
    _life ??= AppLifecycleListener(onPause: () {
      if (on) run();
    }, onResume: () {
      if (on) run();
    });
    _s.removeListener(_changed);
    Vault.instance.removeListener(_changed);
    if (!on) return;
    _timer = Timer.periodic(const Duration(minutes: 3), (_) => run());
    _s.addListener(_changed);
    Vault.instance.addListener(_changed);
    Future.delayed(const Duration(seconds: 3), run);
  }

  static bool _reloading = false;

  static void _changed() {
    if (SyncClock.applying || _reloading || !on) return;
    _soon?.cancel();
    _soon = Timer(const Duration(seconds: 20), run);
  }

  static void _bootstrap() {
    if (_s.setting('syncBoot', false)) return;
    SyncClock.applying = true;
    try {
      for (final st in stores) {
        final b = Hive.box<String>(st);
        for (final k in b.keys) {
          final key = '$st/$k';
          if (SyncClock.localOnly.contains(key)) continue;
          if (SyncClock.get(key) == 0) SyncClock.set(key, 1);
        }
      }
    } finally {
      SyncClock.applying = false;
    }
    _s.setSettingQuiet('syncBoot', true);
  }

  static bool _skip(String store, String raw) => store == 'calevents' && RegExp(r'"calendar":"[^"]+').hasMatch(raw);

  static Future<String?> run() async {
    if (!on) return null;
    if (_running) {
      _again = true;
      return null;
    }
    final t = _transport();
    if (t == null) return 'Falta configurar la sincronización.';
    _running = true;
    status.value = 'Sincronizando…';
    String? error;
    try {
      _bootstrap();
      await t.ensure();
      final me = deviceId;
      final devices = await t.list('devices');
      var applied = 0;
      for (final e in devices.entries) {
        if (e.key == '$me.json' || !e.key.endsWith('.json')) continue;
        if (_seen[e.key] == e.value) continue;
        final raw = await t.read('devices/${e.key}');
        if (raw == null) continue;
        final decoded = await Isolate.run(() => jsonDecode(utf8.decode(raw)));
        if (decoded is Map) applied += _merge(decoded);
        _seen[e.key] = e.value;
      }
      final files = await t.list('files');
      final fbox = Hive.box<Uint8List>('attachments');
      for (final name in files.keys) {
        if (fbox.containsKey(name)) continue;
        final b = await t.read('files/$name');
        if (b != null) await fbox.put(name, b);
      }
      for (final k in fbox.keys) {
        final id = '$k';
        if (files.containsKey(id)) continue;
        final b = fbox.get(k);
        if (b != null) await t.write('files/$id', b);
      }
      if (applied > 0) {
        _reloading = true;
        try {
          _s.reloadFromDisk();
          Vault.instance.reloadFromDisk();
        } finally {
          _reloading = false;
        }
      }
      var top = 0;
      for (final k in SyncClock.keys) {
        final v = SyncClock.get(k).abs();
        if (v > top) top = v;
      }
      if (top != _s.setting<int>('syncWrote', 0) || !devices.containsKey('$me.json')) {
        final snap = _snapshot();
        final bytes = await Isolate.run(() => Uint8List.fromList(utf8.encode(jsonEncode(snap))));
        final ok = await t.write('devices/$me.json', bytes);
        if (!ok) throw const HttpException('No se pudo subir la copia de este dispositivo');
        _s.setSettingQuiet('syncWrote', top);
      }
      final now = DateTime.now();
      _s.setSettingQuiet('syncLast', now.toIso8601String());
      status.value = applied > 0 ? 'Al día · $applied cambios traídos' : 'Al día';
    } catch (e) {
      error = e is SocketException
          ? 'Sin conexión: ${e.message}'
          : e is HttpException
              ? e.message
              : e is FileSystemException
                  ? 'No se puede escribir en la carpeta: ${e.osError?.message ?? e.message}'
                  : 'Error al sincronizar: $e';
      status.value = error;
    } finally {
      _running = false;
      if (_again) {
        _again = false;
        Future.delayed(const Duration(seconds: 2), run);
      }
    }
    return error;
  }

  static Map<String, dynamic> _snapshot() {
    final rec = <String, List<Object?>>{};
    for (final st in stores) {
      final b = Hive.box<String>(st);
      for (final k in b.keys) {
        final key = '$st/$k';
        if (SyncClock.localOnly.contains(key)) continue;
        final raw = b.get(k);
        if (raw == null || _skip(st, raw)) continue;
        rec[key] = [SyncClock.get(key).abs().clamp(1, 1 << 53), raw];
      }
    }
    for (final key in SyncClock.keys) {
      final v = SyncClock.get(key);
      if (v < 0 && !rec.containsKey(key)) rec[key] = [-v, null];
    }
    return {'app': 'tiqo-sync', 'v': 1, 'device': deviceId, 'name': _s.setting<String>('syncName', Platform.localHostname), 'at': DateTime.now().millisecondsSinceEpoch, 'records': rec};
  }

  static int _merge(Map j) {
    if (j['app'] != 'tiqo-sync') return 0;
    final rec = j['records'];
    if (rec is! Map) return 0;
    var n = 0;
    SyncClock.applying = true;
    try {
      for (final e in rec.entries) {
        final key = '${e.key}';
        final slash = key.indexOf('/');
        if (slash < 0 || SyncClock.localOnly.contains(key)) continue;
        final store = key.substring(0, slash);
        if (!stores.contains(store)) continue;
        final id = key.substring(slash + 1);
        final v = e.value;
        if (v is! List || v.length < 2 || v[0] is! num) continue;
        final remote = (v[0] as num).toInt();
        final local = SyncClock.get(key).abs();
        if (remote <= local) continue;
        final b = Hive.box<String>(store);
        final raw = v[1];
        if (raw == null) {
          if (b.containsKey(id)) b.delete(id);
          SyncClock.set(key, -remote);
        } else if (raw is String) {
          if (_skip(store, raw)) continue;
          b.put(id, raw);
          SyncClock.set(key, remote);
        } else {
          continue;
        }
        n++;
      }
    } finally {
      SyncClock.applying = false;
    }
    return n;
  }

  static Future<String?> test() async {
    final t = _transport();
    if (t == null) return 'Falta configurar la sincronización.';
    try {
      await t.ensure();
      final ok = await t.write('devices/.prueba', Uint8List.fromList(utf8.encode('ok')));
      return ok ? null : 'No se pudo escribir en el destino.';
    } catch (e) {
      return '$e';
    }
  }
}
