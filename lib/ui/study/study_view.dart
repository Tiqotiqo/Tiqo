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

class _DashPainter extends CustomPainter {
  _DashPainter(this.c);
  final Color c;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(.5), const Radius.circular(R.lg)));
    final p = Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, min(d + 5, m.length)), p);
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter o) => o.c != c;
}

class _Label extends StatelessWidget {
  const _Label(this.t);
  final String t;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 10),
        child: Text(t, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: kMuted)),
      );
}

class _Empty extends StatelessWidget {
  const _Empty(this.t);
  final String t;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
        child: Center(child: Text(t, style: const TextStyle(color: kFaint, fontSize: 13))),
      );
}

class _Box extends StatelessWidget {
  const _Box({required this.child, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(color: C.s3, borderRadius: BorderRadius.circular(R.lg), border: Border.all(color: C.line), boxShadow: kDepth),
        child: child,
      );
}

class _Info extends StatelessWidget {
  const _Info(this.icon, this.text, {this.trailing, this.color});
  final IconData icon;
  final String text;
  final String? trailing;
  final Color? color;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 7),
        child: Row(children: [
          Icon(icon, size: 13, color: kFaint),
          const SizedBox(width: 8),
          Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: kText2))),
          if (trailing != null) ...[const SizedBox(width: Sp.sm), Text(trailing!, style: TextStyle(fontSize: Fs.xs, color: color ?? kMuted, fontFeatures: const [FontFeature.tabularFigures()]))],
        ]),
      );
}

class _SubjectCard extends StatefulWidget {
  const _SubjectCard({required this.s, required this.onTap});
  final Subject s;
  final VoidCallback onTap;
  @override
  State<_SubjectCard> createState() => _SubjectCardState();
}

class _SubjectCardState extends State<_SubjectCard> {
  bool _h = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final ex = s.nextExam;
    final days = ex == null ? null : _daysTo(ex.date);
    final cls = s.nextClass(DateTime.now());
    final banner = s.layout != 'compact';
    final meta = [if (s.teacher.isNotEmpty) s.teacher, if (s.room.isNotEmpty) s.room].join(' · ');
    final review = s.dueForReview(DateTime.now()).length;
    final avg = s.average;
    final head = Row(children: [
      if (!banner) ...[_IconBadge(s, size: 40), const SizedBox(width: 12)],
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w500, color: kText)),
          const SizedBox(height: 2),
          Text(meta.isEmpty ? '${s.topics.length} temas · ${s.items.length} materiales' : meta,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: kMuted)),
        ]),
      ),
    ]);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        onTap: widget.onTap,
        onSecondaryTapUp: (d) => _subjectMenu(context, s, d.globalPosition),
        child: _CardShell(
          hover: _h,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (banner)
              Stack(clipBehavior: Clip.none, children: [
                SubjectCover(s: s, height: 96, radius: 0),
                Positioned(left: Sp.lg, bottom: -18, child: _IconBadge(s, size: 38)),
                if (days != null && days <= 14)
                  Positioned(
                    right: Sp.sm + 2,
                    top: Sp.sm + 2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: 3),
                      decoration: BoxDecoration(color: const Color(0xE6161616), borderRadius: BorderRadius.circular(R.xs)),
                      child: Text(days == 0 ? 'Examen hoy' : 'Examen ${_inDays(days)}',
                          style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: days <= 7 ? _warn : C.text2)),
                    ),
                  ),
              ]),
            Padding(
              padding: EdgeInsets.fromLTRB(Sp.lg, banner ? Sp.xl + 4 : Sp.lg, Sp.lg, Sp.lg),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                head,
                const SizedBox(height: Sp.md + 2),
                _TopicBar(s),
                const SizedBox(height: Sp.xs),
                _Info(Ic.exam, ex == null ? 'Sin exámenes a la vista' : '${ex.title.toLowerCase().contains(ex.kind.toLowerCase()) ? ex.title : '${ex.kind} · ${ex.title}'} · ${DateFormat('d MMM', 'es').format(ex.date)}',
                    trailing: days == null ? null : _inDays(days), color: days != null && days <= 7 ? _warn : null),
                if (cls != null)
                  _Info(Ic.clock, 'Clase el ${_days[cls.$2.day - 1].toLowerCase()} a las ${_hm(cls.$2.start)}', trailing: '${_hm(cls.$2.end - cls.$2.start)} h')
                else
                  _Info(Ic.rotateCcw, review == 0 ? 'Nada que repasar hoy' : '$review ${review == 1 ? 'tema' : 'temas'} para repasar',
                      trailing: avg == null ? '${(s.minutes / 60).toStringAsFixed(1)} h' : 'media ${avg.toStringAsFixed(1)}'),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _CardShell extends StatelessWidget {
  const _CardShell({required this.child, this.hover = false});
  final Widget child;
  final bool hover;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: Mo.fast,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: hover ? C.s4 : C.s3,
          borderRadius: BorderRadius.circular(R.lg),
          border: Border.all(color: hover ? C.lineStrong : C.line),
        ),
        child: child,
      );
}

