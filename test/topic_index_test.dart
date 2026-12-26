import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/logic/topic_index.dart';

void main() {
  List<(String, String)> read(String s) => [for (final t in topicsFromIndex(s)) (t.name, t.inside.join('|'))];

  test('una línea por tema, sin viñetas ni números', () {
    expect(read('Cinemática\n- Dinámica\n3. Ondas\n4) Óptica\n\n'), [('Cinemática', ''), ('Dinámica', ''), ('Ondas', ''), ('Óptica', '')]);
    expect(read('Tema 1: Edad Media\r\nTema 2: Renacimiento'), [('Tema 1: Edad Media', ''), ('Tema 2: Renacimiento', '')]);
  });

  test('un número que es parte del nombre se queda', () => expect(read('3 leyes de Newton\n2ª Guerra Mundial'), [('3 leyes de Newton', ''), ('2ª Guerra Mundial', '')]));

  test('los apartados van dentro de su tema, y las páginas fuera', () {
    expect(read('ÍNDICE\n1. Cinemática ........ 12\n1.1 MRU ........ 13\n1.2 MRUA\t15\n2. Dinámica ........ 30\n   Fuerzas\n'), [('Cinemática', 'MRU|MRUA'), ('Dinámica', 'Fuerzas')]);
  });

  test('un índice entero sangrado no cuelga de nada', () => expect(read('  Uno\n  Dos'), [('Uno', ''), ('Dos', '')]));
}
