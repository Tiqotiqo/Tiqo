import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

bool get isWindowsDesktop => Platform.isWindows;

int _hwnd = 0;

int _window() {
  if (_hwnd != 0 && IsWindow(_hwnd) != 0) return _hwnd;
  final cls = 'FLUTTER_RUNNER_WIN32_WINDOW'.toNativeUtf16();
  final pid = GetCurrentProcessId();
  final out = calloc<Uint32>();
  var h = FindWindowEx(0, 0, cls, nullptr);
  while (h != 0) {
    GetWindowThreadProcessId(h, out);
    if (out.value == pid) break;
    h = FindWindowEx(0, h, cls, nullptr);
  }
  _hwnd = h;
  free(cls);
  free(out);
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
  GetCursorPos(pt);
  ScreenToClient(view, pt);
  PostMessage(view, WM_LBUTTONUP, 0, (pt.ref.y << 16) | (pt.ref.x & 0xFFFF));
  free(pt);
}

void flashWindow() {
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
  final f = File(path);
  return f.existsSync() ? f.readAsBytes() : null;
}

Future<bool> openExternal(String target) async {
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
