import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:image/image.dart' as img;

/// EPUB pequeños hechos al vuelo para las pruebas.
Uint8List zipOf(Map<String, Object> files) {
  final a = Archive();
  for (final e in files.entries) {
    final b = e.value is String ? utf8.encode(e.value as String) : e.value as List<int>;
    a.addFile(ArchiveFile.bytes(e.key, b));
  }
  return Uint8List.fromList(ZipEncoder().encode(a));
}

Uint8List picture(int w, int h, [int color = 0xFF1F5A4A]) {
  final i = img.Image(width: w, height: h);
  for (final p in i) {
    final v = ((p.x ~/ 16 + p.y ~/ 16) % 2) * 26;
    p.setRgb(((color >> 16) & 255) + v, ((color >> 8) & 255) + v, (color & 255) + v);
  }
  return img.encodePng(i);
}

const container = '<?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>';

String page(String body) => '<?xml version="1.0" encoding="utf-8"?><!DOCTYPE html><html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops"><head><title>x</title><link rel="stylesheet" href="../css/s.css"/></head><body>$body</body></html>';

Uint8List goodEpub({int chapters = 4, int paras = 24}) {
  const talk = [
    'La luz de la mañana entraba por la ventana del desván y dibujaba en el suelo un rectángulo dorado, tan nítido que parecía una puerta. Lucía dejó la mochila junto a la silla y se quedó mirándolo un momento.',
    '—No es una puerta —dijo su abuelo desde la escalera—, pero si le das tiempo se le parece bastante.',
    'Había pasado allí todos los veranos desde que tenía memoria, y cada año encontraba algo que no estaba el anterior: una caja de botones, un mapa sin nombre, una carta que nadie había abierto.',
    'Aquella vez fue un cuaderno. Tenía las tapas de tela verde y las esquinas gastadas, y en la primera página, con una letra pequeña y muy derecha, alguien había escrito una sola frase.',
    'Se sentó en el suelo, dentro del rectángulo de luz, y empezó a leer.',
  ];
  String body(int c) => [
        '<h1 id="t$c">Capítulo $c</h1><p class="sub">Donde empieza ${c == 1 ? 'todo' : 'otra cosa'}</p>',
        for (var i = 0; i < paras; i++) ...[
          '<p id="p$c-$i">${talk[i % talk.length]}${i == 1 ? ' Lo había leído en <em>Las ciudades invisibles</em>, un libro que <strong>no prestaba</strong>.<a epub:type="noteref" href="#n$c"><sup>1</sup></a>' : ''}</p>',
          if (i == 3) '<blockquote><p>Quien abre un cuaderno ajeno se compromete a terminarlo.</p></blockquote>',
          if (i == 6) '<ul><li>Una caja de botones</li><li>Un mapa sin nombre</li></ul>',
          if (i == 8 && c == 2) '<p><img src="../img/mapa%20viejo.png" alt="El mapa"/></p>',
          if (i == 10) '<p>* * *</p>',
          if (i == 12 && c == 2) '<table><tr><th>Año</th><th>Hallazgo</th></tr><tr><td>2019</td><td>Los botones</td></tr><tr><td>2020</td><td>El mapa sin nombre</td></tr></table>',
        ],
        '<p>Sigue en <a href="c${c % chapters + 1}.xhtml#t${c % chapters + 1}">otro capítulo</a>.</p>',
        '<aside epub:type="footnote" id="n$c"><p>Italo Calvino, 1972.</p></aside>',
      ].join('\n');
  return zipOf({
    'mimetype': 'application/epub+zip',
    'META-INF/container.xml': container,
    'OEBPS/content.opf': '''<?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>El desv&#225;n de la luz</dc:title><dc:creator>Marina Ferrer</dc:creator><dc:language>es</dc:language><dc:date>2021-04-02</dc:date></metadata><manifest>
<item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/><item id="css" href="css/s.css" media-type="text/css"/><item id="cov" href="img/tapa.png" media-type="image/png" properties="cover-image"/><item id="map" href="img/mapa%20viejo.png" media-type="image/png"/>
${[for (var c = 1; c <= chapters; c++) '<item id="c$c" href="text/c$c.xhtml" media-type="application/xhtml+xml"/>'].join()}</manifest><spine>${[for (var c = 1; c <= chapters; c++) '<itemref idref="c$c"/>'].join()}</spine></package>''',
    'OEBPS/nav.xhtml': page('<nav epub:type="toc"><ol>${[for (var c = 1; c <= chapters; c++) '<li><a href="text/c$c.xhtml">Capítulo $c</a>${c == 2 ? '<ol><li><a href="text/c2.xhtml#p2-9">El mapa</a></li></ol>' : ''}</li>'].join()}</ol></nav>'),
    'OEBPS/css/s.css': '.sub { font-style: italic; text-align: center } .no { display: none }',
    'OEBPS/img/tapa.png': picture(300, 440),
    'OEBPS/img/mapa viejo.png': picture(600, 360, 0xFF6A4B2A),
    for (var c = 1; c <= chapters; c++) 'OEBPS/text/c$c.xhtml': page(body(c)),
  });
}

/// EPUB 2: índice en NCX, portada por meta y archivos en otra carpeta.
Uint8List oldEpub() => zipOf({
      'mimetype': 'application/epub+zip',
      'META-INF/container.xml': container,
      'OEBPS/content.opf': '''<package xmlns="http://www.idpf.org/2007/opf" version="2.0"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:opf="http://www.idpf.org/2007/opf"><dc:title>Cartas</dc:title><dc:creator opf:role="aut">Ana Gil</dc:creator><dc:creator opf:role="trl">Otra Persona</dc:creator><meta name="cover" content="portada"/></metadata><manifest><item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/><item id="portada" href="tapa.png" media-type="image/png"/><item id="a" href="a.html" media-type="application/xhtml+xml"/><item id="b" href="b.html" media-type="application/xhtml+xml"/></manifest><spine toc="ncx"><itemref idref="a"/><itemref idref="b"/></spine></package>''',
      'OEBPS/toc.ncx': '<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/"><navMap><navPoint id="1"><navLabel><text>Primera</text></navLabel><content src="a.html"/><navPoint id="2"><navLabel><text>Posdata</text></navLabel><content src="a.html#ps"/></navPoint></navPoint><navPoint id="3"><navLabel><text>Segunda</text></navLabel><content src="b.html"/></navPoint></navMap></ncx>',
      'OEBPS/tapa.png': picture(200, 300),
      'OEBPS/a.html': '<html><body><h2>Primera</h2><p>Querida&nbsp;Ana&hellip; ma&ntilde;ana llego.</p><p id="ps">P.&nbsp;D. Trae pan.</p></body></html>',
      'OEBPS/b.html': '<html><body><h2>Segunda</h2><p>Todo bien.</p></body></html>',
    });

/// Sin container, con etiquetas sin cerrar, un archivo que falta y otro sin declarar.
Uint8List brokenEpub() => zipOf({
      'libro.opf': '<package><metadata><title>A medias</title></metadata><manifest><item id="x" href="Uno.HTML" media-type="text/html"><item id="y" href="falta.html" media-type="text/html"/></manifest><spine><itemref idref="x"/><itemref idref="y"/><itemref idref="z"/></spine></package>',
      'uno.html': '<html><body><h1>Título sin cerrar<p>Primero <b>negrita <i>las dos</b> suelta</i><p>Dos < tres & cuatro &noexiste; <img src="nada.png" alt="dibujo"><li>suelto</body>',
    });
