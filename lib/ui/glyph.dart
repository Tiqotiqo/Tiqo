import 'package:flutter/material.dart';
import 'package:solar_icons/solar_icons.dart';

import 'dart:math';

import '../app/icons.dart';
import 'icon_catalog.dart';
import 'kit.dart';
import '../app/lang.dart';

const glyphs = <String, IconData>{
  'dot': Icons.circle_outlined,
  'house': SolarIconsOutline.home2,
  'briefcase': SolarIconsOutline.caseRound,
  'book': SolarIconsOutline.book,
  'student': SolarIconsOutline.squareAcademicCap,
  'code': SolarIconsOutline.code,
  'cart': SolarIconsOutline.cart,
  'heart': SolarIconsOutline.heart,
  'star': SolarIconsOutline.star,
  'drop': SolarIconsOutline.waterdrop,
  'barbell': SolarIconsOutline.dumbbellSmall,
  'person': SolarIconsOutline.running,
  'walk': SolarIconsOutline.walking,
  'leaf': SolarIconsOutline.leaf,
  'moon': SolarIconsOutline.moonStars,
  'sun': SolarIconsOutline.sun,
  'brain': SolarIconsOutline.lightbulbMinimalistic,
  'pen': SolarIconsOutline.pen,
  'phoneOff': SolarIconsOutline.smartphone,
  'apple': SolarIconsOutline.plate,
  'coffee': SolarIconsOutline.cupHot,
  'music': SolarIconsOutline.musicNotes,
  'game': SolarIconsOutline.gamepad,
  'plane': SolarIconsOutline.suitcase,
  'gift': SolarIconsOutline.gift,
  'cake': SolarIconsOutline.balloon,
  'confetti': SolarIconsOutline.confetti,
  'flag': SolarIconsOutline.flag,
  'rocket': SolarIconsOutline.rocket,
  'ring': SolarIconsOutline.crownMinimalistic,
  'tree': SolarIconsOutline.trellis,
  'beach': SolarIconsOutline.umbrella,
  'baby': SolarIconsOutline.smileCircle,
  'calendar': SolarIconsOutline.calendarMark,
  'money': SolarIconsOutline.wadOfMoney,
  'camera': SolarIconsOutline.camera,
  'paw': SolarIconsOutline.paw,
  'fire': SolarIconsOutline.fire,
  'lightning': SolarIconsOutline.bolt,
  'target': SolarIconsOutline.target,
  'meditate': SolarIconsOutline.meditation,
  'run': SolarIconsOutline.running,
  'hike': SolarIconsOutline.hiking,
  'treadmill': SolarIconsOutline.treadmill,
  'bike': SolarIconsOutline.bicycling,
  'swim': SolarIconsOutline.swimming,
  'dumbbells': SolarIconsOutline.dumbbells,
  'football': SolarIconsOutline.football,
  'basketball': SolarIconsOutline.basketball,
  'tennis': SolarIconsOutline.tennis,
  'golf': SolarIconsOutline.golf,
  'scale': SolarIconsOutline.scale,
  'ruler': SolarIconsOutline.ruler,
  'heartPulse': SolarIconsOutline.heartPulse,
  'pill': SolarIconsOutline.pill,
  'pills': SolarIconsOutline.pills,
  'stethoscope': SolarIconsOutline.stethoscope,
  'bath': SolarIconsOutline.bath,
  'bed': SolarIconsOutline.bed,
  'sleep': SolarIconsOutline.sleeping,
  'moonSleep': SolarIconsOutline.moonSleep,
  'alarm': SolarIconsOutline.alarm,
  'stopwatch': SolarIconsOutline.stopwatch,
  'hourglass': SolarIconsOutline.hourglass,
  'bottle': SolarIconsOutline.bottle,
  'tea': SolarIconsOutline.teaCup,
  'wine': SolarIconsOutline.wineglass,
  'donut': SolarIconsOutline.donut,
  'chef': SolarIconsOutline.chefHat,
  'noSmoke': SolarIconsOutline.forbiddenCircle,
  'notebook': SolarIconsOutline.notebook,
  'notes': SolarIconsOutline.notes,
  'library': SolarIconsOutline.library,
  'bookmark': SolarIconsOutline.bookBookmark,
  'atom': SolarIconsOutline.atom,
  'flask': SolarIconsOutline.testTube,
  'calculator': SolarIconsOutline.calculator,
  'headphones': SolarIconsOutline.headphonesRound,
  'mic': SolarIconsOutline.microphone,
  'palette': SolarIconsOutline.palette,
  'paint': SolarIconsOutline.paintRoller,
  'gallery': SolarIconsOutline.gallery,
  'video': SolarIconsOutline.videocamera,
  'globe': SolarIconsOutline.globus,
  'compass': SolarIconsOutline.compass,
  'mapPin': SolarIconsOutline.mapPoint,
  'sunset': SolarIconsOutline.sunset,
  'snow': SolarIconsOutline.snowflake,
  'rain': SolarIconsOutline.cloudRain,
  'shirt': SolarIconsOutline.tShirt,
  'bag': SolarIconsOutline.bag2,
  'wallet': SolarIconsOutline.wallet,
  'dollar': SolarIconsOutline.dollar,
  'bill': SolarIconsOutline.bill,
  'laptop': SolarIconsOutline.laptop,
  'monitor': SolarIconsOutline.monitor,
  'keyboard': SolarIconsOutline.keyboard,
  'people': SolarIconsOutline.usersGroupRounded,
  'userHeart': SolarIconsOutline.userHeart,
  'chat': SolarIconsOutline.chatRound,
  'letter': SolarIconsOutline.letter,
  'phone': SolarIconsOutline.phone,
  'handHeart': SolarIconsOutline.handHeart,
  'handshake': SolarIconsOutline.handShake,
  'bell': SolarIconsOutline.bell,
  'trophy': SolarIconsOutline.cupStar,
  'crown': SolarIconsOutline.crown,
  'shield': SolarIconsOutline.shield,
  'key': SolarIconsOutline.key,
  'sofa': SolarIconsOutline.sofa,
  'lamp': SolarIconsOutline.lamp,
  'cat': SolarIconsOutline.cat,
  'bone': SolarIconsOutline.bone,
  'broom': SolarIconsOutline.broom,
  'washer': SolarIconsOutline.washingMachine,
  'scissors': SolarIconsOutline.scissors,
  'glasses': SolarIconsOutline.glasses,
  'smile': SolarIconsOutline.emojiFunnyCircle,
  'bonfire': SolarIconsOutline.bonfire,
  'bus': SolarIconsOutline.bus,
  'earth': SolarIconsOutline.earth,
};

