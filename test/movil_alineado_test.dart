import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import 'package:tiqo/app/dock.dart';
import 'package:tiqo/app/icons.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/app/tokens.dart';
import 'package:tiqo/app/wallpaper.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/demo.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/main.dart';
import 'package:tiqo/mobile/m_kit.dart';
import 'package:tiqo/ui/ascii/ascii_field.dart';
import 'package:tiqo/ui/calendar/blocks.dart';
import 'package:tiqo/ui/calendar/calendar_view.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/kit.dart' show PillTabs;
import 'package:tiqo/ui/notes/notes_view.dart';
import 'package:tiqo/ui/tasks/quick_add.dart';
import 'package:tiqo/ui/tasks/task_tile.dart';
import 'package:tiqo/ui/today/day_sentence.dart';
import 'package:tiqo/ui/today/day_strip.dart';

AppState? _state;

Future<AppState> _load() async {
  if (_state != null) return _state!;
  AsciiMotion.enabled = false;
  await initializeDateFormatting('es');
  Intl.defaultLocale = 'es';
  final inter = FontLoader('Inter');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    inter.addFont(File('fonts/Inter-$w.ttf').readAsBytes().then((b) => ByteData.view(b.buffer)));
  }
  await inter.load();
  final dir = await Directory.systemTemp.createTemp('tiqo_alinea');
  final s = _state = await AppState.load(path: dir.path);
  await Vault.instance.load();
  seedDemo(s);
  final now = DateTime.now(), d = dateOnly(now);
  s.addTask(Task(id: newId(), title: 'Repasar integrales', due: d.add(const Duration(hours: 9)), duration: 60, hasTime: true, createdAt: now, updatedAt: now));
  return s;
}

