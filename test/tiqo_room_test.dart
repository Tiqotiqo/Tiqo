import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/nlp.dart';
import 'package:tiqo/ui/common.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/mascot.dart';
import 'package:tiqo/ui/tasks/tasks_view.dart';
import 'package:tiqo/ui/tiqo/tiqo_ground.dart';

void main() {
  late AppState s;
  final linux = TargetPlatformVariant.only(TargetPlatform.linux);

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting();
    s = await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_room')).path);
    await Vault.instance.load();
  });

  setUp(() {
    MascotMotion.inTests = true;
    s.tasks.clear();
    s.setSetting('mascotPin', const []);
    s.setSetting('reduceMotion', false);
    Nav.instance.clearSelection();
  });

  Future<void> run(WidgetTester t, int ms) async {
    for (var i = 0; i < ms; i += 16) {
      await t.pump(const Duration(milliseconds: 16));
    }
  }

  Future<void> show(WidgetTester t, Size z, {List<Widget> page = const []}) async {
    Nav.instance.wide = true;
    t.view
      ..physicalSize = z
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: s),
        ChangeNotifierProvider.value(value: Nav.instance),
        ChangeNotifierProvider.value(value: FocusController.instance),
      ],
      child: MaterialApp(
        theme: buildTheme(Brightness.dark, s.accent, s.style),
        navigatorKey: Nav.instance.navigatorKey,
        builder: (_, child) => Stack(children: [child!, const Positioned.fill(child: MascotPet())]),
        home: Scaffold(body: Stack(fit: StackFit.expand, children: page)),
      ),
    ));
    await run(t, 300);
  }

  Rect pet(WidgetTester t) => t.getRect(find.byType(Mascot));
  Rect body(WidgetTester t) => Rect.fromLTRB(pet(t).left + 14, pet(t).top + 8, pet(t).right - 14, pet(t).bottom - 4);
  Rect pill(WidgetTester t, Finder inside) => t.getRect(find.ancestor(of: inside, matching: find.byWidgetPredicate((w) => w is Container && w.decoration is BoxDecoration && (w.decoration! as BoxDecoration).boxShadow != null)).first);
  Future<void> park(WidgetTester t, double x) async {
    final z = t.view.physicalSize;
    s.setSetting('mascotPin', [x / z.width, (z.height - 67) / z.height]);
    await run(t, 1200);
    s.setSetting('mascotPin', const []);
    await run(t, 100);
  }

  for (final z in const [Size(1440, 900), Size(1100, 800), Size(900, 700)]) {
    testWidgets('un aviso lo sube a su borde y al irse baja ${z.width.toInt()}', (t) async {
      await show(t, z);
      await park(t, z.width / 2 - 32);
      final floor = pet(t).top;
      var undone = false;
      toast(Nav.instance.navigatorKey.currentContext!, 'Tarea movida', onUndo: () => undone = true);
      await run(t, 1500);
      final p = pill(t, find.text('Tarea movida'));
      expect(body(t).overlaps(p), isFalse);
      expect(pet(t).top, lessThan(floor - 40));
      expect(pet(t).bottom, closeTo(p.top, 5));
      await t.tap(find.text('Deshacer'));
      expect(undone, isTrue);
      await run(t, 1800);
      expect(pet(t).top, closeTo(floor, 1));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 8));
    }, variant: linux);

    testWidgets('deja libre la barra de selección ${z.width.toInt()}', (t) async {
      final a = s.addParsed(ParsedTask()..title = 'Una'), b = s.addParsed(ParsedTask()..title = 'Dos');
      await show(t, z, page: [
        Positioned(left: 16, right: 16, bottom: 24, child: Consumer<Nav>(builder: (_, nav, _) => nav.selecting ? const Center(heightFactor: 1, child: SelectionBar()) : const SizedBox())),
      ]);
      await park(t, z.width / 2 - 32);
      Nav.instance
        ..toggleSelected(a.id)
        ..toggleSelected(b.id);
      await run(t, 1500);
      final bar = pill(t, find.text('2 seleccionadas'));
      expect(body(t).overlaps(bar), isFalse);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 8));
    }, variant: linux);
  }

  testWidgets('con texto encima del aviso no se sube: se va andando', (t) async {
    await show(t, const Size(1100, 800), page: [
      Positioned(left: 260, right: 260, bottom: 80, height: 40, child: Text('una fila escrita ' * 20, maxLines: 1)),
    ]);
    await park(t, 518);
    toast(Nav.instance.navigatorKey.currentContext!, 'Tarea movida', undo: true);
    await run(t, 2500);
    expect(body(t).overlaps(pill(t, find.text('Tarea movida'))), isFalse);
    expect(body(t).overlaps(t.getRect(find.byType(Text).first)), isFalse);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  }, variant: linux);

  testWidgets('si agachado también taparía, se mete del todo y no roba pulsaciones', (t) async {
    var taps = 0;
    await show(t, const Size(900, 700), page: [
      Positioned(left: 0, right: 0, bottom: 0, height: 60, child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => taps++, child: Text('una fila escrita ' * 60, maxLines: 3, style: const TextStyle(fontSize: 16, height: 1.25)))),
    ]);
    await run(t, 1500);
    expect(pet(t).top, greaterThanOrEqualTo(700));
    await t.tapAt(Offset(pet(t).center.dx, 670));
    expect(taps, 1);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  }, variant: linux);

  testWidgets('quieto donde lo dejaste, se aparta del aviso y vuelve', (t) async {
    await show(t, const Size(1440, 900));
    s.setSetting('mascotPin', const [688 / 1440, 826 / 900]);
    await run(t, 1500);
    final home = pet(t);
    toast(Nav.instance.navigatorKey.currentContext!, 'Tarea movida');
    await run(t, 1400);
    expect(body(t).overlaps(pill(t, find.text('Tarea movida'))), isFalse);
    await run(t, 4000);
    expect((pet(t).topLeft - home.topLeft).distance, lessThan(1));
    expect(s.setting<List>('mascotPin', const []), hasLength(2));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  }, variant: linux);

  testWidgets('con reducir movimiento aparece ya apartado, sin pasos intermedios', (t) async {
    s.setSetting('reduceMotion', true);
    addTearDown(() => s.setSetting('reduceMotion', false));
    await show(t, const Size(1100, 800));
    s.setSetting('mascotPin', const [518 / 1100, 733 / 800]);
    await run(t, 900);
    s.setSetting('mascotPin', const []);
    await run(t, 900);
    final seen = <double>{};
    toast(Nav.instance.navigatorKey.currentContext!, 'Tarea movida');
    for (var i = 0; i < 70; i++) {
      await t.pump(const Duration(milliseconds: 16));
      seen.add(pet(t).top);
    }
    expect(seen.length, lessThanOrEqualTo(2));
    expect(body(t).overlaps(pill(t, find.text('Tarea movida'))), isFalse);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  }, variant: linux);


  testWidgets('una página de PDF cuenta como escrita', (t) async {
    Future<int> gaps(Widget page) async {
      await t.pumpWidget(Directionality(textDirection: TextDirection.ltr, child: page));
      return TiqoGround.free(t.binding.rootElement!.renderObject!, const Rect.fromLTRB(0, 540, 800, 600), 46).length;
    }

    expect(await gaps(const SizedBox.expand()), 1);
    expect(await gaps(const TiqoOff(child: SizedBox.expand())), 0);
  });
}
