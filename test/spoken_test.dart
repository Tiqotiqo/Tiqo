import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/data/app_state.dart';
import 'package:tiqo/data/demo.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/note_blocks.dart';
import 'package:tiqo/logic/spoken.dart';
import 'package:tiqo/logic/spoken_math.dart';

void main() {
  String es(String s) => speakable(s, lang: 'es');
  final ugly = RegExp(r'[|\\`*_#\[\]{}$<>~=\uE000\uE001]|https?:|tiqo-');

  test('una frase se dice como se ve', () {
    for (final (md, said) in const [
      ('**Negrita**, *cursiva*, ~~tachado~~, ==marcado== y `variable_x`', 'Negrita, cursiva, tachado, marcado y variable x.'),
      ('Ver [[Límites]] y [[Apuntes/Cálculo#Derivadas|las derivadas]].', 'Ver Límites y las derivadas.'),
      ('Mira [[Apuntes/Cálculo#Derivadas]]', 'Mira Cálculo, Derivadas.'),
      ('Lee [este artículo](https://es.wikipedia.org/wiki/F(x)) hoy', 'Lee este artículo hoy.'),
      ('Sale de https://www.boe.es/buscar/doc.php?id=1_2.', 'Sale de enlace a boe.es.'),
      ('Está en /home/ana/apuntes/tema_1.pdf y ya', 'Está en tema 1 y ya.'),
      (r'Está en C:\Users\ana\notas.txt', 'Está en notas.'),
      ('Hecho ✅ 🎉 :tiqo-feliz: del todo', 'Hecho del todo.'),
      ('El libro [Dune](tiqo-book:abc#big) me gusta', 'El libro Dune me gusta.'),
      ('Uno<br>dos', 'Uno, dos.'),
      ('<span style="color:#C4563A">rojo</span> &amp; <mark style="background:#fff">claro</mark>', 'rojo y claro.'),
      ('Va a 100 km/h y baja a 9,8 m/s²', 'Va a 100 kilómetros por hora y baja a 9,8 metros por segundo al cuadrado.'),
      ('El 2026-12-23 o el 3/1/2027', 'El 23 de diciembre de 2026 o el 3 de enero de 2027.'),
      ('Páginas 10-15, tel. 600-123-456', 'Páginas 10 a 15, tel. 600-123-456.'),
      ('causa -> efecto y/o nada', 'causa, efecto y o nada.'),
      ('Cuesta 5\$ y 10\$', 'Cuesta 5\$ y 10\$.'),
      ('Capital::París', 'Capital: París.'),
      ('Un dato[^1] suelto #tema/uno', 'Un dato suelto etiqueta tema uno.'),
      ('![foto de la célula](blob:1) y ![[mapa.png]]', 'Imagen: foto de la célula y Imagen.'),
      ('Haz `git commit -m "x" && git push --force`', 'Haz código.'),
      (r'No es \*negrita\*', 'No es negrita.'),
    ]) {
      expect(es(md), said, reason: md);
    }
  });

  test('las fórmulas se dicen con palabras', () {
    for (final (tex, said) in const [
      (r'E = mc^2', 'E igual a m c al cuadrado'),
      (r'\frac{1}{2}', 'un medio'),
      (r'\frac{a+b}{c}', 'a más b partido por c,'),
      (r'\sqrt{x}', 'raíz de x'),
      (r'\sum_{i=1}^{n} x_i', 'suma desde i igual a 1 hasta n de x sub i'),
      (r'\lim_{x \to 0} f(x)', 'límite cuando x tiende a 0 de f x'),
      (r'\text{fuerza} = 3{,}5\,\text{N}', 'fuerza igual a 3, 5 N'),
    ]) {
      expect(spokenMath(tex, true), said, reason: tex);
    }
    expect(spokenMath(r'\frac{a}{b}', false), 'a over b,');
    expect(spokenMath(r'\begin{pmatrix}1&2\\3&4\end{pmatrix}', true), isNull);
    expect(es(r'$$\begin{pmatrix}1&2\\3&4\end{pmatrix}$$'), 'Fórmula.');
  });

  test('tablas, avisos, casillas y bloques de la app', () {
    expect(es('| Planeta | Radio |\n|---|---|\n| Tierra | 6371 |\n| Marte | 3390 |'), 'Tabla: Planeta, Radio. Tierra: 6371. Marte: 3390.');
    expect(es('| A | B | C |\n|:-:|---|--:|\n| x | y | |'), 'Tabla: A, B, C. x, B: y.');
    expect(es('Planeta | Radio\n--- | ---\nTierra | 6371'), 'Tabla: Planeta, Radio. Tierra: 6371.');
    expect(es('> [!TIP] Truco\n> Usa **listas**.\n>\n> | a | b |\n> |---|---|\n> | 1 | 2 |'), 'Truco. Usa listas. Tabla: a, b. 1: 2.');
    expect(es('> [!warning]\n> Ojo'), 'Cuidado. Ojo.');
    expect(es('> [!columns] 60/40\n> Izquierda\n>\n> ---\n>\n> Derecha'), 'Izquierda. Derecha.');
    expect(es('- [x] Leer\n- [ ] Repasar\n  - tema 1'), 'Hecho: Leer. Pendiente: Repasar. tema 1.');
    expect(es('1. Uno\n2. Dos'), '1: Uno. 2: Dos.');
    expect(es('```python\nprint("a|b-c")\n```'), 'Código en Python.');
    expect(es('```audio\naudio:x\n42\nabcd\n```'), 'Nota de voz.');
    expect(speakable('```book\nb1\n```', lang: 'es', nameOf: (k, id) => k == 'book' && id == 'b1' ? 'El Quijote' : null), 'Libro: El Quijote.');
    expect(es('```lienzo\nx1\n```'), 'Lienzo.');
    expect(es('![[Biología#Célula]]'), 'Nota incrustada: Biología, Célula.');
    expect(es('---\n\n***\n\n%% oculto %%'), '');
    expect(speakable('```mermaid\ngraph LR\n```\n\n- [ ] Read', lang: 'en'), 'Diagram. To do: Read.');
  });

  test('ninguna nota de la demo dice un signo, y cada trozo es de un bloque', () async {
    final dir = await Directory.systemTemp.createTemp('tiqo_spoken');
    await AppState.load(path: dir.path);
    final v = Vault.instance;
    await v.load();
    seedDemoNotes(v);
    seedDemoStudy(v);
    expect(v.notes.length, greaterThan(20));
    for (final n in v.notes.values) {
      final starts = {for (final b in splitBlocks(n.body)) b.start};
      for (final p in spokenParts(n.body)) {
        expect(p.text, isNot(contains(ugly)), reason: n.title);
        expect(starts, contains(p.start), reason: n.title);
      }
    }
    final py = v.notes.values.firstWhere((n) => n.title == 'Python');
    final said = [for (final p in spokenParts(py.body)) p.text];
    expect(said, [
      'Apuntes de Machine learning y Algoritmos. etiqueta lenguaje.',
      'Truco. Usa listas por comprensión para filtrar en una línea.',
      'Código en Python.',
      'La varianza es sigma al cuadrado igual a 1 partido por n, suma en i de x sub i menos x media al cuadrado y en bloque:',
      'x media igual a 1 partido por n, suma desde i igual a 1 hasta n de x sub i.',
      'Diagrama.',
    ]);
  });

  test('lo que enseña la pantalla y no el código: nombres al día, comparaciones y tablas con enlaces', () {
    for (final (md, said) in const [
      ('Si x<3 y 3>2, a>=b, a<=b y a!=b', 'Si x menor que 3 y 3 mayor que 2, a mayor o igual que b, a menor o igual que b y a distinto de b.'),
      ('Con f(x)=2x+1 y 2^10', 'Con f(x) igual a 2x+1 y 2 elevado a 10.'),
      ('Sé C# y C++', 'Sé C sharp y C++.'),
      ('causa ↔ efecto', 'causa, efecto.'),
      ('Pon [25 min](tiqo-timer:25) y vas al [40 %](tiqo-progress:55)', 'Pon 25 minutos y vas al 55 por ciento.'),
      ('![[Apuntes.pdf#page=3]]', 'Archivo: Apuntes, página 3.'),
      ('| A | B |\n|---|---|\n| [[Notas/Tema 1\\|el tema]] | uno |', 'Tabla: A, B. el tema: uno.'),
      ('> [!columns] 60/40\n> ```\n> a\n> ---\n> b\n> ```\n>\n> ---\n>\n> Derecha', 'Código. Derecha.'),
    ]) {
      expect(es(md), said, reason: md);
    }
    String? now(String k, String id) => '$k:$id' == 'task:9' ? 'Entregar' : null;
    expect(speakable('Queda [Viejo](tiqo-task:9), [mío](tiqo-task:9#name.own) y [otra](tiqo-task:8)', lang: 'es', nameOf: now), 'Queda Entregar, mío y otra.');
  });

  test('un trozo elegido se lee solo, y se resalta su bloque', () {
    const t = 'Primero esto.\n\nLuego **aquello** y más.';
    final p = spokenParts(t, from: t.indexOf('**'), to: t.indexOf(' y más'), lang: 'es');
    expect(p.single.text, 'aquello.');
    expect(p.single.start, t.indexOf('Luego'));
  });
}