Future<void> _boot(WidgetTester t, double w, Dest d, {CalMode? mode}) async {
  late AppState s;
  await t.runAsync(() async => s = await _load());
  t.view.physicalSize = Size(w, 820);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  CalendarView.debugMode = mode;
  addTearDown(() => CalendarView.debugMode = null);
  Nav.instance.dest = d;
  Nav.instance.openTask = null;
  await t.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: s),
      ChangeNotifierProvider.value(value: Nav.instance),
      ChangeNotifierProvider.value(value: FocusController.instance),
      ChangeNotifierProvider.value(value: Wallpaper.instance),
      ChangeNotifierProvider.value(value: Vault.instance),
      ChangeNotifierProvider.value(value: NoteNav.instance),
    ],
    child: const TiqoApp(),
  ));
  for (var i = 0; i < 20; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Rect _cardOf(WidgetTester t, Finder inside) => t.getRect(find.ancestor(of: inside, matching: find.byType(ClipRRect)).first);

(Rect, Rect) _dock(WidgetTester t) {
  final add = find.descendant(of: find.byType(DockAdd), matching: find.byType(DockGlass));
  final a = t.getRect(add), b = t.getRect(find.byWidgetPredicate((x) => x is DockGlass && x != t.widget(add)));
  expect(a.top, closeTo(b.top, .01));
  expect(a.bottom, closeTo(b.bottom, .01));
  expect(a.width, closeTo(a.height, .01));
  expect(t.getCenter(find.descendant(of: add, matching: find.byIcon(Ic.mAddRounded))), offsetMoreOrLessEquals(a.center, epsilon: .5));
  return (b, a);
}

void main() {
  for (final w in [360.0, 412.0]) {
    void sides(Rect r, String what) {
      expect(r.left, closeTo(M.side, .6), reason: '$what, borde izquierdo a $w');
      expect(r.right, closeTo(w - M.side, .6), reason: '$what, borde derecho a $w');
    }

    testWidgets('Hoy cuadra a $w: tira, título, tarjetas y barra', (t) async {
      await _boot(t, w, Dest.today);
      final strip = t.getRect(find.byType(DayStrip));
      final disc = t.widget<DayStrip>(find.byType(DayStrip)).disc, pitch = strip.width / 7;
      expect(strip.left + (pitch - disc) / 2, closeTo(M.side, .6));
      expect(strip.right - (pitch - disc) / 2, closeTo(w - M.side, .6));
      final menu = t.getRect(find.byType(MenuDots).first);
      expect(menu.left, closeTo(M.side, .6));
      expect(menu.height, M.tap);

      final day = toBeginningOfSentenceCase(DateFormat('EEEE', 'es').format(DateTime.now()));
      expect(t.getRect(find.text(day).first).left, closeTo(M.side, 1.5));
      for (final l in t.widgetList(find.byType(MLabel)).take(2)) {
        final text = find.descendant(of: find.byWidget(l), matching: find.byType(Text)).first;
        expect(t.getRect(text).left, closeTo(M.side, .6));
      }
      sides(_cardOf(t, find.byType(TaskTile).first), 'primera tarjeta');

      final (bar, circle) = _dock(t);
      expect(bar.left, closeTo(M.side, .6));
      expect(circle.right, closeTo(w - M.side, .6));
      expect(t.takeException(), null);
    });

    testWidgets('el + mide lo mismo que la barra también mientras se encoge y con el teclado a $w', (t) async {
      await _boot(t, w, Dest.today);
      final tall = _dock(t).$1.height;
      final g = await t.startGesture(t.getCenter(find.byKey(const ValueKey('today-list'))));
      for (var i = 0; i < 8; i++) {
        await g.moveBy(const Offset(0, -20));
        await t.pump(const Duration(milliseconds: 40));
        _dock(t);
      }
      await t.pump(const Duration(milliseconds: 400));
      expect(_dock(t).$1.height, lessThan(tall));
      await g.up();
      t.view.viewInsets = FakeViewPadding(bottom: 300 * t.view.devicePixelRatio);
      addTearDown(t.view.resetViewInsets);
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byType(DockGlass), findsNothing);
      t.view.viewInsets = FakeViewPadding.zero;
      await t.pump(const Duration(milliseconds: 400));
      _dock(t);
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    });

    testWidgets('al llegar abajo del todo, la barra no tapa lo último de Hoy a $w', (t) async {
      await _boot(t, w, Dest.today);
      final list = find.byKey(const ValueKey('today-list'));
      await t.drag(list, const Offset(0, -6000));
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      final pos = t.state<ScrollableState>(find.descendant(of: list, matching: find.byType(Scrollable)).first).position;
      expect(pos.pixels, pos.maxScrollExtent);
      final (bar, _) = _dock(t);
      final under = [
        for (final e in find.descendant(of: list, matching: find.byType(Text)).evaluate())
          if (t.getRect(find.byWidget(e.widget).first).bottom > bar.top) (e.widget as Text).data,
      ];
      expect(under, isEmpty);
    });

    for (final m in [CalMode.month, CalMode.week, CalMode.day, CalMode.agenda]) {
      testWidgets('Calendario ${m.name} cuadra a $w', (t) async {
        await _boot(t, w, Dest.calendar, mode: m);
        expect(t.getRect(find.byType(MenuDots).first).left, closeTo(M.side, .6));
        expect(t.getRect(find.byType(MRound).last).right, closeTo(w - M.side, .6));
        expect(t.getRect(find.byType(PillTabs<CalMode>)).left, closeTo(M.side, .6));
        if (m == CalMode.agenda) {
          expect(t.getRect(find.text('${DateTime.now().day}').first).left, closeTo(M.side, .6));
          expect(_cardOf(t, find.byType(TaskTile).first).right, closeTo(w - M.side, .6));
        }
        if (m == CalMode.week || m == CalMode.day) {
          expect(t.getRect(find.textContaining(RegExp(r'^\d\d:00$')).first).left, closeTo(M.side, .6));
        }
        if (m == CalMode.day) expect(t.getRect(find.byType(BlockFace).first).right, closeTo(w - M.side, .6));
        expect(t.takeException(), null);
      });
    }

    testWidgets('la semana no corta letras a $w: palabras enteras o por sílabas', (t) async {
      await _boot(t, w, Dest.calendar, mode: CalMode.week);
      final face = find.byWidgetPredicate((x) => x is BlockFace && x.title == 'Repasar integrales');
      final words = t.widgetList<Text>(find.descendant(of: face, matching: find.byType(Text))).toList();
      expect([for (final x in words) x.data!.replaceAll('-', '')].join(), 'Repasarintegrales');
      final box = t.getRect(face);
      for (final x in words) {
        final tp = TextPainter(text: TextSpan(text: x.data, style: DefaultTextStyle.of(t.element(find.byWidget(x))).style.merge(x.style)), textDirection: TextDirection.ltr)..layout();
        expect(tp.width, lessThanOrEqualTo(box.width), reason: x.data);
      }
      expect(words.every((x) => x.maxLines == 1 && x.softWrap == false), isTrue);
    });
  }

  for (final w in [1100.0, 1440.0]) {
    testWidgets('escritorio a $w: título, tira de días y caja de apuntar en la misma línea', (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      await _boot(t, w, Dest.today);
      final box = t.getRect(find.byType(QuickAdd).first);
      final strip = t.widget<DayStrip>(find.byType(DayStrip));
      final r = t.getRect(find.byType(DayStrip));
      final pitch = r.width / (7 * strip.weeks);
      expect(r.left + (pitch - strip.disc) / 2, closeTo(box.left, .6));
      expect(r.right - (pitch - strip.disc) / 2, closeTo(box.right, .6));
      expect(t.getRect(find.byType(DaySentence).last).left, closeTo(box.left, .6));
      expect(t.takeException(), null);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('escritorio a $w: el mes empieza donde su título', (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      await _boot(t, w, Dest.calendar, mode: CalMode.month);
      final title = t.getRect(find.text(toBeginningOfSentenceCase(DateFormat('MMMM y', 'es').format(DateTime.now()))).first);
      final grid = t.getRect(find.ancestor(of: find.text('Lun'), matching: find.byType(Container)).first);
      expect(title.left, closeTo(grid.left, .6));
      expect(t.takeException(), null);
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets('hoy va en azul, o en el acento que hayas elegido', (t) async {
    late AppState s;
    await t.runAsync(() async => s = await _load());
    expect(todayColor, C.blue);
    expect(nowColor, C.red);
    s.setSetting('accent', C.green.toARGB32());
    addTearDown(() => s.setSetting('accent', null));
    expect(todayColor, C.green);
    await t.pump(const Duration(seconds: 2));
  });
}
