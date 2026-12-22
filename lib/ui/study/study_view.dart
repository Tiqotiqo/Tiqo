import '../pickers.dart';
import '../../mobile/m_kit.dart' show M, MLabel, MLink, MPress, MRound;
import 'dart:convert';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show listEquals, visibleForTesting;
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
import '../../logic/flashcards.dart';
import '../../logic/grades.dart';
import '../ai/ai_view.dart';
import '../common.dart';
import '../files/files_view.dart' show openBytes, fileKind, fmtSize;
import '../focus/focus_view.dart' show FocusController;
import '../empty.dart';
import '../glyph.dart';
import '../kit.dart';
import '../dots.dart';
import 'cards_session.dart';
import 'week_schedule.dart';
import '../notes/notes_view.dart' show NoteNav;
import '../tasks/task_tile.dart';
import '../today/day_sentence.dart' show SentenceFact, SentenceText;
import '../../app/lang.dart';

part 'subject_home.dart';
part 'subject_cards.dart';
part 'subject_grades.dart';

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

String _slug(Subject s) => subjectSlug(s);
String _hm(int m) => '${m ~/ 60}:${(m % 60).toString().padLeft(2, '0')}';

String _clock(int m) => AppState.instance.use24h ? _hm(m) : fmtMinutes(m);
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

  static final round = ValueNotifier<CardRound?>(null);
}

final _imgCache = <String, ImageProvider>{};

