import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/app/theme.dart';
import 'package:tiqo/app/ui_scale.dart';

class _Binding extends AutomatedTestWidgetsFlutterBinding with UiScaleBinding {}

void main() {
  final binding = _Binding();

  Future<void> scale(WidgetTester t, double k) async {
    UiScale.apply(k);
    addTearDown(() => UiScale.apply(1));
    await t.pump();
  }

  Widget app(Widget home) => MaterialApp(
        builder: (c, child) => MediaQuery(data: UiScale.media(MediaQuery.of(c)), child: child!),
        home: Scaffold(body: home),
      );

  testWidgets('la pantalla se reparte en la escala y MediaQuery lo sabe', (t) async {
    late Size size;
    await t.pumpWidget(app(Builder(builder: (c) {
      size = MediaQuery.sizeOf(c);
      return const SizedBox.expand();
    })));
    expect(size.width, 800);
    await scale(t, 1.25);
    await t.pumpWidget(app(Builder(builder: (c) {
      size = MediaQuery.sizeOf(c);
      return const SizedBox.expand();
    })));
    expect(size.width, closeTo(640, .01));
    expect(t.getSize(find.byType(Scaffold)).width, closeTo(640, .01));
    expect(binding.renderViews.first.configuration.devicePixelRatio, closeTo(3 * 1.25, .001));
  });

  testWidgets('un menú abierto en coordenadas globales sale donde se tocó y se puede tocar', (t) async {
    await scale(t, 1.3);
    String? got;
    Offset? tapped;
    await t.pumpWidget(app(Builder(
      builder: (c) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) async {
          tapped = d.globalPosition;
          got = await showMenu<String>(
            context: c,
            position: RelativeRect.fromLTRB(d.globalPosition.dx, d.globalPosition.dy, MediaQuery.sizeOf(c).width - d.globalPosition.dx, 0),
            items: const [PopupMenuItem(value: 'a', child: Text('uno'))],
          );
        },
        child: const SizedBox.expand(),
      ),
    )));
    await t.tapAt(const Offset(260, 130));
    await t.pumpAndSettle();
    expect(tapped!.dx, closeTo(200, .01));
    expect(tapped!.dy, closeTo(100, .01));
    final at = t.getTopLeft(find.byType(PopupMenuItem<String>));
    expect((at.dx - 200).abs(), lessThan(24));
    await t.tapAt(t.getCenter(find.text('uno')) * 1.3);
    await t.pumpAndSettle();
    expect(got, 'a');
  });

  testWidgets('arrastrar deja la pieza debajo del dedo', (t) async {
    await scale(t, .85);
    var dropped = false;
    await t.pumpWidget(app(Stack(children: [
      const Positioned(left: 20, top: 20, child: Draggable<int>(data: 1, feedback: SizedBox(key: Key('f'), width: 40, height: 40), child: SizedBox(width: 40, height: 40, child: ColoredBox(color: Colors.white)))),
      Positioned(
        left: 300,
        top: 300,
        child: DragTarget<int>(onAcceptWithDetails: (_) => dropped = true, builder: (_, _, _) => const SizedBox(width: 60, height: 60, child: ColoredBox(color: Colors.white))),
      ),
    ])));
    final g = await t.startGesture(const Offset(40, 40) * .85);
    await g.moveTo(const Offset(200, 200) * .85);
    await t.pump();
    await g.moveTo(const Offset(330, 330) * .85);
    await t.pump();
    expect(t.getCenter(find.byKey(const Key('f'))).dx, closeTo(330, .5));
    await g.up();
    await t.pump();
    expect(dropped, isTrue);
  });

  test('los escalones no se salen', () {
    expect(UiScale.next(1, 1), 1.1);
    expect(UiScale.next(1, -1), .9);
    expect(UiScale.next(1.3, 1), 1.3);
    expect(UiScale.next(.85, -1), .85);
  });

  test('la fuerza del acento va del gris de la app al color entero', () {
    const c = Color(0xFF4F90EC);
    expect(strengthen(c, 1), c);
    final soft = HSLColor.fromColor(strengthen(c, 0)).saturation;
    final half = strengthen(c, .5);
    expect((half.b - half.r), lessThan(c.b - c.r));
    expect(strengthen(c, 0).r, greaterThan(half.r));
    expect(soft, lessThanOrEqualTo(1));
  });
}
