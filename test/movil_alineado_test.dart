import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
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

void main() {
  for (final w in [360.0, 412.0]) {
    void sides(Rect r, String what) {
      expect(r.left, closeTo(M.side, .6), reason: '$what, borde izquierdo a $w');
      expect(r.right, closeTo(w - M.side, .6), reason: '$what, borde derecho a $w');
    }

    testWidgets('Hoy cuadra a $w: tira, título, tarjetas y barra', (t) async {
      await _boot(t, w, Dest.today);
      final strip = find.ancestor(of: find.byType(DayStrip), matching: find.byType(DockGlass));
      sides(t.getRect(strip), 'tira de días');
      final menu = t.getRect(find.descendant(of: strip, matching: find.byType(MenuDots)));
      final mid = t.getRect(strip).center.dy;
      expect(menu.center.dy, closeTo(mid, .6));
      expect(menu.height, 44);
      expect(t.getRect(find.byType(DayStrip)).center.dy, closeTo(mid, .6));

      final day = toBeginningOfSentenceCase(DateFormat('EEEE', 'es').format(DateTime.now()));
      expect(t.getRect(find.text(day).first).left, closeTo(M.side, 1.5));
      for (final l in t.widgetList(find.byType(MLabel)).take(2)) {
        final text = find.descendant(of: find.byWidget(l), matching: find.byType(Text)).first;
        expect(t.getRect(text).left, closeTo(M.side, .6));
      }
      sides(_cardOf(t, find.byType(TaskTile).first), 'primera tarjeta');

      final bar = t.getRect(find.byType(DockGlass).last);
      final add = t.getRect(find.byIcon(Ic.mAddRounded).last);
      expect(bar.left, closeTo(M.side, .6));
      expect(add.center.dy, closeTo(bar.center.dy, .6));
      final circle = t.getRect(find.ancestor(of: find.byIcon(Ic.mAddRounded).last, matching: find.byType(DecoratedBox)).first);
      expect(circle.height, closeTo(bar.height, .6));
      expect(circle.right, closeTo(w - M.side, .6));
      expect(t.takeException(), null);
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
      final bar = t.getRect(find.byType(DockGlass).last);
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

    testWidgets('la semana no parte palabras a $w', (t) async {
      await _boot(t, w, Dest.calendar, mode: CalMode.week);
      final face = find.byWidgetPredicate((x) => x is BlockFace && x.title == 'Repasar integrales');
      final words = t.widgetList<Text>(find.descendant(of: face, matching: find.byType(Text))).toList();
      expect([for (final x in words) x.data], ['Repasar', 'integrales']);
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
      expect(t.getRect(find.byType(DaySentence)).left, closeTo(box.left, .6));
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

  testWidgets('hoy va en coral, o en el acento que hayas elegido', (t) async {
    late AppState s;
    await t.runAsync(() async => s = await _load());
    expect(todayColor, C.red);
    s.setSetting('accent', C.blue.toARGB32());
    addTearDown(() => s.setSetting('accent', null));
    expect(todayColor, C.blue);
    await t.pump(const Duration(seconds: 2));
  });
}
