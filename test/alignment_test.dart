import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/demo.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/main.dart';
import 'package:tiqo/mobile/m_kit.dart' show M;
import 'package:tiqo/ui/ascii/ascii_field.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/kit.dart';
import 'package:tiqo/ui/notes/notes_view.dart';
import 'package:tiqo/ui/tasks/board.dart' show TasksHeader;

import 'align.dart';

AppState? _state;

Future<void> _load() async {
  AsciiMotion.enabled = false;
  if (_state != null) return;
  await initializeDateFormatting();
  final loader = FontLoader('Inter');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    loader.addFont(File('fonts/Inter-$w.ttf').readAsBytes().then((b) => ByteData.view(b.buffer)));
  }
  await loader.load();
  final dir = await Directory.systemTemp.createTemp('tiqo_align');
  _state = await AppState.load(path: dir.path);
  await Vault.instance.load();
  seedDemo(_state!);
  seedDemoNotes(Vault.instance);
  seedDemoDbs(Vault.instance);
  seedDemoBoard(Vault.instance);
  Vault.instance
    ..newSketch(title: 'Esquema de física con un nombre muy largo para ver si cabe', folder: 'Estudios', scene: '{"elements":[]}')
    ..openedFile('Apuntes de Historia.md', '/no/existe/Apuntes.md', 1200)
    ..openedFile('Gastos.csv', '/no/existe/Gastos.csv', 900);
}

Future<void> _pump(WidgetTester t) async {
  for (var i = 0; i < 14; i++) {
    await t.pump(const Duration(milliseconds: 80));
  }
}

void main() {
  AppState s() => AppState.instance;
  final screens = <String, (Dest, Future<void> Function(WidgetTester))>{
    'lista': (Dest.tasks, (t) async => s().setView(Nav.instance.sel, 'list')),
    'columnas': (Dest.tasks, (t) async => s().setView(Nav.instance.sel, 'kanban')),
    'cronograma': (Dest.tasks, (t) async => s().setView(Nav.instance.sel, 'timeline')),
    'matriz': (Dest.matrix, (t) async {}),
    'notas': (Dest.notes, (t) async => NoteNav.instance.filter()),
    'bases': (Dest.data, (t) async {}),
    'archivos': (Dest.files, (t) async {}),
    'tableros': (Dest.board, (t) async {}),
    'lienzos': (Dest.canvas, (t) async {}),
  };

  for (final (label, size) in [('escritorio', const Size(1440, 900)), ('ventana pequeña', const Size(900, 700)), ('móvil', const Size(390, 844))]) {
    for (final e in screens.entries) {
      testWidgets('${e.key} en $label: todo empieza y acaba en el mismo borde', (t) async {
        final phone = label == 'móvil';
        if (!phone) debugDefaultTargetPlatformOverride = TargetPlatform.linux;
        await t.runAsync(_load);
        t.view.physicalSize = size;
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        Nav.instance
          ..select(const Sel.smart(SmartList.all))
          ..dest = Dest.home;
        await t.pumpWidget(MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: s()),
            ChangeNotifierProvider.value(value: Nav.instance),
            ChangeNotifierProvider.value(value: FocusController.instance),
            ChangeNotifierProvider.value(value: Wallpaper.instance),
            ChangeNotifierProvider.value(value: Vault.instance),
            ChangeNotifierProvider.value(value: NoteNav.instance),
          ],
          child: const TiqoApp(),
        ));
        await _pump(t);
        Nav.instance.go(e.value.$1);
        await _pump(t);
        await e.value.$2(t);
        await _pump(t);

        final heads = find.byType(TasksHeader), head = heads.evaluate().isNotEmpty ? heads : find.byType(PageHead);
        final page = head.evaluate().isEmpty ? find.byType(Scrollable).first : find.ancestor(of: head.first, matching: find.byType(Column)).first;
        final area = t.getRect(page);
        final side = phone ? M.side : kSide;
        final bad = crooked(page.evaluate().first.renderObject!, left: area.left + side, right: area.right - side);
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 8));
        debugDefaultTargetPlatformOverride = null;
        expect(bad, isEmpty, reason: bad.join('\n'));
      });
    }
  }
}
