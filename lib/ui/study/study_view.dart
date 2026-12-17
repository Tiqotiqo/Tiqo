import '../pickers.dart';
import '../../mobile/m_kit.dart' show M, MLabel, MLink, MPress, MRound;
import 'dart:convert';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:solar_icons/solar_icons.dart';
import 'package:provider/provider.dart';

import '../../app/back_layer.dart';
import '../../app/icons.dart';
import '../../app/nav.dart';
import '../../app/native/win_native.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../data/demo.dart' show seedDemoStudy;
import '../ai/ai_view.dart';
import '../masonry.dart';
import '../common.dart';
import '../files/files_view.dart' show openBytes, fileKind, fmtSize;
import '../focus/focus_view.dart' show FocusController;
import '../empty.dart';
import '../glyph.dart';
import '../kit.dart';
import 'week_schedule.dart';
import '../notes/notes_view.dart' show NoteNav;
import '../tasks/task_tile.dart';
import '../today/day_sentence.dart' show SentenceFact, SentenceText;
import '../../app/lang.dart';

final topicStates = [tr('Not seen', 'Sin ver'), tr('Seen', 'Visto'), tr('Reviewed', 'Repasado'), tr('Mastered', 'Dominado')];
/// Estados de un tema en escala de brillo (sin ver → dominado). Donde se conoce la asignatura, el dominado usa su
/// color (ver _TopicDot); aquí no hay semáforo de ámbar, azul y verde.
const topicColors = [C.dim, C.faint, C.muted, C.text];
const subjectColors = [0xFFFF5A4E, 0xFFFF9F0A, 0xFFFFCF33, 0xFFA3E635, 0xFF30D158, 0xFF2ED3C6, 0xFF38BDF8, 0xFF3D8BFF, 0xFFA48BFF, 0xFFFF5E8E, 0xFFF472D0, 0xFFC08552, 0xFFA3A3A3];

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

IconData subjectIcon(Subject s) => subjectIcons[s.icon] ?? glyphIcon(s.icon) ?? SolarIconsOutline.book;

String _slug(Subject s) => s.name.toLowerCase().trim().replaceAll(RegExp(r'\s+'), '-');
String _hm(int m) => '${m ~/ 60}:${(m % 60).toString().padLeft(2, '0')}';
final _days = [tr('Mon', 'Lun'), tr('Tue', 'Mar'), tr('Wed', 'Mié'), tr('Thu', 'Jue'), tr('Fri', 'Vie'), tr('Sat', 'Sáb'), tr('Sun', 'Dom')];
int _dayDiff(DateTime a, DateTime b) => DateTime.utc(a.year, a.month, a.day).difference(DateTime.utc(b.year, b.month, b.day)).inDays;
int _daysTo(DateTime d) => _dayDiff(d, DateTime.now());
String _inDays(int d) => d == 0 ? tr('today', 'hoy') : (d == 1 ? tr('tomorrow', 'mañana') : (d < 0 ? tr('${-d} d ago', 'hace ${-d} d') : tr('in $d days', 'en $d días')));
/// El examen cerca se marca con brillo (blanco), no con un color: el ámbar molestaba y competía con el de la asignatura.
const _warn = C.text;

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

/// Máscara del fundido de la portada: opaca arriba y luego una caída en curva S hasta transparente.
final LinearGradient _coverFade = () {
  const from = .30, steps = 12;
  final stops = <double>[0, from];
  final colors = <Color>[Colors.black, Colors.black];
  for (var i = 1; i <= steps; i++) {
    final t = i / steps;
    final e = t * t * t * (t * (t * 6 - 15) + 10);
    stops.add(from + (1 - from) * t);
    colors.add(Colors.black.withValues(alpha: 1 - e));
  }
  return LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors, stops: stops);
}();

class SubjectCover extends StatelessWidget {
  const SubjectCover({super.key, required this.s, this.height = 90, this.radius = 12, this.shade = false, this.squareBottom = false});
  final Subject s;
  final double height;
  final double radius;

  /// Sin curva abajo: para la portada que se funde con la página, donde una esquina redondeada
  /// asomaría a media transparencia.
  final bool squareBottom;

  final bool shade;

  @override
  Widget build(BuildContext context) {
    final img = _subjectImage(s);
    final c = Color(s.color);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: ClipRRect(
        borderRadius: squareBottom ? BorderRadius.vertical(top: Radius.circular(radius)) : BorderRadius.circular(radius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (img != null) Image(image: img, fit: BoxFit.cover, gaplessPlayback: true) else CustomPaint(painter: _CoverPainter(c, s.cover, s.id.hashCode)),
            if (shade)
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xCC161616)], stops: [.25, 1]),
                ),
              ),
          ],
        ),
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
    canvas.drawRect(rect, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(c, Colors.white, .08)!, dark]).createShader(rect));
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
        color: C.s6,
        borderRadius: BorderRadius.circular(size * .3),
        border: Border.all(color: C.line),
      ),
      child: Icon(subjectIcon(s), size: size * .5, color: c),
    );
  }
}

class _GlassPill extends StatelessWidget {
  const _GlassPill({required this.icon, this.label, required this.onTap});
  final IconData icon;
  final String? label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(999),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
      child: Hover(
        onTap: onTap,
        r: 999,
        color: const Color(0x52000000),
        hoverColor: const Color(0x1FFFFFFF),
        padding: EdgeInsets.fromLTRB(label == null ? 7 : 8, 5, label == null ? 7 : 12, 5),
        builder: (_) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: Colors.white),
            if (label != null) ...[
              const SizedBox(width: 4),
              Text(
                label!,
                style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: Colors.white),
              ),
            ],
          ],
        ),
      ),
    ),
  );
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
    if (sub != null) {
      return OpenZoom(
        key: ValueKey(sub.id),
        child: BackLayer(
          hideDock: false,
          onBack: () => setState(() => _open = null),
          child: _SubjectPage(s: sub, onBack: () => setState(() => _open = null)),
        ),
      );
    }
    final grid = st.setting('studyGrid', true);
    final phone = MediaQuery.sizeOf(context).width < 600;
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
        m += s.log[dayKey(addDays(DateTime.now(), -i))] ?? 0;
      }
      return a + m;
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FabClaim(onTap: () => editSubject(context, null)),
        PageHead(
          title: tr('Studies', 'Estudios'),
          sub: tr('${subs.length} ${subs.length == 1 ? 'subject' : 'subjects'} · ${exams.length} upcoming ${exams.length == 1 ? 'exam' : 'exams'}', '${subs.length} ${subs.length == 1 ? 'asignatura' : 'asignaturas'} · ${exams.length} ${exams.length == 1 ? 'examen' : 'exámenes'} por venir'),
          phoneSub: '${subs.length} ${subs.length == 1 ? tr('subject', 'asignatura') : tr('subjects', 'asignaturas')}',
          onMenu: widget.onMenu,
          actions: [
            if (!phone)
              SizedBox(
                width: 92,
                child: SegTabs<bool>(dense: true, items: const [(true, '', Ic.layoutGrid), (false, '', Ic.list)], value: grid, onChanged: (v) => st.setSetting('studyGrid', v)),
              ),
            if (subs.isNotEmpty && (!grid || subs.length >= 4)) ...[const SizedBox(width: Sp.sm), Btn(tr('New subject', 'Nueva asignatura'), icon: Ic.plus, onTap: () => editSubject(context, null))],
            const SizedBox(width: Sp.xs),
            Builder(
              builder: (b) {
                Future<void> more() async {
                  final box = b.findRenderObject() as RenderBox;
                  final demo = [for (final x in st.setting<List>('studyDemoIds', const [])) x as String].where(v.subjects.containsKey).toList();
                  final r = await menuAt<String>(b, box.localToGlobal(Offset(0, box.size.height + 4)), [
                    if (phone) ...[MenuOpt('grid', tr('View as cards', 'Ver en tarjetas'), icon: Ic.layoutGrid, selected: grid), MenuOpt('list', tr('View as list', 'Ver en lista'), icon: Ic.list, selected: !grid, divider: true)],
                    if (demo.isEmpty) MenuOpt('demo', tr('Add example subjects', 'Añadir asignaturas de ejemplo'), icon: Ic.sparkle) else MenuOpt('undemo', tr('Remove the example subjects', 'Quitar las asignaturas de ejemplo'), icon: Ic.x),
                  ]);
                  if (r == 'grid' || r == 'list') st.setSetting('studyGrid', r == 'grid');
                  if (r == 'demo') {
                    st.setSetting('studyDemoIds', seedDemoStudy(Vault.instance, force: true));
                    if (context.mounted) toast(context, tr('Added 4 example subjects', 'Añadidas 4 asignaturas de ejemplo'));
                  } else if (r == 'undemo') {
                    for (final id in demo) {
                      final x = v.subjects[id];
                      if (x != null) Vault.instance.deleteSubject(x);
                    }
                    st.setSetting('studyDemoIds', const <String>[]);
                  }
                }

                return phone ? MRound(Ic.ellipsis, tip: tr('More', 'Más'), onTap: more) : IconBtn(Ic.ellipsis, tip: tr('More', 'Más'), onTap: more);
              },
            ),
          ],
        ),
        Expanded(
          child: subs.isEmpty
              ? EmptyHero(
                  icon: Ic.student,
                  title: tr('Your course, in order', 'Tu curso, ordenado'),
                  body: tr('Topics, exams and reviews for each subject.', 'Temas, exámenes y repasos de cada asignatura.'),
                  action: tr('New subject', 'Nueva asignatura'),
                  onAction: () => editSubject(context, null),
                  examplesLabel: tr('Or start with one', 'O empieza con una'),
                  examples: [
                    for (final (n, i) in [(tr('Math', 'Matemáticas'), 'math'), (tr('Language', 'Lengua'), 'write'), (tr('English', 'Inglés'), 'lang'), (tr('History', 'Historia'), 'history'), (tr('Physics', 'Física'), 'physics'), (tr('Programming', 'Programación'), 'code')])
                      EmptyExample(n, () => editSubject(context, null, presetName: n, icon: i)),
                  ],
                )
              : EdgeFade(
                  bottom: 0,
                  child: ListView(
                    padding: MediaQuery.sizeOf(context).width < 600
                        ? EdgeInsets.fromLTRB(M.side, Sp.xs, M.side, MediaQuery.paddingOf(context).bottom + Sp.xl)
                        : const EdgeInsets.fromLTRB(Sp.xl + 2, Sp.xs, Sp.xl + 2, Sp.x3),
                    children: [
                      Builder(
                        builder: (context) {
                          final next = exams.isEmpty ? null : exams.first;
                          final days = next == null ? 0 : _daysTo(next.$2.date);
                          var order = 0;
                          InlineSpan fact(IconData icon, String text, {Color tint = C.text2}) =>
                              WidgetSpan(alignment: PlaceholderAlignment.middle, child: SentenceFact(icon: icon, text: text, tint: tint, order: order++));
                          TextSpan grey(String t) => TextSpan(text: t, style: SentenceText.grey);
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(0, Sp.sm, Sp.xs, Sp.xs),
                            child: SentenceText([
                              if (topics > 0) ...[
                                grey(tr("You've mastered ", 'Dominas ')),
                                fact(Ic.circleCheck, tr('$mastered of $topics topics', '$mastered de $topics temas')),
                                grey('. '),
                              ],
                              if (review.isNotEmpty) ...[
                                grey(tr('Today, ', 'Hoy toca repasar ')),
                                fact(Ic.rotateCcw, tr('${review.length} to review', '${review.length}')),
                                grey(tr('. ', '. ')),
                              ] else
                                grey(tr('Nothing to review today. ', 'Hoy no hay repasos. ')),
                              grey(tr('This week: ', 'Esta semana llevas ')),
                              fact(Ic.clock, studyTime(week)),
                              grey('.'),
                              if (next != null) ...[
                                grey(tr(' ${next.$1.name} exam ', ' El examen de ${next.$1.name} es ')),
                                fact(Ic.exam, _inDays(days), tint: days <= 7 ? C.text : C.text2),
                                grey('.'),
                              ],
                            ]),
                          );
                        },
                      ),
                      const SizedBox(height: 22),
                      if (grid)
                        LayoutBuilder(
                          builder: (context, c) {
                            final cols = max(1, (c.maxWidth / 280).floor());
                            final items = <Widget>[
                              for (var i = 0; i < subs.length; i++)
                                Entrance(delay: Duration(milliseconds: 80 + min(i, 8) * 50), offset: 18, child: _SubjectCard(s: subs[i], onTap: () => setState(() => _open = subs[i].id))),
                              if (subs.length < 4 && !touchUI(context))
                                NewTile(label: tr('New subject', 'Nueva asignatura'), sub: tr('Cover, schedule, topics and exams', 'Portada, horario, temas y exámenes'), row: cols == 1, onTap: () => editSubject(context, null)),
                            ];
                            final rows = <Widget>[];
                            for (var i = 0; i < items.length; i += cols) {
                              rows.add(
                                Padding(
                                  padding: EdgeInsets.only(top: i == 0 ? 0 : Sp.lg),
                                  child: IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        for (var j = 0; j < cols; j++) ...[if (j > 0) const SizedBox(width: Sp.lg), Expanded(child: i + j < items.length ? items[i + j] : const SizedBox())],
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }
                            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
                          },
                        )
                      else
                        _Box(
                          padding: EdgeInsets.zero,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(R.lg),
                            child: Column(
                              children: [
                                for (var i = 0; i < subs.length; i++) ...[
                                  if (i > 0) const Divider(height: 1, thickness: 1, color: C.lineSoft),
                                  _SubjectRow(s: subs[i], onTap: () => setState(() => _open = subs[i].id)),
                                ],
                              ],
                            ),
                          ),
                        ),
                      SizedBox(height: touchUI(context) ? 0 : 26),
                      _Label(tr('Weekly schedule', 'Horario de la semana')),
                      if (subs.any((x) => x.slots.isNotEmpty))
                        WeekSchedule(subjects: subs, onOpen: (x) => setState(() => _open = x.id))
                      else
                        _Box(
                          child: MediaQuery.sizeOf(context).width < 600
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(tr('Add the class times for each subject and you\'ll see your Monday to Friday schedule here.', 'Pon las horas de clase de cada asignatura y aquí verás tu horario de lunes a viernes.'), style: TextStyle(fontSize: Fs.md, color: C.muted, height: 1.4)),
                                    const SizedBox(height: Sp.md),
                                    MLink(tr('Add times', 'Poner horas'), onTap: () => editSubject(context, subs.first)),
                                  ],
                                )
                              : Row(
                                  children: [
                                    const Icon(Ic.calendar, size: 16, color: C.faint),
                                    const SizedBox(width: Sp.md),
                                    Expanded(
                                      child: Text(
                                        tr('Add the class times for each subject and you\'ll see your Monday to Friday schedule here.', 'Pon las horas de clase de cada asignatura y aquí verás tu horario de lunes a viernes.'),
                                        style: TextStyle(fontSize: Fs.sm, color: C.muted),
                                      ),
                                    ),
                                    Btn(tr('Add times', 'Poner horas'), dense: true, ghost: true, onTap: () => editSubject(context, subs.first)),
                                  ],
                                ),
                        ),
                      SizedBox(height: touchUI(context) ? 0 : 26),
                      LayoutBuilder(
                        builder: (context, c) {
                          final examsBox = Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _Label(tr('Upcoming exams', 'Próximos exámenes')),
                              // El gris del hover queda 6 px dentro de la caja y la fila recupera ese margen en su relleno:
                              // el texto sigue en su sitio y el gris no toca ni el borde ni las letras.
                              _Box(
                                padding: const EdgeInsets.all(6),
                                child: exams.isEmpty
                                    ? _Empty(tr('No exams in sight', 'Sin exámenes a la vista'))
                                    : Column(
                                        children: [for (final (s, e) in exams.take(8)) _ExamRow(s: s, e: e, onTap: () => setState(() => _open = s.id))],
                                      ),
                              ),
                            ],
                          );
                          final reviewBox = Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _Label(tr('To review today', 'Para repasar hoy')),
                              _Box(
                                padding: const EdgeInsets.symmetric(vertical: 6),
                                child: review.isEmpty
                                    ? _Empty(tr('Nothing to review today', 'Nada que repasar hoy'))
                                    : Column(
                                        children: [for (final (s, t) in review.take(10)) _ReviewRow(s: s, t: t)],
                                      ),
                              ),
                            ],
                          );
                          if (c.maxWidth < 760) {
                            return Column(
                              children: [
                                examsBox,
                                SizedBox(height: touchUI(context) ? 0 : 18),
                                reviewBox,
                              ],
                            );
                          }
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 3, child: examsBox),
                              const SizedBox(width: 16),
                              Expanded(flex: 2, child: reviewBox),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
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
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(color: C.s4, shape: BoxShape.circle),
                child: Icon(Ic.plus, size: 18, color: _h ? C.text : C.muted),
              ),
              const SizedBox(height: Sp.md),
              Text(
                tr('New subject', 'Nueva asignatura'),
                style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: _h ? C.text : C.muted),
              ),
            ],
          ),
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
  Widget build(BuildContext context) => touchUI(context)
      ? MLabel(t)
      : Padding(
          // Rótulo de grupo con la voz de las secciones del Resumen: título, no etiqueta gris.
          padding: const EdgeInsets.only(top: Sp.md, bottom: Sp.md),
          child: Text(
            t,
            style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.2),
          ),
        );
}

