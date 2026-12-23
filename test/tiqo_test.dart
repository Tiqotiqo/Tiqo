import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:tiqo/app/nav.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/nlp.dart';
import 'package:tiqo/ui/focus/focus_view.dart';
import 'package:tiqo/ui/mascot.dart';
import 'package:tiqo/ui/tiqo/tiqo_mind.dart';

void main() {
  late AppState s;
  final now = DateTime(2026, 12, 22, 10);

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    MascotMotion.inTests = true;
    await initializeDateFormatting();
    s = await AppState.load(path: (await Directory.systemTemp.createTemp('tiqo_mind')).path);
    await Vault.instance.load();
  });

  setUp(() {
    s.tasks.clear();
    Vault.instance.subjects.clear();
    s.setSetting('tiqoSeen', const []);
    s.setSetting('mascotPin', const []);
  });

  Task add(String title, DateTime? due, {bool hasTime = false, int? duration}) => s.addParsed(ParsedTask()
    ..title = title
    ..due = due
    ..hasTime = hasTime
    ..duration = duration);

  test('contesta por el día con tus tareas', () {
    add('Comprar pan', DateTime(2026, 12, 22));
    add('Médico', DateTime(2026, 12, 23, 9), hasTime: true);
    expect(tiqoAnswer('¿Qué tengo hoy?', at: now)!.tasks.single.title, 'Comprar pan');
    expect(tiqoAnswer('que tengo mañana', at: now)!.tasks.single.title, 'Médico');
    expect(tiqoAnswer('What do I have today?', at: now)!.tasks, hasLength(1));
  });

  test('lo que no es una pregunta sigue siendo una tarea', () {
    add('Informe', DateTime(2026, 12, 22));
    for (final t in ['Examen de física el viernes', 'Llamar a Ana mañana', 'Termina el informe', 'Marca la cita del dentista', 'Mueve el coche hoy o mañana', 'Busca piso', 'Abre una cuenta en el banco', 'Buy bread today', 'Deja lo de Ana para mañana']) {
      expect(tiqoAnswer(t, at: now), isNull, reason: t);
    }
    expect(s.tasks.values.single.isOpen, isTrue);
    expect(s.tasks.values.single.due, DateTime(2026, 12, 22));
  });

  test('pasa lo vencido a hoy y se deshace de una vez', () {
    final a = add('Uno', DateTime(2026, 12, 19)), b = add('Dos', DateTime(2026, 12, 20, 18), hasTime: true);
    final r = tiqoAnswer('Pasa las 2 vencidas a hoy', at: now)!;
    expect(r.done.single, '2 tareas pasadas a hoy');
    expect(s.tasks[a.id]!.due, DateTime(2026, 12, 22));
    expect(s.tasks[b.id]!.due, DateTime(2026, 12, 22, 18));
    s.undo();
    expect(s.tasks[a.id]!.due, DateTime(2026, 12, 19));
    expect(s.tasks[b.id]!.due, DateTime(2026, 12, 20, 18));
  });

  test('calcula los huecos entre lo que tiene hora', () {
    add('Clase', DateTime(2026, 12, 22, 12), hasTime: true, duration: 90);
    add('Gimnasio', DateTime(2026, 12, 22, 13), hasTime: true, duration: 60);
    expect(freeSlots(now), [(now, DateTime(2026, 12, 22, 12)), (DateTime(2026, 12, 22, 14), DateTime(2026, 12, 22, 22))]);
    expect(tiqoAnswer('¿Cuándo estoy libre?', at: now)!.text, contains('de 14:00 a 22:00'));
  });

  test('cada aviso sale una vez al día y se puede apagar', () {
    add('Uno', addDays(dateOnly(DateTime.now()), -2));
    expect(tiqoTip()!.id, 'late');
    tipSeen('late');
    expect(tiqoTip()?.id, isNot('late'));
    s.setSetting('tiqoSeen', const []);
    s.setSetting('mascotTips', false);
    expect(tiqoTip(), isNull);
    s.setSetting('mascotTips', true);
  });

  test('marca una tarea por su nombre solo si no hay duda', () {
    add('Regar plantas', null);
    add('Comprar plantas', null);
    expect(tiqoAnswer('Marca plantas como hecha', at: now)!.tasks, hasLength(2));
    expect(tiqoAnswer('Marca regar plantas como hecha', at: now)!.done.single, 'Hecha: Regar plantas');
  });

  Widget host() => MultiProvider(
        providers: [ChangeNotifierProvider.value(value: s), ChangeNotifierProvider.value(value: FocusController.instance)],
        child: MaterialApp(navigatorKey: Nav.instance.navigatorKey, home: const Stack(children: [SizedBox.expand(), Positioned.fill(child: MascotPet())])),
      );

  Future<void> run(WidgetTester t, int ms) async {
    for (var i = 0; i < ms; i += 16) {
      await t.pump(const Duration(milliseconds: 16));
    }
  }

  testWidgets('soltado con cuidado se queda; lanzado vuela y acaba en el suelo', (t) async {
    await t.pumpWidget(host());
    await run(t, 200);
    final pet = find.byType(Mascot);
    final floor = t.getCenter(pet).dy;
    final g = await t.startGesture(t.getCenter(pet));
    for (var i = 0; i < 20; i++) {
      await g.moveBy(const Offset(4, -14));
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(t.widget<Mascot>(pet).mood, TiqoMood.held);
    await t.pump(const Duration(milliseconds: 400));
    await g.moveBy(const Offset(0, 1), timeStamp: const Duration(seconds: 3));
    await g.up(timeStamp: const Duration(seconds: 4));
    await run(t, 600);
    expect(s.setting<List>('mascotPin', const []), hasLength(2));
    expect(t.getCenter(pet).dy, lessThan(floor - 100));

    await t.fling(pet, const Offset(160, -60), 1600);
    await run(t, 4000);
    expect(s.setting<List>('mascotPin', const []), isEmpty);
    expect(t.getCenter(pet).dy, closeTo(floor, 6));
    await run(t, 3200);
    expect(t.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('ofrece mover lo vencido y el botón lo hace', (t) async {
    final task = add('Uno', addDays(dateOnly(DateTime.now()), -2));
    await t.pumpWidget(host());
    for (var i = 0; i < 1200 && find.text('A hoy').evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(find.text('A hoy'));
    await t.pump();
    expect(dateOnly(s.tasks[task.id]!.due!), dateOnly(DateTime.now()));
    expect(find.text('A hoy'), findsNothing);
    await t.pump(const Duration(seconds: 15));
    await t.pump(const Duration(seconds: 15));
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
