import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/app/nav.dart';

void main() {
  test('la Bandeja solo se ve sola en las pantallas de tareas', () {
    final nav = Nav.instance;
    nav.right = 'inbox';
    nav.sidePanel = true;
    nav.dest = Dest.today;
    expect(nav.rightShown, isTrue);
    nav.dest = Dest.focus;
    expect(nav.rightShown, isFalse);

    nav.togglePanel();
    expect(nav.rightShown, isTrue, reason: 'abrirla a mano en Focus la enseña');
    nav.dest = Dest.notes;
    expect(nav.rightShown, isFalse, reason: 'pero no en otras pantallas');
    nav.dest = Dest.focus;
    nav.togglePanel();
    expect(nav.rightShown, isFalse);

    nav.dest = Dest.today;
    expect(nav.rightShown, isTrue, reason: 'en Hoy sigue abierta');
    nav.dest = Dest.focus;
    nav.right = 'ai';
    expect(nav.rightShown, isTrue, reason: 'el Asistente se ve en cualquier pantalla');
  });
}