class _TopicBar extends StatelessWidget {
  const _TopicBar(this.s);
  final Subject s;
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(
          child: SizedBox(
            height: 6,
            child: s.topics.isEmpty
                ? Container(decoration: BoxDecoration(color: C.s7, borderRadius: BorderRadius.circular(3)))
                : ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      for (var i = 3; i >= 0; i--)
                        if (s.topics.any((t) => t.status == i))
                          Expanded(flex: s.topics.where((t) => t.status == i).length, child: ColoredBox(color: i == 0 ? const Color(0x14FFFFFF) : topicColors[i])),
                    ]),
                  ),
          ),
        ),
        const SizedBox(width: 10),
        Text('${(s.progress * 100).round()} %', style: const TextStyle(fontSize: Fs.xs, color: kMuted, fontFeatures: [FontFeature.tabularFigures()])),
      ]);
}

class _SubjectRow extends StatelessWidget {
  const _SubjectRow({required this.s, required this.onTap});
  final Subject s;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final ex = s.nextExam;
    final days = ex == null ? null : _daysTo(ex.date);
    return GestureDetector(
      onSecondaryTapUp: (d) => _subjectMenu(context, s, d.globalPosition),
      child: Hover(
        onTap: onTap,
        r: 10,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        builder: (h) => Row(children: [
          _IconBadge(s, size: 34),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w500, color: kText, fontSize: 14)),
              Text([if (s.teacher.isNotEmpty) s.teacher, '${s.topics.length} temas'].join(' · '), style: const TextStyle(color: kMuted, fontSize: 12)),
            ]),
          ),
          Expanded(flex: 2, child: _TopicBar(s)),
          const SizedBox(width: 20),
          SizedBox(
            width: 170,
            child: Text(ex == null ? 'Sin exámenes' : '${ex.title} · ${_inDays(days!)}',
                maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.end, style: TextStyle(fontSize: Fs.sm, color: days != null && days <= 7 ? _warn : kMuted)),
          ),
          const SizedBox(width: 8),
          Icon(Ic.chevronRight, size: 14, color: h ? kText : kFaint),
        ]),
      ),
    );
  }
}

