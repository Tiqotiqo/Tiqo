import 'dart:typed_data';
import 'dart:ui';

bool get isWindowsDesktop => false;

String? desktopWallpaperPath() => null;

Rect? clientRectOnScreen() => null;

void hideTitleBar(bool hide) {}

void startWindowDrag() {}

void minimizeWindow() {}

void toggleMaximizeWindow() {}

void closeWindow() {}

Future<Uint8List?> readNativeFile(String path) async => null;

void flashWindow() {}

Future<bool> openExternal(String target) async => false;

Future<String?> connectClaudeDesktop(int port) async => 'Solo en la app de escritorio.';