const _legacy = {
  '🏠': 'house', '💼': 'briefcase', '📚': 'book', '📖': 'book', '🎓': 'student', '💻': 'code', '🛒': 'cart', '❤️': 'heart', '⭐': 'star',
  '💧': 'drop', '🏃': 'person', '🚶': 'walk', '🧘': 'leaf', '😴': 'moon', '📵': 'phoneOff', '🍎': 'apple', '✍️': 'pen', '✨': 'star',
  '🎉': 'confetti', '🎂': 'cake', '✈️': 'plane', '💍': 'ring', '🏖️': 'beach', '🎄': 'tree', '🏁': 'flag', '📅': 'calendar',
  '🚀': 'rocket', '🍼': 'baby', '💪': 'barbell', '🧠': 'brain', '☕': 'coffee', '🎵': 'music', '🎮': 'game', '💰': 'money',
};

String glyphKey(String stored) {
  if (stored.isEmpty) return '';
  if (glyphs.containsKey(stored)) return stored;
  if (stored.startsWith('sol:') && solarAll.containsKey(stored.substring(4))) return stored;
  return _legacy[stored] ?? 'dot';
}

class Glyph extends StatelessWidget {
  const Glyph(this.stored, {super.key, this.size = 18, this.color, this.boxed = false});
  final String stored;
  final double size;
  final Color? color;
  final bool boxed;