class _ExamRow extends StatelessWidget {
  const _ExamRow({required this.s, required this.e, this.onTap});
  final Subject s;
  final Exam e;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final days = _daysTo(e.date);
    final ready = _ready(s, e);
    return Hover(
      onTap: onTap,
      r: 10,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      builder: (h) => Row(children: [
        SizedBox(
          width: 40,
          child: Column(children: [
            Text(DateFormat('d', 'es').format(e.date), style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: kText, height: 1.1, fontFeatures: [FontFeature.tabularFigures()])),
            Text(DateFormat('MMM', 'es').format(e.date), style: const TextStyle(fontWeight: FontWeight.w500, fontSize: Fs.xs, color: kFaint)),
          ]),
        ),
        Container(width: 7, height: 7, margin: const EdgeInsets.symmetric(horizontal: Sp.md), decoration: BoxDecoration(color: Color(s.color), shape: BoxShape.circle)),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w500, color: kText, fontSize: Fs.md)),
            Text('${s.name} · ${e.kind}${e.weight == null ? '' : ' · ${e.weight!.round()} %'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: kMuted, fontSize: 12)),
          ]),
        ),
        SizedBox(width: 90, child: Ticks(value: ready, n: 10, height: 8, color: Color(s.color))),
        SizedBox(
          width: 74,
          child: Text(_inDays(days), textAlign: TextAlign.end, style: TextStyle(fontSize: Fs.xs, color: days <= 7 ? _warn : kMuted, fontFeatures: const [FontFeature.tabularFigures()])),
        ),
      ]),
    );
  }
}

double _ready(Subject s, Exam e) {
  final ts = e.topicIds.isEmpty ? s.topics : s.topics.where((t) => e.topicIds.contains(t.id)).toList();
  return ts.isEmpty ? 0 : ts.fold<int>(0, (a, t) => a + t.status) / (ts.length * 3);
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({required this.s, required this.t});
  final Subject s;
  final Topic t;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
        child: Row(children: [
          Container(width: 7, height: 7, decoration: BoxDecoration(color: Color(s.color), shape: BoxShape.circle)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: kText, fontWeight: FontWeight.w500, fontSize: 13)),
              Text('${s.name} · ${topicStates[t.status].toLowerCase()} el ${DateFormat('d MMM', 'es').format(t.last!)}', style: const TextStyle(color: kMuted, fontSize: 12)),
            ]),
          ),
          Btn('Repasado', dense: true, onTap: () {
            t.last = DateTime.now();
            Vault.instance.saveSubject(s);
          }),
        ]),
      );
}

Future<void> _subjectMenu(BuildContext context, Subject s, Offset at) async {
  final r = await menuAt(context, at, const [
    MenuOpt('edit', 'Editar asignatura', icon: Ic.pencil),
    MenuOpt('delete', 'Borrar asignatura', icon: Ic.trash2, danger: true, divider: true),
  ]);
  if (!context.mounted || r == null) return;
  if (r == 'edit') {
    await editSubject(context, s);
  } else if (await confirmSq(context, '¿Borrar ${s.name}?', 'Se borran sus temas, exámenes, materiales y registro de tiempo.')) {
    _deleteSubject(s);
  }
}

void _deleteSubject(Subject s) {
  final v = Vault.instance;
  for (final i in s.items.where((i) => i.kind == 'file')) {
    v.setBlob(i.ref, null);
  }
  v.setBlob('subject:${s.id}', null);
  v.deleteSubject(s);
}

