export 'updates_stub.dart' if (dart.library.io) 'updates_io.dart';

const appVersion = '0.1.0';
const appChannel = 'beta';
const updateFeed = 'https://api.github.com/repos/Tiqotiqo/Tiqo/releases/latest';
const websiteUrl = 'https://tiqotiqo.github.io';
const repoUrl = 'https://github.com/Tiqotiqo/Tiqo';
const issuesUrl = 'https://github.com/Tiqotiqo/Tiqo/issues/new/choose';
const contactEmail = 'inlitx@proton.me';
const supportUrl = 'https://ko-fi.com/inlitx';

class UpdateInfo {
  const UpdateInfo(this.version, {this.notes = '', this.url = ''});
  final String version;
  final String notes;
  final String url;
}

bool isNewer(String remote, String local) {
  List<int> p(String v) => [for (final x in v.replaceFirst(RegExp(r'^v'), '').split(RegExp(r'[.+-]')).take(3)) int.tryParse(x) ?? 0];
  final a = p(remote), b = p(local);
  for (var i = 0; i < 3; i++) {
    final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
    if (x != y) return x > y;
  }
  return false;
}