class _Empty extends StatelessWidget {
  const _Empty(this.t);
  final String t;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
    child: Center(
      child: Text(t, style: const TextStyle(color: kFaint, fontSize: Fs.sm)),
    ),
  );
}

class _Blank extends StatelessWidget {
  const _Blank({required this.icon, required this.title, required this.text, this.action, this.onAction});
  final IconData icon;
  final String title;
  final String text;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => _Box(
    padding: const EdgeInsets.fromLTRB(22, 28, 22, 24),
    child: Column(children: [
      Icon(icon, size: 30, color: kFaint),
      const SizedBox(height: 14),
      Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w700, color: kText)),
      const SizedBox(height: 6),
      Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: Fs.sm, color: kMuted, height: 1.4)),
      if (action != null) ...[
        const SizedBox(height: 18),
        Btn(action!, icon: Ic.plus, primary: true, onTap: onAction),
      ],
    ]),
  );
}

class _Box extends StatelessWidget {
  const _Box({required this.child, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final EdgeInsetsGeometry padding;
  @override
  // La misma superficie que las secciones del Resumen: así todas las pestañas hablan igual.
  Widget build(BuildContext context) => Panel(r: R.xl, color: C.s2, padding: padding, child: child);
}

class _Info extends StatelessWidget {
  const _Info(this.icon, this.text, {this.trailing});
  final IconData icon;
  final String text;
  final String? trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Sp.md),
    child: Row(
      children: [
        Icon(icon, size: 13, color: C.faint),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text2),
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: Sp.sm),
          Text(
            trailing!,
            style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.muted, fontFeatures: [FontFeature.tabularFigures()]),
          ),
        ],
      ],
    ),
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
    final head = Row(
      children: [
        if (!banner) ...[_IconBadge(s, size: 40), const SizedBox(width: 12)],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.2),
              ),
              const SizedBox(height: 2),
              Text(
                meta.isEmpty ? '${s.topics.length} ${s.topics.length == 1 ? tr('topic', 'tema') : tr('topics', 'temas')} · ${s.items.length} ${s.items.length == 1 ? 'material' : tr('materials', 'materiales')}' : meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: Fs.sm, color: kMuted),
              ),
            ],
          ),
        ),
      ],
    );
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        onTap: widget.onTap,
        onSecondaryTapUp: (d) => _subjectMenu(context, s, d.globalPosition),
        child: _CardShell(
          hover: _h,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (banner)
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    SubjectCover(s: s, height: MediaQuery.sizeOf(context).width < 600 ? 68 : 96, radius: 0),
                    Positioned(
                      left: Sp.lg - 3,
                      bottom: -21,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(color: _h ? C.s4 : C.s3, borderRadius: BorderRadius.circular(16)),
                        child: _IconBadge(s, size: 38),
                      ),
                    ),
                  ],
                ),
              // El cuerpo: el nombre, y como protagonista la cuenta atrás del próximo examen; debajo el temario
              // en puntos (el mismo idioma que dentro) y una línea con la próxima clase o los repasos.
              Expanded(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(Sp.lg, banner ? Sp.xl + 4 : Sp.lg, Sp.lg, Sp.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      head,
                      const SizedBox(height: Sp.lg),
                      const Spacer(),
                      if (ex == null)
                        Text(tr('No exams in sight', 'Sin exámenes a la vista'), style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.faint))
                      else
                        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                          Text(days! <= 0 ? tr('Today', 'Hoy') : '$days', style: const TextStyle(fontSize: Fs.x3, height: 1, fontWeight: FontWeight.w700, letterSpacing: -1.2, color: C.text, fontFeatures: [FontFeature.tabularFigures()])),
                          const SizedBox(width: Sp.sm),
                          Expanded(
                            child: Text(
                              '${days <= 0 ? '' : (days == 1 ? tr('day · ', 'día · ') : tr('days · ', 'días · '))}${ex.title.toLowerCase().contains(ex.kind.toLowerCase()) ? ex.title : '${Exam.label(ex.kind)} · ${ex.title}'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted),
                            ),
                          ),
                        ]),
                      const SizedBox(height: Sp.md),
                      Row(children: [
                        Expanded(
                          child: s.topics.isEmpty
                              ? Text(tr('No topics yet', 'Sin temas todavía'), style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.dim))
                              : ClipRect(
                                  child: SizedBox(
                                    height: 10,
                                    child: Row(children: [
                                      for (final t in s.topics.take(24)) ...[_TopicDot(status: t.status.clamp(0, 3), color: Color(s.color), size: 10), const SizedBox(width: 4)],
                                    ]),
                                  ),
                                ),
                        ),
                        const SizedBox(width: Sp.sm),
                        Text('${(s.progress * 100).round()} %', style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.muted, fontFeatures: [FontFeature.tabularFigures()])),
                      ]),
                      const SizedBox(height: Sp.md),
                      const Divider(height: 1, color: C.lineSoft),
                      if (cls != null)
                        _Info(Ic.clock, tr('Class on ${_days[cls.$2.day - 1]} at ${_hm(cls.$2.start)}', 'Clase el ${_days[cls.$2.day - 1].toLowerCase()} a las ${_hm(cls.$2.start)}'), trailing: '${_hm(cls.$2.end - cls.$2.start)} h')
                      else
                        _Info(
                          Ic.rotateCcw,
                          review == 0 ? tr('Nothing to review today', 'Nada que repasar hoy') : tr('$review ${review == 1 ? 'topic' : 'topics'} to review', '$review ${review == 1 ? 'tema' : 'temas'} para repasar'),
                          trailing: avg == null ? studyTime(s.minutes) : 'media ${avg.toStringAsFixed(1)}',
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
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
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: SizedBox(
          height: 6,
          child: s.topics.isEmpty
              ? Container(
                  decoration: BoxDecoration(color: C.s7, borderRadius: BorderRadius.circular(3)),
                )
              : ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 3; i >= 0; i--)
                        if (s.topics.any((t) => t.status == i))
                          Expanded(
                            flex: s.topics.where((t) => t.status == i).length,
                            child: ColoredBox(color: const [C.active, C.ghost, C.muted, C.text][i]),
                          ),
                    ],
                  ),
                ),
        ),
      ),
      const SizedBox(width: 10),
      Text(
        '${(s.progress * 100).round()} %',
        style: const TextStyle(fontSize: Fs.xs, color: kMuted, fontFeatures: [FontFeature.tabularFigures()]),
      ),
    ],
  );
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
        r: 0,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        builder: (h) => Row(
          children: [
            _IconBadge(s, size: 32),
            const SizedBox(width: 12),
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600, color: kText, fontSize: Fs.md),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    [if (s.teacher.isNotEmpty) s.teacher, '${s.topics.length} ${s.topics.length == 1 ? tr('topic', 'tema') : tr('topics', 'temas')}'].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: kMuted, fontSize: Fs.xs),
                  ),
                ],
              ),
            ),
            Expanded(flex: 2, child: _TopicBar(s)),
            const SizedBox(width: 20),
            SizedBox(
              width: 170,
              child: Text(
                ex == null ? tr('No exams', 'Sin exámenes') : '${ex.title} · ${_inDays(days!)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: TextStyle(fontSize: Fs.sm, color: days != null && days <= 7 ? _warn : kMuted),
              ),
            ),
            const SizedBox(width: 8),
            Icon(Ic.chevronRight, size: 14, color: h ? kText : kFaint),
          ],
        ),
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
      r: R.md,
      padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: 8),
      builder: (h) => Row(
        children: [
          SizedBox(
            width: 40,
            child: Column(
              children: [
                Text(
                  DateFormat('d', Lang.code).format(e.date),
                  style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: kText, height: 1.1, fontFeatures: [FontFeature.tabularFigures()]),
                ),
                Text(
                  DateFormat('MMM', Lang.code).format(e.date),
                  style: const TextStyle(fontWeight: FontWeight.w500, fontSize: Fs.xs, color: kFaint),
                ),
              ],
            ),
          ),
          Container(
            width: 7,
            height: 7,
            margin: const EdgeInsets.symmetric(horizontal: Sp.md),
            decoration: BoxDecoration(color: Color(s.color), shape: BoxShape.circle),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w500, color: kText, fontSize: Fs.md),
                ),
                Text(
                  '${s.name} · ${Exam.label(e.kind)}${e.weight == null ? '' : ' · ${e.weight!.round()} %'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: kMuted, fontSize: Fs.xs),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 90,
            child: Ticks(value: ready, n: 10, height: 8, color: Color(s.color)),
          ),
          SizedBox(
            width: 84,
            child: Text(
              _inDays(days),
              maxLines: 1,
              softWrap: false,
              textAlign: TextAlign.end,
              style: TextStyle(fontSize: Fs.xs, color: days <= 7 ? _warn : kMuted, fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ),
        ],
      ),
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
    child: Row(
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: Color(s.color), shape: BoxShape.circle),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: kText, fontWeight: FontWeight.w500, fontSize: Fs.sm),
              ),
              Text(tr('${s.name} · ${topicStates[t.status].toLowerCase()} on ${DateFormat('MMM d', 'en').format(t.last!)}', '${s.name} · ${topicStates[t.status].toLowerCase()} el ${DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(t.last!)}'), style: const TextStyle(color: kMuted, fontSize: Fs.xs)),
            ],
          ),
        ),
        Btn(
          tr('Reviewed', 'Repasado'),
          dense: true,
          onTap: () {
            t.last = DateTime.now();
            Vault.instance.saveSubject(s);
          },
        ),
      ],
    ),
  );
}

Future<void> _subjectMenu(BuildContext context, Subject s, Offset at) async {
  final r = await menuAt(context, at, [MenuOpt('edit', tr('Edit subject', 'Editar asignatura'), icon: Ic.pencil), MenuOpt('delete', tr('Delete subject', 'Borrar asignatura'), icon: Ic.trash2, danger: true, divider: true)]);
  if (!context.mounted || r == null) return;
  if (r == 'edit') {
    await editSubject(context, s);
  } else if (await confirmSq(context, tr('Delete ${s.name}?', '¿Borrar ${s.name}?'), tr('Its topics, exams, materials and time log will be deleted.', 'Se borran sus temas, exámenes, materiales y registro de tiempo.'))) {
    if (context.mounted) _deleteSubject(context, s);
  }
}

void _deleteSubject(BuildContext context, Subject s) {
  final v = Vault.instance;
  if (!v.subjects.containsKey(s.id)) return;
  for (final i in s.items.where((i) => i.kind == 'file')) {
    v.setBlob(i.ref, null);
  }
  v.setBlob('subject:${s.id}', null);
  v.deleteSubject(s);
  toast(context, tr('${s.name} deleted', '${s.name} borrada'));
}

Future<Subject?> editSubject(BuildContext context, Subject? s, {String? presetName, String? icon}) async {
  final v = Vault.instance;
  final draft = Subject(
    id: s?.id ?? v.newId(),
    name: s?.name ?? presetName ?? '',
    color: s?.color ?? subjectColors[v.subjects.length % subjectColors.length],
    icon: s?.icon ?? icon ?? 'book',
    teacher: s?.teacher ?? '',
    room: s?.room ?? '',
    about: s?.about ?? '',
    goal: s?.goal,
    cover: s?.cover ?? 2,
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
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        Widget label(String t) => Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 8),
          child: Text(
            t,
            style: const TextStyle(fontSize: Fs.sm, color: kMuted, fontWeight: FontWeight.w500),
          ),
        );
        final preview = Subject(id: draft.id, name: name.text.isEmpty ? tr('Subject', 'Asignatura') : name.text, color: draft.color, icon: draft.icon, cover: draft.cover, layout: draft.layout);
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .88),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 0),
                child: Text(
                  s == null ? tr('New subject', 'Nueva asignatura') : tr('Edit subject', 'Editar asignatura'),
                  style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: kText),
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(22, 14, 22, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: SizedBox(
                          width: 300,
                          // El cambio entre «Con portada» y «Compacta» se ve ocurrir: la portada se despliega
                          // o se recoge y el icono viaja de la portada a la fila (antes saltaba de golpe).
                          child: _CardShell(
                            child: TweenAnimationBuilder<double>(
                              tween: Tween(end: draft.layout != 'compact' ? 1 : 0),
                              duration: const Duration(milliseconds: 420),
                              curve: Mo.settle,
                              builder: (context, v, _) => Stack(clipBehavior: Clip.none, children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    ClipRect(
                                      child: Align(
                                        alignment: Alignment.topCenter,
                                        heightFactor: v,
                                        child: Opacity(
                                          opacity: v.clamp(0, 1),
                                          child: SizedBox(
                                            height: 96,
                                            child:
                                                AnimatedSwitcher(
                                                  duration: const Duration(milliseconds: 320),
                                                  switchInCurve: Mo.settle,
                                                  transitionBuilder: (c, a) => FadeTransition(
                                                    opacity: a,
                                                    child: ScaleTransition(scale: Tween(begin: 1.04, end: 1.0).animate(a), child: c),
                                                  ),
                                                  layoutBuilder: (cur, prev) => Stack(children: [...prev, ?cur]),
                                                  child: KeyedSubtree(
                                                    key: ValueKey('${draft.cover}-${draft.color}-${image?.length}'),
                                                    child: image != null
                                                        ? SizedBox(
                                                            height: 96,
                                                            child: Image.memory(b64Bytes(image!), fit: BoxFit.cover, width: double.infinity, gaplessPlayback: true),
                                                          )
                                                        : SubjectCover(s: preview, height: 96, radius: 0),
                                                  ),
                                                ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: EdgeInsets.fromLTRB(Sp.lg + (1 - v) * (38 + Sp.md), Sp.lg + v * (Sp.xl + 4 - Sp.lg), Sp.lg, Sp.lg),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            preview.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            [
                                              if (teacher.text.trim().isNotEmpty) teacher.text.trim(),
                                              if (room.text.trim().isNotEmpty) room.text.trim(),
                                            ].join(' · ').ifEmpty(tr('This is how it\'ll look in Studies', 'Así se verá en Estudios')),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.muted),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                // El icono: sobre el borde de la portada (v = 1) o en la fila, centrado con el texto (v = 0).
                                Positioned(left: Sp.lg, top: 96 * v - 18 * v + (1 - v) * (Sp.lg + 2), child: _IconBadge(preview, size: 38)),
                              ]),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: Sp.xl),
                      Field(controller: name, hint: tr('Name: Math, History…', 'Nombre: Matemáticas, Historia…'), autofocus: s == null, onChanged: (_) => set(() {})),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Field(controller: teacher, hint: tr('Teacher', 'Profesor'), icon: Ic.student, onChanged: (_) => set(() {})),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Field(controller: room, hint: tr('Room or link', 'Aula o enlace'), icon: Ic.house, onChanged: (_) => set(() {})),
                          ),
                        ],
                      ),
                      label(tr('Icon', 'Icono')),
                      IconGrid(
                        value: draft.icon,
                        items: [for (final e in subjectIcons.entries) (e.key, e.value)],
                        color: kText,
                        resolve: (k) => subjectIcons[k] ?? glyphIcon(k),
                        onChanged: (k) => set(() => draft.icon = k),
                      ),
                      label('Color'),
                      ColorDots(value: draft.color, colors: subjectColors, onChanged: (c) => set(() => draft.color = c)),
                      label(tr('Cover', 'Portada')),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final (i, n) in [(0, tr('Gradient', 'Degradado')), (1, tr('Pattern', 'Trama')), (2, tr('Stripes', 'Rayas')), (-1, tr('Plain', 'Liso'))])
                            Chip2(
                              n,
                              on: image == null && draft.cover == i,
                              color: kText,
                              onTap: () => set(() {
                                draft.cover = i;
                                image = null;
                              }),
                            ),
                          Chip2(
                            tr('Upload image', 'Subir imagen'),
                            icon: Ic.imagePlus,
                            on: image != null,
                            color: kText,
                            onTap: () async {
                              final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
                              final b = r?.files.single.bytes;
                              if (b == null) return;
                              if (b.length > 6 * 1024 * 1024) {
                                if (ctx.mounted) toast(ctx, tr('The image is too large (6 MB max)', 'La imagen pesa demasiado (máximo 6 MB)'));
                                return;
                              }
                              set(() => image = base64Encode(b));
                            },
                          ),
                        ],
                      ),
                      label(tr('Card layout', 'Disposición de la tarjeta')),
                      SegTabs<String>(
                        dense: true,
                        items: [('banner', tr('With cover', 'Con portada'), Ic.imagePlus), ('compact', tr('Compact', 'Compacta'), Ic.list)],
                        value: draft.layout,
                        onChanged: (l) => set(() => draft.layout = l),
                      ),
                      label(tr('Class schedule', 'Horario de clases')),
                      for (var i = 0; i < draft.slots.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              for (var d = 1; d <= 7; d++)
                                Padding(
                                  padding: const EdgeInsets.only(right: 4),
                                  child: Chip2(_days[d - 1], on: draft.slots[i].day == d, color: kText, onTap: () => set(() => draft.slots[i].day = d)),
                                ),
                              const Spacer(),
                              for (final start in [true, false]) ...[
                                Btn(
                                  _hm(start ? draft.slots[i].start : draft.slots[i].end),
                                  dense: true,
                                  onTap: () async {
                                    final m = start ? draft.slots[i].start : draft.slots[i].end;
                                    final t = await pickTimeSq(
                                      context: ctx,
                                      initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
                                    );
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
                                  },
                                ),
                                if (start)
                                  const Padding(
                                    padding: EdgeInsets.symmetric(horizontal: 4),
                                    child: Text('–', style: TextStyle(color: kFaint)),
                                  ),
                              ],
                              IconBtn(Ic.x, size: 28, iconSize: 13, tip: tr('Remove', 'Quitar'), onTap: () => set(() => draft.slots.removeAt(i))),
                            ],
                          ),
                        ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Btn(
                          tr('Add class', 'Añadir clase'),
                          icon: Ic.plus,
                          dense: true,
                          ghost: true,
                          onTap: () => set(() => draft.slots.add(StudySlot(draft.slots.isEmpty ? 1 : min(7, draft.slots.last.day + 1), 540, 600))),
                        ),
                      ),
                      label(tr('Grade you want to get', 'Nota que quieres sacar')),
                      Row(
                        children: [
                          SizedBox(
                            width: 160,
                            child: Field(controller: goal, hint: 'Ej. 8,5', icon: Ic.target, mono: true),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              tr('With the exam weights, Tiqotiqo tells you what grade you need.', 'Con los pesos de los exámenes, Tiqotiqo te dice qué nota te hace falta.'),
                              style: TextStyle(fontSize: Fs.xs, color: kFaint, height: 1.4),
                            ),
                          ),
                        ],
                      ),
                      label(tr('Description', 'Descripción')),
                      Field(controller: about, hint: tr('What it is, how it\'s graded, course links…', 'Qué es, cómo se evalúa, enlaces del curso…'), maxLines: 4),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 10, 22, 20),
                child: dialogActions(ctx, ok: s == null ? tr('Create subject', 'Crear asignatura') : tr('Save', 'Guardar'), onOk: () => Navigator.pop(ctx, true), onCancel: () => Navigator.pop(ctx, false)),
              ),
            ],
          ),
        );
      },
    ),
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

