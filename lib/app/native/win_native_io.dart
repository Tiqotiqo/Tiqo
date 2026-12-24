import 'package:flutter/services.dart' show MethodChannel;
import 'package:url_launcher/url_launcher.dart';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';
import '../lang.dart';

bool get isWindowsDesktop => Platform.isWindows;

bool get isLinuxDesktop => Platform.isLinux;

bool get isDesktop => Platform.isWindows || Platform.isLinux || Platform.isMacOS;

bool get hasNativeWindow => Platform.isWindows || Platform.isLinux;

String get desktopName => Platform.isWindows ? 'Windows' : Platform.isMacOS ? 'macOS' : 'Linux';

const _windowChannel = MethodChannel('tiqo/window');

int _hwnd = 0;

int _window() {
  if (_hwnd != 0 && IsWindow(_hwnd) != 0) return _hwnd;
  final cls = 'FLUTTER_RUNNER_WIN32_WINDOW'.toNativeUtf16();
  final pid = GetCurrentProcessId();
  final out = calloc<Uint32>();
  try {
    var h = FindWindowEx(0, 0, cls, nullptr);
    while (h != 0) {
      GetWindowThreadProcessId(h, out);
      if (out.value == pid) break;
      h = FindWindowEx(0, h, cls, nullptr);
    }
    _hwnd = h;
  } finally {
    free(cls);
    free(out);
  }
  return _hwnd;
}

String? desktopWallpaperPath() {
  if (!Platform.isWindows) return null;
  final buf = wsalloc(MAX_PATH);
  try {
    final ok = SystemParametersInfo(SPI_GETDESKWALLPAPER, MAX_PATH, buf, 0);
    if (ok == 0) return null;
    final path = buf.toDartString();
    if (path.isNotEmpty && File(path).existsSync()) return path;
    final transcoded = '${Platform.environment['APPDATA']}\\Microsoft\\Windows\\Themes\\TranscodedWallpaper';
    return File(transcoded).existsSync() ? transcoded : null;
  } finally {
    free(buf);
  }
}

Rect? clientRectOnScreen() {
  if (!Platform.isWindows) return null;
  final h = _window();
  if (h == 0) return null;
  final pt = calloc<POINT>();
  final rc = calloc<RECT>();
  try {
    ClientToScreen(h, pt);
    GetClientRect(h, rc);
    return Rect.fromLTWH(pt.ref.x.toDouble(), pt.ref.y.toDouble(), (rc.ref.right - rc.ref.left).toDouble(), (rc.ref.bottom - rc.ref.top).toDouble());
  } finally {
    free(pt);
    free(rc);
  }
}