ImageProvider? _subjectImage(Subject s) {
  final b = Vault.instance.blob('subject:${s.id}');
  if (b == null) return null;
  return _imgCache.putIfAbsent('${s.id}:${b.length}:${b.hashCode}', () => MemoryImage(base64Decode(b)));
}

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
    canvas.drawRect(rect, Paint()..color = Color.lerp(c, C.s1, .84)!);
    if (style < 0) return;
    const cell = 8.0;
    final rnd = Random(seed);
    final focus = Offset(s.width * (.55 + rnd.nextDouble() * .3), s.height * (.2 + rnd.nextDouble() * .5));
    final reach = max(s.width * .55, 1.0);
    final cols = (s.width / cell).ceil(), rows = (s.height / cell).ceil();
    final p = Paint();
    for (var j = 0; j < rows; j++) {
      for (var i = 0; i < cols; i++) {
        final at = Offset((i + .5) * cell, (j + .5) * cell);
        final f = switch (style) {
          1 => 1 - ((at - focus).distance / reach),
          2 => .5 + .5 * sin((at.dx + at.dy * 1.4) / 26 + seed % 7) - .35 * (1 - at.dx / s.width),
          _ => (at.dx / s.width) * .85 + (1 - at.dy / s.height) * .35 - .25,
        }
            .clamp(0.0, 1.0);
        p.color = Color.lerp(Color.lerp(c, C.s1, .7), c, f)!;
        canvas.drawCircle(at, cell * (.1 + .32 * f), p);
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
    StudyNav.round.addListener(_onRound);
  }

  @override
  void dispose() {
    StudyNav.round.removeListener(_onRound);
    super.dispose();
  }

  bool _back = false;
  final _reviewKey = GlobalKey();
  final _gradesKey = GlobalKey();

  void _onRound() {
    if (mounted) setState(() {});
  }

  void _show(String id, {String? tab}) => setState(() {
    StudyNav.tab = tab;
    _open = id;
    _back = true;
  });

  void _to(GlobalKey k) {
    final c = k.currentContext;
    if (c != null) Scrollable.ensureVisible(c, duration: reduceMotion ? Duration.zero : Mo.panel, curve: Mo.move, alignment: .06);
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final st = context.watch<AppState>();
    final sub = _open == null ? null : v.subjects[_open];
    final round = StudyNav.round.value;
    return Stack(fit: StackFit.expand, children: [
      ExcludeFocus(
        excluding: round != null,
        child: AnimatedSwitcher(
          duration: reduceMotion ? Duration.zero : Mo.panel,
          reverseDuration: reduceMotion ? Duration.zero : Mo.fast,
          switchInCurve: Mo.enter,
          switchOutCurve: Mo.exit,
          layoutBuilder: (now, old) => Stack(fit: StackFit.expand, children: [...old, ?now]),
          child: sub == null
              ? KeyedSubtree(key: const ValueKey('studies'), child: _main(context, v, st))
              : OpenZoom(
                  key: ValueKey(sub.id),
                  child: BackLayer(
                    hideDock: false,
                    onBack: () => setState(() => _open = null),
                    child: _SubjectPage(s: sub, onBack: () => setState(() => _open = null)),
                  ),
                ),
        ),
      ),
      IgnorePointer(
        ignoring: round == null,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 1),
          reverseDuration: reduceMotion ? Duration.zero : Mo.base,
          switchOutCurve: Mo.exit,
          child: round == null
              ? const SizedBox.expand()
              : OpenZoom(
                  key: ObjectKey(round),
                  child: BackLayer(
                    onBack: _closeRound,
                    child: ColoredBox(
                      color: MediaQuery.sizeOf(context).width < 600 ? M.bg : C.s2,
                      child: CardsSession(round: round, onClose: _closeRound, more: () => StudyCards.more(round)),
                    ),
                  ),
                ),
        ),
      ),
    ]);
  }

  void _closeRound() => StudyNav.round.value = null;

  Widget _main(BuildContext context, Vault v, AppState st) {
    final grid = st.setting('studyGrid', true);
    final phone = MediaQuery.sizeOf(context).width < 600;
    final subs = v.subjects.values.toList()..sort((a, b) => a.name.compareTo(b.name));
    final today = dateOnly(DateTime.now());
    final exams = [
      for (final s in subs)
        for (final e in s.exams)
          if (!e.date.isBefore(today)) (s, e),
    ]..sort((a, b) => a.$2.date.compareTo(b.$2.date));
    final cards = StudyCards.today();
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
          sub: [
            '${subs.length} ${subs.length == 1 ? tr('subject', 'asignatura') : tr('subjects', 'asignaturas')}',
            if (topics > 0) tr('$mastered of $topics topics mastered', '$mastered de $topics temas dominados'),
          ].join(' · '),
          phoneSub: '${subs.length} ${subs.length == 1 ? tr('subject', 'asignatura') : tr('subjects', 'asignaturas')}',
          onMenu: widget.onMenu,
          actions: [
            if (!phone)
              SizedBox(
                width: 92,
                child: SegTabs<bool>(dense: true, items: const [(true, '', Ic.layoutGrid), (false, '', Ic.list)], value: grid, onChanged: (v) => st.setSetting('studyGrid', v)),
              ),
            if (subs.isNotEmpty && (!grid || subs.length >= 4)) ...[const SizedBox(width: Sp.sm), Btn(tr('New subject', 'Nueva asignatura'), icon: Ic.plus, primary: true, onTap: () => editSubject(context, null))],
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
                  child: SingleChildScrollView(
                    key: const PageStorageKey('studies'),
                    padding: MediaQuery.sizeOf(context).width < 600
                        ? EdgeInsets.fromLTRB(M.side, Sp.xs, M.side, MediaQuery.paddingOf(context).bottom + 120)
                        : const EdgeInsets.fromLTRB(Sp.xl + 2, Sp.xs, Sp.xl + 2, Sp.x3),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Builder(
                        builder: (context) {
                          final next = exams.isEmpty ? null : exams.first;
                          final days = next == null ? 0 : _daysTo(next.$2.date);
                          final avgs = [for (final s in subs) ?s.average];
                          final avg = avgs.isEmpty ? null : avgs.reduce((a, b) => a + b) / avgs.length;
                          var order = 0;
                          InlineSpan fact(IconData icon, String text, VoidCallback tap) =>
                              WidgetSpan(alignment: PlaceholderAlignment.middle, child: SentenceFact(icon: icon, text: text, tint: C.text2, order: order++, onTap: tap));
                          TextSpan grey(String t) => TextSpan(text: t, style: SentenceText.grey);
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(0, Sp.sm, Sp.xs, Sp.xs),
                            child: SentenceText([
                              if (cards.isNotEmpty) ...[
                                fact(Ic.cards, cards.length == 1 ? tr('1 card', '1 tarjeta') : tr('${cards.length} cards', '${cards.length} tarjetas'), StudyCards.start),
                                grey(review.isEmpty ? tr(' for today. ', ' para hoy. ') : tr(' and ', ' y ')),
                              ],
                              if (review.isNotEmpty) ...[
                                fact(Ic.rotateCcw, review.length == 1 ? tr('1 topic', '1 tema') : tr('${review.length} topics', '${review.length} temas'), () => _to(_reviewKey)),
                                grey(tr(' to review today. ', ' para repasar hoy. ')),
                              ] else if (cards.isEmpty)
                                grey(tr('Nothing to review today. ', 'Hoy no hay repasos. ')),
                              if (next != null) ...[
                                grey(tr('${next.$1.name} exam ', 'El examen de ${next.$1.name} es ')),
                                fact(Ic.exam, _inDays(days), () => _show(next.$1.id)),
                                grey('. '),
                              ],
                              if (week > 0) ...[
                                grey(tr('This week: ', 'Esta semana llevas ')),
                                fact(Ic.clock, studyTime(week), () => Nav.instance.go(Dest.stats)),
                                grey('. '),
                              ],
                              if (avg != null) ...[
                                grey(tr('Your average is ', 'Tu media es ')),
                                fact(Ic.chartColumn, gradeText(avg), () => _to(_gradesKey)),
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
                                _back
                                    ? _SubjectCard(s: subs[i], onTap: () => _show(subs[i].id))
                                    : Entrance(delay: Duration(milliseconds: 80 + min(i, 8) * 50), offset: 18, child: _SubjectCard(s: subs[i], onTap: () => _show(subs[i].id))),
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
                                  _SubjectRow(s: subs[i], onTap: () => _show(subs[i].id)),
                                ],
                              ],
                            ),
                          ),
                        ),
                      SizedBox(height: touchUI(context) ? 0 : 26),
                      _Label(tr('Weekly schedule', 'Horario de la semana')),
                      if (subs.any((x) => x.slots.isNotEmpty))
                        WeekSchedule(subjects: subs, onOpen: (x) => _show(x.id))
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
                              _Box(
                                padding: const EdgeInsets.all(6),
                                child: exams.isEmpty
                                    ? _Empty(tr('No exams in sight', 'Sin exámenes a la vista'))
                                    : Column(
                                        children: [for (final (s, e) in exams.take(8)) _ExamRow(s: s, e: e, onTap: () => _show(s.id, tab: 'exams'))],
                                      ),
                              ),
                            ],
                          );
                          final reviewBox = Column(
                            key: _reviewKey,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _Label(tr('To review today', 'Para repasar hoy')),
                              _Box(
                                padding: const EdgeInsets.symmetric(vertical: 6),
                                child: review.isEmpty && cards.isEmpty
                                    ? _Empty(tr('Nothing to review today', 'Nada que repasar hoy'))
                                    : Column(
                                        children: [
                                          if (cards.isNotEmpty) _CardsRow(cards: cards),
                                          for (final (s, t) in review.take(10)) _ReviewRow(s: s, t: t),
                                        ],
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
                      if (subs.any((s) => s.average != null)) ...[
                        SizedBox(height: touchUI(context) ? Sp.xl : Sp.x2),
                        KeyedSubtree(key: _gradesKey, child: _CourseGrades(subjects: subs, onOpen: (s) => _show(s.id, tab: 'exams'))),
                      ],
                    ]),
                  ),
                ),
        ),
      ],
    );
  }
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
                      if (!banner)
                        for (final t in s.topics.take(3))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(children: [
                              _TopicDot(status: t.status.clamp(0, 3), color: Color(s.color), size: 10),
                              const SizedBox(width: Sp.sm + 2),
                              Expanded(child: Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, height: 1.3, fontWeight: FontWeight.w500, color: t.status == 0 ? C.faint : C.text2))),
                            ]),
                          ),
                      const Spacer(),
                      if (ex == null)
                        Text(tr('No exams in sight', 'Sin exámenes a la vista'), style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.faint))
                      else
                        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                          Text(days! <= 0 ? tr('Today', 'Hoy') : '$days', style: TextStyle(fontSize: Fs.x3, height: 1, fontWeight: FontWeight.w700, letterSpacing: -1.2, color: C.text, fontFeatures: const [FontFeature.tabularFigures()])),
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
                        _Info(Ic.clock, tr('Class ${_dayDiff(cls.$1, DateTime.now()) < 2 ? _inDays(_dayDiff(cls.$1, DateTime.now())) : 'on ${_days[cls.$2.day - 1]}'} at ${_clock(cls.$2.start)}', 'Clase ${_dayDiff(cls.$1, DateTime.now()) < 2 ? _inDays(_dayDiff(cls.$1, DateTime.now())) : 'el ${_days[cls.$2.day - 1].toLowerCase()}'} a las ${_clock(cls.$2.start)}'), trailing: '${_hm(cls.$2.end - cls.$2.start)} h')
                      else
                        _Info(
                          Ic.rotateCcw,
                          review == 0 ? tr('Nothing to review today', 'Nada que repasar hoy') : tr('$review ${review == 1 ? 'topic' : 'topics'} to review', '$review ${review == 1 ? 'tema' : 'temas'} para repasar'),
                          trailing: avg == null ? studyTime(s.minutes) : tr('average ${gradeText(avg)}', 'media ${gradeText(avg)}'),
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
            if (MediaQuery.sizeOf(context).width >= 600) ...[
              Expanded(flex: 2, child: DotTrack(s.progress, color: Color(s.color), dot: 6)),
              SizedBox(width: 48, child: Text('${(s.progress * 100).round()} %', textAlign: TextAlign.end, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.muted, fontFeatures: [FontFeature.tabularFigures()]))),
              const SizedBox(width: Sp.lg),
              SizedBox(
                width: 190,
                child: Text(
                  ex == null ? tr('No exams', 'Sin exámenes') : '${ex.title} · ${_inDays(days!)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: days != null && days <= 7 ? _warn : C.muted),
                ),
              ),
            ] else if (days != null)
              Text(_inDays(days), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: days <= 7 ? _warn : C.muted)),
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
          if (MediaQuery.sizeOf(context).width >= 600) Tooltip(message: tr('${(ready * 100).round()} % ready', '${(ready * 100).round()} % listo'), child: SizedBox(width: 90, height: 14, child: Center(child: DotTrack(ready, color: Color(s.color), dot: 5)))),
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
  const _ReviewRow({required this.s, required this.t, this.inside = false});
  final bool inside;
  final Subject s;
  final Topic t;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
    child: Row(
      children: [
        inside
            ? _TopicDot(status: t.status.clamp(0, 3), color: Color(s.color), size: 12)
            : Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: Color(s.color), shape: BoxShape.circle),
              ),
        const SizedBox(width: Sp.md),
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
              Text(
                [
                  if (!inside) s.name,
                  tr('${topicStates[t.status].toLowerCase()} on ${DateFormat('MMM d', 'en').format(t.last!)}', '${topicStates[t.status].toLowerCase()} el ${DateFormat('d MMM', Lang.code).format(t.last!)}'),
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: C.faint, fontWeight: FontWeight.w500, fontSize: Fs.xs),
              ),
            ],
          ),
        ),
        Btn(
          tr('Reviewed', 'Repasado'),
          dense: true,
          onTap: () {
            final last = t.last, status = t.status;
            t.last = DateTime.now();
            t.status = max(2, t.status);
            Vault.instance.saveSubject(s);
            toast(context, tr('${t.name}: reviewed today', '${t.name}: repasado hoy'), onUndo: () {
              t.last = last;
              t.status = status;
              Vault.instance.saveSubject(s);
            });
          },
        ),
      ],
    ),
  );
}

