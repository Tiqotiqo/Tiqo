import 'dart:convert';
import 'dart:io';

import 'updates.dart';

Future<UpdateInfo?> fetchLatest() async {
  if (updateFeed.isEmpty) return null;
  final c = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final req = await c.getUrl(Uri.parse(updateFeed));
    req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
    req.headers.set(HttpHeaders.userAgentHeader, 'tiqotiqo');
    final res = await req.close().timeout(const Duration(seconds: 10));
    if (res.statusCode == 404) return null;
    if (res.statusCode != 200) throw HttpException('status ${res.statusCode}');
    final m = jsonDecode(await res.transform(utf8.decoder).join()) as Map<String, dynamic>;
    final tag = (m['tag_name'] ?? m['version'] ?? '') as String;
    if (tag.isEmpty) return null;
    return UpdateInfo(tag.replaceFirst(RegExp(r'^v'), ''), notes: (m['body'] ?? '') as String, url: (m['html_url'] ?? m['url'] ?? '') as String);
  } finally {
    c.close(force: true);
  }
}