void hideTitleBar(bool hide) {
  if (!Platform.isWindows) return;
  final h = _window();
  if (h == 0) return;
  final style = GetWindowLongPtr(h, GWL_STYLE);
  final next = hide ? (style & ~WS_CAPTION) | WS_THICKFRAME : style | WS_CAPTION;
  if (next == style) return;
  SetWindowLongPtr(h, GWL_STYLE, next);
  SetWindowPos(h, 0, 0, 0, 0, 0, SWP_FRAMECHANGED | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
}

void startWindowDrag() {
  if (!Platform.isWindows) return;
  final h = _window();
  if (h == 0) return;
  ReleaseCapture();
  SendMessage(h, WM_NCLBUTTONDOWN, HTCAPTION, 0);
  final cls = 'FLUTTERVIEW'.toNativeUtf16();
  final view = FindWindowEx(h, 0, cls, nullptr);
  free(cls);
  if (view == 0) return;
  final pt = calloc<POINT>();
  try {
    GetCursorPos(pt);
    ScreenToClient(view, pt);
    PostMessage(view, WM_LBUTTONUP, 0, ((pt.ref.y & 0xFFFF) << 16) | (pt.ref.x & 0xFFFF));
  } finally {
    free(pt);
  }
}

void flashWindow() {
  if (Platform.isLinux) {
    _windowChannel.invokeMethod('flash').catchError((_) => null);
    return;
  }
  if (!Platform.isWindows) return;
  final h = _window();
  if (h == 0 || GetForegroundWindow() == h) return;
  _flash(h, 1);
}

final _flash = DynamicLibrary.open('user32.dll').lookupFunction<Int32 Function(IntPtr, Int32), int Function(int, int)>('FlashWindow');

void minimizeWindow() {
  if (!Platform.isWindows) return;
  final h = _window();
  if (h != 0) ShowWindow(h, SW_MINIMIZE);
}

void toggleMaximizeWindow() {
  if (!Platform.isWindows) return;
  final h = _window();
  if (h == 0) return;
  ShowWindow(h, IsZoomed(h) != 0 ? SW_RESTORE : SW_MAXIMIZE);
}

void closeWindow() {
  if (!Platform.isWindows) return;
  final h = _window();
  if (h != 0) PostMessage(h, WM_CLOSE, 0, 0);
}

Future<Uint8List?> readNativeFile(String path) async {
  try {
    final f = File(path);
    return await f.exists() ? await f.readAsBytes() : null;
  } catch (_) {
    return null;
  }
}

Future<String?> connectClaudeDesktop(int port, {required String token}) async {
  if (!Platform.isWindows && !Platform.isMacOS && !Platform.isLinux) return tr('Desktop only.', 'Solo en el ordenador.');
  try {
    final npx = await Process.run(Platform.isWindows ? 'where' : 'which', ['npx']);
    if (npx.exitCode != 0) return tr('Node.js is missing (Claude Desktop uses it to talk to Tiqotiqo). Install it from nodejs.org and press again.', 'Falta Node.js (lo usa Claude Desktop para hablar con Tiqotiqo). Instálalo desde nodejs.org y vuelve a pulsar.');
  } catch (_) {}
  final home = Platform.environment['HOME'] ?? '';
  if (Platform.isMacOS && home.contains('/Library/Containers/')) {
    return tr('macOS doesn\'t let Tiqotiqo edit that file. The setup is copied: paste it in Claude Desktop, Settings, Developer, Edit Config.', 'macOS no deja que Tiqotiqo toque ese archivo. La configuración está copiada: pégala en Claude Desktop, Ajustes, Desarrollador, Editar configuración.');
  }
  final xdg = Platform.environment['XDG_CONFIG_HOME'];
  final dir = Platform.isWindows
      ? '${Platform.environment['APPDATA']}\\Claude'
      : Platform.isMacOS
          ? '$home/Library/Application Support/Claude'
          : '${xdg != null && xdg.isNotEmpty ? xdg : '$home/.config'}/Claude';
  final file = File(Platform.isWindows ? '$dir\\claude_desktop_config.json' : '$dir/claude_desktop_config.json');
  try {
    Map<String, dynamic> cfg = {};
    if (await file.exists()) {
      final text = await file.readAsString();
      final backup = File('${file.path}.antes-de-tiqo');
      if (!await backup.exists()) await backup.writeAsString(text);
      if (text.trim().isNotEmpty) cfg = Map<String, dynamic>.from(jsonDecode(text) as Map);
    } else {
      await Directory(dir).create(recursive: true);
    }
    final servers = Map<String, dynamic>.from((cfg['mcpServers'] as Map?) ?? {});
    final url = 'http://127.0.0.1:$port/mcp';
    const args = ['-y', 'mcp-remote'];
    const header = ['--header', r'Authorization:${TIQO_AUTH}'];
    servers['tiqo'] = {
      'command': Platform.isWindows ? 'cmd' : 'npx',
      'args': [if (Platform.isWindows) ...['/c', 'npx'], ...args, url, ...header],
      'env': {'TIQO_AUTH': 'Bearer $token'},
    };
    cfg['mcpServers'] = servers;
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(cfg));
    return null;
  } catch (e) {
    return tr('Couldn\'t write the Claude Desktop config: $e', 'No se pudo escribir la configuración de Claude Desktop: $e');
  }
}

Future<bool> openExternal(String target) async {
  if (Platform.isAndroid || Platform.isIOS) {
    final uri = target.contains('://') || target.startsWith('mailto:') ? Uri.tryParse(target) : Uri.file(target);
    if (uri == null) return false;
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
  try {
    if (Platform.isWindows) {
      await Process.run('rundll32', ['url.dll,FileProtocolHandler', target]);
    } else if (Platform.isMacOS) {
      await Process.run('open', [target]);
    } else {
      await Process.run('xdg-open', [target]);
    }
    return true;
  } catch (_) {
    return false;
  }
}