class _CardsRow extends StatelessWidget {
  const _CardsRow({required this.cards});
  final List<DeckCard> cards;
  @override
  Widget build(BuildContext context) {
    final names = {for (final c in cards) c.subject?.name ?? c.note.title}.toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(cards.length == 1 ? tr('1 card', '1 tarjeta') : tr('${cards.length} cards', '${cards.length} tarjetas'), style: const TextStyle(color: C.text, fontWeight: FontWeight.w600, fontSize: Fs.md)),
            Text(names.take(3).join(', ') + (names.length > 3 ? '…' : ''), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.faint, fontWeight: FontWeight.w500, fontSize: Fs.xs)),
          ]),
        ),
        const SizedBox(width: Sp.sm),
        Btn(tr('Start', 'Empezar'), icon: Ic.cards, dense: true, onTap: StudyCards.start),
      ]),
    );
  }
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
  final kept = {for (final i in s.items) if (i.kind == 'file') i.ref: v.blob(i.ref), 'subject:${s.id}': v.blob('subject:${s.id}')};
  for (final k in kept.keys) {
    v.setBlob(k, null);
  }
  v.deleteSubject(s);
  toast(context, tr('${s.name} deleted', '${s.name} borrada'), onUndo: () {
    kept.forEach(v.setBlob);
    v.restoreSubject(s);
  });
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
                padding: const EdgeInsets.fromLTRB(22, Sp.xl, 22, 0),
                child: Text(
                  s == null ? tr('New subject', 'Nueva asignatura') : tr('Edit subject', 'Editar asignatura'),
                  style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: kText, letterSpacing: -.3),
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
                          child: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            runSpacing: 6,
                            children: [
                              for (var d = 1; d <= 7; d++)
                                Padding(
                                  padding: const EdgeInsets.only(right: 4),
                                  child: _DayDot(weekdayShort[d - 1], tip: _days[d - 1], on: draft.slots[i].day == d, onTap: () => set(() => draft.slots[i].day = d)),
                                ),
                              const SizedBox(width: Sp.sm),
                              for (final start in [true, false]) ...[
                                Btn(
                                  _clock(start ? draft.slots[i].start : draft.slots[i].end),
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
                            child: Field(controller: goal, hint: tr('8.5', '8,5'), icon: Ic.target, mono: true),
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
    ..goal = _parseNum(goal.text)?.clamp(0, 10).toDouble()
    ..cover = draft.cover
    ..layout = draft.layout;
  target.slots
    ..clear()
    ..addAll(draft.slots);
  v.setBlob('subject:${target.id}', image);
  v.saveSubject(target);
  return target;
}

class _DayDot extends StatelessWidget {
  const _DayDot(this.label, {required this.on, required this.onTap, required this.tip});
  final String label;
  final String tip;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final d = touchUI(context) ? 36.0 : 30.0;
    return Tooltip(
      message: tip,
      waitDuration: const Duration(milliseconds: 500),
      child: Hover(
        onTap: onTap,
        r: R.pill,
        color: on ? C.picked : C.s4,
        builder: (h) => SizedBox(width: d, height: d, child: Center(child: Text(label, style: TextStyle(fontSize: Fs.sm, height: 1.2, fontWeight: FontWeight.w600, color: on || h ? C.text : C.muted)))),
      ),
    );
  }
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

  final _taskFocus = FocusNode();
  final _tabKeys = <String, GlobalKey>{};
  FocusNode? _cardFocus;
  String? _cardTopic;

  void go(String tab) {
    if (tab == _tab) return;
    setState(() => _tab = tab);
    _reveal();
  }

  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final c = _tabKeys[_tab]?.currentContext;
    if (c != null && c.mounted) Scrollable.ensureVisible(c, alignment: .5, duration: reduceMotion ? Duration.zero : Mo.slow, curve: Mo.move);
  });

  @override
  void initState() {
    super.initState();
    StudyNav.tab = null;
    if (_tab != 'home') _reveal();
  }

  void _fab() {
    switch (_tab) {
      case 'exams':
        _editExam(context, s);
      case 'items':
        final b = context.size ?? Size.zero;
        _addMenu(Offset(b.width - 60, b.height - 60));
      case 'tasks':
        _taskFocus.requestFocus();
      case 'cards':
        _cardFocus?.requestFocus();
      default:
        go('topics');
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _topicFocus.requestFocus();
        });
    }
  }

  double? _dragH;
  bool _gripHover = false;

  double _coverH(Subject s) {
    if (_dragH != null) return _dragH!;
    if (_tab != 'home') return 44;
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
    _taskFocus.dispose();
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
    final meta = [if (s.teacher.isNotEmpty) s.teacher, if (s.room.isNotEmpty) s.room, if (cls != null) tr('next class ${_days[cls.$2.day - 1]} ${_clock(cls.$2.start)}', 'próxima clase ${_days[cls.$2.day - 1].toLowerCase()} ${_clock(cls.$2.start)}')].join(' · ');
    final tabs = [('home', tr('Overview', 'Resumen')), ('topics', tr('Topics', 'Temas')), ('cards', tr('Cards', 'Tarjetas')), ('items', tr('Materials', 'Materiales')), ('exams', tr('Grades', 'Evaluación')), ('tasks', tr('Tasks', 'Tareas')), ('ai', tr('Study with AI', 'Estudiar con IA')), ('time', tr('Time', 'Tiempo'))];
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
              ShaderMask(
                shaderCallback: (r) => _coverFade.createShader(r),
                blendMode: BlendMode.dstIn,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: _coverH(s) + 64),
                  duration: _dragH != null || reduceMotion ? Duration.zero : Mo.panel,
                  curve: Mo.settle,
                  builder: (_, h, _) => SubjectCover(s: s, height: h, radius: R.xl, squareBottom: true),
                ),
              ),
              if (_tab == 'home') Positioned(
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
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                child: Row(children: [for (final (k, l) in tabs) KeyedSubtree(key: _tabKeys[k] ??= GlobalKey(), child: _PillTab(k == 'ai' ? tr('AI', 'IA') : l, on: _tab == k, onTap: () => go(k)))]),
              ),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Wrap(
              runSpacing: 6,
              children: [for (final (k, l) in tabs) _PillTab(l, on: _tab == k, onTap: () => go(k))],
            ),
          ),
        Expanded(
          child: EdgeFade(
            bottom: 0,
            child: AnimatedSwitcher(
              duration: reduceMotion ? Duration.zero : Mo.slow,
              reverseDuration: reduceMotion ? Duration.zero : const Duration(milliseconds: 90),
              switchInCurve: Mo.enter,
              switchOutCurve: Mo.exit,
              transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, .012), end: Offset.zero).animate(a), child: c)),
              child: KeyedSubtree(
                key: ValueKey(_tab),
                child: switch (_tab) {
                  'topics' => _topics(c),
                  'items' => _items(),
                  'cards' => _CardsTab(this),
                  'exams' => _GradesTab(this),
                  'tasks' => _tasks(),
                  'ai' => _aiTab(),
                  'time' => _time(c),
                  _ => _HomeTab(this),
                },
              ),
            ),
          ),
        ),
      ],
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

  Widget _topics(Color c) {
    final cards = <String, int>{};
    for (final x in StudyCards.of(s)) {
      if (x.topicId != null) cards[x.topicId!] = (cards[x.topicId!] ?? 0) + 1;
    }
    return ListView(
    padding: EdgeInsets.fromLTRB(_px, 0, _px, _pb),
    children: [
      if (touchUI(context)) ...[
        Field(controller: _topic, focus: _topicFocus, hint: tr('Add topic', 'Añadir tema'), icon: Ic.plus, onSubmit: _addTopic),
        const SizedBox(height: 4),
        if (s.topics.isNotEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Text(tr('Tap the circle to move a topic forward: seen, reviewed, mastered.', 'Toca el círculo para avanzar un tema: visto, repasado, dominado.'), style: TextStyle(fontSize: Fs.xs, color: kFaint)),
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
                      cards: cards[s.topics[i].id] ?? 0,
                      onCards: () {
                        _cardTopic = s.topics[i].id;
                        go('cards');
                      },
                      onDelete: () async {
                        final t = s.topics[i];
                        final moved = [for (final x in s.items) if (x.topicId == t.id) x];
                        for (final x in moved) {
                          x.topicId = null;
                        }
                        s.topics.remove(t);
                        _save();
                        toast(context, tr('${t.name} removed', '${t.name}: quitado'), onUndo: () {
                          if (s.topics.contains(t)) return;
                          s.topics.insert(min(i, s.topics.length), t);
                          for (final x in moved) {
                            x.topicId = t.id;
                          }
                          Vault.instance.saveSubject(s);
                        });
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
  }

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
                tr('Card', 'Tarjeta'),
                icon: Ic.cards,
                dense: true,
                onTap: () {
                  _cardTopic = t.id;
                  go('cards');
                  WidgetsBinding.instance.addPostFrameCallback((_) => _cardFocus?.requestFocus());
                },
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
          focus: _taskFocus,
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
        tr('Ready to paste into a note', 'Listas para pegar en una nota'),
        (at) async {
          _ai(tr('Create 15 flashcards about: ${pending.isEmpty ? 'the whole subject' : pending}. One per line, not numbered, in the exact format "question :: answer", so I can paste them into a note.', 'Crea 15 tarjetas de repaso sobre: ${pending.isEmpty ? 'toda la asignatura' : pending}. Una por línea y sin numerar, con el formato exacto «pregunta :: respuesta», para poder pegarlas en una nota.'));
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
        Field(
          controller: _ask,
          hint: tr('Ask anything about ${s.name}', 'Pregunta lo que quieras sobre ${s.name}'),
          icon: Ic.chatAi,
          onSubmit: (t) {
            if (t.trim().isEmpty) return;
            _ai(t.trim());
            _ask.clear();
          },
        ),
        const SizedBox(height: Sp.lg),
        _Box(
          padding: const EdgeInsets.all(6),
          child: LayoutBuilder(builder: (context, c) {
            final w = c.maxWidth > 760 ? c.maxWidth / 2 : c.maxWidth;
            return Wrap(children: [for (final (icon, title, sub, run) in actions) SizedBox(width: w, child: Builder(builder: (b) => _AskRow(icon: icon, title: title, sub: sub, onTap: () => run(_below(b)))))]);
          }),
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
            DotChart(
              series: [mins],
              height: 150,
              highlight: 13,
              average: avg.toDouble(),
              peakLabel: mins.reduce(max) == 0 ? null : studyTime(mins.reduce(max)),
              labels: [for (final d in days) weekdayShort[d.weekday - 1]],
              tips: [for (final d in days) '${toBeginningOfSentenceCase(DateFormat('EEEE d', Lang.code).format(d))} · ${studyTime(s.log[dayKey(d)] ?? 0)}'],
            ),
            const SizedBox(height: Sp.lg),
            const Divider(height: 1, color: C.lineSoft),
            const SizedBox(height: Sp.lg),
            LayoutBuilder(builder: (context, c) {
              final all = [
                number(tr('Daily average', 'Media por día'), studyTime(avg), tr('$studied of 14 days', '$studied de 14 días')),
                number(tr('Best day', 'Mejor día'), mins[bestI] == 0 ? '—' : studyTime(mins[bestI]), mins[bestI] == 0 ? tr('nothing yet', 'aún nada') : DateFormat('EEEE d', Lang.code).format(days[bestI])),
                if (ex > 0) ...[
                  number(tr('Exercises', 'Ejercicios'), '$ok / $ex', tr('right / done', 'bien / hechos')),
                  number(tr('Accuracy', 'Acierto'), '${(ok * 100 / ex).round()} %', tr('${ex - ok} to improve', '${ex - ok} por mejorar')),
                ],
              ];
              final per = c.maxWidth < 520 ? 2 : all.length;
              return Column(children: [
                for (var i = 0; i < all.length; i += per) ...[
                  if (i > 0) const SizedBox(height: Sp.lg),
                  Row(children: [for (var j = i; j < min(all.length, i + per); j++) ...[if (j > i) gap(), all[j]]]),
                ],
              ]);
            }),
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

class _AskRow extends StatelessWidget {
  const _AskRow({required this.icon, required this.title, required this.sub, required this.onTap});
  final IconData icon;
  final String title;
  final String sub;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Hover(
    onTap: onTap,
    r: R.lg - 2,
    padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.md),
    builder: (h) => Row(children: [
      Icon(icon, size: 18, color: h ? C.text : C.muted),
      const SizedBox(width: Sp.md + 2),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text)),
          Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
        ]),
      ),
      AnimatedSlide(duration: Mo.fast, offset: Offset(h ? 0 : -.3, 0), child: AnimatedOpacity(duration: Mo.fast, opacity: h ? 1 : 0, child: const Icon(Ic.chevronRight, size: 14, color: C.text2))),
    ]),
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
        duration: Mo.fast,
        margin: const EdgeInsets.only(right: 4),
        height: touchUI(context) ? 40 : 30,
        padding: EdgeInsets.symmetric(horizontal: touchUI(context) ? 14 : 12),
        decoration: BoxDecoration(
          color: widget.on ? C.picked : (_h ? C.hover : Colors.transparent),
          borderRadius: BorderRadius.circular(R.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.label,
              style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, height: 1.25, color: widget.on || _h ? C.text : C.muted),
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

class _TopicRow extends StatelessWidget {
  const _TopicRow({required this.t, required this.index, required this.onChanged, required this.onDelete, required this.open, required this.onToggle, this.items = 0, this.color = C.text, this.cards = 0, required this.onCards});
  final int cards;
  final VoidCallback onCards;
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
                child: _TopicMark(status: st, color: color),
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
          if (cards > 0) ...[
            Hover(onTap: onCards, r: R.xs, padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2), builder: (h) => Tooltip(message: tr('Cards', 'Tarjetas'), child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Ic.cards, size: 13, color: h ? C.text : C.faint), const SizedBox(width: 4), Text('$cards', style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: h ? C.text : C.faint, fontFeatures: fig))]))),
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
    final sub = [topicStates[t.status], if (t.exercises > 0) tr('${t.exercisesOk}/${t.exercises} exercises', '${t.exercisesOk}/${t.exercises} ejercicios'), if (items > 0) '$items ${items == 1 ? 'material' : tr('materials', 'materiales')}', if (cards > 0) cards == 1 ? tr('1 card', '1 tarjeta') : tr('$cards cards', '$cards tarjetas')].join(' · ');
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
                  child: Center(child: _TopicMark(status: t.status, color: color, size: 22)),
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
                      style: const TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: C.text),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint),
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