class _SubjectPage extends StatefulWidget {
  const _SubjectPage({required this.s, required this.onBack});
  final Subject s;
  final VoidCallback onBack;

  @override
  State<_SubjectPage> createState() => _SubjectPageState();
}

class _SubjectPageState extends State<_SubjectPage> {
  // Mismo borde que la portada de la asignatura (16), para que portada, pestañas y tarjetas caigan en una línea.
  double get _px => 16;
  double get _pb => touchUI(context) ? 120 : 40;
  final _topicFocus = FocusNode();

  void _fab() {
    setState(() => _tab = 'topics');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _topicFocus.requestFocus();
    });
  }

  double? _dragH;
  bool _gripHover = false;

  double _coverH(Subject s) {
    if (_dragH != null) return _dragH!;
    final st = AppState.instance;
    final own = st.setting<double>('studyBannerH:${s.id}', -1);
    if (own > 0) return own;
    return const {'s': 84.0, 'm': 112.0, 'l': 150.0}[st.setting<String>('studyBanner', 'm')] ?? 112.0;
  }

  final _topic = TextEditingController();
  final _task = TextEditingController();
  final _ask = TextEditingController();
  String _tab = StudyNav.tab ?? 'home';
  String _itemFilter = 'all';
  final _openTopics = <String>{};

  Subject get s => widget.s;
  void _save() => Vault.instance.saveSubject(s);

  @override
  void dispose() {
    _topic.dispose();
    _topicFocus.dispose();
    _task.dispose();
    _ask.dispose();
    super.dispose();
  }

  void _addTopic(String t) {
    for (final line in t.split('\n')) {
      final n = line.trim();
      if (n.isNotEmpty) s.topics.add(Topic(id: Vault.instance.newId(), name: n));
    }
    _topic.clear();
    _save();
    _topicFocus.requestFocus();
  }

  void _log(int min) {
    final k = dayKey(DateTime.now());
    s.log[k] = (s.log[k] ?? 0) + min;
    _save();
    toast(context, tr('+$min min of ${s.name}', '+$min min de ${s.name}'));
  }

  void _focus() {
    final f = FocusController.instance;
    f.subjectId = s.id;
    f.setTask(null);
    Nav.instance.go(Dest.focus);
    f.start();
  }

  Future<void> _addFile({String? topicId}) async {
    final r = await FilePicker.platform.pickFiles(withData: true, allowMultiple: true);
    if (r == null) return;
    var n = 0;
    for (final f in r.files) {
      final b = f.bytes;
      if (b == null) continue;
      if (b.length > 25 * 1024 * 1024) {
        if (mounted) toast(context, tr('${f.name} is larger than 25 MB', '${f.name} pesa más de 25 MB'));
        continue;
      }
      final id = Vault.instance.newId();
      Vault.instance.setBlob('item:$id', base64Encode(b));
      s.items.add(StudyItem(id: id, kind: 'file', title: f.name, ref: 'item:$id', topicId: topicId, size: b.length));
      n++;
    }
    _save();
    if (mounted && n > 0) toast(context, '$n ${n == 1 ? tr('file added', 'archivo añadido') : tr('files added', 'archivos añadidos')}');
  }

  Future<void> _addLink({String? topicId}) async {
    final url = await askText(context, tr('Add link', 'Añadir enlace'), hint: 'https://…', ok: tr('Add', 'Añadir'));
    if (url == null) return;
    final u = url.contains('://') ? url : 'https://$url';
    final host = Uri.tryParse(u)?.host ?? u;
    s.items.add(StudyItem(id: Vault.instance.newId(), kind: 'link', title: host.replaceFirst('www.', ''), ref: u, topicId: topicId));
    _save();
  }

  void _newNote({String? topicId}) {
    final t = topicId == null ? null : s.topics.where((x) => x.id == topicId).firstOrNull;
    final n = Vault.instance.newNote(title: t == null ? tr('${s.name} notes', 'Apuntes de ${s.name}') : t.name, folder: 'Estudios/${s.name}', body: '#${_slug(s)}\n\n');
    s.items.add(StudyItem(id: Vault.instance.newId(), kind: 'note', title: n.title, ref: n.id, topicId: topicId));
    _save();
    _openItem(s.items.last);
  }

  Future<void> _linkNote({String? topicId}) async {
    final v = Vault.instance;
    var q = '';
    final picked = await showSqDialog<Note>(
      context,
      width: 440,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final list = v.notes.values.where((n) => n.title.toLowerCase().contains(q.toLowerCase())).toList()..sort((a, b) => b.updated.compareTo(a.updated));
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  tr('Link a note', 'Enlazar una nota'),
                  style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: kText),
                ),
                const SizedBox(height: 12),
                Field(hint: tr('Search notes', 'Buscar nota'), icon: Ic.search, autofocus: true, onChanged: (t) => set(() => q = t)),
                const SizedBox(height: 8),
                SizedBox(
                  height: 300,
                  child: list.isEmpty
                      ? _Empty(tr('No notes', 'Ninguna nota'))
                      : ListView(
                          children: [
                            for (final n in list.take(60))
                              Hover(
                                onTap: () => Navigator.pop(ctx, n),
                                r: 8,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                builder: (h) => Row(
                                  children: [
                                    const Icon(Ic.notebook, size: 14, color: kMuted),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        n.title.isEmpty ? tr('Untitled', 'Sin título') : n.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(color: kText, fontSize: Fs.md),
                                      ),
                                    ),
                                    Text(n.folder, style: const TextStyle(color: kFaint, fontSize: Fs.xs)),
                                  ],
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (picked == null) return;
    s.items.add(StudyItem(id: v.newId(), kind: 'note', title: picked.title, ref: picked.id, topicId: topicId));
    _save();
  }

  Future<void> _addMenu(Offset at, {String? topicId}) async {
    final r = await menuAt(context, at, [
      MenuOpt('file', tr('Upload files', 'Subir archivos'), icon: Ic.upload),
      MenuOpt('link', tr('Link', 'Enlace'), icon: Ic.link),
      MenuOpt('newnote', tr('New class note', 'Nueva nota de apuntes'), icon: Ic.squarePen),
      MenuOpt('note', tr('Link a vault note', 'Enlazar nota de la bóveda'), icon: Ic.notebook),
    ]);
    switch (r) {
      case 'file':
        await _addFile(topicId: topicId);
      case 'link':
        await _addLink(topicId: topicId);
      case 'newnote':
        _newNote(topicId: topicId);
      case 'note':
        await _linkNote(topicId: topicId);
    }
  }

  Future<void> _openItem(StudyItem i) async {
    switch (i.kind) {
      case 'file':
        final b = Vault.instance.blob(i.ref);
        if (b == null) {
          toast(context, tr('The file is no longer saved', 'El archivo ya no está guardado'));
          return;
        }
        openBytes(context, i.title, base64Decode(b));
      case 'link':
        if (!await openExternal(i.ref) && mounted) toast(context, tr('Couldn\'t open the link', 'No se pudo abrir el enlace'));
      case 'note':
        if (!Vault.instance.notes.containsKey(i.ref)) {
          toast(context, tr('The note no longer exists', 'La nota ya no existe'));
          return;
        }
        Nav.instance.go(Dest.notes);
        NoteNav.instance.openNote(i.ref);
    }
  }

  Future<void> _itemMenu(StudyItem i, Offset at) async {
    final r = await menuAt(context, at, [
      MenuOpt('open', tr('Open', 'Abrir'), icon: Ic.maximize2),
      MenuOpt('rename', tr('Rename', 'Renombrar'), icon: Ic.pencil),
      MenuOpt('move', tr('Move to a topic…', 'Mover a un tema…'), icon: Ic.folderInput),
      if (i.kind == 'file') MenuOpt('save', tr('Save a copy…', 'Guardar una copia…'), icon: Ic.download),
      MenuOpt('delete', tr('Remove', 'Quitar'), icon: Ic.trash2, danger: true, divider: true),
    ]);
    if (!mounted || r == null) return;
    switch (r) {
      case 'open':
        await _openItem(i);
      case 'rename':
        final t = await askText(context, tr('Rename', 'Renombrar'), initial: i.title);
        if (t != null) {
          i.title = t;
          _save();
        }
      case 'move':
        final t = await menuAt(context, at, [MenuOpt('', tr('General (no topic)', 'General (sin tema)'), icon: Ic.layers), for (final t in s.topics) MenuOpt(t.id, t.name, icon: Ic.listChecks)]);
        if (t == null) return;
        i.topicId = t.isEmpty ? null : t;
        _save();
      case 'save':
        final b = Vault.instance.blob(i.ref);
        if (b != null) await FilePicker.platform.saveFile(fileName: i.title, bytes: base64Decode(b));
      case 'delete':
        if (!await confirmSq(context, tr('Remove "${i.title}"', 'Quitar «${i.title}»'), i.kind == 'file' ? tr('The file is deleted from Tiqotiqo.', 'El archivo se borra de Tiqotiqo.') : tr('It\'s removed from the subject (the note or link isn\'t deleted).', 'Se quita de la asignatura (la nota o el enlace no se borran).'), ok: tr('Remove', 'Quitar'))) {
          return;
        }
        if (i.kind == 'file') Vault.instance.setBlob(i.ref, null);
        s.items.remove(i);
        _save();
    }
  }

  String _context() {
    final ex = s.nextExam;
    final b = StringBuffer(tr('Subject: ${s.name}.', 'Asignatura: ${s.name}.'));
    if (s.teacher.isNotEmpty) b.write(tr(' Teacher: ${s.teacher}.', ' Profesor: ${s.teacher}.'));
    if (s.about.isNotEmpty) b.write(tr(' Description: ${s.about}.', ' Descripción: ${s.about}.'));
    if (s.topics.isNotEmpty) b.write(tr(' Topics (status): ${s.topics.map((t) => '${t.name} (${topicStates[t.status].toLowerCase()})').join('; ')}.', ' Temas (estado): ${s.topics.map((t) => '${t.name} (${topicStates[t.status].toLowerCase()})').join('; ')}.'));
    if (ex != null) b.write(tr(' Next exam: ${ex.title} (${Exam.label(ex.kind)}) on ${DateFormat('MMM d, y', 'en').format(ex.date)}.', ' Próximo examen: ${ex.title} (${Exam.label(ex.kind)}) el ${DateFormat(Lang.es ? 'd MMM y' : 'MMM d, y', Lang.code).format(ex.date)}.'));
    if (s.goal != null) b.write(tr(' I want to get a ${s.goal}.', ' Quiero sacar un ${s.goal}.'));
    return b.toString();
  }

  String _notesText({int limit = 6000}) {
    final v = Vault.instance;
    final ids = {
      for (final i in s.items)
        if (i.kind == 'note') i.ref,
    };
    final notes = [...v.notes.values.where((n) => ids.contains(n.id) || n.folder == 'Estudios/${s.name}')];
    final b = StringBuffer();
    for (final n in notes) {
      b.write('\n\n## ${n.title}\n${n.body}');
      if (b.length > limit) break;
    }
    final t = b.toString();
    return t.length > limit ? t.substring(0, limit) : t;
  }

  Future<Topic?> _pickTopic(Offset at, {bool pendingFirst = true}) async {
    if (s.topics.isEmpty) {
      toast(context, tr('Add a topic first', 'Añade primero algún tema'));
      return null;
    }
    final list = [...s.topics]..sort((a, b) => pendingFirst ? a.status.compareTo(b.status) : 0);
    final id = await menuAt(context, at, [for (final t in list.take(14)) MenuOpt(t.id, t.name, icon: Ic.listChecks)]);
    return id == null ? null : s.topics.firstWhere((t) => t.id == id);
  }

  void _ai(String prompt) {
    AiView.ask('${_context()}\n\n$prompt');
    toast(context, tr('Sent to Tiqo in the right panel', 'Enviado a Tiqo, en el panel derecho'));
  }

  @override
  Widget build(BuildContext context) {
    context.watch<Vault>();
    context.watch<AppState>();
    final c = Color(s.color);
    final cls = s.nextClass(DateTime.now());
    final meta = [if (s.teacher.isNotEmpty) s.teacher, if (s.room.isNotEmpty) s.room, if (cls != null) tr('next class ${_days[cls.$2.day - 1]} ${_hm(cls.$2.start)}', 'próxima clase ${_days[cls.$2.day - 1].toLowerCase()} ${_hm(cls.$2.start)}')].join(' · ');
    final tabs = [('home', tr('Overview', 'Resumen')), ('topics', tr('Topics', 'Temas')), ('items', tr('Materials', 'Materiales')), ('exams', tr('Grades', 'Evaluación')), ('tasks', tr('Tasks', 'Tareas')), ('ai', tr('Study with AI', 'Estudiar con IA')), ('time', tr('Time', 'Tiempo'))];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FabClaim(onTap: _fab),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Stack(
            children: [
              // La portada se funde hacia abajo con la página y el nombre se apoya en esa transición, en
              // grande, como el título de cualquier otra pantalla; antes era una tira con el nombre dentro.
              // El fundido sigue una curva suave (smootherstep) en vez de una recta: así no se ve dónde
              // empieza ni dónde acaba, y la parte de abajo no tiene esquinas que asomen.
              ShaderMask(
                shaderCallback: (r) => _coverFade.createShader(r),
                blendMode: BlendMode.dstIn,
                child: SubjectCover(s: s, height: _coverH(s) + 64, radius: R.xl, squareBottom: true),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 64,
                height: 18,
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeUpDown,
                  onEnter: (_) => setState(() => _gripHover = true),
                  onExit: (_) => setState(() => _gripHover = false),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onVerticalDragStart: (_) => setState(() => _dragH = _coverH(s)),
                    onVerticalDragUpdate: (d) => setState(() => _dragH = (_dragH! + d.delta.dy).clamp(64.0, 360.0)),
                    onVerticalDragEnd: (_) {
                      AppState.instance.setSetting('studyBannerH:${s.id}', _dragH!.roundToDouble());
                      setState(() => _dragH = null);
                    },
                    onDoubleTap: () => AppState.instance.setSetting('studyBannerH:${s.id}', 112.0),
                    child: Center(
                      child: AnimatedOpacity(
                        duration: Mo.fast,
                        opacity: _gripHover || _dragH != null ? 1 : 0,
                        child: Container(
                          width: 44,
                          height: 5,
                          decoration: BoxDecoration(color: Colors.white.withValues(alpha: .75), borderRadius: BorderRadius.circular(3)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 10,
                top: 10,
                child: _GlassPill(icon: Ic.chevronLeft, label: tr('Studies', 'Estudios'), onTap: widget.onBack),
              ),
              Positioned(
                right: 8,
                top: 8,
                child: Builder(
                  builder: (bctx) => _GlassPill(
                    icon: Ic.ellipsis,
                    onTap: () async {
                      final b = bctx.findRenderObject() as RenderBox;
                      final r = await menuAt(bctx, b.localToGlobal(Offset(0, b.size.height + 4)), [
                        MenuOpt('focus', tr('Study now (Focus)', 'Estudiar ahora (Focus)'), icon: Ic.timer),
                        MenuOpt(15, tr('Log 15 min', 'Registrar 15 min'), icon: Ic.clock),
                        MenuOpt(25, tr('Log 25 min', 'Registrar 25 min'), icon: Ic.clock),
                        MenuOpt(50, tr('Log 50 min', 'Registrar 50 min'), icon: Ic.clock),
                        MenuOpt(90, tr('Log 1 h 30 min', 'Registrar 1 h 30 min'), icon: Ic.clock),
                        MenuOpt('edit', tr('Edit subject', 'Editar asignatura'), icon: Ic.pencil),
                        MenuOpt('delete', tr('Delete subject', 'Borrar asignatura'), icon: Ic.trash2, danger: true, divider: true),
                      ]);
                      if (!mounted || r == null) return;
                      if (r is int) _log(r);
                      if (r == 'focus') _focus();
                      if (r == 'edit') editSubject(this.context, s);
                      if (r == 'delete' && await confirmSq(this.context, tr('Delete ${s.name}?', '¿Borrar ${s.name}?'), tr('Its topics, exams, materials and time log will be deleted.', 'Se borran sus temas, exámenes, materiales y registro de tiempo.'))) {
                        if (!mounted) return;
                        widget.onBack();
                        _deleteSubject(this.context, s);
                      }
                    },
                  ),
                ),
              ),
              Positioned(
                left: Sp.xl,
                right: Sp.xl,
                bottom: 0,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _IconBadge(s, size: 52),
                    const SizedBox(width: Sp.lg),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            s.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -1, height: 1.15),
                          ),
                          if (meta.isNotEmpty)
                            Text(
                              meta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (touchUI(context))
          SizedBox(
            height: 52,
            child: EdgeFade(
              horizontal: true,
              top: 32,
              bottom: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                children: [for (final (k, l) in tabs) _PillTab(k == 'ai' ? 'IA' : l, on: _tab == k, onTap: () => setState(() => _tab = k))],
              ),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Wrap(
              runSpacing: 6,
              children: [for (final (k, l) in tabs) _PillTab(l, on: _tab == k, onTap: () => setState(() => _tab = k))],
            ),
          ),
        Expanded(
          child: EdgeFade(
            bottom: 0,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: KeyedSubtree(
                key: ValueKey(_tab),
                child: switch (_tab) {
                  'topics' => _topics(c),
                  'items' => _items(),
                  'exams' => _exams(c),
                  'tasks' => _tasks(),
                  'ai' => _aiTab(),
                  'time' => _time(c),
                  _ => _home(c),
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _homePhone(Color c) {
    final ex = s.nextExam;
    final review = s.dueForReview(DateTime.now());
    final recent = [...s.items]..sort((a, b) => b.added.compareTo(a.added));
    final slug = _slug(s);
    final tasks = AppState.instance.tasks.values.where((t) => t.isOpen && t.tags.contains(slug)).toList()..sort((a, b) => (a.due ?? DateTime(9999)).compareTo(b.due ?? DateTime(9999)));
    final today = dateOnly(DateTime.now());
    final week = [for (var i = 6; i >= 0; i--) s.log[dayKey(addDays(today, -i))] ?? 0];
    final weekMin = week.fold<int>(0, (a, b) => a + b);
    final topMin = week.reduce(max);
    var streak = 0;
    for (var i = 0; i < 365; i++) {
      if ((s.log[dayKey(addDays(today, -i))] ?? 0) > 0) {
        streak++;
      } else if (i > 0) {
        break;
      }
    }
    final counts = [for (var i = 0; i < 4; i++) s.topics.where((t) => t.status == i).length];
    final n = s.topics.length;
    // En pantallas anchas (tableta) el fondo del panel es casi el color de la tarjeta móvil: sube un tono para que se vea.
    final wideT = MediaQuery.sizeOf(context).width >= 600;
    final card = BoxDecoration(color: wideT ? C.s3 : M.card, borderRadius: const BorderRadius.all(Radius.circular(M.radius)));
    Widget title(String t, {Widget? trailing}) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(children: [
            Expanded(child: Text(t, style: const TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w700, color: kText))),
            ?trailing,
          ]),
        );
    Widget action(IconData ic, String label, VoidCallback onTap) => Expanded(
          child: MPress(
            onTap: onTap,
            radius: M.radius,
            haptic: true,
            child: Container(
              height: 76,
              decoration: card,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(ic, size: 22, color: c),
                const SizedBox(height: 8),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: kText2)),
              ]),
            ),
          ),
        );
    final days = ex == null ? 0 : max(0, _daysTo(ex.date));
    final ready = ex == null ? 0.0 : _ready(s, ex);
    final children = <Widget>[
      Row(children: [
        action(Ic.timer, tr('Study', 'Estudiar'), _focus),
        const SizedBox(width: 8),
        action(Ic.plus, '+15 min', () => _log(15)),
        const SizedBox(width: 8),
        Builder(builder: (b) => action(Ic.paperclip, 'Material', () => _addMenu(_below(b)))),
        const SizedBox(width: 8),
        action(Ic.calendarPlus, tr('Exam', 'Examen'), _newExam),
      ]),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: card,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Ring(
              value: s.progress,
              size: 88,
              stroke: 8,
              color: c,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: s.progress * 100),
                duration: const Duration(milliseconds: 900),
                curve: Mo.enter,
                builder: (_, v, _) => Text('${v.round()} %', style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, color: kText, letterSpacing: -.5, fontFeatures: [FontFeature.tabularFigures()])),
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(n == 0 ? tr('No topics yet', 'Aún sin temas') : tr('${counts[3]} of $n topics mastered', '${counts[3]} de $n temas dominados'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: kText, height: 1.2)),
                const SizedBox(height: 6),
                Text(
                  n == 0
                      ? tr('Add the course topics and mark how you\'re doing with them.', 'Añade los temas del curso y ve marcando cómo los llevas.')
                      : counts[3] == n
                          ? tr('You\'ve mastered everything!', '¡Lo tienes todo dominado!')
                          : counts[0] > 0
                              ? tr('${counts[0]} left to start.', 'Te quedan ${counts[0]} por empezar.')
                              : tr('Everything seen: time to review.', 'Todo visto: ahora toca repasar.'),
                  style: const TextStyle(fontSize: Fs.sm, color: kMuted, height: 1.35),
                ),
              ]),
            ),
          ]),
          if (n > 0) ...[
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: SizedBox(
                height: 10,
                child: Row(children: [
                  for (var i = 3; i >= 0; i--)
                    if (counts[i] > 0) Expanded(flex: counts[i], child: Container(margin: const EdgeInsets.only(right: 2), color: i == 0 ? const Color(0x24FFFFFF) : topicColors[i])),
                ]),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 14, runSpacing: 6, children: [
              for (var i = 3; i >= 0; i--)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 8, height: 8, decoration: BoxDecoration(color: i == 0 ? const Color(0x40FFFFFF) : topicColors[i], shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Text('${topicStates[i]} ${counts[i]}', style: const TextStyle(fontSize: Fs.xs, color: kMuted)),
                ]),
            ]),
          ],
        ]),
      ),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: card,
        child: ex == null
            ? Row(children: [
                const Icon(Ic.calendarDays, size: 26, color: kFaint),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('No exams in sight', 'Sin exámenes a la vista'), style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w700, color: kText)),
                    SizedBox(height: 3),
                    Text(tr('Add it and you\'ll see the countdown and how prepared you are.', 'Ponlo y verás la cuenta atrás y lo preparado que vas.'), style: TextStyle(fontSize: Fs.sm, color: kMuted, height: 1.35)),
                  ]),
                ),
                const SizedBox(width: 8),
                MRound(Ic.plus, size: 38, tip: tr('Add exam', 'Añadir examen'), onTap: _newExam),
              ])
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('$days', style: TextStyle(fontSize: 44, height: 1, fontWeight: FontWeight.w700, letterSpacing: -1.5, color: days <= 7 ? _warn : c)),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Text(days == 0 ? tr('it\'s today!', '¡es hoy!') : (days == 1 ? tr('day to the exam', 'día para el examen') : tr('days to the exam', 'días para el examen')), style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: kText2)),
                  ),
                ]),
                const SizedBox(height: 10),
                Text(ex.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: kText)),
                const SizedBox(height: 2),
                Text('${Exam.label(ex.kind)} · ${DateFormat(Lang.es ? "EEEE d 'de' MMMM" : "EEEE, MMMM d", Lang.code).format(ex.date)}', style: const TextStyle(fontSize: Fs.sm, color: kMuted)),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: Ticks(value: ready, n: 14, height: 8, color: c)),
                  const SizedBox(width: 10),
                  Text(tr('${(ready * 100).round()} % ready', '${(ready * 100).round()} % listo'), style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: kMuted)),
                ]),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: Btn(tr('Study plan', 'Plan de estudio'), icon: Ic.calendarPlus, onTap: () => _plan(ex))),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Btn(tr('AI quiz', 'Test con IA'), icon: Ic.sparkle, onTap: () => _ai(tr('Make me a 10-question multiple-choice quiz (with the answers at the end) to prepare for "${ex.title}", focused on the least mastered topics.', 'Hazme un test de 10 preguntas tipo test (con la solución al final) para preparar «${ex.title}», centrado en los temas menos dominados.'))),
                  ),
                ]),
              ]),
      ),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: card,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          title(tr('This week', 'Esta semana'), trailing: Text(weekMin == 0 ? tr('nothing yet', 'nada aún') : studyTime(weekMin), style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: kMuted))),
          SizedBox(
            height: 96,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: topMin == 0 ? 0 : week[i] / topMin),
                        duration: Duration(milliseconds: 600 + i * 50),
                        curve: Mo.enter,
                        builder: (_, v, _) => Container(
                          height: max(6, 64 * v),
                          decoration: BoxDecoration(color: week[i] == 0 ? const Color(0x12FFFFFF) : (i == 6 ? c : c.withValues(alpha: .45)), borderRadius: BorderRadius.circular(6)),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(_days[addDays(today, i - 6).weekday - 1].substring(0, 1), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: i == 6 ? kText : kFaint)),
                    ]),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 10),
          Text(
            streak > 1 ? tr('$streak days in a row studying. Nice!', '$streak días seguidos estudiando. ¡Bien!') : (weekMin == 0 ? tr('Press "Study" or "+15 min" to log what you study.', 'Pulsa «Estudiar» o «+15 min» para apuntar lo que estudias.') : tr('${studyTime(s.minutes)} in total on this subject.', '${studyTime(s.minutes)} en total con esta asignatura.')),
            style: const TextStyle(fontSize: Fs.sm, color: kMuted, height: 1.35),
          ),
        ]),
      ),
      if (n > 0) ...[
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: card,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            title(tr('Topics', 'Temas'), trailing: MLink(tr('See all', 'Ver todos'), onTap: () => setState(() => _tab = 'topics'))),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final t in s.topics.take(14))
                MPress(
                  onTap: () {
                    t.status = (t.status + 1) % 4;
                    t.last = DateTime.now();
                    _save();
                  },
                  radius: 999,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.fromLTRB(8, 7, 12, 7),
                    decoration: BoxDecoration(
                      color: t.status == 0 ? C.hover : topicColors[t.status].withValues(alpha: .16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      TopicRing(status: t.status, size: 16),
                      const SizedBox(width: 7),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 220),
                        child: Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, color: t.status == 0 ? kText2 : kText)),
                      ),
                    ]),
                  ),
                ),
              if (s.topics.length > 14) Padding(padding: const EdgeInsets.all(7), child: Text('+${s.topics.length - 14}', style: const TextStyle(fontSize: Fs.sm, color: kFaint))),
            ]),
            const SizedBox(height: 10),
            Text(tr('Tap a topic to move its status forward.', 'Toca un tema para avanzar su estado.'), style: TextStyle(fontSize: Fs.xs, color: kFaint)),
          ]),
        ),
      ],
      if (review.isNotEmpty) ...[
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.fromLTRB(0, 18, 0, 8),
          decoration: card,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: title(tr('To review today · ${review.length}', 'Para repasar hoy · ${review.length}'))),
            for (final t in review.take(5)) _ReviewRow(s: s, t: t),
          ]),
        ),
      ],
      if (s.slots.isNotEmpty) ...[
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: card,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            title(tr('Classes', 'Clases'), trailing: MLink(tr('Edit', 'Editar'), onTap: () => editSubject(context, s))),
            for (final sl in [...s.slots]..sort((a, b) => a.day * 2000 + a.start - b.day * 2000 - b.start))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  SizedBox(width: 52, child: Text(_days[sl.day - 1], style: const TextStyle(color: kText, fontWeight: FontWeight.w600, fontSize: Fs.md))),
                  Text('${_hm(sl.start)} – ${_hm(sl.end)}', style: const TextStyle(fontSize: Fs.md, color: kText2, fontFeatures: [FontFeature.tabularFigures()])),
                  const Spacer(),
                  if (s.room.isNotEmpty) Text(s.room, style: const TextStyle(fontSize: Fs.sm, color: kMuted)),
                ]),
              ),
          ]),
        ),
      ],
      if (recent.isNotEmpty) ...[
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.fromLTRB(0, 18, 0, 8),
          decoration: card,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: title(tr('Recent materials', 'Materiales recientes'), trailing: MLink(tr('See all', 'Ver todos'), onTap: () => setState(() => _tab = 'items')))),
            for (final i in recent.take(4)) _itemRow(i),
          ]),
        ),
      ],
      if (tasks.isNotEmpty) ...[
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.fromLTRB(0, 18, 0, 8),
          decoration: card,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: title(tr('Tasks · ${tasks.length}', 'Tareas · ${tasks.length}'), trailing: MLink(tr('See all', 'Ver todas'), onTap: () => setState(() => _tab = 'tasks')))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Column(children: [for (final t in tasks.take(4)) TaskTile(key: ValueKey(t.id), task: t, dense: true)]),
            ),
          ]),
        ),
      ],
    ];
    return LayoutBuilder(builder: (context, box) {
      // Ancho de tableta: las mismas tarjetas en dos columnas (mosaico) en vez de una tira de 1300 px.
      if (box.maxWidth >= 860) {
        final cards = [for (final w in children) if (w is! SizedBox) w];
        final actions = cards.first;
        return ListView(
          padding: EdgeInsets.fromLTRB(_px, 4, _px, _pb),
          children: [
            Entrance(child: actions),
            const SizedBox(height: 10),
            Masonry(cols: 2, gap: 10, children: [for (var i = 1; i < cards.length; i++) Entrance(delay: Duration(milliseconds: min(i, 10) * 40), child: cards[i])]),
          ],
        );
      }
      return ListView(
        padding: EdgeInsets.fromLTRB(_px, 4, _px, _pb),
        children: [for (var i = 0; i < children.length; i++) children[i] is SizedBox ? children[i] : Entrance(delay: Duration(milliseconds: min(i, 10) * 40), child: children[i])],
      );
    });
  }

  Widget _home(Color c) {
    if (touchUI(context)) return _homePhone(c);
    final ex = s.nextExam;
    final review = s.dueForReview(DateTime.now());
    final recent = [...s.items]..sort((a, b) => b.added.compareTo(a.added));
    final slug = _slug(s);
    final tasks = AppState.instance.tasks.values.where((t) => t.isOpen && t.tags.contains(slug)).toList()..sort((a, b) => (a.due ?? DateTime(9999)).compareTo(b.due ?? DateTime(9999)));
    // Resumen de escritorio con el lenguaje de Tiqotiqo: una protagonista (el próximo examen y los temas
    // en puntos), la semana de la asignatura dibujada, y lo demás como secciones con su título.
    Widget section(String title, {String? meta, Widget? trailing}) => Padding(
          padding: const EdgeInsets.only(bottom: Sp.md),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Flexible(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, letterSpacing: -.4, color: C.text))),
                if (meta != null) ...[
                  const SizedBox(width: Sp.md),
                  Flexible(child: Padding(padding: const EdgeInsets.only(bottom: 2), child: Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.faint)))),
                ],
              ]),
            ),
            ?trailing,
          ]),
        );
    final days = ex == null ? null : max(0, _daysTo(ex.date));
    final ready = ex == null ? s.progress : _ready(s, ex);
    final mastered = s.topics.where((t) => t.status == 3).length;
    final hero = Panel(
      r: R.xl,
      color: C.s2,
      padding: const EdgeInsets.all(Sp.xl + 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          flex: 5,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(ex == null ? tr('No exam in sight', 'Ningún examen a la vista') : (ex.title.toLowerCase().contains(Exam.label(ex.kind).toLowerCase()) ? ex.title : '${Exam.label(ex.kind)} · ${ex.title}'),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)),
            const SizedBox(height: Sp.sm),
            if (ex != null) ...[
              Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                CountUp(days!, style: TextStyle(fontSize: 64, height: 1, fontWeight: FontWeight.w700, letterSpacing: -2.5, color: days <= 7 ? _warn : C.text, fontFeatures: const [FontFeature.tabularFigures()])),
                const SizedBox(width: Sp.sm),
                Text(days == 1 ? tr('day left', 'día') : tr('days left', 'días'), style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.muted)),
              ]),
              const SizedBox(height: Sp.xs),
              Text(toBeginningOfSentenceCase(DateFormat(Lang.es ? "EEEE d 'de' MMMM" : 'EEEE, MMMM d', Lang.code).format(ex.date)), style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text2)),
            ] else
              Text(tr('Add the date and Tiqo plans the study for you.', 'Pon la fecha y Tiqo te planifica el estudio.'), style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text2, height: 1.3)),
            const SizedBox(height: Sp.xl),
            Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
              if (ex != null) ...[
                Btn(tr('Study plan', 'Plan de estudio'), icon: Ic.calendarPlus, primary: true, pill: true, onTap: () => _plan(ex)),
                Btn(tr('AI quiz', 'Test con IA'), icon: Ic.sparkle, pill: true, onTap: () => _ai(tr('Make me a 10-question multiple-choice quiz (with the answers at the end) to prepare for "${ex.title}", focused on the least mastered topics.', 'Hazme un test de 10 preguntas tipo test (con la solución al final) para preparar «${ex.title}», centrado en los temas menos dominados.'))),
              ] else
                Btn(tr('Add exam', 'Añadir examen'), icon: Ic.calendarPlus, primary: true, pill: true, onTap: () => _newExam()),
            ]),
          ]),
        ),
        const SizedBox(width: Sp.xl),
        Expanded(
          flex: 4,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(tr('${(ready * 100).round()} % ready', '${(ready * 100).round()} % listo'), style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w700, color: C.text, fontFeatures: [FontFeature.tabularFigures()])),
              const Spacer(),
              Text(tr('$mastered of ${s.topics.length} mastered', '$mastered de ${s.topics.length} dominados'), style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.faint)),
            ]),
            const SizedBox(height: Sp.md),
            _TopicDots(topics: s.topics, color: c, onTap: () => setState(() => _tab = 'topics')),
            const SizedBox(height: Sp.md),
            Wrap(spacing: Sp.lg, runSpacing: Sp.xs, children: [
              for (var i = 3; i >= 0; i--)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  _TopicDot(status: i, color: c, size: 10),
                  const SizedBox(width: 6),
                  Text(topicStates[i], style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint)),
                ]),
            ]),
          ]),
        ),
      ]),
    );
    // Bajo «Esta semana» van los minutos de los últimos siete días (como en Tiempo), no el total de siempre.
    final today0 = dateOnly(DateTime.now());
    final weekMin = [for (var i = 0; i < 7; i++) s.log[dayKey(addDays(today0, -i))] ?? 0].fold<int>(0, (a, b) => a + b);
    final facts = [
      if (weekMin > 0) tr('${studyTime(weekMin)} studied', '${studyTime(weekMin)} estudiadas'),
      if (s.average != null) tr('average ${s.average!.toStringAsFixed(1)}', 'media ${s.average!.toStringAsFixed(1)}'),
      if (s.goal != null) tr('goal ${s.goal!.toStringAsFixed(1)}', 'objetivo ${s.goal!.toStringAsFixed(1)}'),
    ];
    final week = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      section(tr('This week', 'Esta semana'), meta: facts.isEmpty ? null : facts.join(' · '), trailing: Btn(tr('Edit', 'Editar'), dense: true, ghost: true, onTap: () => editSubject(context, s))),
      _SubjectWeek(subject: s, color: c, exam: ex),
    ]);
    final reviewSec = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      section(tr('To review today', 'Para repasar hoy'), meta: review.isEmpty ? null : '${review.length}'),
      Panel(
        r: R.xl,
        color: C.s2,
        padding: const EdgeInsets.symmetric(vertical: Sp.sm),
        child: review.isEmpty
            ? _Empty(tr('Up to date with reviews. Tiqo will tell you when a topic needs another pass.', 'Al día con los repasos. Tiqo te avisará cuando un tema necesite otra vuelta.'))
            : Column(children: [for (final t in review.take(5)) _ReviewRow(s: s, t: t)]),
      ),
    ]);
    final tasksSec = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      section(tr('Tasks', 'Tareas'), meta: tasks.isEmpty ? null : '${tasks.length}', trailing: tasks.isEmpty ? null : Btn(tr('See all', 'Ver todas'), dense: true, ghost: true, onTap: () => setState(() => _tab = 'tasks'))),
      Panel(
        r: R.xl,
        color: C.s2,
        padding: const EdgeInsets.symmetric(vertical: Sp.xs, horizontal: Sp.xs),
        child: tasks.isEmpty ? _Empty(tr('No pending tasks', 'Sin tareas pendientes')) : Column(children: [for (final t in tasks.take(4)) TaskTile(key: ValueKey(t.id), task: t, dense: true)]),
      ),
    ]);
    final materialsSec = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      section(tr('Materials', 'Materiales'), meta: recent.isEmpty ? null : '${s.items.length}', trailing: Builder(builder: (b) => Btn(tr('Add', 'Añadir'), icon: Ic.plus, dense: true, ghost: true, onTap: () => _addMenu(_below(b))))),
      Panel(
        r: R.xl,
        color: C.s2,
        padding: const EdgeInsets.symmetric(vertical: Sp.sm),
        child: recent.isEmpty ? _Empty(tr('Upload notes, PDFs or links', 'Sube apuntes, PDFs o enlaces')) : Column(children: [for (final i in recent.take(5)) _itemRow(i)]),
      ),
    ]);
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth > 900;
        const gap = Sp.x3;
        return ListView(
          padding: EdgeInsets.fromLTRB(_px, 4, _px, _pb),
          children: [
            Entrance(offset: 16, child: hero),
            const SizedBox(height: gap),
            Entrance(delay: const Duration(milliseconds: 80), offset: 16, child: week),
            const SizedBox(height: gap),
            if (wide)
              Entrance(
                delay: const Duration(milliseconds: 140),
                offset: 16,
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [reviewSec, const SizedBox(height: gap), tasksSec])),
                  const SizedBox(width: Sp.xl),
                  Expanded(child: materialsSec),
                ]),
              )
            else ...[reviewSec, const SizedBox(height: gap), tasksSec, const SizedBox(height: gap), materialsSec],
          ],
        );
      },
    );
  }

  Offset _below(BuildContext b) {
    final box = b.findRenderObject() as RenderBox;
    return box.localToGlobal(Offset(0, box.size.height + 4));
  }

  Widget _itemRow(StudyItem i, {bool showTopic = false}) {
    // El icono dice qué es (enlace, nota, PDF…) por su forma; todos en el mismo gris, sin colores sueltos.
    final icon = switch (i.kind) {
      'link' => Ic.link,
      'note' => Ic.notebook,
      _ => fileKind(i.title).$1,
    };
    const color = C.muted;
    final topic = i.topicId == null ? null : s.topics.where((t) => t.id == i.topicId).firstOrNull;
    final sub = [
      switch (i.kind) {
        'link' => Uri.tryParse(i.ref)?.host ?? i.ref,
        'note' => tr('Vault note', 'Nota de la bóveda'),
        _ => fmtSize(i.size),
      },
      if (showTopic && topic != null) topic.name,
    ].join(' · ');
    return GestureDetector(
      onSecondaryTapUp: (d) => _itemMenu(i, d.globalPosition),
      child: Hover(
        onTap: () => _openItem(i),
        r: 9,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        builder: (h) => Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(color: C.s4, borderRadius: BorderRadius.circular(R.sm)),
              child: Icon(icon, size: 15, color: color),
            ),
            const SizedBox(width: Sp.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    i.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: C.text, fontWeight: FontWeight.w600, fontSize: Fs.md),
                  ),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: C.faint, fontWeight: FontWeight.w500, fontSize: Fs.xs),
                  ),
                ],
              ),
            ),
            Opacity(
              opacity: h || touchUI(context) ? 1 : 0,
              child: Builder(
                builder: (b) => IconBtn(Ic.ellipsis, size: touchUI(b) ? 40 : 26, iconSize: 14, tip: tr('Options', 'Opciones'), onTap: () => _itemMenu(i, _below(b))),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _topics(Color c) => ListView(
    padding: EdgeInsets.fromLTRB(_px, 0, _px, _pb),
    children: [
      if (touchUI(context)) ...[
        Field(controller: _topic, focus: _topicFocus, hint: tr('Add topic', 'Añadir tema'), icon: Ic.plus, onSubmit: _addTopic),
        const SizedBox(height: 4),
        if (s.topics.isNotEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Text(tr('Tap the ring to move forward: each segment is a step (seen, reviewed) and full means mastered.', 'Toca el anillo para avanzar: cada tramo es un paso (visto, repasado) y lleno es dominado.'), style: TextStyle(fontSize: Fs.xs, color: kFaint)),
          ),
      ] else
        Row(
          children: [
            Expanded(
              child: Field(controller: _topic, focus: _topicFocus, dense: true, hint: tr('Add topics (paste several, one per line)', 'Añadir temas (pega varios, uno por línea)'), icon: Ic.plus, onSubmit: _addTopic),
            ),
            const SizedBox(width: Sp.lg),
            // La leyenda usa las mismas formas que los puntos de cada tema, de menos a más.
            for (var i = 0; i < 4; i++) ...[
              _TopicDot(status: i, color: c, size: 12),
              const SizedBox(width: 6),
              Text(topicStates[i], style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.muted)),
              if (i < 3) const SizedBox(width: Sp.md),
            ],
          ],
        ),
      const SizedBox(height: 12),
      if (s.topics.isEmpty)
        _Blank(icon: Ic.listChecks, title: tr('No topics yet', 'Sin temas todavía'), text: tr('Add the course topics and mark how you\'re doing: seen, reviewed or mastered.', 'Añade los temas del curso y marca cómo los llevas: visto, repasado o dominado.'), action: tr('Add topic', 'Añadir tema'), onAction: () => _topicFocus.requestFocus())
      else
        _Box(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: ReorderableListView(
            shrinkWrap: true,
            buildDefaultDragHandles: false,
            physics: const NeverScrollableScrollPhysics(),
            onReorderStart: (_) => HapticFeedback.selectionClick(),
            proxyDecorator: (child, i, a) => AnimatedBuilder(
              animation: a,
              child: child,
              builder: (_, child) {
                final v = Mo.enter.transform(a.value);
                return Transform.scale(
                  scale: 1 + .03 * v,
                  child: Material(
                    color: Color.lerp(M.card, M.card2, v),
                    borderRadius: BorderRadius.circular(14),
                    elevation: 0,
                    shadowColor: Colors.transparent,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .45 * v), blurRadius: 24, offset: const Offset(0, 10), spreadRadius: -6)],
                      ),
                      child: child,
                    ),
                  ),
                );
              },
            ),
            onReorder: (a, b) {
              if (b > a) b--;
              s.topics.insert(b, s.topics.removeAt(a));
              _save();
            },
            children: [
              for (var i = 0; i < s.topics.length; i++)
                Column(
                  key: ValueKey(s.topics[i].id),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _TopicRow(
                      color: c,
                      t: s.topics[i],
                      index: i,
                      open: _openTopics.contains(s.topics[i].id),
                      items: s.items.where((x) => x.topicId == s.topics[i].id).length,
                      onToggle: () => setState(() => _openTopics.contains(s.topics[i].id) ? _openTopics.remove(s.topics[i].id) : _openTopics.add(s.topics[i].id)),
                      onChanged: _save,
                      onDelete: () async {
                        final t = s.topics[i];
                        if (!await confirmSq(context, tr('Remove "${t.name}"', 'Quitar «${t.name}»'), tr('Its materials move to "General".', 'Sus materiales pasan a «General».'), ok: tr('Remove', 'Quitar')) || !mounted) return;
                        for (final x in s.items.where((x) => x.topicId == t.id)) {
                          x.topicId = null;
                        }
                        s.topics.remove(t);
                        _save();
                      },
                    ),
                    if (_openTopics.contains(s.topics[i].id)) _topicBody(s.topics[i]),
                  ],
                ),
            ],
          ),
        ),
    ],
  );

  Widget _topicBody(Topic t) {
    final items = s.items.where((x) => x.topicId == t.id).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(52, 2, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            initialValue: t.note,
            maxLines: null,
            onChanged: (v) {
              t.note = v;
              _save();
            },
            style: const TextStyle(fontSize: Fs.sm, color: kText2, height: 1.4),
            decoration: InputDecoration(
              hintText: tr('Topic note: what\'s covered, questions, book pages…', 'Apunte del tema: qué entra, dudas, páginas del libro…'),
              hintStyle: TextStyle(color: kFaint, fontSize: Fs.sm),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: 6),
            ),
          ),
          for (final i in items) _itemRow(i),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              Btn(
                tr('File', 'Archivo'),
                icon: Ic.upload,
                dense: true,
                onTap: () => _addFile(topicId: t.id),
              ),
              Btn(
                tr('Link', 'Enlace'),
                icon: Ic.link,
                dense: true,
                onTap: () => _addLink(topicId: t.id),
              ),
              Btn(
                tr('Note', 'Nota'),
                icon: Ic.squarePen,
                dense: true,
                onTap: () => _newNote(topicId: t.id),
              ),
              Btn(
                tr('Explain it', 'Explícamelo'),
                icon: Ic.sparkle,
                dense: true,
                onTap: () => _ai(tr('Explain the topic "${t.name}" clearly, with an example and a 5-point summary at the end.${t.note.isEmpty ? '' : ' My notes on the topic: ${t.note}'}', 'Explícame el tema «${t.name}» de forma clara, con un ejemplo y un resumen final de 5 puntos.${t.note.isEmpty ? '' : ' Mis notas del tema: ${t.note}'}')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _items() {
    final list = s.items.where((i) => _itemFilter == 'all' || i.kind == _itemFilter).toList();
    final groups = <String?, List<StudyItem>>{null: []};
    for (final t in s.topics) {
      groups[t.id] = [];
    }
    for (final i in list) {
      (groups[i.topicId] ?? groups[null]!).add(i);
    }
    Future<void> noteMenu(BuildContext b) async {
      final r = await menuAt(b, _below(b), [MenuOpt('new', tr('New class note', 'Nueva nota de apuntes'), icon: Ic.squarePen), MenuOpt('link', tr('Link a vault note', 'Enlazar nota de la bóveda'), icon: Ic.notebook)]);
      if (r == 'new') _newNote();
      if (r == 'link') await _linkNote();
    }

    final pills = [
      for (final (k, l) in [('all', tr('All', 'Todo')), ('file', tr('Files', 'Archivos')), ('link', tr('Links', 'Enlaces')), ('note', tr('Notes', 'Notas'))])
        _PillTab(l, on: _itemFilter == k, count: k == 'all' ? s.items.length : s.items.where((i) => i.kind == k).length, onTap: () => setState(() => _itemFilter = k)),
    ];
    if (touchUI(context)) {
      Widget tile(IconData ic, String label, void Function(BuildContext) onTap) => Expanded(
        child: Builder(
          builder: (b) => MPress(
            onTap: () => onTap(b),
            radius: M.radius,
            haptic: true,
            child: Container(
              height: 72,
              decoration: const BoxDecoration(color: M.card, borderRadius: BorderRadius.all(Radius.circular(M.radius))),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(ic, size: 21, color: Color(s.color)),
                const SizedBox(height: 7),
                Text(label, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: kText2)),
              ]),
            ),
          ),
        ),
      );
      return ListView(
        padding: EdgeInsets.fromLTRB(_px, 4, _px, _pb),
        children: [
          Row(children: [
            tile(Ic.upload, tr('File', 'Archivo'), (_) => _addFile()),
            const SizedBox(width: 8),
            tile(Ic.link, tr('Link', 'Enlace'), (_) => _addLink()),
            const SizedBox(width: 8),
            tile(Ic.notebook, tr('Note', 'Nota'), noteMenu),
          ]),
          const SizedBox(height: 14),
          if (s.items.isEmpty)
            _Blank(icon: Ic.paperclip, title: tr('No materials yet', 'Aún no hay materiales'), text: tr('Upload notes, PDFs, slides or course links and keep them always at hand.', 'Sube apuntes, PDFs, diapositivas o enlaces del curso y tenlos siempre a mano.'))
          else ...[
            SizedBox(height: 40, child: ListView(scrollDirection: Axis.horizontal, children: pills)),
            const SizedBox(height: 12),
            for (final e in groups.entries)
              if (e.value.isNotEmpty) ...[
                _Label(e.key == null ? 'General' : s.topics.firstWhere((t) => t.id == e.key).name),
                _Box(padding: const EdgeInsets.all(6), child: Column(children: [for (final i in e.value) _itemRow(i)])),
                const SizedBox(height: 16),
              ],
          ],
        ],
      );
    }
    return ListView(
      padding: EdgeInsets.fromLTRB(_px, 0, _px, _pb),
      children: [
        Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: pills),
              ),
            ),
            const SizedBox(width: 8),
            Btn(tr('Files', 'Archivos'), icon: Ic.upload, dense: true, onTap: () => _addFile()),
            const SizedBox(width: 6),
            Btn(tr('Link', 'Enlace'), icon: Ic.link, dense: true, onTap: () => _addLink()),
            const SizedBox(width: 6),
            Builder(
              builder: (b) => Btn(
                tr('Note', 'Nota'),
                icon: Ic.notebook,
                dense: true,
                onTap: () async {
                  final r = await menuAt(b, _below(b), [MenuOpt('new', tr('New class note', 'Nueva nota de apuntes'), icon: Ic.squarePen), MenuOpt('link', tr('Link a vault note', 'Enlazar nota de la bóveda'), icon: Ic.notebook)]);
                  if (r == 'new') _newNote();
                  if (r == 'link') await _linkNote();
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (s.items.isEmpty)
          _Blank(icon: Ic.paperclip, title: tr('No materials yet', 'Aún no hay materiales'), text: tr('Upload notes, PDFs, slides or course links and keep them always at hand.', 'Sube apuntes, PDFs, diapositivas o enlaces del curso y tenlos siempre a mano.'))
        else
          for (final e in groups.entries)
            if (e.value.isNotEmpty) ...[
              _Label(e.key == null ? 'General' : s.topics.firstWhere((t) => t.id == e.key).name),
              _Box(
                padding: const EdgeInsets.all(6),
                child: Column(children: [for (final i in e.value) _itemRow(i)]),
              ),
              const SizedBox(height: 16),
            ],
      ],
    );
  }

  Future<void> _newExam() async {
    final title = TextEditingController(text: tr('Exam', 'Examen'));
    final weight = TextEditingController();
    var kind = tr('Exam', 'Examen');
    var date = addDays(DateTime.now(), 14);
    final ok = await showSqDialog<bool>(
      context,
      width: 460,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr('New assessment', 'Nueva prueba'),
                style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: kText),
              ),
              const SizedBox(height: 14),
              Field(controller: title, hint: tr('Title', 'Título'), autofocus: true),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [for (final k in Exam.kinds) Chip2(Exam.label(k), on: kind == k, color: kText, onTap: () => set(() => kind = k))],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Btn(
                    DateFormat(Lang.es ? "EEE d 'de' MMM y" : "EEE, MMM d, y", Lang.code).format(date),
                    icon: Ic.calendar,
                    onTap: () async {
                      final d = await pickDateSq(context: ctx, firstDate: addDays(DateTime.now(), -365), lastDate: addDays(DateTime.now(), 730), initialDate: date);
                      if (d != null) set(() => date = d);
                    },
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 130,
                    child: Field(controller: weight, hint: tr('Weight %', 'Peso %'), mono: true, dense: true),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Btn(tr('Cancel', 'Cancelar'), ghost: true, onTap: () => Navigator.pop(ctx, false)),
                  const SizedBox(width: 8),
                  Btn(tr('Add', 'Añadir'), primary: true, onTap: () => Navigator.pop(ctx, true)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true) return;
    s.exams.add(
      Exam(
        id: Vault.instance.newId(),
        title: title.text.trim().isEmpty ? kind : title.text.trim(),
        date: date,
        kind: kind,
        weight: double.tryParse(weight.text.replaceAll(',', '.').replaceAll('%', '')),
      ),
    );
    _save();
  }

  /// La media que hace falta en lo que queda para llegar al objetivo (null si no se puede saber).
  double? _needNum() {
    if (s.goal == null || s.exams.isEmpty || s.exams.any((e) => e.weight == null)) return null;
    final left = s.exams.where((e) => e.grade == null);
    final wl = left.fold<double>(0, (a, e) => a + e.weight!);
    if (wl <= 0) return null;
    final total = s.exams.fold<double>(0, (a, e) => a + e.weight!);
    final got = s.exams.where((e) => e.grade != null).fold<double>(0, (a, e) => a + e.grade! * e.weight!);
    return (s.goal! * total - got) / wl;
  }

  String? _needed() {
    if (s.goal == null || s.exams.isEmpty || s.exams.any((e) => e.weight == null)) return null;
    final done = s.exams.where((e) => e.grade != null);
    final left = s.exams.where((e) => e.grade == null);
    final wl = left.fold<double>(0, (a, e) => a + e.weight!);
    if (wl <= 0) return null;
    final total = s.exams.fold<double>(0, (a, e) => a + e.weight!);
    final got = done.fold<double>(0, (a, e) => a + e.grade! * e.weight!);
    final need = (s.goal! * total - got) / wl;
    if (need <= 0) return tr('Your goal is already secured', 'Ya tienes el objetivo asegurado');
    if (need > 10) return tr('With what\'s left you can\'t reach ${s.goal!.toStringAsFixed(1)}: you\'d need ${need.toStringAsFixed(1)} out of 10', 'Con lo que queda ya no llegas al ${s.goal!.toStringAsFixed(1)}: harían falta ${need.toStringAsFixed(1)} sobre 10');
    return tr('You need an average of ${need.toStringAsFixed(1)} in what\'s left to reach ${s.goal!.toStringAsFixed(1)}', 'Necesitas un ${need.toStringAsFixed(1)} de media en lo que queda para el ${s.goal!.toStringAsFixed(1)}');
  }

  /// Evaluación: arriba la media en grande (lo que importa) y lo que necesitas; debajo, las pruebas en una
  /// sola lista por fecha. Cada prueba dice cuándo es, cuánto pesa, su nota y qué temas entran, como puntos
  /// con su estado (los que no entran, apagados; tocarlos los mete o los saca).
  Widget _exams(Color c) {
    final list = [...s.exams]..sort((a, b) => a.date.compareTo(b.date));
    final need = _needed();
    final totalW = s.exams.fold<double>(0, (a, e) => a + (e.weight ?? 0));
    const fig = [FontFeature.tabularFigures()];
    final facts = [
      if (totalW > 0) tr('weights add up to ${totalW.round()} %', 'los pesos suman ${totalW.round()} %'),
      '${list.length} ${list.length == 1 ? tr('assessment', 'prueba') : tr('assessments', 'pruebas')}',
    ].join(' · ');
    return ListView(
      padding: EdgeInsets.fromLTRB(_px, Sp.sm, _px, _pb),
      children: [
        if (list.isEmpty)
          _Blank(icon: Ic.calendarDays, title: tr('No assessments yet', 'Sin pruebas apuntadas'), text: tr('Add exams, labs and assignments with their weight and you\'ll see your average and what you need to get.', 'Apunta exámenes, prácticas y trabajos con su peso y verás tu media y lo que necesitas sacar.'), action: tr('New assessment', 'Nueva prueba'), onAction: _newExam)
        else ...[
          Builder(builder: (_) {
            // El número grande es la media si ya hay notas; si no, la media que necesitas para tu objetivo.
            final avg = s.average;
            final needN = _needNum();
            final showNeed = avg == null && needN != null && needN > 0 && needN <= 10;
            final label = avg != null ? tr('Average', 'Media') : (showNeed ? tr('You need on average', 'Necesitas de media') : tr('Average', 'Media'));
            final big = avg?.toStringAsFixed(2) ?? (showNeed ? needN.toStringAsFixed(1) : null);
            final line = showNeed ? tr('in what\'s left to reach your ${s.goal!.toStringAsFixed(1)}', 'en lo que queda para llegar a tu ${s.goal!.toStringAsFixed(1)}') : need;
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)),
                  const SizedBox(height: Sp.sm),
                  if (big != null)
                    Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                      Text(big, style: const TextStyle(fontSize: 48, height: 1, fontWeight: FontWeight.w700, letterSpacing: -1.8, color: C.text, fontFeatures: fig)),
                      if (avg != null && s.goal != null) ...[
                        const SizedBox(width: Sp.sm),
                        Text(tr('goal ${s.goal!.toStringAsFixed(1)}', 'objetivo ${s.goal!.toStringAsFixed(1)}'), style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.faint)),
                      ],
                    ])
                  else
                    Text(tr('No grades yet', 'Aún sin notas'), style: const TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w700, letterSpacing: -.6, color: C.faint)),
                  const SizedBox(height: Sp.sm),
                  if (line != null) Text(line, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text2)),
                  const SizedBox(height: 2),
                  Text(facts, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint)),
                ]),
              ),
              Btn(tr('New assessment', 'Nueva prueba'), icon: Ic.plus, pill: true, onTap: _newExam),
            ]);
          }),
          const SizedBox(height: Sp.xl),
          _Box(
            padding: const EdgeInsets.symmetric(vertical: Sp.sm),
            child: Column(children: [
              for (final (n, e) in list.indexed) ...[
                if (n > 0) const Padding(padding: EdgeInsets.symmetric(horizontal: Sp.xl), child: Divider(height: 1, color: C.lineSoft)),
                _examRow(e, c),
              ],
            ]),
          ),
        ],
      ],
    );
  }

  Widget _examRow(Exam e, Color c) {
    const fig = [FontFeature.tabularFigures()];
    final days = _daysTo(e.date);
    final past = days < 0;
    final topics = s.topics;
    bool inExam(Topic t) => e.topicIds.isEmpty || e.topicIds.contains(t.id);
    final ready = _ready(s, e);
    Future<void> menu(BuildContext b) async {
      final r = await menuAt(b, _below(b), [
        for (final k in Exam.kinds) MenuOpt('k:$k', Exam.label(k), selected: k == e.kind),
        MenuOpt('date', tr('Change date', 'Cambiar fecha'), icon: Ic.calendar, divider: true),
        MenuOpt('plan', tr('Study plan until the day', 'Plan de estudio hasta el día'), icon: Ic.calendarPlus),
        MenuOpt('test', tr('AI practice quiz', 'Test de práctica con IA'), icon: Ic.sparkle),
        MenuOpt('delete', tr('Delete', 'Borrar'), icon: Ic.trash2, danger: true, divider: true),
      ]);
      if (!mounted || r == null) return;
      if (r.startsWith('k:')) {
        e.kind = r.substring(2);
        _save();
        return;
      }
      switch (r) {
        case 'date':
          final d = await pickDateSq(context: context, firstDate: addDays(DateTime.now(), -730), lastDate: addDays(DateTime.now(), 730), initialDate: e.date);
          if (d != null) {
            e.date = d;
            _save();
          }
        case 'plan':
          _plan(e);
        case 'test':
          _ai(tr('Make me a 10-question quiz (with answers at the end) for "${e.title}" (${Exam.label(e.kind)}).', 'Hazme un test de 10 preguntas (con soluciones al final) para «${e.title}» (${Exam.label(e.kind)}).'));
        case 'delete':
          if (await confirmSq(context, tr('Delete "${e.title}"?', '¿Borrar «${e.title}»?'), tr('The assessment and its grade will be deleted.', 'Se borra la prueba y su nota.'))) {
            s.exams.remove(e);
            _save();
          }
      }
    }

    return Hover(
      r: R.lg,
      cursor: SystemMouseCursors.basic,
      padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.md, Sp.md),
      builder: (h) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // La fecha como columna fija: el día grande, el mes debajo. Lo pasado se apaga.
        SizedBox(
          width: 52,
          child: Column(children: [
            Text(DateFormat('d', Lang.code).format(e.date), style: TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w700, height: 1.1, letterSpacing: -.6, color: past ? C.faint : C.text, fontFeatures: fig)),
            Text(DateFormat('MMM', Lang.code).format(e.date), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: Fs.xs, color: C.faint)),
          ]),
        ),
        const SizedBox(width: Sp.lg),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextFormField(
              initialValue: e.title,
              onChanged: (t) {
                e.title = t;
                _save();
              },
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: Fs.lg, color: past ? C.text2 : C.text, letterSpacing: -.2),
              decoration: const InputDecoration(border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false, isDense: true, contentPadding: EdgeInsets.zero),
            ),
            const SizedBox(height: 3),
            Text(
              [if (!e.title.toLowerCase().contains(Exam.label(e.kind).toLowerCase())) Exam.label(e.kind), DateFormat(Lang.es ? "EEEE d 'de' MMMM" : 'EEEE, MMMM d', Lang.code).format(e.date), _inDays(days)].join(' · '),
              style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: !past && days <= 7 ? C.text2 : C.muted),
            ),
            if (topics.isNotEmpty) ...[
              const SizedBox(height: Sp.md),
              Row(children: [
                Flexible(
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final t in topics)
                      Tooltip(
                        message: '${t.name} · ${inExam(t) ? topicStates[t.status.clamp(0, 3)] : tr('not in this exam', 'no entra')}',
                        waitDuration: const Duration(milliseconds: 250),
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: () {
                              if (e.topicIds.isEmpty) e.topicIds.addAll([for (final x in topics) x.id]);
                              e.topicIds.contains(t.id) ? e.topicIds.remove(t.id) : e.topicIds.add(t.id);
                              if (e.topicIds.length == topics.length) e.topicIds.clear();
                              _save();
                            },
                            child: AnimatedOpacity(duration: Mo.fast, opacity: inExam(t) ? 1 : .25, child: _TopicDot(status: t.status.clamp(0, 3), color: c, size: 14)),
                          ),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(width: Sp.md),
                Text(tr('${(ready * 100).round()} % ready', '${(ready * 100).round()} % listo'), style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.muted, fontFeatures: fig)),
              ]),
            ],
          ]),
        ),
        const SizedBox(width: Sp.lg),
        // Peso y nota: números sin caja hasta que se pasa el ratón o se escribe.
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            _NumBox(value: e.weight, hint: tr('weight', 'peso'), suffix: ' %', hot: h, onChanged: (v) {
              e.weight = v;
              _save();
            }),
            const SizedBox(width: Sp.xs),
            _NumBox(value: e.grade, hint: tr('grade', 'nota'), strong: true, hot: h, onChanged: (v) {
              e.grade = v;
              _save();
            }),
            const SizedBox(width: Sp.xs),
            Opacity(opacity: h ? 1 : 0, child: Builder(builder: (b) => IconBtn(Ic.ellipsis, size: 30, iconSize: 15, tip: tr('Options', 'Opciones'), onTap: () => menu(b)))),
          ]),
        ]),
      ]),
    );
  }

  void _plan(Exam e) {
    final st = AppState.instance;
    final today = dateOnly(DateTime.now());
    final last = addDays(dateOnly(e.date), -1);
    final pending = s.topics.where((t) => (e.topicIds.isEmpty || e.topicIds.contains(t.id)) && t.status < 3).toList()..sort((a, b) => a.status.compareTo(b.status));
    if (pending.isEmpty || last.isBefore(today)) {
      toast(context, pending.isEmpty ? tr('Everything mastered for this exam', 'Todo dominado para este examen') : tr('The exam is too soon to spread out', 'El examen es demasiado pronto para repartir'));
      return;
    }
    final days = _dayDiff(last, today) + 1;
    final now = DateTime.now();
    final plan = <Task>[
      for (var i = 0; i < pending.length; i++)
        Task(
          id: newId(),
          title: '${pending[i].status == 0 ? tr('Study', 'Estudiar') : tr('Review', 'Repasar')} ${pending[i].name}',
          notes: '${s.name} · ${e.title}',
          due: addDays(today, (i * days / pending.length).floor()),
          tags: [_slug(s)],
          estimate: pending[i].status == 0 ? 2 : 1,
          createdAt: now,
          updatedAt: now,
        ),
      Task(id: newId(), title: tr('${s.name} ${e.title}', '${e.title} de ${s.name}'), due: dateOnly(e.date), priority: Priority.high, tags: [_slug(s)], createdAt: now, updatedAt: now),
    ];
    st.batch(tr('Plan exam', 'Planificar examen'), plan, (_) {});
    toast(context, tr('${pending.length} sessions planned until the exam', '${pending.length} sesiones planificadas hasta el examen'), undo: true);
  }

  Widget _tasks() {
    final slug = _slug(s);
    final all = AppState.instance.tasks.values.where((t) => t.tags.contains(slug) && !t.template).toList();
    final open = all.where((t) => t.isOpen).toList()..sort((a, b) => (a.due ?? DateTime(9999)).compareTo(b.due ?? DateTime(9999)));
    final done = all.where((t) => !t.isOpen).length;
    return ListView(
      padding: EdgeInsets.fromLTRB(_px, 0, _px, _pb),
      children: [
        Field(
          controller: _task,
          dense: true,
          hint: touchUI(context) ? tr('New ${s.name} task', 'Nueva tarea de ${s.name}') : tr('New ${s.name} task (assignments, exercises, readings…)', 'Nueva tarea de ${s.name} (entregas, ejercicios, lecturas…)'),
          icon: Ic.plus,
          onSubmit: (t) {
            if (t.trim().isEmpty) return;
            final now = DateTime.now();
            AppState.instance.addTask(Task(id: newId(), title: t.trim(), tags: [slug], createdAt: now, updatedAt: now));
            _task.clear();
          },
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 10, top: 4),
          child: Text(tr('Tagged #$slug · ${open.length} pending · $done done', 'Llevan la etiqueta #$slug · ${open.length} pendientes · $done hechas'), style: const TextStyle(color: kFaint, fontSize: Fs.xs)),
        ),
        if (open.isEmpty)
          _Blank(icon: Ic.circleCheck, title: tr('No pending tasks', 'Sin tareas pendientes'), text: tr('Write above any assignments, exercises or anything you need to do for this subject.', 'Escribe arriba entregas, ejercicios o lo que tengas que hacer para esta asignatura.'))
        else
          _Box(
            padding: const EdgeInsets.all(6),
            child: Column(
              children: [for (final t in open) TaskTile(key: ValueKey(t.id), task: t)],
            ),
          ),
      ],
    );
  }

  Widget _aiTab() {
    final pending = s.topics.where((t) => t.status < 3).map((t) => t.name).take(12).join(', ');
    final actions = <(IconData, String, String, Future<void> Function(Offset))>[
      (
        Ic.sparkle,
        tr('Explain a topic', 'Explícame un tema'),
        tr('With an example and a summary', 'Con un ejemplo y un resumen'),
        (at) async {
          final t = await _pickTopic(at);
          if (t != null) _ai(tr('Explain the topic "${t.name}" clearly, with an example and a 5-point summary at the end.', 'Explícame el tema «${t.name}» de forma clara, con un ejemplo y un resumen final de 5 puntos.'));
        },
      ),
      (
        Ic.listChecks,
        tr('Quiz me', 'Hazme un test'),
        tr('10 questions with answers', '10 preguntas con soluciones'),
        (at) async {
          _ai(tr('Make me a 10-question multiple-choice quiz, with the answers explained at the end, about: ${pending.isEmpty ? 'the whole subject' : pending}.', 'Hazme un test de 10 preguntas tipo test, con las soluciones explicadas al final, sobre: ${pending.isEmpty ? 'toda la asignatura' : pending}.'));
        },
      ),
      (
        Ic.cards,
        tr('Flashcards', 'Tarjetas de repaso'),
        tr('Question and answer to memorize', 'Pregunta y respuesta para memorizar'),
        (at) async {
          _ai(tr('Create 15 flashcards (short question / answer) about: ${pending.isEmpty ? 'the whole subject' : pending}.', 'Crea 15 tarjetas de repaso (pregunta / respuesta cortas) sobre: ${pending.isEmpty ? 'toda la asignatura' : pending}.'));
        },
      ),
      (
        Ic.notebook,
        tr('Summarize my notes', 'Resume mis apuntes'),
        tr('Uses the linked notes', 'Usa las notas enlazadas'),
        (at) async {
          final notes = _notesText();
          if (notes.trim().isEmpty) {
            toast(context, tr('Link or create notes in Materials first', 'Enlaza o crea notas en Materiales primero'));
            return;
          }
          _ai(tr('Summarize these notes in a clear outline, with the most important points for the exam:$notes', 'Resume estos apuntes en un esquema claro, con lo más importante para el examen:$notes'));
        },
      ),
      (
        Ic.calendarPlus,
        tr('Plan until the exam', 'Plan hasta el examen'),
        tr('Sessions spread across days', 'Sesiones repartidas por días'),
        (at) async {
          _ai(tr('Make me a day-by-day study plan until the next exam, prioritizing the least mastered topics, with 25 to 50 minute sessions.', 'Hazme un plan de estudio día a día hasta el próximo examen, priorizando los temas menos dominados, con sesiones de 25 a 50 minutos.'));
        },
      ),
      (
        Ic.pencilLine,
        tr('Check an exercise', 'Corrige un ejercicio'),
        tr('Paste the problem and your solution', 'Pega el enunciado y tu solución'),
        (at) async {
          final t = await askText(context, tr('Exercise to check', 'Ejercicio a corregir'), hint: tr('Problem and your solution', 'Enunciado y tu solución'), ok: tr('Send', 'Enviar'));
          if (t != null) _ai(tr('Check this exercise, explain the mistakes step by step and give the correct solution:\n$t', 'Corrige este ejercicio, explica los errores paso a paso y da la solución correcta:\n$t'));
        },
      ),
    ];
    return ListView(
      padding: EdgeInsets.fromLTRB(_px, 0, _px, _pb),
      children: [
        LayoutBuilder(
          builder: (context, c) {
            final cols = c.maxWidth > 900 ? 3 : (c.maxWidth < 500 ? 1 : 2);
            final w = (c.maxWidth - (cols - 1) * 12) / cols;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final (icon, title, sub, run) in actions)
                  SizedBox(
                    width: w,
                    child: Builder(
                      builder: (b) => _ActionCard(icon: icon, title: title, sub: sub, onTap: () => run(_below(b))),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        Field(
          controller: _ask,
          dense: true,
          hint: tr('Ask anything about ${s.name}', 'Pregunta lo que quieras sobre ${s.name}'),
          icon: Ic.chatAi,
          onSubmit: (t) {
            if (t.trim().isEmpty) return;
            _ai(t.trim());
            _ask.clear();
          },
        ),
        Padding(
          padding: const EdgeInsets.only(top: 10, left: 2),
          child: Text(
            touchUI(context) ? tr('The AI already knows your topics, how you\'re doing and when the exam is.', 'La IA ya sabe tus temas, cómo los llevas y cuándo es el examen.') : tr('The answer shows up in the AI panel on the right, with the subject\'s context (topics, status and exam).', 'La respuesta aparece en el panel de IA de la derecha, con el contexto de la asignatura (temas, estado y examen).'),
            style: const TextStyle(color: kFaint, fontSize: Fs.xs),
          ),
        ),
      ],
    );
  }

  Widget _time(Color c) {
    final today = dateOnly(DateTime.now());
    final days = [for (var i = 13; i >= 0; i--) addDays(today, -i)];
    final maxM = max(1, days.map((d) => s.log[dayKey(d)] ?? 0).fold(0, max));
    final ex = s.topics.fold<int>(0, (a, t) => a + t.exercises), ok = s.topics.fold<int>(0, (a, t) => a + t.exercisesOk);
    final mins = [for (final d in days) s.log[dayKey(d)] ?? 0];
    final week = mins.skip(7).fold<int>(0, (a, b) => a + b);
    final studied = mins.where((m) => m > 0).length;
    var run = 0;
    for (var i = 0; i < 365; i++) {
      final m = s.log[dayKey(addDays(today, -i))] ?? 0;
      if (m > 0) {
        run++;
      } else if (i > 0) {
        break;
      }
    }
    final bestI = mins.isEmpty ? 0 : mins.indexOf(mins.reduce(max));
    final avg = studied == 0 ? 0 : (mins.fold<int>(0, (a, b) => a + b) / studied).round();
    final byStatus = [for (var k = 0; k < 4; k++) s.topics.where((t) => t.status == k).length];
    const fig = [FontFeature.tabularFigures()];
    // Una cifra que manda (el total), el gráfico de los 14 días justo debajo y el resto de números en una
    // sola fila, sin tarjetas ni iconos de colores: se leen como una frase de datos.
    Widget number(String label, String value, String detail) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)),
            const SizedBox(height: Sp.xs),
            FitText(value, minScale: .6, style: const TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w700, letterSpacing: -.6, color: C.text, fontFeatures: fig)),
            const SizedBox(height: 2),
            Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
          ]),
        );
    Widget gap() => Container(width: 1, height: 44, margin: const EdgeInsets.symmetric(horizontal: Sp.lg), color: C.line);
    return ListView(
      padding: EdgeInsets.fromLTRB(_px, Sp.sm, _px, _pb),
      children: [
        Text(tr('Studied in total', 'Estudiado en total'), style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)),
        const SizedBox(height: Sp.sm),
        Text(studyTime(s.minutes), style: const TextStyle(fontSize: 48, height: 1, fontWeight: FontWeight.w700, letterSpacing: -1.8, color: C.text, fontFeatures: fig)),
        const SizedBox(height: Sp.sm),
        Text(
          [
            tr('${studyTime(week)} this week', '${studyTime(week)} esta semana'),
            if (run > 0) tr('$run ${run == 1 ? 'day' : 'days'} in a row', '$run ${run == 1 ? 'día' : 'días'} seguidos') else tr('study today to start a streak', 'estudia hoy para empezar racha'),
          ].join(' · '),
          style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text2),
        ),
        const SizedBox(height: Sp.xl),
        _Box(
          padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.lg, Sp.xl, Sp.lg),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              height: 150,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final d in days)
                    Expanded(
                      child: Tooltip(
                        message: '${DateFormat('EEEE d', Lang.code).format(d)} · ${studyTime(s.log[dayKey(d)] ?? 0)}',
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TweenAnimationBuilder<double>(
                              tween: Tween(begin: 0, end: (s.log[dayKey(d)] ?? 0) / maxM),
                              duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 620),
                              curve: Mo.enter,
                              builder: (_, v, _) => Container(
                                height: max(3, 116 * v),
                                margin: const EdgeInsets.symmetric(horizontal: 5),
                                decoration: BoxDecoration(color: (s.log[dayKey(d)] ?? 0) == 0 ? C.s4 : (d == today ? c : c.withValues(alpha: .45)), borderRadius: BorderRadius.circular(R.xs)),
                              ),
                            ),
                            const SizedBox(height: Sp.sm),
                            Text(
                              weekdayShort[d.weekday - 1],
                              style: TextStyle(fontWeight: FontWeight.w600, fontSize: Fs.xs, color: d == today ? C.text : C.faint),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: Sp.lg),
            const Divider(height: 1, color: C.lineSoft),
            const SizedBox(height: Sp.lg),
            Row(children: [
              number(tr('Daily average', 'Media por día'), studyTime(avg), tr('$studied of 14 days', '$studied de 14 días')),
              gap(),
              number(tr('Best day', 'Mejor día'), mins.isEmpty || mins[bestI] == 0 ? '—' : studyTime(mins[bestI]), mins.isEmpty || mins[bestI] == 0 ? tr('nothing yet', 'aún nada') : DateFormat('EEEE d', Lang.code).format(days[bestI])),
              gap(),
              number(tr('Exercises', 'Ejercicios'), '$ok / $ex', tr('right / done', 'bien / hechos')),
              gap(),
              number(tr('Accuracy', 'Acierto'), ex == 0 ? '—' : '${(ok * 100 / ex).round()} %', ex == 0 ? tr('no exercises yet', 'sin ejercicios aún') : tr('${ex - ok} to improve', '${ex - ok} por mejorar')),
            ]),
          ]),
        ),
        if (s.topics.isNotEmpty) ...[
          const SizedBox(height: Sp.x3),
          Row(children: [
            Text(tr('Topics', 'Temas'), style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, letterSpacing: -.3, color: C.text)),
            const SizedBox(width: Sp.sm),
            Text('${byStatus[3]} ${tr('of', 'de')} ${s.topics.length} ${tr('mastered', 'dominados')}', style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.faint)),
          ]),
          const SizedBox(height: Sp.md),
          _Box(
            padding: const EdgeInsets.all(Sp.xl),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _TopicDots(topics: s.topics, color: c, onTap: () => setState(() => _tab = 'topics')),
              const SizedBox(height: Sp.lg),
              Wrap(spacing: Sp.lg, runSpacing: Sp.sm, children: [
                for (var k = 3; k >= 0; k--)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    _TopicDot(status: k, color: c, size: 12),
                    const SizedBox(width: 6),
                    Text('${topicStates[k]} · ${byStatus[k]}', style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.muted)),
                  ]),
              ]),
            ]),
          ),
        ],
      ],
    );
  }
}