  @override
  Widget build(BuildContext context) {
    final k = glyphKey(stored);
    final c = color ?? kMuted;
    final icon = Icon(glyphIcon(k.isEmpty ? 'dot' : k), size: size, color: c);
    if (!boxed) return icon;
    return Container(
      width: size * 1.9,
      height: size * 1.9,
      decoration: sqBox(color: c.withValues(alpha: .14), r: size * .6),
      child: Center(child: icon),
    );
  }
}

IconData? glyphIcon(String key) => key.startsWith('sol:') ? solarAll[key.substring(4)] : glyphs[key];

class GlyphPicker extends StatelessWidget {
  const GlyphPicker({super.key, required this.value, required this.onChanged, this.color, this.keys});
  final String value;
  final ValueChanged<String> onChanged;
  final Color? color;
  final List<String>? keys;

  @override
  Widget build(BuildContext context) {
    final first = keys ?? glyphs.keys.toList();
    final items = [
      for (final k in first)
        if (glyphs[k] != null) (k, glyphs[k]!),
      for (final e in glyphs.entries)
        if (!first.contains(e.key) && e.key != 'dot') (e.key, e.value),
    ];
    return IconGrid(value: glyphKey(value), items: items, color: color, onChanged: onChanged, resolve: glyphIcon);
  }
}

class IconGrid extends StatelessWidget {
  const IconGrid({super.key, required this.value, required this.items, required this.onChanged, required this.resolve, this.color, this.rows = 3});
  final String value;
  final List<(String, IconData)> items;
  final ValueChanged<String> onChanged;

  final IconData? Function(String) resolve;
  final Color? color;
  final int rows;

  @override
  Widget build(BuildContext context) {
    final c = color ?? kText;
    return LayoutBuilder(builder: (context, box) {
      final per = max(2, ((box.maxWidth + 6) / 42).floor());
      final w = box.maxWidth.isFinite ? (box.maxWidth - (per - 1) * 6) / per - .01 : 36.0;
      final slots = per * rows - 1;
      final shown = items.take(slots).toList();
      if (value.isNotEmpty && !shown.any((e) => e.$1 == value)) {
        final ic = resolve(value);
        if (ic != null) {
          if (shown.length == slots) shown.removeLast();
          shown.insert(0, (value, ic));
        }
      }
      Widget cell(String k, IconData ic) => Hover(
            onTap: () => onChanged(k),
            r: 10,
            on: value == k,
            onColor: c.withValues(alpha: .2),
            color: Colors.white.withValues(alpha: .04),
            builder: (h) => SizedBox(width: w, height: 36, child: Icon(ic, size: 17, color: value == k ? c : (h ? kText : kMuted))),
          );
      return Wrap(spacing: 6, runSpacing: 6, children: [
        for (final e in shown) cell(e.$1, e.$2),
        Tooltip(
          message: tr('All icons', 'Todos los iconos'),
          waitDuration: const Duration(milliseconds: 500),
          child: Hover(
            onTap: () async {
              final k = await pickIcon(context, items: items, value: value, color: c);
              if (k != null) onChanged(k);
            },
            r: 10,
            color: Colors.white.withValues(alpha: .04),
            builder: (h) => SizedBox(width: w, height: 36, child: Icon(SolarIconsOutline.menuDots, size: 17, color: h ? kText : kMuted)),
          ),
        ),
      ]);
    });
  }
}

String _plain(String s) {
  const from = 'áéíóúüñ';
  const to = 'aeiouun';
  final b = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    final i = from.indexOf(ch);
    b.write(i < 0 ? ch : to[i]);
  }
  return b.toString();
}

