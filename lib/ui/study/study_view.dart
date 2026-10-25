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

class _IconBadge extends StatelessWidget {
  const _IconBadge(this.s, {this.size = 40});
  final Subject s;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = Color(s.color);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Color.lerp(c, const Color(0xFF1D1D1D), .78),
        borderRadius: BorderRadius.circular(size * .28),
        border: Border.all(color: c.withValues(alpha: .35)),
      ),
      child: Icon(subjectIcon(s), size: size * .5, color: Color.lerp(c, Colors.white, .35)),
    );
  }
}

class StudyView extends StatefulWidget {
  const StudyView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  State<StudyView> createState() => _StudyViewState();
}

class _StudyViewState extends State<StudyView> {
  String? _open = StudyNav.open;

  @override
  void initState() {
    super.initState();
    if (StudyNav.debugNew) {
      StudyNav.debugNew = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) editSubject(context, null);
      });
    }
    StudyNav.open = null;
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final st = context.watch<AppState>();
    final sub = _open == null ? null : v.subjects[_open];
    if (sub != null) return _SubjectPage(key: ValueKey(sub.id), s: sub, onBack: () => setState(() => _open = null));
    final grid = st.setting('studyGrid', true);
    final subs = v.subjects.values.toList()..sort((a, b) => a.name.compareTo(b.name));
    final today = dateOnly(DateTime.now());
    final exams = [
      for (final s in subs)
        for (final e in s.exams)
          if (!e.date.isBefore(today)) (s, e),
    ]..sort((a, b) => a.$2.date.compareTo(b.$2.date));
    final topics = subs.fold<int>(0, (a, s) => a + s.topics.length);
    final mastered = subs.fold<int>(0, (a, s) => a + s.topics.where((t) => t.status == 3).length);
    final review = [
      for (final s in subs)
        for (final t in s.dueForReview(DateTime.now())) (s, t),
    ];
    final week = subs.fold<int>(0, (a, s) {
      var m = 0;
      for (var i = 0; i < 7; i++) {
        m += s.log[dayKey(DateTime.now().subtract(Duration(days: i)))] ?? 0;
      }
      return a + m;
    });

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PageHead(
        title: 'Estudios',
        sub: '${subs.length} ${subs.length == 1 ? 'asignatura' : 'asignaturas'} · ${exams.length} ${exams.length == 1 ? 'examen' : 'exámenes'} por venir',
        onMenu: widget.onMenu,
        actions: [
          SizedBox(
            width: 92,
            child: SegTabs<bool>(dense: true, items: const [(true, '', Ic.layoutGrid), (false, '', Ic.list)], value: grid, onChanged: (v) => st.setSetting('studyGrid', v)),
          ),
          if (!grid && subs.isNotEmpty) ...[const SizedBox(width: Sp.sm), Btn('Nueva asignatura', icon: Ic.plus, onTap: () => editSubject(context, null))],
        ],
      ),
      Expanded(
        child: subs.isEmpty
            ? CreateEmpty(label: 'Nueva asignatura', sub: 'Con portada, horario, temas, materiales y exámenes', onTap: () => editSubject(context, null))
            : ListView(padding: const EdgeInsets.fromLTRB(Sp.xl + 2, Sp.xs, Sp.xl + 2, Sp.x3), children: [
                Builder(builder: (context) {
                  final next = exams.isEmpty ? null : exams.first;
                  return _Box(
                    padding: const EdgeInsets.symmetric(horizontal: Sp.xl, vertical: Sp.lg),
                    child: Wrap(spacing: Sp.x2, runSpacing: Sp.md, children: [
                      _Stat(IcF.circleCheck, '$mastered / $topics', 'temas dominados'),
                      _Stat(Ic.rotateCcw, '${review.length}', 'para repasar hoy', color: review.isEmpty ? null : C.amber),
                      _Stat(Ic.clock, '${(week / 60).toStringAsFixed(1)} h', 'esta semana'),
                      _Stat(Ic.exam, next == null ? '—' : _inDays(_daysTo(next.$2.date)), next == null ? 'sin exámenes' : 'examen de ${next.$1.name}',
                          color: next != null && _daysTo(next.$2.date) <= 7 ? _warn : null),
                    ]),
                  );
                }),
                const SizedBox(height: 22),
                if (grid)
                  LayoutBuilder(builder: (context, c) {
                    final cols = max(1, (c.maxWidth / 280).floor());
                    final w = (c.maxWidth - (cols - 1) * Sp.lg) / cols;
                    return Wrap(spacing: Sp.lg, runSpacing: Sp.lg, children: [
                      for (var i = 0; i < subs.length; i++)
                        SizedBox(width: w, child: _SubjectCard(s: subs[i], onTap: () => setState(() => _open = subs[i].id))),
                      SizedBox(width: w, height: 214, child: NewTile(label: 'Nueva asignatura', sub: 'Portada, horario, temas y exámenes', onTap: () => editSubject(context, null))),
                    ]);
                  })
                else
                  _Box(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(children: [for (final s in subs) _SubjectRow(s: s, onTap: () => setState(() => _open = s.id))]),
                  ),
                const SizedBox(height: 26),
                LayoutBuilder(builder: (context, c) {
                  final examsBox = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const _Label('Próximos exámenes'),
                    _Box(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: exams.isEmpty
                          ? const _Empty('Sin exámenes a la vista')
                          : Column(children: [for (final (s, e) in exams.take(8)) _ExamRow(s: s, e: e, onTap: () => setState(() => _open = s.id))]),
                    ),
                  ]);
                  final reviewBox = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const _Label('Para repasar hoy'),
                    _Box(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: review.isEmpty
                          ? const _Empty('Nada que repasar hoy')
                          : Column(children: [for (final (s, t) in review.take(10)) _ReviewRow(s: s, t: t)]),
                    ),
                  ]);
                  if (c.maxWidth < 760) return Column(children: [examsBox, const SizedBox(height: 18), reviewBox]);
                  return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(flex: 3, child: examsBox),
                    const SizedBox(width: 16),
                    Expanded(flex: 2, child: reviewBox),
                  ]);
                }),
              ]),
      ),
    ]);
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.icon, this.value, this.label, {this.color});
  final IconData icon;
  final String value;
  final String label;
  final Color? color;
  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 150, maxWidth: 240),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: color ?? C.faint),
          const SizedBox(width: Sp.sm + 2),
          Flexible(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: color ?? C.text, fontFeatures: const [FontFeature.tabularFigures()])),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, color: C.faint)),
            ]),
          ),
        ]),
      );
}

class _AddCard extends StatefulWidget {
  const _AddCard({required this.onTap});
  final VoidCallback onTap;
  @override
  State<_AddCard> createState() => _AddCardState();
}

class _AddCardState extends State<_AddCard> {
  bool _h = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: CustomPaint(
            painter: _DashPainter(_h ? C.lineStrong : C.line),
            child: AnimatedContainer(
              duration: Mo.fast,
              height: 214,
              decoration: BoxDecoration(color: _h ? C.hover : Colors.transparent, borderRadius: BorderRadius.circular(R.lg)),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(color: C.s4, shape: BoxShape.circle),
                  child: Icon(Ic.plus, size: 18, color: _h ? C.text : C.muted),
                ),
                const SizedBox(height: Sp.md),
                Text('Nueva asignatura', style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: _h ? C.text : C.muted)),
              ]),
            ),
          ),
        ),
      );
}
