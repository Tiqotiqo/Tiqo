import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/ui/motion/calm_ticker.dart';

void main() {
  testWidgets('lo que se mueve despacio pide unos 30 fotogramas por segundo y no los de la pantalla', (t) async {
    await t.pumpWidget(const SizedBox());
    var ticks = 0, asked = 0;
    final c = CalmTicker((_) => ticks++)..start();
    for (var i = 0; i < 180; i++) {
      if (t.binding.hasScheduledFrame) asked++;
      await t.pump(const Duration(microseconds: 5556));
    }
    expect(ticks, inInclusiveRange(24, 38));
    expect(asked, lessThan(45));
    c.muted = true;
    final before = ticks;
    await t.pump(const Duration(seconds: 1));
    expect(ticks, before);
    expect(t.binding.hasScheduledFrame, isFalse);
    c.dispose();
  });

  testWidgets('con otra ventana delante va cuatro veces más despacio', (t) async {
    await t.pumpWidget(const SizedBox());
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    addTearDown(() => t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
    var ticks = 0;
    final c = CalmTicker((_) => ticks++)..start();
    for (var i = 0; i < 180; i++) {
      await t.pump(const Duration(microseconds: 5556));
    }
    expect(ticks, inInclusiveRange(6, 11));
    c.dispose();
  });
}
