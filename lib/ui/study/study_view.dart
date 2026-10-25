import 'dart:convert';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:solar_icons/solar_icons.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/nav.dart';
import '../../app/native/win_native.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../ai/ai_view.dart';
import '../common.dart';
import '../files/files_view.dart' show openBytes, fileKind, fmtSize;
import '../focus/focus_view.dart' show FocusController;
import '../kit.dart';
import '../notes/notes_view.dart' show NoteNav;
import '../tasks/task_tile.dart';

const topicStates = ['Sin ver', 'Visto', 'Repasado', 'Dominado'];
const topicColors = [Color(0x33FFFFFF), C.amber, C.blue, C.green];
const subjectColors = [
  0xFFED756E, 0xFFF1944F, 0xFFEBBD57, 0xFFA9CD63, 0xFF62C37A, 0xFF49C7C0, //
  0xFF5DBEE9, 0xFF70A6F5, 0xFFAA95E8, 0xFFE68AAF, 0xFFE17CC2, 0xFFA3A3A3,
];

const subjectIcons = <String, IconData>{
  'book': SolarIconsOutline.book,
  'math': SolarIconsOutline.calculator,
  'function': Icons.functions_rounded,
  'calc': SolarIconsOutline.calculatorMinimalistic,
  'physics': SolarIconsOutline.atom,
  'chem': SolarIconsOutline.testTube,
  'bio': SolarIconsOutline.dna,
  'micro': SolarIconsOutline.magnifierZoomIn,
  'plant': SolarIconsOutline.leaf,
  'geo': SolarIconsOutline.globus,
  'history': SolarIconsOutline.history3,
  'lang': SolarIconsOutline.translation,
  'write': SolarIconsOutline.pen,
  'art': SolarIconsOutline.palette,
  'music': SolarIconsOutline.musicNotes,
  'code': SolarIconsOutline.code,
  'cpu': SolarIconsOutline.cpu,
  'law': SolarIconsOutline.notebookBookmark,
  'econ': SolarIconsOutline.graphUp,
  'business': SolarIconsOutline.caseRound,
  'health': SolarIconsOutline.heartPulse,
  'psy': SolarIconsOutline.meditation,
  'sport': SolarIconsOutline.dumbbellSmall,
  'photo': SolarIconsOutline.camera,
  'tech': SolarIconsOutline.bolt,
  'draw': SolarIconsOutline.rulerCrossPen,
  'nature': SolarIconsOutline.waterSun,
  'student': SolarIconsOutline.squareAcademicCap,
  'cap': SolarIconsOutline.squareAcademicCap2,
  'notebook': SolarIconsOutline.notebook,
  'bookmark': SolarIconsOutline.bookmark,
  'docs': SolarIconsOutline.documentText,
  'idea': SolarIconsOutline.lightbulb,
  'space': SolarIconsOutline.planet2,
  'rocket': SolarIconsOutline.rocket,
  'stars': SolarIconsOutline.stars,
  'map': SolarIconsOutline.map,
  'compass': SolarIconsOutline.compass,
  'ruler': SolarIconsOutline.ruler,
  'chart': SolarIconsOutline.pieChart2,
  'stats': SolarIconsOutline.chart,
  'money': SolarIconsOutline.wallet,
  'shop': SolarIconsOutline.shopMinimalistic,
  'scale': SolarIconsOutline.scale,
  'data': SolarIconsOutline.database,
  'server': SolarIconsOutline.server,
  'bug': SolarIconsOutline.bug,
  'mobile': SolarIconsOutline.smartphone,
  'screen': SolarIconsOutline.monitor,
  'game': SolarIconsOutline.gamepad,
  'football': SolarIconsOutline.football,
  'basket': SolarIconsOutline.basketball,
  'run': SolarIconsOutline.running,
  'med': SolarIconsOutline.stethoscope,
  'pill': SolarIconsOutline.pill,
  'hospital': SolarIconsOutline.hospital,
  'paint': SolarIconsOutline.paintRoller,
  'video': SolarIconsOutline.videoFrame,
  'mic': SolarIconsOutline.microphone,
  'audio': SolarIconsOutline.headphonesRound,
  'talk': SolarIconsOutline.chatRound,
  'coffee': SolarIconsOutline.cupHot,
  'telescope': SolarIconsOutline.telescope,
  'magnet': SolarIconsOutline.magnet,
  'virus': SolarIconsOutline.virus,
  'bacteria': SolarIconsOutline.bacteria,
  'bone': SolarIconsOutline.bone,
  'syringe': SolarIconsOutline.syringe,
  'thermo': SolarIconsOutline.thermometer,
  'dropper': SolarIconsOutline.dropper,
  'programming': SolarIconsOutline.programming,
  'infinity': SolarIconsOutline.infinity,
  'planet2': SolarIconsOutline.planet2,
  'sun': SolarIconsOutline.sun2,
  'weather': SolarIconsOutline.cloudSun,
  'water': SolarIconsOutline.waterdrop,
  'wind': SolarIconsOutline.wind,
  'fire': SolarIconsOutline.fire,
  'hourglass': SolarIconsOutline.hourglass,
  'past': SolarIconsOutline.history,
  'dollar': SolarIconsOutline.dollar,
  'euro': SolarIconsOutline.euro,
  'cash': SolarIconsOutline.banknote,
  'keyboard': SolarIconsOutline.keyboard,
  'slides': SolarIconsOutline.presentationGraph,
  'backpack': SolarIconsOutline.backpack,
  'book2': SolarIconsOutline.book2,
  'diploma': SolarIconsOutline.diploma,
  'medal': SolarIconsOutline.medalRibbonStar,
  'theater': SolarIconsOutline.masks,
  'cinema': SolarIconsOutline.clapperboard,
  'vinyl': SolarIconsOutline.vinyl,
  'songs': SolarIconsOutline.soundwave,
  'gallery': SolarIconsOutline.gallery,
  'design': SolarIconsOutline.paletteRound,
  'rulerpen': SolarIconsOutline.rulerPen,
  'cook': SolarIconsOutline.chefHat,
  'social': SolarIconsOutline.handHeart,
  'people': SolarIconsOutline.usersGroupRounded,
  'city': SolarIconsOutline.city,
  'building': SolarIconsOutline.buildings,
  'bus': SolarIconsOutline.bus,
  'swim': SolarIconsOutline.swimming,
  'tennis': SolarIconsOutline.tennis,
  'bike': SolarIconsOutline.bicycling,
  'walk': SolarIconsOutline.walking,
  'tools': SolarIconsOutline.sledgehammer,
  'flag': SolarIconsOutline.flag,
  'clipboard': SolarIconsOutline.clipboardText,
  'notes': SolarIconsOutline.notes,
  'magic': SolarIconsOutline.magicStick,
  'glasses': SolarIconsOutline.glasses,
  'crown': SolarIconsOutline.crown,
};