const _es = <String, String>{
  'casa': 'home house', 'hogar': 'home sofa', 'libro': 'book library', 'trabajo': 'case briefcase suitcase', 'dinero': 'money wallet dollar banknote',
  'corazon': 'heart', 'estrella': 'star', 'agua': 'water drop bottle', 'deporte': 'dumbbell running football ball', 'correr': 'running',
  'andar': 'walking', 'caminar': 'walking hiking', 'hoja': 'leaf', 'planta': 'leaf plant trellis', 'luna': 'moon', 'sol': 'sun',
  'idea': 'lightbulb', 'bombilla': 'lightbulb', 'lapiz': 'pen pencil', 'escribir': 'pen pencil', 'comida': 'plate chef donut pizza',
  'cafe': 'cup', 'te': 'tea', 'musica': 'music', 'juego': 'gamepad', 'viaje': 'suitcase plane airplane map', 'avion': 'airplane plane',
  'regalo': 'gift', 'fiesta': 'confetti balloon', 'bandera': 'flag', 'cohete': 'rocket', 'arbol': 'tree trellis', 'playa': 'umbrella',
  'calendario': 'calendar', 'fecha': 'calendar', 'camara': 'camera', 'foto': 'camera gallery', 'imagen': 'gallery', 'fuego': 'fire bonfire',
  'rayo': 'bolt', 'energia': 'bolt battery', 'objetivo': 'target', 'meta': 'target flag', 'cama': 'bed', 'dormir': 'sleeping moon bed',
  'reloj': 'clock alarm stopwatch watch', 'hora': 'clock', 'alarma': 'alarm', 'medicina': 'pill medical', 'pastilla': 'pill',
  'salud': 'heart medical stethoscope', 'medico': 'stethoscope medical', 'ciencia': 'atom test dna', 'quimica': 'test flask',
  'fisica': 'atom', 'biologia': 'dna', 'matematicas': 'calculator', 'mates': 'calculator', 'calculadora': 'calculator',
  'cascos': 'headphones', 'auriculares': 'headphones', 'microfono': 'microphone', 'pintura': 'palette paint', 'arte': 'palette paint',
  'video': 'video', 'pelicula': 'video clapperboard', 'mundo': 'globus earth', 'mapa': 'map', 'lugar': 'map point', 'lluvia': 'rain',
  'nieve': 'snow', 'nube': 'cloud', 'tiempo': 'sun cloud', 'ropa': 'shirt', 'bolsa': 'bag', 'cartera': 'wallet', 'factura': 'bill',
  'ordenador': 'laptop monitor', 'portatil': 'laptop', 'pantalla': 'monitor display', 'teclado': 'keyboard', 'gente': 'users',
  'persona': 'user', 'usuario': 'user', 'amigos': 'users', 'familia': 'users home', 'chat': 'chat', 'mensaje': 'chat letter',
  'correo': 'letter mailbox', 'email': 'letter', 'telefono': 'phone', 'movil': 'smartphone', 'campana': 'bell', 'aviso': 'bell danger',
  'trofeo': 'cup', 'premio': 'cup medal', 'corona': 'crown', 'escudo': 'shield', 'seguridad': 'shield lock', 'llave': 'key',
  'lampara': 'lamp', 'gato': 'cat', 'perro': 'paw bone', 'mascota': 'paw', 'limpiar': 'broom', 'lavadora': 'washing',
  'tijeras': 'scissors', 'gafas': 'glasses', 'cara': 'smile emoji', 'autobus': 'bus', 'coche': 'car bus', 'tren': 'train',
  'bici': 'bicycling', 'nadar': 'swimming', 'futbol': 'football', 'baloncesto': 'basketball', 'tenis': 'tennis', 'peso': 'scale dumbbell',
  'regla': 'ruler', 'carpeta': 'folder', 'archivo': 'file document', 'documento': 'document file', 'nota': 'notes notebook note',
  'cuaderno': 'notebook', 'estudio': 'book academic notebook', 'clase': 'academic presentation', 'escuela': 'academic square',
  'universidad': 'academic', 'profesor': 'user presentation', 'alumno': 'academic user', 'examen': 'document checklist',
  'codigo': 'code programming', 'programar': 'code programming', 'tienda': 'shop cart', 'compra': 'cart bag', 'pago': 'card wallet',
  'tarjeta': 'card', 'banco': 'card banknote', 'grafico': 'chart graph', 'estadistica': 'chart graph', 'lista': 'list checklist',
  'tarea': 'checklist check clipboard', 'buscar': 'magnifier', 'ajustes': 'settings tuning', 'herramienta': 'tool wrench hammer',
  'candado': 'lock', 'enlace': 'link', 'bandeja': 'inbox', 'flecha': 'arrow', 'cerebro': 'lightbulb', 'meditar': 'meditation',
  'yoga': 'meditation', 'gimnasio': 'dumbbell treadmill', 'vino': 'wineglass', 'bebe': 'smile', 'edificio': 'buildings',
  'oficina': 'buildings case', 'idioma': 'globus translation', 'reunion': 'users chat', 'proyecto': 'folder rocket',
};