class _ActionCard extends StatefulWidget {
  const _ActionCard({required this.icon, required this.title, required this.sub, required this.onTap});
  final IconData icon;
  final String title;
  final String sub;
  final VoidCallback onTap;
  @override
  State<_ActionCard> createState() => _ActionCardState();
}

class _ActionCardState extends State<_ActionCard> {
  bool _h = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    onEnter: (_) => setState(() => _h = true),
    onExit: (_) => setState(() => _h = false),
    child: GestureDetector(
      onTap: widget.onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: C.s2,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _h ? C.lineStrong : C.line),
        ),
        child: Row(
          children: [
            Icon(widget.icon, size: 18, color: _h ? kText : kMuted),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    style: const TextStyle(color: kText, fontWeight: FontWeight.w500, fontSize: Fs.md),
                  ),
                  const SizedBox(height: 2),
                  Text(widget.sub, style: const TextStyle(color: kFaint, fontSize: Fs.xs)),
                ],
              ),
            ),
            Icon(Ic.chevronRight, size: 14, color: _h ? kText : kFaint),
          ],
        ),
      ),
    ),
  );
}

class _PillTab extends StatefulWidget {
  const _PillTab(this.label, {required this.on, required this.onTap, this.count});
  final String label;
  final bool on;
  final VoidCallback onTap;
  final int? count;
  @override
  State<_PillTab> createState() => _PillTabState();
}

