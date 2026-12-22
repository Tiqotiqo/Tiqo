import 'dart:typed_data';
import 'dart:ui';
import '../lang.dart';

bool get isWindowsDesktop => false;

bool get isLinuxDesktop => false;

bool get isDesktop => false;

bool get hasNativeWindow => false;

String get desktopName => '';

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

Future<String?> connectClaudeDesktop(int port, {required String token}) async => tr('Only in the desktop app.', 'Solo en la app de escritorio.');