Future<Subject?> editSubject(BuildContext context, Subject? s) async {
  final v = Vault.instance;
  final draft = Subject(
    id: s?.id ?? v.newId(),
    name: s?.name ?? '',
    color: s?.color ?? subjectColors[v.subjects.length % subjectColors.length],
    icon: s?.icon ?? 'book',
    teacher: s?.teacher ?? '',
    room: s?.room ?? '',
    about: s?.about ?? '',
    goal: s?.goal,
    cover: s?.cover ?? 0,
    layout: s?.layout ?? 'banner',
    slots: [for (final x in s?.slots ?? const <StudySlot>[]) StudySlot(x.day, x.start, x.end)],
  );
  String? image = v.blob('subject:${draft.id}');
  final name = TextEditingController(text: draft.name);
  final teacher = TextEditingController(text: draft.teacher);
  final room = TextEditingController(text: draft.room);
  final about = TextEditingController(text: draft.about);
  final goal = TextEditingController(text: draft.goal == null ? '' : draft.goal!.toString().replaceAll(RegExp(r'\.0$'), ''));
  final ok = await showSqDialog<bool>(
    context,
    width: 600,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      Widget label(String t) => Padding(
            padding: const EdgeInsets.only(top: 18, bottom: 8),
            child: Text(t, style: const TextStyle(fontSize: Fs.sm, color: kMuted, fontWeight: FontWeight.w500)),
          );
      final preview = Subject(id: draft.id, name: name.text.isEmpty ? 'Asignatura' : name.text, color: draft.color, icon: draft.icon, cover: draft.cover, layout: draft.layout);
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .88),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 0),
            child: Text(s == null ? 'Nueva asignatura' : 'Editar asignatura', style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: kText)),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 14, 22, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Center(
                  child: SizedBox(
                    width: 300,
                    child: _CardShell(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if (draft.layout != 'compact')
                          Stack(clipBehavior: Clip.none, children: [
                            if (image != null)
                              SizedBox(height: 96, child: Image.memory(base64Decode(image!), fit: BoxFit.cover, width: double.infinity, gaplessPlayback: true))
                            else
                              SubjectCover(s: preview, height: 96, radius: 0),
                            Positioned(left: Sp.lg, bottom: -18, child: _IconBadge(preview, size: 38)),
                          ]),
                        Padding(
                          padding: EdgeInsets.fromLTRB(Sp.lg, draft.layout != 'compact' ? Sp.xl + 4 : Sp.lg, Sp.lg, Sp.lg),
                          child: Row(children: [
                            if (draft.layout == 'compact') ...[_IconBadge(preview, size: 38), const SizedBox(width: Sp.md)],
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(preview.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w500, color: C.text)),
                                const SizedBox(height: 2),
                                Text([if (teacher.text.trim().isNotEmpty) teacher.text.trim(), if (room.text.trim().isNotEmpty) room.text.trim()].join(' · ').ifEmpty('Así se verá en Estudios'),
                                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: C.muted)),
                              ]),
                            ),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(height: Sp.xl),
                Field(controller: name, hint: 'Nombre: Matemáticas, Historia…', autofocus: s == null, onChanged: (_) => set(() {})),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: Field(controller: teacher, hint: 'Profesor o profesora', icon: Ic.student, onChanged: (_) => set(() {}))),
                  const SizedBox(width: 10),
                  Expanded(child: Field(controller: room, hint: 'Aula o enlace de clase', icon: Ic.house, onChanged: (_) => set(() {}))),
                ]),
                label('Icono'),
                LayoutBuilder(builder: (_, box) {
                  final per = max(1, ((box.maxWidth + 6) / 42).floor());
                  final all = subjectIcons.entries.toList();
                  final shown = all.take((all.length ~/ per) * per).toList();
                  if (!shown.any((e) => e.key == draft.icon)) {
                    final sel = all.where((e) => e.key == draft.icon).firstOrNull;
                    if (sel != null) shown[shown.length - 1] = sel;
                  }
                  return Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final e in shown)
                    Tooltip(
                      message: e.key,
                      waitDuration: const Duration(milliseconds: 700),
                      child: Hover(
                        onTap: () => set(() => draft.icon = e.key),
                        r: R.sm,
                        color: draft.icon == e.key ? C.s7 : null,
                        builder: (h) => SizedBox(width: 36, height: 36, child: Icon(e.value, size: 18, color: draft.icon == e.key || h ? kText : kFaint)),
                      ),
                    ),
                  ]);
                }),
                label('Color'),
                ColorDots(value: draft.color, colors: subjectColors, onChanged: (c) => set(() => draft.color = c)),
                label('Portada'),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final (i, n) in [(0, 'Degradado'), (1, 'Trama'), (2, 'Rayas'), (-1, 'Liso')])
                    Chip2(n, on: image == null && draft.cover == i, color: kText, onTap: () => set(() {
                      draft.cover = i;
                      image = null;
                    })),
                  Chip2('Subir imagen', icon: Ic.imagePlus, on: image != null, color: kText, onTap: () async {
                    final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
                    final b = r?.files.single.bytes;
                    if (b == null) return;
                    if (b.length > 6 * 1024 * 1024) {
                      if (ctx.mounted) toast(ctx, 'La imagen pesa demasiado (máximo 6 MB)');
                      return;
                    }
                    set(() => image = base64Encode(b));
                  }),
                ]),
                label('Disposición de la tarjeta'),
                SegTabs<String>(
                  dense: true,
                  items: const [('banner', 'Con portada', Ic.imagePlus), ('compact', 'Compacta', Ic.list)],
                  value: draft.layout,
                  onChanged: (l) => set(() => draft.layout = l),
                ),
                label('Horario de clases'),
                for (var i = 0; i < draft.slots.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(children: [
                      for (var d = 1; d <= 7; d++)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Chip2(_days[d - 1], on: draft.slots[i].day == d, color: kText, onTap: () => set(() => draft.slots[i].day = d)),
                        ),
                      const Spacer(),
                      for (final start in [true, false]) ...[
                        Btn(_hm(start ? draft.slots[i].start : draft.slots[i].end), dense: true, onTap: () async {
                          final m = start ? draft.slots[i].start : draft.slots[i].end;
                          final t = await showTimePicker(context: ctx, initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60));
                          if (t == null) return;
                          set(() {
                            final v = t.hour * 60 + t.minute;
                            if (start) {
                              final len = draft.slots[i].end - draft.slots[i].start;
                              draft.slots[i].start = v;
                              draft.slots[i].end = min(24 * 60 - 1, v + max(30, len));
                            } else {
                              draft.slots[i].end = max(v, draft.slots[i].start + 15);
                            }
                          });
                        }),
                        if (start) const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Text('–', style: TextStyle(color: kFaint))),
                      ],
                      IconBtn(Ic.x, size: 28, iconSize: 13, tip: 'Quitar', onTap: () => set(() => draft.slots.removeAt(i))),
                    ]),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Btn('Añadir clase', icon: Ic.plus, dense: true, ghost: true, onTap: () => set(() => draft.slots.add(StudySlot(draft.slots.isEmpty ? 1 : min(7, draft.slots.last.day + 1), 540, 600)))),
                ),
                label('Nota que quieres sacar'),
                Row(children: [
                  SizedBox(width: 160, child: Field(controller: goal, hint: 'Ej. 8,5', icon: Ic.target, mono: true)),
                  const SizedBox(width: 12),
                  const Expanded(child: Text('Con los pesos de los exámenes, Tiqo te dice qué nota te hace falta.', style: TextStyle(fontSize: Fs.xs, color: kFaint, height: 1.4))),
                ]),
                label('Descripción'),
                Field(controller: about, hint: 'Qué es, cómo se evalúa, enlaces del curso…', maxLines: 4),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 10, 22, 20),
            child: dialogActions(ctx, ok: s == null ? 'Crear asignatura' : 'Guardar', onOk: () => Navigator.pop(ctx, true), onCancel: () => Navigator.pop(ctx, false)),
          ),
        ]),
      );
    }),
  );
  if (ok != true || name.text.trim().isEmpty) return null;
  final target = s ?? v.newSubject(name.text.trim(), color: draft.color, icon: draft.icon);
  target
    ..name = name.text.trim()
    ..color = draft.color
    ..icon = draft.icon
    ..teacher = teacher.text.trim()
    ..room = room.text.trim()
    ..about = about.text.trim()
    ..goal = double.tryParse(goal.text.replaceAll(',', '.'))
    ..cover = draft.cover
    ..layout = draft.layout;
  target.slots
    ..clear()
    ..addAll(draft.slots);
  v.setBlob('subject:${target.id}', image);
  v.saveSubject(target);
  return target;
}