bool _matches(String key, String q) {
  final k = _plain(key);
  if (k.contains(q)) return true;
  for (final e in _es.entries) {
    if (e.key.startsWith(q) || (q.length >= 4 && q.startsWith(e.key))) {
      for (final w in e.value.split(' ')) {
        if (k.contains(w)) return true;
      }
    }
  }
  return false;
}

Future<String?> pickIcon(BuildContext context, {required List<(String, IconData)> items, String value = '', Color? color}) {
  final c = color ?? kText;
  final all = [
    ...items,
    for (final e in solarAll.entries) ('sol:${e.key}', e.value),
  ];
  final q = ValueNotifier('');
  final cache = <String, List<(String, IconData)>>{};
  return showSqDialog<String>(
    context,
    width: 560,
    builder: (ctx) => SqAlert(
      title: tr('Icons', 'Iconos'),
      child: SizedBox(
        height: 420,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Field(autofocus: true, hint: tr('Search: home, book, sport, money…', 'Buscar: casa, libro, deporte, dinero…'), icon: Ic.search, onChanged: (v) => q.value = _plain(v.trim())),
          const SizedBox(height: Sp.md),
          Expanded(
            child: ValueListenableBuilder<String>(
              valueListenable: q,
              builder: (_, v, __) {
                final list = cache.putIfAbsent(v, () {
                  final seen = <int>{};
                  return [
                    for (final e in all)
                      if ((v.isEmpty || _matches(e.$1.replaceFirst('sol:', ''), v)) && seen.add(e.$2.codePoint)) e,
                  ];
                });
                if (list.isEmpty) {
                  return Center(child: Text(tr('No icon with that name', 'Ningún icono con ese nombre'), style: TextStyle(fontSize: Fs.sm, color: C.faint)));
                }
                return RepaintBoundary(
                  child: GridView.builder(
                    addAutomaticKeepAlives: false,
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 44, mainAxisSpacing: 6, crossAxisSpacing: 6),
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final e = list[i];
                      final on = e.$1 == value;
                      return RepaintBoundary(
                        child: _IconCell(icon: e.$2, on: on, color: c, onTap: () => Navigator.pop(ctx, e.$1)),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ]),
      ),
    ),
  ).whenComplete(() => Future.delayed(const Duration(milliseconds: 600), q.dispose));
}

class _IconCell extends StatefulWidget {
  const _IconCell({required this.icon, required this.on, required this.color, required this.onTap});
  final IconData icon;
  final bool on;
  final Color color;
  final VoidCallback onTap;

  @override
  State<_IconCell> createState() => _IconCellState();
}

class _IconCellState extends State<_IconCell> {
  bool _h = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: widget.on ? widget.color.withValues(alpha: .2) : Colors.white.withValues(alpha: _h ? .09 : .04),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(child: Icon(widget.icon, size: 18, color: widget.on ? widget.color : (_h ? kText : kMuted))),
          ),
        ),
      );
}
