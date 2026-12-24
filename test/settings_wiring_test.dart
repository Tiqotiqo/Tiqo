import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/rail.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/backups.dart';
import 'package:tiqo/main.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/kit.dart';
import 'package:tiqo/ui/notes/notes_view.dart';
import 'package:tiqo/ui/settings/settings_view.dart';

void main() {
  late AppState s;
  late Directory tmp;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    tmp = Directory.systemTemp.createTempSync('ajustes');
    s = await AppState.load(path: '${tmp.path}/datos');
    await Vault.instance.load();
  });
  tearDownAll(() => tmp.deleteSync(recursive: true));

  Future<void> boot(WidgetTester t, {Dest dest = Dest.tasks, String? sec, Size size = const Size(1400, 900)}) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SettingsView.debugSec = sec;
    Nav.instance.dest = dest;
    Nav.instance.openTask = null;
    await t.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider.value(value: s),
      ChangeNotifierProvider.value(value: Nav.instance),
      ChangeNotifierProvider.value(value: FocusController.instance),
      ChangeNotifierProvider.value(value: Wallpaper.instance),
      ChangeNotifierProvider.value(value: Vault.instance),
      ChangeNotifierProvider.value(value: NoteNav.instance),
    ], child: const TiqoApp()));
    await t.pump(const Duration(seconds: 1));
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
    SettingsView.debugSec = null;
    debugDefaultTargetPlatformOverride = null;
  }

  test('cada ajuste que se guarda se lee fuera de Ajustes', () {
    final files = [for (final f in Directory('lib').listSync(recursive: true)) if (f is File && f.path.endsWith('.dart')) (f.path.replaceAll('\\', '/'), f.readAsStringSync())];
    final wrote = <String, String>{};
    for (final (p, src) in files) {
      for (final m in RegExp(r"(?:setSetting(?:Quiet)?|\bsetW|\bw\.set)\(\s*'([\w:]+?):?(?:\$|')").allMatches(src)) {
        wrote[m[1]!.split(':').first] = p;
      }
    }
    expect(wrote.length, greaterThan(100));
    for (final e in wrote.entries) {
      final read = RegExp("(?:setting|_s\\.setting)(?:<[^(]*>)?\\(\\s*'${RegExp.escape(e.key)}|_settings\\.get\\('${RegExp.escape(e.key)}");
      expect(files.any((f) => (!f.$1.contains('ui/settings/') || f.$1.endsWith('sync_panel.dart')) && read.hasMatch(f.$2)), isTrue, reason: '«${e.key}» se guarda en ${e.value} y nadie lo usa');
    }
  });

  testWidgets('la barra lateral hace caso a lado, ancho, contadores y vistas', (t) async {
    s.addTask(Task(id: 'x1', title: 'Leer el tema 3', listId: s.activeLists.first.id, createdAt: DateTime.now(), updatedAt: DateTime.now()));
    await boot(t);
    final panel = find.byType(ListsPanel);
    final left = t.getRect(panel);
    expect(left.left, lessThan(200));
    s.setSetting('sideWidth', 330.0);
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400));
    expect(t.getSize(panel).width - left.width, closeTo(66, 1));
    s.setSetting('sideSide', 'right');
    await t.pump(const Duration(milliseconds: 400));
    expect(t.getRect(panel).left, greaterThan(1000));
    expect(t.takeException(), isNull);

    expect(find.descendant(of: panel, matching: find.text('Papelera')), findsOneWidget);
    s.setSetting('hiddenSmart', ['trash']);
    await t.pump();
    expect(find.descendant(of: panel, matching: find.text('Papelera')), findsNothing);

    final digits = find.descendant(of: panel, matching: find.byWidgetPredicate((w) => w is Text && RegExp(r'^\d+$').hasMatch(w.data ?? '')));
    expect(digits, findsWidgets);
    s.setSetting('sideCounts', false);
    await t.pump();
    expect(digits, findsNothing);
    for (final k in ['sideWidth', 'sideSide', 'hiddenSmart', 'sideCounts']) {
      s.setSetting(k, null);
    }
    await close(t);
  });

  testWidgets('volver a como venía quita lo cambiado y se puede deshacer', (t) async {
    s.setSetting('weekStart', 7);
    s.setSetting('use24h', false);
    await boot(t, dest: Dest.settings, sec: 'tareas');
    final back = find.widgetWithText(Btn, 'Volver a como venía');
    await t.ensureVisible(back);
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(back);
    await t.pump(const Duration(milliseconds: 500));
    expect((s.weekStart, s.use24h), (1, true));
    expect(back, findsNothing);
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.tap(find.text('Deshacer'));
    await t.pump(const Duration(milliseconds: 500));
    expect((s.weekStart, s.use24h), (7, false));
    s.setSetting('weekStart', null);
    s.setSetting('use24h', null);
    await close(t);
  });

  testWidgets('el buscador entiende palabras de la calle en los dos idiomas', (t) async {
    await boot(t, dest: Dest.settings, sec: 'apariencia');
    for (final (q, hit) in [('password', 'Bloquear con PIN'), ('contraseña', 'Bloquear con PIN'), ('wallpaper', 'Fondo'), ('excel', 'Llevar las tareas a una hoja de cálculo'), ('todoist', 'Traer tareas de otra app'), ('backup', 'Guardar una copia'), ('silencio', 'Sonido y parpadeo'), ('ingles', 'Idioma'), ('am pm', 'Formato de 24 horas')]) {
      await t.enterText(find.byType(TextField).first, q);
      await t.pump(const Duration(milliseconds: 400));
      expect(find.textContaining(hit, findRichText: true), findsWidgets, reason: q);
    }
    await close(t);
  });

  testWidgets('lo buscado en la paleta llega hecho a Ajustes', (t) async {
    expect(SettingsView.knows('contraseña'), isTrue);
    expect(SettingsView.knows('zzzz'), isFalse);
    await boot(t);
    SettingsView.ask.value = 'contraseña';
    Nav.instance.go(Dest.settings);
    await t.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('Bloquear con PIN', findRichText: true), findsWidgets);
    SettingsView.ask.value = 'excel';
    await t.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('Llevar las tareas', findRichText: true), findsWidgets);
    expect(SettingsView.ask.value, isNull);
    await close(t);
  });

  test('antes de unir otra copia se guarda cómo está, sin pisar la de hoy', () async {
    final today = await AutoBackup.runNow(), before = await AutoBackup.beforeImport();
    expect(before, isNotNull);
    expect(before, isNot(today));
    expect(File(today!).existsSync() && File(before!).existsSync(), isTrue);
  });
}
