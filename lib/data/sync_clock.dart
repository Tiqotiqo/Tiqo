import 'package:hive_ce_flutter/hive_flutter.dart';

abstract final class SyncClock {
  static Box<int>? _box;
  static bool applying = false;

  static const localOnly = {'vaultmisc/recent', 'vaultmisc/chat', 'vaultmisc/seeded'};

  static Future<void> open(Future<Box<int>> Function(String) opener) async => _box ??= await opener('syncclock');

  static bool get ready => _box != null;

  static void put(String store, String id) => _stamp(store, id, 1);

  static void del(String store, String id) => _stamp(store, id, -1);

  static void _stamp(String store, String id, int sign) {
    final b = _box;
    if (b == null || applying) return;
    final k = '${store.toLowerCase()}/$id';
    if (localOnly.contains(k)) return;
    b.put(k, sign * DateTime.now().millisecondsSinceEpoch);
  }

  static int get(String key) => _box?.get(key) ?? 0;

  static void set(String key, int v) => _box?.put(key, v);

  static Iterable<String> get keys => _box?.keys.cast<String>() ?? const [];
}
