import 'package:flutter/material.dart';
import 'package:solar_icons/solar_icons.dart';

import 'common.dart' show EdgeFade;
import 'kit.dart';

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
    final icon = Icon(glyphs[k.isEmpty ? 'dot' : k], size: size, color: c);
    if (!boxed) return icon;
    return Container(
      width: size * 1.9,
      height: size * 1.9,
      decoration: sqBox(color: c.withValues(alpha: .14), r: size * .6),
      child: Center(child: icon),
    );
  }
}

class GlyphPicker extends StatelessWidget {
  const GlyphPicker({super.key, required this.value, required this.onChanged, this.color, this.keys});
  final String value;
  final ValueChanged<String> onChanged;
  final Color? color;
  final List<String>? keys;

  @override
  Widget build(BuildContext context) {
    final cur = glyphKey(value);
    final c = color ?? Colors.white;
    final all = keys ?? glyphs.keys.toList();
    final grid = Wrap(spacing: 6, runSpacing: 6, children: [
      for (final k in all)
        Hover(
          onTap: () => onChanged(k),
          r: 10,
          on: cur == k,
          onColor: c.withValues(alpha: .2),
          color: Colors.white.withValues(alpha: .04),
          builder: (h) => SizedBox(width: 36, height: 36, child: Icon(glyphs[k], size: 17, color: cur == k ? c : (h ? kText : kMuted))),
        ),
    ]);
    if (all.length <= 40) return grid;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 206),
      child: EdgeFade(top: 8, bottom: 16, child: SingleChildScrollView(child: SizedBox(width: double.infinity, child: grid))),
    );
  }
}