class _PillTabState extends State<_PillTab> {
  bool _h = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    onEnter: (_) => setState(() => _h = true),
    onExit: (_) => setState(() => _h = false),
    child: GestureDetector(
      onTap: widget.onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        margin: const EdgeInsets.only(right: 4),
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: widget.on ? C.active : (_h ? C.hover : Colors.transparent),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: Colors.transparent),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.label,
              style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: widget.on || _h ? kText : kMuted),
            ),
            if (widget.count != null) ...[
              const SizedBox(width: 6),
              Text(
                '${widget.count}',
                style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()], fontSize: Fs.xxs, color: kFaint),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// Un número que se escribe en su sitio (peso, nota). Sin caja: solo aparece un fondo al pasar el ratón por la
/// fila, para que la lista se lea como números y no como un formulario.
class _NumBox extends StatelessWidget {
  const _NumBox({required this.value, required this.hint, required this.onChanged, this.strong = false, this.hot = false, this.suffix = ''});
  final double? value;
  final String hint;
  final ValueChanged<double?> onChanged;
  final bool strong;
  final bool hot;
  final String suffix;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: Mo.fast,
    width: strong ? 64 : 60,
    height: strong ? 40 : 32,
    decoration: BoxDecoration(color: hot ? C.s4 : Colors.transparent, borderRadius: BorderRadius.circular(R.sm)),
    alignment: Alignment.center,
    child: TextFormField(
      initialValue: value == null ? '' : '${value!.toString().replaceAll(RegExp(r'\.0$'), '')}$suffix',
      onChanged: (t) => onChanged(double.tryParse(t.replaceAll(',', '.').replaceAll('%', '').trim())),
      textAlign: TextAlign.center,
      style: TextStyle(fontFeatures: const [FontFeature.tabularFigures()], fontSize: strong ? Fs.xl : Fs.sm, color: strong ? C.text : C.muted, fontWeight: strong ? FontWeight.w700 : FontWeight.w600),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: C.dim, fontSize: Fs.xs, fontWeight: FontWeight.w600),
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        filled: false,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 6),
      ),
    ),
  );
}

