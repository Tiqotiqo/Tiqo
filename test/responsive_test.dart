import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/demo.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/main.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/notes/notes_view.dart';

AppState? _state;

Future<AppState> _load() async {
  AsciiMotion.enabled = false;
  if (_state != null) return _state!;
  await initializeDateFormatting('es');
  Intl.defaultLocale = 'es';
  final geist = FontLoader('Geist');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    geist.addFont(File('fonts/Geist-$w.ttf').readAsBytes().then((b) => ByteData.view(b.buffer)));
  }
  await geist.load();
  final inter = FontLoader('Inter');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    inter.addFont(File('fonts/Inter-$w.ttf').readAsBytes().then((b) => ByteData.view(b.buffer)));
  }
  await inter.load();
  final heavy = FontLoader('NunitoHeavy');
  for (final w in ['600', '700', '800', '900']) {
    heavy.addFont(File('fonts/Nunito-$w.ttf').readAsBytes().then((b) => ByteData.view(b.buffer)));
  }
  await heavy.load();
  final dir = await Directory.systemTemp.createTemp('tiqo_resp');
  _state = await AppState.load(path: dir.path);
  await Vault.instance.load();
  seedDemo(_state!);
  seedDemoNotes(Vault.instance);
  seedDemoStudy(Vault.instance);
  return _state!;
}

Future<AppState> _boot(WidgetTester tester, Size size) async {
  late AppState s;
  await tester.runAsync(() async {
    s = await _load();
  });
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  Nav.instance.dest = Dest.today;
  Nav.instance.sel = const Sel.smart(SmartList.today);
  Nav.instance.openTask = null;
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: s),
        ChangeNotifierProvider.value(value: Nav.instance),
        ChangeNotifierProvider.value(value: FocusController.instance),
        ChangeNotifierProvider.value(value: Wallpaper.instance),
        ChangeNotifierProvider.value(value: Vault.instance),
        ChangeNotifierProvider.value(value: NoteNav.instance),
      ],
      child: const TiqoApp(),
    ),
  );
  return s;
}

String _describe(FlutterErrorDetails d) {
  final deep = d.toString();
  final lines = deep.split('\n').map((l) => l.trim()).toList();
  final msg = d.exceptionAsString().split('\n').first.trim();
  final where = <String>{};
  final re = RegExp(r'(lib/[\w/\.]+\.dart:\d+(?::\d+)?)');
  for (var i = 0; i < lines.length; i++) {
    if (lines[i].contains('relevant error-causing widget')) {
      for (var j = i; j < lines.length && j < i + 3; j++) {
        final m = re.firstMatch(lines[j]);
        if (m != null) {
          where.add(m.group(1)!);
          break;
        }
      }
    }
  }
  if (where.isEmpty) {
    final m = re.firstMatch('${d.stack ?? ''}');
    if (m != null) where.add(m.group(1)!);
  }
  return '$msg @ ${where.isEmpty ? '?' : where.join(', ')}';
}

class _Combo {
  const _Combo(this.name, this.size, [this.scale = 1.0]);
  final String name;
  final Size size;
  final double scale;
}

const _combos = [
  _Combo('360x640', Size(360, 640)),
  _Combo('412x915', Size(412, 915)),
  _Combo('800x1280', Size(800, 1280)),
  _Combo('1280x800', Size(1280, 800)),
  _Combo('1920x1080', Size(1920, 1080)),
  _Combo('3840x2160', Size(3840, 2160)),
  _Combo('360x640@1.3', Size(360, 640), 1.3),
];

Future<void> _sweep(WidgetTester tester, String where, Future<void> Function(Future<void> Function(String) settle) body) async {
  final errors = <String>[];
  final prev = FlutterError.onError;
  FlutterError.onError = (d) => errors.add(_describe(d));
  Future<void> settle(String step) async {
    try {
      await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
    } catch (e) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    final ex = tester.takeException();
    if (ex != null) errors.add('$step: ${'$ex'.split('\n').first}');
  }

  try {
    await body(settle);
  } catch (e) {
    errors.add('excepción: ${'$e'.split('\n').first}');
  } finally {
    FlutterError.onError = prev;
  }
  final uniq = errors.toSet().toList();
  for (final e in uniq) {
    debugPrint('RESP|$where|$e');
  }
  expect(uniq, isEmpty, reason: '$where\n${uniq.join('\n')}');
}

void main() {
  for (final c in _combos) {
    group(c.name, () {
      for (final d in Dest.values) {
        testWidgets('${d.name} a ${c.name}', (tester) async {
          final s = await _boot(tester, c.size);
          s.setSetting('textScale', c.scale);
          addTearDown(() => s.setSetting('textScale', 1.0));
          await _sweep(tester, '${d.name}|${c.name}', (settle) async {
            await settle('arranque');
            Nav.instance.go(d);
            await settle('ir a ${d.name}');
          });
        });
      }

      testWidgets('detalle de tarea a ${c.name}', (tester) async {
        final s = await _boot(tester, c.size);
        s.setSetting('textScale', c.scale);
        addTearDown(() => s.setSetting('textScale', 1.0));
        await _sweep(tester, 'detalle|${c.name}', (settle) async {
          await settle('arranque');
          Nav.instance.go(Dest.tasks);
          Nav.instance.select(const Sel.smart(SmartList.all));
          await settle('tareas');
          final open = s.tasks.values.where((t) => t.isOpen).toList();
          expect(open, isNotEmpty);
          Nav.instance.open(open.first.id);
          await settle('abrir detalle');
        });
        Nav.instance.openTask = null;
      });
    });
  }
}
