import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/logic/paste_cards.dart';
import 'package:tiqo/logic/study_time.dart';

FocusSession _s(DateTime at, int min) => FocusSession(id: '$at', start: at, minutes: min, subjectId: 'x');

void main() {
  test('casi cualquier manera de separar sirve', () {
    final c = pastedCards('''
Velocidad :: Espacio entre tiempo
1. Mitosis\tDivisión de una célula
- **Ósmosis**: Paso de agua por una membrana
¿Capital de Francia? París
H2O = Agua
perro ; dog
# Un título
Una frase suelta que no pregunta nada
velocidad :: repetida
''');
    expect([for (final x in c) (x.question, x.answer)], [
      ('Velocidad', 'Espacio entre tiempo'),
      ('Mitosis', 'División de una célula'),
      ('Ósmosis', 'Paso de agua por una membrana'),
      ('¿Capital de Francia?', 'París'),
      ('H2O', 'Agua'),
      ('perro', 'dog'),
    ]);
  });

  test('de una nota no se repite lo que ya es tarjeta ni se parte la prosa', () {
    final c = pastedCards('#bio\n\nCélula :: Unidad\n**Núcleo**: Guarda el ADN\nFuimos - por fin - al laboratorio; bien\nhttps://a.es: hola\n```\na = b\n```\n', fromNote: true);
    expect([for (final x in c) x.question], ['Núcleo']);
  });

  test('la costumbre solo se dice con datos suficientes', () {
    final tue = DateTime(2026, 12, 1);
    expect(studyHabit([_s(tue.add(const Duration(hours: 18)), 25)]), isNull);
    final h = studyHabit([
      for (var i = 0; i < 4; i++) _s(DateTime(2026, 12, 1 + i * 7, 17, 50), 60),
      _s(DateTime(2026, 12, 3, 9), 20),
    ])!;
    expect((h.hour, h.weekday), (18, DateTime.tuesday));
  });

  test('lo apuntado a mano no tiene hora, y pasarse de medianoche no se sale del día', () {
    final d = DateTime(2026, 12, 10);
    final x = studyDay(d, 100, [_s(DateTime(2026, 12, 10, 23, 30), 60), _s(DateTime(2026, 12, 9, 10), 30)]);
    expect((x.spans.single.to, x.loose), (24.0, 40));
    expect(studyHours(x.spans), (from: 16, to: 24));
    expect(studyHours([]).to - studyHours([]).from, 8);
  });
}