IconData subjectIcon(Subject s) => subjectIcons[s.icon] ?? SolarIconsOutline.book;

String _slug(Subject s) => s.name.toLowerCase().trim().replaceAll(RegExp(r'\s+'), '-');
String _hm(int m) => '${m ~/ 60}:${(m % 60).toString().padLeft(2, '0')}';
const _days = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
int _daysTo(DateTime d) => dateOnly(d).difference(dateOnly(DateTime.now())).inDays;
String _inDays(int d) => d == 0 ? 'hoy' : (d == 1 ? 'mañana' : (d < 0 ? 'hace ${-d} d' : 'en $d días'));
const _warn = C.red;

abstract final class StudyNav {
  static String? open;

  static bool debugNew = false;

  static String? tab;
}

final _imgCache = <String, ImageProvider>{};

ImageProvider? _subjectImage(Subject s) {
  final b = Vault.instance.blob('subject:${s.id}');
  if (b == null) return null;
  return _imgCache.putIfAbsent('${s.id}:${b.length}:${b.hashCode}', () => MemoryImage(base64Decode(b)));
}

class SubjectCover extends StatelessWidget {
  const SubjectCover({super.key, required this.s, this.height = 90, this.radius = 12, this.shade = false});
  final Subject s;
  final double height;
  final double radius;

  final bool shade;

  @override
  Widget build(BuildContext context) {
    final img = _subjectImage(s);
    final c = Color(s.color);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(fit: StackFit.expand, children: [
          if (img != null)
            Image(image: img, fit: BoxFit.cover, gaplessPlayback: true)
          else
            CustomPaint(painter: _CoverPainter(c, s.cover, s.id.hashCode)),
          if (shade)
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xCC161616)], stops: [.25, 1]),
              ),
            ),
        ]),
      ),
    );
  }
}

class _CoverPainter extends CustomPainter {
  _CoverPainter(this.c, this.style, this.seed);
  final Color c;
  final int style;
  final int seed;

  @override
  void paint(Canvas canvas, Size s) {
    final rect = Offset.zero & s;
    final dark = Color.lerp(c, const Color(0xFF161616), .72)!;
    if (style < 0) {
      canvas.drawRect(rect, Paint()..color = Color.lerp(c, C.s2, .78)!);
      return;
    }
    canvas.drawRect(
      rect,
      Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(c, Colors.white, .08)!, dark]).createShader(rect),
    );
    if (style == 1) {
      final rnd = Random(seed);
      final cx = s.width * (.25 + rnd.nextDouble() * .5), cy = s.height * (.3 + rnd.nextDouble() * .4);
      const cell = 8.0;
      final p = Paint()..color = Colors.black.withValues(alpha: .32);
      for (var y = cell / 2; y < s.height; y += cell) {
        for (var x = cell / 2; x < s.width; x += cell) {
          final d = sqrt(pow(x - cx, 2) + pow((y - cy) * 1.6, 2)) / max(s.width, 1);
          canvas.drawCircle(Offset(x, y), (cell * .5) * (.25 + d * 1.4).clamp(.15, 1.0), p);
        }
      }
    } else if (style == 2) {
      final p = Paint()
        ..color = Colors.white.withValues(alpha: .07)
        ..strokeWidth = 10;
      for (var x = -s.height; x < s.width; x += 26) {
        canvas.drawLine(Offset(x, s.height), Offset(x + s.height, 0), p);
      }
    }
  }

  @override
  bool shouldRepaint(_CoverPainter o) => o.c != c || o.style != style;
}