class _TopicRow extends StatelessWidget {
  const _TopicRow({required this.t, required this.index, required this.onChanged, required this.onDelete, required this.open, required this.onToggle, this.items = 0, this.color = C.text});
  final Color color;
  final Topic t;
  final int index;
  final VoidCallback onChanged;
  final VoidCallback onDelete;
  final bool open;
  final VoidCallback onToggle;
  final int items;

  @override
  Widget build(BuildContext context) {
    final touch = touchUI(context);
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final bs = touch ? 40.0 : 24.0;
    if (narrow) return _phone(context);
    // Un tema del temario: su número, el punto de estado (el mismo del Resumen; se toca para avanzar), el
    // nombre y, a la derecha, lo que lleva dentro. Los controles de ejercicios aparecen al pasar el ratón.
    const fig = [FontFeature.tabularFigures()];
    final st = t.status.clamp(0, 3);
    return Hover(
      r: R.md,
      onTap: onToggle,
      cursor: SystemMouseCursors.basic,
      padding: const EdgeInsets.fromLTRB(Sp.xs, Sp.sm, Sp.sm, Sp.sm),
      builder: (h) => Row(
        children: [
          ReorderableDragStartListener(
            index: index,
            child: MouseRegion(cursor: SystemMouseCursors.grab, child: Icon(Ic.mDragIndicator, size: 16, color: h || touch ? C.faint : Colors.transparent)),
          ),
          const SizedBox(width: Sp.xs),
          SizedBox(width: 26, child: Text((index + 1).toString().padLeft(2, '0'), style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.dim, fontFeatures: fig))),
          const SizedBox(width: Sp.sm),
          Tooltip(
            message: '${topicStates[st]} · ${tr('click to move forward', 'pulsa para avanzar')}',
            waitDuration: const Duration(milliseconds: 400),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () {
                  t.status = (t.status + 1) % 4;
                  t.last = DateTime.now();
                  onChanged();
                },
                child: AnimatedSwitcher(
                  duration: Mo.base,
                  transitionBuilder: (c, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Mo.pop), child: c),
                  child: _TopicDot(key: ValueKey(st), status: st, color: color, size: 20),
                ),
              ),
            ),
          ),
          const SizedBox(width: Sp.md),
          Expanded(
            child: Row(children: [
              Flexible(
                child: Text(
                  t.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: Fs.base, color: st == 0 ? C.text2 : C.text),
                ),
              ),
              const SizedBox(width: Sp.sm),
              AnimatedRotation(
                turns: open ? .25 : 0,
                duration: Mo.base,
                curve: Mo.settle,
                child: Icon(Ic.chevronRight, size: 13, color: h || open ? C.muted : Colors.transparent),
              ),
            ]),
          ),
          if (items > 0) ...[
            Tooltip(message: tr('Materials', 'Materiales'), child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Ic.paperclip, size: 13, color: C.faint), const SizedBox(width: 4), Text('$items', style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint, fontFeatures: fig))])),
            const SizedBox(width: Sp.md),
          ],
          if (t.note.isNotEmpty) ...[Tooltip(message: tr('Has a note', 'Tiene apunte'), child: const Icon(Ic.alignLeft, size: 13, color: C.faint)), const SizedBox(width: Sp.md)],
          // Ejercicios: el recuento siempre que haya; los botones solo al pasar el ratón.
          AnimatedOpacity(
            duration: Mo.fast,
            opacity: h || touch ? 1 : 0,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              IconBtn(Ic.close, size: bs, iconSize: 12, tip: tr('Exercise wrong', 'Ejercicio fallado'), onTap: () {
                t.exercises++;
                onChanged();
              }),
              IconBtn(Ic.check, size: bs, iconSize: 12, tip: tr('Exercise right', 'Ejercicio bien'), onTap: () {
                t.exercises++;
                t.exercisesOk++;
                onChanged();
              }),
            ]),
          ),
          SizedBox(
            width: 64,
            child: Tooltip(
              message: tr('Exercises right / done', 'Ejercicios bien / hechos'),
              child: Text(
                t.exercises == 0 ? '' : '${t.exercisesOk}/${t.exercises}',
                textAlign: TextAlign.end,
                style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.muted, fontFeatures: fig),
              ),
            ),
          ),
          SizedBox(
            width: 92,
            child: Text(
              topicStates[st],
              textAlign: TextAlign.end,
              style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: st == 3 ? C.text2 : C.faint),
            ),
          ),
          SizedBox(
            width: 56,
            child: Text(
              t.last == null ? '' : DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(t.last!),
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.dim, fontFeatures: fig),
            ),
          ),
          const SizedBox(width: Sp.xs),
          Opacity(
            opacity: h || touch ? 1 : 0,
            child: Builder(
              builder: (b) => IconBtn(
                Ic.ellipsis,
                size: bs,
                iconSize: 13,
                tip: tr('Topic options', 'Opciones del tema'),
                onTap: () async {
                  final box = b.findRenderObject() as RenderBox;
                  final r = await menuAt(b, box.localToGlobal(Offset(0, box.size.height + 4)), [
                    for (var i = 0; i < 4; i++) MenuOpt('s$i', topicStates[i], selected: st == i),
                    if (t.exercises > 0) MenuOpt('undo', tr('Undo last exercise', 'Deshacer último ejercicio'), icon: Ic.rotateCcw, divider: true),
                    MenuOpt('rename', tr('Rename', 'Renombrar'), icon: Ic.pencil, divider: t.exercises == 0),
                    MenuOpt('delete', tr('Remove topic', 'Quitar tema'), icon: Ic.trash2, danger: true, divider: true),
                  ]);
                  if (!b.mounted || r == null) return;
                  if (r.startsWith('s')) {
                    t.status = int.parse(r.substring(1));
                    t.last = DateTime.now();
                    onChanged();
                  } else if (r == 'undo') {
                    t.exercises--;
                    t.exercisesOk = min(t.exercisesOk, t.exercises);
                    onChanged();
                  } else if (r == 'rename') {
                    final v = await askText(b, tr('Rename topic', 'Renombrar tema'), initial: t.name);
                    if (v != null) {
                      t.name = v;
                      onChanged();
                    }
                  } else if (r == 'delete') {
                    onDelete();
                  }
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

extension on _TopicRow {
  Widget _phone(BuildContext context) {
    final col = t.status == 0 ? C.dim : topicColors[t.status];
    final sub = [topicStates[t.status], if (t.exercises > 0) tr('${t.exercisesOk}/${t.exercises} exercises', '${t.exercisesOk}/${t.exercises} ejercicios'), if (items > 0) '$items ${items == 1 ? 'material' : tr('materials', 'materiales')}'].join(' · ');
    Future<void> menu(BuildContext b) async {
      final box = b.findRenderObject() as RenderBox;
      final r = await menuAt(b, box.localToGlobal(Offset(0, box.size.height + 4)), [
        for (var i = 0; i < 4; i++) MenuOpt('s$i', topicStates[i], icon: i == 3 ? Ic.circleCheck : Ic.circleDashed, color: i == 0 ? null : topicColors[i], selected: t.status == i),
        MenuOpt('ok', tr('Exercise right', 'Ejercicio bien'), icon: Ic.check, divider: true),
        MenuOpt('ko', tr('Exercise wrong', 'Ejercicio fallado'), icon: Ic.close),
        MenuOpt('rename', tr('Rename', 'Renombrar'), icon: Ic.pencil, divider: true),
        MenuOpt('delete', tr('Remove topic', 'Quitar tema'), icon: Ic.trash2, danger: true),
      ]);
      if (!b.mounted || r == null) return;
      if (r.startsWith('s')) {
        t.status = int.parse(r.substring(1));
        t.last = DateTime.now();
        onChanged();
      } else if (r == 'ok' || r == 'ko') {
        t.exercises++;
        if (r == 'ok') t.exercisesOk++;
        onChanged();
      } else if (r == 'rename') {
        final v = await askText(b, tr('Rename topic', 'Renombrar tema'), initial: t.name);
        if (v != null) {
          t.name = v;
          onChanged();
        }
      } else if (r == 'delete') {
        onDelete();
      }
    }

    return ReorderableDelayedDragStartListener(
      index: index,
      child: MPress(
        onTap: onToggle,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
          child: Row(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  t.status = (t.status + 1) % 4;
                  t.last = DateTime.now();
                  onChanged();
                },
                child: SizedBox(
                  width: 36,
                  height: 36,
                  child: Center(child: TopicRing(status: t.status, size: 24)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      t.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: Fs.lg, color: kText),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: Fs.xs, color: t.status == 0 ? kFaint : col),
                    ),
                  ],
                ),
              ),
              Builder(
                builder: (b) => Semantics(
                  label: tr('Topic options', 'Opciones del tema'),
                  button: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      menu(b);
                    },
                    child: const SizedBox(width: 40, height: 40, child: Icon(Ic.ellipsis, size: 18, color: C.faint)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

extension _IfEmpty on String {
  String ifEmpty(String o) => isEmpty ? o : this;
}

class TopicRing extends StatelessWidget {
  const TopicRing({super.key, required this.status, this.size = 24});
  final int status;
  final double size;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: status.toDouble()),
    duration: const Duration(milliseconds: 260),
    curve: Mo.enter,
    builder: (_, v, __) => SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(v, topicColors[status.clamp(1, 3)]),
        child: status == 3
            ? Center(
                child: Icon(Ic.mCheck, size: size * .55, color: Colors.black),
              )
            : null,
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v, this.color);
  final double v;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width * .11;
    final r = (Offset.zero & size).deflate(w / 2);
    if (v >= 2.99) {
      canvas.drawOval(Offset.zero & size, Paint()..color = color);
      return;
    }
    const gap = .32;
    const seg = 3.14159265 * 2 / 3;
    for (var i = 0; i < 3; i++) {
      final fill = (v - i).clamp(0.0, 1.0);
      final start = -3.14159265 / 2 + i * seg + gap / 2;
      final sweep = seg - gap;
      canvas.drawArc(
        r,
        start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: .16),
      );
      if (fill > 0) {
        canvas.drawArc(
          r,
          start,
          sweep * fill,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = w
            ..strokeCap = StrokeCap.round
            ..color = color,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.color != color;
}

/// Un tema dibujado por su estado, con forma y no solo color (L3): aro vacío sin ver, aro con medio relleno
/// visto, lleno gris repasado y lleno con el color de la asignatura dominado.
class _TopicDot extends StatelessWidget {
  const _TopicDot({super.key, required this.status, required this.color, this.size = 14});
  final int status;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CustomPaint(painter: _TopicDotPainter(status, color)));
}

class _TopicDotPainter extends CustomPainter {
  _TopicDotPainter(this.status, this.color);
  final int status;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    switch (status) {
      case 0:
        canvas.drawCircle(c, r - .75, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = C.dim);
      case 1:
        canvas.drawCircle(c, r - .75, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = C.muted);
        canvas.drawArc(Rect.fromCircle(center: c, radius: r - 2.5), pi / 2, pi, true, Paint()..color = C.muted);
      case 2:
        canvas.drawCircle(c, r, Paint()..color = C.muted);
      default:
        canvas.drawCircle(c, r, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_TopicDotPainter old) => old.status != status || old.color != color;
}

/// Todos los temas de la asignatura como puntos, en el orden del temario. Pasar el ratón dice cuál es.
class _TopicDots extends StatelessWidget {
  const _TopicDots({required this.topics, required this.color, required this.onTap});
  final List<Topic> topics;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (topics.isEmpty) {
      return Text(tr('Add the syllabus topics to see how ready you are.', 'Añade los temas del temario para ver cómo vas.'), style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint));
    }
    return Wrap(spacing: 10, runSpacing: 10, children: [
      for (final (i, t) in topics.indexed)
        Tooltip(
          message: '${t.name} · ${topicStates[t.status.clamp(0, 3)]}',
          waitDuration: const Duration(milliseconds: 250),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: onTap,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: reduceMotion ? Duration.zero : Duration(milliseconds: 260 + min(i, 30) * 18),
                curve: Mo.pop,
                builder: (_, v, child) => Transform.scale(scale: v, child: child),
                child: _TopicDot(status: t.status.clamp(0, 3), color: color, size: topics.length > 40 ? 16 : 24),
              ),
            ),
          ),
        ),
    ]);
  }
}

/// La semana de la asignatura dibujada: siete columnas de lunes a domingo con sus clases como bloques a su
/// hora (de 8 a 21), el día de hoy en blanco y el día del examen marcado.
class _SubjectWeek extends StatelessWidget {
  const _SubjectWeek({required this.subject, required this.color, this.exam});
  final Subject subject;
  final Color color;
  final Exam? exam;

  static const _from = 8 * 60, _to = 20 * 60, _h = 168.0;

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(DateTime.now());
    final monday = addDays(today, -(today.weekday - 1));
    final room = subject.room;
    return Panel(
      r: R.xl,
      color: C.s2,
      padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.lg, Sp.lg, Sp.lg),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var d = 1; d <= 7; d++) ...[
          if (d > 1) const SizedBox(width: Sp.sm),
          Expanded(
            child: Builder(builder: (context) {
              final date = addDays(monday, d - 1);
              final isToday = date == today;
              final isExam = exam != null && dateOnly(exam!.date) == date;
              final slots = subject.slots.where((x) => x.day == d).toList();
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Text(_days[d - 1], style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w700, color: isToday ? C.text : C.faint)),
                  const SizedBox(width: 6),
                  Text('${date.day}', style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: isToday ? C.text : C.dim, fontFeatures: const [FontFeature.tabularFigures()])),
                ]),
                const SizedBox(height: Sp.sm),
                Container(
                  height: _h,
                  decoration: BoxDecoration(
                    color: isToday ? C.s3 : C.s1,
                    borderRadius: BorderRadius.circular(R.md),
                    border: isExam ? Border.all(color: _warn, width: 1.5) : null,
                  ),
                  child: LayoutBuilder(builder: (context, b) {
                    double y(int m) => ((m - _from) / (_to - _from)).clamp(0.0, 1.0) * b.maxHeight;
                    return Stack(clipBehavior: Clip.none, children: [
                      for (final sl in slots)
                        Positioned(
                          left: 4,
                          right: 4,
                          top: y(sl.start),
                          height: max(18.0, y(sl.end) - y(sl.start)),
                          child: Tooltip(
                            message: '${_hm(sl.start)} – ${_hm(sl.end)}${room.isEmpty ? '' : ' · $room'}',
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                              decoration: BoxDecoration(color: Color.lerp(color, C.s2, .55), borderRadius: BorderRadius.circular(R.sm)),
                              child: Text(_hm(sl.start), maxLines: 1, overflow: TextOverflow.clip, style: const TextStyle(fontSize: Fs.xxs, fontWeight: FontWeight.w700, color: C.text, fontFeatures: [FontFeature.tabularFigures()])),
                            ),
                          ),
                        ),
                      if (isExam)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: Sp.sm,
                          child: Text(Exam.label(exam!.kind), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w700, color: _warn)),
                        ),
                    ]);
                  }),
                ),
              ]);
            }),
          ),
        ],
      ]),
    );
  }
}

