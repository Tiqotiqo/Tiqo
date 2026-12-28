import 'dart:async';

import '../../app/soft_box.dart';
import '../pickers.dart';
import '../../mobile/m_kit.dart' show M, MLink, MRound;
import 'dart:convert';
import 'dart:io' show FileSystemEntity;
import 'dart:math';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show compute, listEquals, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:solar_icons/solar_icons.dart';
import 'package:provider/provider.dart';

import '../../app/back_layer.dart';
import '../../app/float_room.dart';
import '../../app/icons.dart';
import '../../app/nav.dart';
import '../../app/nav_place.dart';
import '../../app/sidebar.dart' show destIcons;
import '../../app/native/win_native.dart';
import '../../app/theme.dart' show Tq, onAccent;
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../data/demo.dart' show seedDemoStudy;
import '../../logic/assistant.dart';
import '../../logic/flashcards.dart';
import '../../logic/grades.dart';
import '../../logic/mock_exam.dart';
import '../../logic/epub.dart' show foldText;
import '../../logic/nlp.dart' show parseQuick;
import '../../logic/paste_cards.dart';
import '../../logic/study_now.dart';
import '../../logic/study_time.dart';
import '../../logic/topic_index.dart';
import '../../logic/voice.dart' show VoiceRef;
import '../../logic/tiqo_context.dart';
import '../ai/ask_tiqo.dart';
import '../common.dart';
import '../files/file_face.dart' show FileFace;
import '../files/file_kind.dart';
import '../files/files_view.dart' show FileViewer, openBytes;
import '../focus/focus_faces.dart' show focusFace;
import '../focus/focus_view.dart' show FocusClock, FocusController, FocusPhase, PlayButton, RoundGlass, phaseColor, phaseLabel;
import '../empty.dart';
import '../glyph.dart';
import '../kit.dart';
import '../photo_frame.dart';
import '../postits/postits.dart';
import '../stats/brush.dart';
import 'paper.dart';
import '../mascot.dart' show MascotCheer;
import '../dots.dart';
import 'cards_session.dart';
import 'week_schedule.dart';
import '../tiqo/tiqo_talk.dart';
import '../../logic/note_gaps.dart';
import '../notes/md_blocks.dart';
import '../notes/md_extras.dart' show noteImage;
import '../notes/note_face.dart' show NoteFace, plainLine;
import '../notes/note_md.dart' show NoteMd;
import '../notes/notes_view.dart' show NoteNav, mdStyle;
import '../canvas/canvas_view.dart' show CanvasNav;
import '../library/book_art.dart' show BookCover;
import '../library/book_links.dart' show openBook;
import '../tiqo/tiqo_files.dart' show pastedImage;
import '../voice/voice_ui.dart' show AudioBlock, recordVoice;
import '../tasks/task_tile.dart';
import '../today/day_sentence.dart' show SentenceFact, SentenceText;
import '../../app/lang.dart';

part 'subject_home.dart';
part 'subject_cards.dart';
part 'subject_grades.dart';
part 'study_session.dart';
part 'study_desk.dart';
part 'subject_time.dart';
part 'grade_views.dart';
part 'cards_start.dart';
part 'study_drop.dart';
part 'study_kit.dart';
part 'mock_exam_view.dart';
part 'gap_field.dart';
part 'things.dart';
part 'peek.dart';
part 'topics_tab.dart';
part 'topic_page.dart';
part 'subject_week.dart';
part 'subject_tasks.dart';
part 'subject_rows.dart';

final topicStates = [tr('Not seen', 'Sin ver'), tr('Seen', 'Visto'), tr('Reviewed', 'Repasado'), tr('Mastered', 'Dominado')];
const subjectColors = [0xFFF2675A, 0xFFEFA03E, 0xFFF0C64C, 0xFFA8CB5C, 0xFF4DBD72, 0xFF45BFB4, 0xFF58B3E0, 0xFF4F90EC, 0xFFA693F2, 0xFFEC7096, 0xFFDE82C5, 0xFFC08552, 0xFFA3A3A3];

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

String _clock(int m) => fmtMinutes(m);
final _days = [tr('Mon', 'Lun'), tr('Tue', 'Mar'), tr('Wed', 'Mié'), tr('Thu', 'Jue'), tr('Fri', 'Vie'), tr('Sat', 'Sáb'), tr('Sun', 'Dom')];
int _dayDiff(DateTime a, DateTime b) => DateTime.utc(a.year, a.month, a.day).difference(DateTime.utc(b.year, b.month, b.day)).inDays;
int _daysTo(DateTime d) => _dayDiff(d, DateTime.now());
String _inDays(int d) => inDaysText(d);
/// El examen cerca se marca con brillo (blanco), no con un color: el ámbar molestaba y competía con el de la asignatura.
Color get _warn => C.text;

abstract final class StudyNav {
  static String? open;

  static bool debugNew = false;

  static String? tab;

  static String? at;

  static String? topic;

  static final round = ValueNotifier<CardRound?>(null);

  static final session = ValueNotifier<StudyPlan?>(null);

  static final mock = ValueNotifier<MockPlan?>(null);

  static final jump = ValueNotifier<(String, String)?>(null);

  static bool get free => round.value == null && session.value == null && mock.value == null;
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

class _Overhang extends SingleChildRenderObjectWidget {
  const _Overhang({required this.by, required super.child});
  final double by;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderOverhang(by);

  @override
  void updateRenderObject(BuildContext context, _RenderOverhang r) => r.by = by;
}

class _RenderOverhang extends RenderShiftedBox {
  _RenderOverhang(this._by) : super(null);
  double _by;
  set by(double v) {
    if (v == _by) return;
    _by = v;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    child!.layout(constraints.copyWith(minHeight: 0), parentUsesSize: true);
    size = constraints.constrain(Size(child!.size.width, max(0, child!.size.height - _by)));
    (child!.parentData! as BoxParentData).offset = Offset(0, -_by);
  }
}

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
    final c = pigment(Color(s.color));
    return SizedBox(
      height: height,
      width: double.infinity,
      child: ClipRRect(
        borderRadius: squareBottom ? BorderRadius.vertical(top: Radius.circular(radius)) : BorderRadius.circular(radius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (img != null) FramedPhoto(id: 'subject:${s.id}', image: img, banner: squareBottom, radius: radius) else RepaintBoundary(child: CustomPaint(painter: _CoverPainter(c, s.cover, s.id.hashCode))),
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
  _CoverPainter(this.c, this.style, this.seed, {this.ground = true});
  final bool ground;
  final Color c;
  final int style;
  final int seed;

  @override
  void paint(Canvas canvas, Size s) {
    paintStrokes(canvas, s, c, style, seed, ground: ground);
  }

  @override
  bool shouldRepaint(_CoverPainter o) => o.c != c || o.style != style || o.seed != seed;
}

class _IconBadge extends StatelessWidget {
  const _IconBadge(this.s, {this.size = 40, this.icon});
  final Subject s;
  final double size;
  final double? icon;
  @override
  Widget build(BuildContext context) {
    final c = pigment(Color(s.color));
    return SizedBox(height: size, child: Center(widthFactor: 1, child: Icon(subjectIcon(s), size: icon ?? size * .58, color: C.ink(c))));
  }
}

class _GlassPill extends StatelessWidget {
  const _GlassPill({required this.icon, this.label, required this.onTap, this.photo = false});

  final bool photo;
  final IconData icon;
  final String? label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final h = touchUI(context) ? 40.0 : 32.0;
    final paper = C.light && !photo;
    final ink = paper ? C.text : Colors.white;
    return ClipRRect(
      borderRadius: BorderRadius.circular(R.pill),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Hover(
          onTap: onTap,
          r: R.pill,
          color: paper ? C.s4.withValues(alpha: .78) : const Color(0x52000000),
          hoverColor: paper ? C.s4 : const Color(0x1FFFFFFF),
          padding: EdgeInsets.fromLTRB(label == null ? 0 : Sp.sm, 0, label == null ? 0 : Sp.md, 0),
          builder: (_) => SizedBox(
            height: h,
            width: label == null ? h : null,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 16, color: ink),
                if (label != null) ...[
                  const SizedBox(width: Sp.xs),
                  Text(label!, style: TextStyle(fontSize: Fs.sm, height: 1.25, fontWeight: FontWeight.w600, color: ink)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class StudyView extends StatefulWidget {
  const StudyView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  State<StudyView> createState() => _StudyViewState();
}

class _StudyViewState extends State<StudyView> with OpensInside {
  @override
  Dest get section => Dest.study;

  @override
  String? takeAsked() {
    final id = StudyNav.open;
    StudyNav.open = null;
    return id;
  }

  @override
  String? get insideTab => StudyNav.at == 'topics' && StudyNav.topic != null ? 'topics ${StudyNav.topic}' : StudyNav.at;

  @override
  void restoreTab(String? tab) => StudyNav.tab = tab;

  String? get _open => inside;

  @override
  void initState() {
    super.initState();
    if (StudyNav.debugNew) {
      StudyNav.debugNew = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) editSubject(context, null);
      });
    }
    StudyNav.round.addListener(_onRound);
    StudyNav.session.addListener(_onRound);
    StudyNav.mock.addListener(_onRound);
    StudyNav.jump.addListener(_onJump);
  }

  @override
  void dispose() {
    StudyNav.round.removeListener(_onRound);
    StudyNav.session.removeListener(_onRound);
    StudyNav.mock.removeListener(_onRound);
    StudyNav.jump.removeListener(_onJump);
    super.dispose();
  }

  void _onJump() {
    final to = StudyNav.jump.value;
    if (to == null || !mounted) return;
    if (_open != to.$1) _show(to.$1, tab: to.$2);
  }

  bool _back = false;
  final _reviewKey = GlobalKey();
  final _gradesKey = GlobalKey();

  void _onRound() {
    if (mounted) setState(() {});
  }

  void _show(String id, {String? tab}) {
    StudyNav.tab = tab;
    _back = true;
    openInside(id);
  }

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
    final plan = StudyNav.session.value;
    final mock = StudyNav.mock.value;
    return Stack(fit: StackFit.expand, children: [
      ExcludeFocus(
        excluding: !_free,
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
                    onBack: closeInside,
                    child: _SubjectPage(s: sub, from: leavesTo, onBack: closeInside),
                  ),
                ),
        ),
      ),
      _layer(plan, () => _StudySession(key: ObjectKey(plan), plan: plan!, onClose: _closeSession), _closeSession, covered: round != null || mock != null),
      _layer(mock, () => _MockExam(plan: mock!, onClose: _closeMock), _closeMock, covered: round != null),
      _layer(round, () => CardsSession(round: round!, onClose: _closeRound, more: () => StudyCards.more(round)), _closeRound),
    ]);
  }

  Widget _layer(Object? of, Widget Function() child, VoidCallback close, {bool covered = false}) => IgnorePointer(
        ignoring: of == null || covered,
        child: ExcludeFocus(
          excluding: of == null || covered,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 1),
            reverseDuration: reduceMotion ? Duration.zero : Mo.base,
            switchOutCurve: Mo.exit,
            child: of == null
                ? const SizedBox.expand()
                : OpenZoom(
                    key: ObjectKey(of),
                    child: BackLayer(
                      onBack: close,
                      child: ColoredBox(color: MediaQuery.sizeOf(context).width < 600 ? M.bg : C.s2, child: child()),
                    ),
                  ),
          ),
        ),
      );

  void _closeSession() => StudyNav.session.value = null;

  void _closeMock() => StudyNav.mock.value = null;

  bool get _free => StudyNav.free;

  Widget _enter(int i, Widget child) => _back ? child : Entrance(delay: Duration(milliseconds: 40 + i * 50), offset: 18, child: child);

  void _closeRound() => StudyNav.round.value = null;

  Widget _main(BuildContext context, Vault v, AppState st) {
    final grid = st.setting('studyGrid', true);
    final phone = _small(context);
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
    final picks = studyPicks(subs, cards, DateTime.now());
    final week = subs.fold<int>(0, (a, s) => a + studiedThisWeek(s, DateTime.now()));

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
              : LayoutBuilder(builder: (context, room) => EdgeFade(
                  bottom: 0,
                  child: SingleChildScrollView(
                    key: const PageStorageKey('studies'),
                    padding: EdgeInsets.fromLTRB(_sideOf(room.maxWidth), Sp.xs, _sideOf(room.maxWidth), phone ? MediaQuery.paddingOf(context).bottom + 120 : Sp.x3),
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
                            padding: const EdgeInsets.only(top: Sp.sm),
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
                      SizedBox(height: _inset(context)),
                      if (picks.isNotEmpty) ...[_enter(1, _StudyNow(picks: picks, onOpen: (s) => _show(s.id))), const SizedBox(height: Sp.lg)],
                      if (grid)
                        LayoutBuilder(
                          builder: (context, c) {
                            final fit = max(1, (c.maxWidth / 280).floor());
                            final n = subs.length + (subs.length < 4 && !touchUI(context) ? 1 : 0);
                            final cols = n >= 3 && fit >= 3 && c.maxWidth / n >= 270 ? n : (n == 4 && fit == 3 ? 2 : fit);
                            final items = <Widget>[
                              for (var i = 0; i < subs.length; i++)
                                _enter(2 + min(i, 8), _DropZone(s: subs[i], small: true, radius: phone ? M.radius : R.xl, enabled: _free, child: PostItTarget(place: 's:${subs[i].id}', r: phone ? M.radius : R.xl, mark: true, child: _SubjectCard(s: subs[i], onTap: () => _show(subs[i].id))))),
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
                        _SubjectList(subjects: subs, enabled: _free, onOpen: (x, {tab}) => _show(x.id, tab: tab)),
                      SizedBox(height: _gap(context)),
                      _SectionHead(tr('Weekly schedule', 'Horario de la semana')),
                      if (subs.any((x) => x.slots.isNotEmpty))
                        WeekSchedule(subjects: subs, onOpen: (x) => _show(x.id))
                      else
                        _Box(
                          child: Builder(builder: (context) {
                            final text = Text(tr('Add the class times for each subject and you\'ll see your Monday to Friday schedule here.', 'Pon las horas de clase de cada asignatura y aquí verás tu horario de lunes a viernes.'), style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.muted, height: 1.4));
                            final add = Btn(tr('Add times', 'Poner horas'), icon: Ic.clock, onTap: () => editSubject(context, subs.first));
                            return phone
                                ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [text, const SizedBox(height: Sp.md), add])
                                : Row(children: [Expanded(child: text), const SizedBox(width: Sp.lg), add]);
                          }),
                        ),
                      SizedBox(height: _gap(context)),
                      LayoutBuilder(
                        builder: (context, c) {
                          final examsBox = Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _SectionHead(tr('Upcoming exams', 'Próximos exámenes'), meta: exams.isEmpty ? null : '${exams.length}'),
                              _Box.list([
                                if (exams.isEmpty) _Empty(tr('No exams in sight', 'Sin exámenes a la vista')),
                                for (final (s, e) in exams.take(8)) PostItTarget(place: 'e:${e.id}', mark: true, child: _ExamRow(s: s, e: e, onTap: () => _show(s.id, tab: 'exams'))),
                              ]),
                            ],
                          );
                          final reviewBox = Column(
                            key: _reviewKey,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _SectionHead(tr('To review today', 'Para repasar hoy'), meta: review.isEmpty ? null : '${review.length}'),
                              _Box.list([
                                if (review.isEmpty && cards.isEmpty) _Empty(tr('Nothing to review today', 'Nada que repasar hoy')),
                                if (cards.isNotEmpty) _CardsRow(cards: cards),
                                for (final (s, t) in review.take(10)) _ReviewRow(s: s, t: t),
                              ]),
                            ],
                          );
                          if (c.maxWidth < 760) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [examsBox, SizedBox(height: _gap(context)), reviewBox]);
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [Expanded(flex: 3, child: examsBox), const SizedBox(width: Sp.lg), Expanded(flex: 2, child: reviewBox)],
                          );
                        },
                      ),
                      if (subs.any((s) => s.average != null)) ...[
                        SizedBox(height: _gap(context)),
                        KeyedSubtree(key: _gradesKey, child: _CourseGrades(subjects: subs, onOpen: (s) => _show(s.id, tab: 'exams'))),
                      ],
                    ]),
                  ),
                )),
        ),
      ],
    );
  }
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
        Icon(icon, size: 14, color: C.faint),
        const SizedBox(width: Sp.sm),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text2),
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: Sp.sm),
          Text(
            trailing!,
            style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.muted, fontFeatures: [FontFeature.tabularFigures()]),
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
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.2),
              ),
              const SizedBox(height: 2),
              Text(
                meta.isEmpty ? '${s.topics.length} ${s.topics.length == 1 ? tr('topic', 'tema') : tr('topics', 'temas')} · ${s.items.length} ${s.items.length == 1 ? 'material' : tr('materials', 'materiales')}' : meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: Fs.sm, color: kMuted),
              ),
            ],
          ),
        ),
        const SizedBox(width: Sp.md),
        _IconBadge(s, size: 38),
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
                SubjectCover(s: s, height: _small(context) ? 68 : 96, radius: 0),
              // El cuerpo: el nombre, y como protagonista la cuenta atrás del próximo examen; debajo el temario
              // en puntos (el mismo idioma que dentro) y una línea con la próxima clase o los repasos.
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.lg, Sp.lg, Sp.md),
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
                              _TopicDot(status: t.status.clamp(0, 3), color: pigment(Color(s.color)), size: 10),
                              const SizedBox(width: Sp.sm + 2),
                              Expanded(child: Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, height: 1.3, fontWeight: FontWeight.w500, color: t.status == 0 ? C.faint : C.text2))),
                            ]),
                          ),
                      const Spacer(),
                      if (ex == null)
                        Text(tr('No exams in sight', 'Sin exámenes a la vista'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.faint))
                      else
                        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                          Text(days! <= 0 ? tr('Today', 'Hoy') : '$days', style: TextStyle(fontSize: Fs.x3, height: 1, fontWeight: FontWeight.w700, letterSpacing: -1.2, color: C.text, fontFeatures: const [FontFeature.tabularFigures()])),
                          const SizedBox(width: Sp.sm),
                          Expanded(
                            child: Text(
                              '${days <= 0 ? '' : (days == 1 ? tr('day · ', 'día · ') : tr('days · ', 'días · '))}${ex.title.toLowerCase().contains(ex.kind.toLowerCase()) ? ex.title : '${Exam.label(ex.kind)} · ${ex.title}'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted),
                            ),
                          ),
                        ]),
                      const SizedBox(height: Sp.md),
                      Row(children: [
                        Expanded(
                          child: s.topics.isEmpty
                              ? Text(tr('No topics yet', 'Sin temas todavía'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.dim))
                              : ClipRect(
                                  child: SizedBox(
                                    height: 10,
                                    child: Row(children: [
                                      for (final t in s.topics.take(24)) ...[_TopicDot(status: t.status.clamp(0, 3), color: pigment(Color(s.color)), size: 10), const SizedBox(width: 4)],
                                    ]),
                                  ),
                                ),
                        ),
                        const SizedBox(width: Sp.sm),
                        Text('${(s.progress * 100).round()} %', style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.muted, fontFeatures: [FontFeature.tabularFigures()])),
                      ]),
                      const SizedBox(height: Sp.md),
                      Divider(height: 1, color: C.lineSoft),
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
      color: hover && !C.light ? C.s4 : _paper,
      borderRadius: BorderRadius.circular(MediaQuery.sizeOf(context).width < 600 ? M.radius : R.xl),
      border: Border.all(color: hover ? (C.light ? C.ghost : C.lineStrong) : C.line),
      boxShadow: C.light ? (hover ? Sh.float : kDepth) : null,
    ),
    child: child,
  );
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
    final c = pigment(Color(s.color));
    return _Line(
      onTap: onTap,
      builder: (h) => Row(
        children: [
          _DatePlate(e.date, color: c),
          const SizedBox(width: Sp.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w600, color: C.text, fontSize: Fs.md),
                ),
                Text(
                  '${s.name} · ${Exam.label(e.kind)}${e.weight == null ? '' : ' · ${e.weight!.round()} %'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: C.faint, fontWeight: FontWeight.w500, fontSize: Fs.xs),
                ),
              ],
            ),
          ),
          const SizedBox(width: Sp.sm),
          if (MediaQuery.sizeOf(context).width >= 600) Tooltip(message: tr('${(ready * 100).round()} % ready', '${(ready * 100).round()} % listo'), child: SizedBox(width: 90, height: 14, child: Center(child: DotTrack(ready, color: pigment(Color(s.color)), dot: 5)))),
          SizedBox(
            width: _small(context) ? null : 84,
            child: Text(
              _inDays(days),
              maxLines: 1,
              softWrap: false,
              textAlign: TextAlign.end,
              style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: days <= 7 ? _warn : C.muted, fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ),
        ],
      ),
    );
  }
}

class _DatePlate extends StatelessWidget {
  const _DatePlate(this.date, {required this.color, this.past = false});
  final DateTime date;
  final Color color;
  final bool past;

  @override
  Widget build(BuildContext context) => Container(
        width: 44,
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(vertical: Sp.xs),
        decoration: BoxDecoration(color: past ? (C.light ? C.s6 : C.s5) : _tint(color, .18), borderRadius: BorderRadius.circular(R.md)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
          Text(DateFormat('d', Lang.code).format(date), maxLines: 1, style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w700, height: 1.15, letterSpacing: -.3, color: past ? C.muted : C.text, fontFeatures: const [FontFeature.tabularFigures()])),
          Text(DateFormat('MMM', Lang.code).format(date).replaceAll('.', ''), maxLines: 1, style: TextStyle(fontWeight: FontWeight.w600, height: 1.2, fontSize: Fs.xxs, color: past ? C.dim : _label(color))),
        ]),
      );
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
    padding: EdgeInsets.symmetric(horizontal: _rowPad(context), vertical: Sp.xs + 2),
    child: Row(
      children: [
        inside
            ? _TopicDot(status: t.status.clamp(0, 3), color: pigment(Color(s.color)), size: 16)
            : SizedBox(width: 20, child: Icon(subjectIcon(s), size: 18, color: C.ink(pigment(Color(s.color))))),
        const SizedBox(width: Sp.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: C.text, fontWeight: FontWeight.w600, fontSize: Fs.md),
              ),
              Text(
                [
                  if (!inside) s.name,
                  tr('${topicStates[t.status].toLowerCase()} on ${DateFormat('MMM d', 'en').format(t.last!)}', '${topicStates[t.status].toLowerCase()} el ${DateFormat('d MMM', Lang.code).format(t.last!)}'),
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: C.faint, fontWeight: FontWeight.w500, fontSize: Fs.xs),
              ),
            ],
          ),
        ),
        const SizedBox(width: Sp.sm),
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
      padding: EdgeInsets.symmetric(horizontal: _rowPad(context), vertical: Sp.xs + 2),
      child: Row(children: [
        SizedBox(width: 20, child: Icon(Ic.cards, size: 18, color: C.text2)),
        const SizedBox(width: Sp.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(cards.length == 1 ? tr('1 card', '1 tarjeta') : tr('${cards.length} cards', '${cards.length} tarjetas'), style: TextStyle(color: C.text, fontWeight: FontWeight.w600, fontSize: Fs.md)),
            Text(names.take(3).join(', ') + (names.length > 3 ? '…' : ''), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.faint, fontWeight: FontWeight.w500, fontSize: Fs.xs)),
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
  final kept = {for (final i in s.items) if (i.kind == 'file') i.ref: v.blob(i.ref), for (final k in ['subject:${s.id}', 'frame:subject:${s.id}']) k: v.blob(k)};
  for (final k in kept.keys) {
    v.setBlob(k, null);
  }
  v.deleteSubject(s);
  Mocks.forget(s);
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
  var frame = PhotoFrame.of('subject:${draft.id}');
  Future<void> placeIt(BuildContext ctx, StateSetter set) => placePhoto(ctx, id: 'subject:${draft.id}', image: MemoryImage(b64Bytes(image!)), from: frame, height: 112, onDone: (f) {
        if (ctx.mounted) set(() => frame = f);
      });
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
          padding: const EdgeInsets.only(top: Sp.lg, bottom: Sp.sm),
          child: Text(
            t,
            style: TextStyle(fontSize: Fs.sm, color: C.muted, fontWeight: FontWeight.w600),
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
                padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.xl, Sp.xl, Sp.sm),
                child: Text(
                  s == null ? tr('New subject', 'Nueva asignatura') : tr('Edit subject', 'Editar asignatura'),
                  style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.4),
                ),
              ),
              Flexible(
                child: EdgeFade(top: 24, bottom: 32, child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.sm, Sp.xl, Sp.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        child: SizedBox(
                          width: double.infinity,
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
                                                            child: FramedPhoto(id: 'subject:${draft.id}', image: MemoryImage(b64Bytes(image!)), frame: frame, banner: true, radius: R.lg),
                                                          )
                                                        : SubjectCover(s: preview, height: 96, radius: 0),
                                                  ),
                                                ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.lg, Sp.lg + 38, Sp.lg),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            preview.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            [
                                              if (teacher.text.trim().isNotEmpty) teacher.text.trim(),
                                              if (room.text.trim().isNotEmpty) room.text.trim(),
                                            ].join(' · ').ifEmpty(tr('This is how it\'ll look in Studies', 'Así se verá en Estudios')),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.muted),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                Positioned(right: Sp.lg, top: 96 * v + Sp.lg, child: _IconBadge(preview, size: 38)),
                              ]),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: Sp.xl),
                      Field(controller: name, hint: tr('Name: Math, History…', 'Nombre: Matemáticas, Historia…'), autofocus: s == null, onChanged: (_) => set(() {})),
                      const SizedBox(height: Sp.sm),
                      Row(
                        children: [
                          Expanded(
                            child: Field(controller: teacher, hint: tr('Teacher', 'Profesor'), icon: Ic.student, onChanged: (_) => set(() {})),
                          ),
                          const SizedBox(width: Sp.sm),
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
                              raised: true,
                              on: image == null && draft.cover == i,
                              color: kText,
                              onTap: () => set(() {
                                draft.cover = i;
                                image = null;
                              }),
                            ),
                          Chip2(
                            tr('Upload image', 'Subir imagen'),
                            raised: true,
                            icon: Ic.imagePlus,
                            on: image != null,
                            color: kText,
                            onTap: () async {
                              final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
                              final b = r?.files.single.bytes;
                              if (b == null) return;
                              if (b.length > 6 * 1024 * 1024) {
                                if (ctx.mounted) toast(ctx, tr('The image is too large (6 MB max)', 'La imagen pesa demasiado (máximo 6 MB)'), bad: true);
                                return;
                              }
                              set(() {
                                image = base64Encode(b);
                                frame = PhotoFrame.center;
                              });
                              if (ctx.mounted) await placeIt(ctx, set);
                            },
                          ),
                          if (image != null) Chip2(tr('Reposition', 'Recolocar'), raised: true, icon: Ic.gallery, color: kText, onTap: () => placeIt(ctx, set)),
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
                                        draft.slots[i].end = min(24 * 60 - 1, max(v, draft.slots[i].start + 15));
                                      }
                                    });
                                  },
                                ),
                                if (start)
                                  Padding(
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
                          const SizedBox(width: Sp.md),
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
                )),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.md, Sp.xl, Sp.xl),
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
  PhotoFrame.save('subject:${target.id}', frame);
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
        color: on ? (C.light ? C.primary : C.picked) : C.fill,
        builder: (h) => SizedBox(width: d, height: d, child: Center(child: Text(label, style: TextStyle(fontSize: Fs.sm, height: 1.2, fontWeight: FontWeight.w600, color: on ? (C.light ? C.onPrimary : C.text) : (h ? C.text : C.muted))))),
      ),
    );
  }
}

class _SubjectPage extends StatefulWidget {
  const _SubjectPage({required this.s, this.from, required this.onBack});
  final Subject s;

  final Dest? from;
  final VoidCallback onBack;

  @override
  State<_SubjectPage> createState() => _SubjectPageState();
}

class _SubjectPageState extends State<_SubjectPage> {
  double _w = 1000;
  double _pageW = 1000;
  double get _px => _sideOf(_pageW);
  double get _pb => touchUI(context) ? 120 : Sp.x3;
  final _topicFocus = FocusNode();

  final _taskFocus = FocusNode();
  final _rowKeys = <String, GlobalKey>{};
  String? _dropTopic;
  int _dir = 1;
  FocusNode? _cardFocus;
  String? _cardTopic;

  static const _order = ['home', 'topics', 'cards', 'items', 'exams', 'tasks', 'ai', 'time'];

  String? _openTopicId;

  String? _peekKey;
  bool _peekWrite = false;
  StudyItem? _fresh;

  void go(String tab) {
    if (tab == _tab) {
      if (tab == 'topics' && _openTopicId != null) openTopic(null);
      return;
    }
    _dropFresh();
    setState(() {
      _peekKey = null;
      if (tab == 'topics') _openTopicId = StudyNav.topic = null;
      _dir = _order.indexOf(tab) > _order.indexOf(_tab) ? 1 : -1;
      _tab = StudyNav.at = tab;
    });
  }

  @override
  void initState() {
    super.initState();
    if (_tab.startsWith('topics ')) {
      _openTopicId = _tab.substring(7);
      _tab = 'topics';
    }
    StudyNav.at = _tab;
    StudyNav.topic = _openTopicId;
    StudyNav.tab = null;
    StudyNav.jump.addListener(_onJump);
    TiqoContext.show(this, _view);
    HardwareKeyboard.instance.addHandler(_key);
  }

  void _onJump() {
    final to = StudyNav.jump.value;
    if (to != null && to.$1 == s.id && mounted) go(to.$2);
  }

  TiqoView _view() => TiqoView(kind: 'subject', title: s.name, text: '${subjectContext(s)}${openedTopic == null ? '' : tr(' Looking at the topic ${openedTopic!.name}.', ' Está mirando el tema ${openedTopic!.name}.')}${_notesText(limit: 4000)}');

  void _fab() {
    switch (_tab) {
      case 'exams':
        _editExam(context, s);
      case 'items':
        final b = context.size ?? Size.zero;
        addMenu(Offset(b.width - 60, b.height - 60));
      case 'tasks':
        _taskFocus.requestFocus();
      case 'cards':
        _cardFocus?.requestFocus();
      default:
        if (openedTopic case final t?) {
          final b = context.size ?? Size.zero;
          addMenu(Offset(b.width - 60, b.height - 60), topicId: t.id);
          return;
        }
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
    if (_tab != 'home' && _small(context)) return 56;
    if (openedTopic != null) return 60;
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

  Subject get s => widget.s;
  void _save() => Vault.instance.saveSubject(s);

  void refresh(VoidCallback change) => setState(change);

  @override
  void dispose() {
    StudyNav.jump.removeListener(_onJump);
    HardwareKeyboard.instance.removeHandler(_key);
    if (_fresh != null) Vault.instance.whileClosing(_dropFresh);
    TiqoContext.hide(this);
    _topic.dispose();
    _topicFocus.dispose();
    _taskFocus.dispose();
    _task.dispose();
    _ask.dispose();
    super.dispose();
  }

  void _log(int min) {
    final k = dayKey(DateTime.now());
    s.log[k] = (s.log[k] ?? 0) + min;
    _save();
    toast(context, tr('+$min min of ${s.name}', '+$min min de ${s.name}'));
  }

  void study([Topic? topic]) => openStudy(s, topic: topic ?? studyPicks([s], const [], DateTime.now()).where((p) => p.topic != null).firstOrNull?.topic);

  String? _topicAt(Offset at) {
    if (openedTopic case final t?) return t.id;
    if (_tab != 'topics' && _tab != 'items') return null;
    for (final e in _rowKeys.entries) {
      if (e.key.startsWith('items:') != (_tab == 'items')) continue;
      final box = e.value.currentContext?.findRenderObject() as RenderBox?;
      if (box != null && box.attached && (box.localToGlobal(Offset.zero) & box.size).contains(at)) return e.key == 'items:' ? null : e.key.replaceFirst('items:', '');
    }
    return null;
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
      toast(context, tr('Add a topic first', 'Añade primero algún tema'), bad: true);
      return null;
    }
    final list = [...s.topics]..sort((a, b) => pendingFirst ? a.status.compareTo(b.status) : 0);
    final id = await menuAt(context, at, [for (final t in list.take(14)) MenuOpt(t.id, t.name, icon: Ic.listChecks)]);
    return id == null ? null : s.topics.firstWhere((t) => t.id == id);
  }

  void _ai(String prompt) => askTiqo(context, prompt: prompt, view: _view());

  @override
  Widget build(BuildContext context) {
    context.watch<Vault>();
    context.watch<AppState>();
    return LayoutBuilder(builder: (context, box) {
      _w = box.maxWidth;
      return _DropZone(
        s: s,
        enabled: StudyNav.free,
        topicAt: _topicAt,
        onTopic: (t) => setState(() => _dropTopic = t),
        onFiles: takeFiles,
        child: PostItTarget(place: 's:${s.id}', r: R.xl, child: _beside(context)),
      );
    });
  }

  Widget _page(BuildContext context) {
    final c = pigment(Color(s.color));
    final small = _small(context);
    final cls = s.nextClass(DateTime.now());
    final meta = [if (s.teacher.isNotEmpty) s.teacher, if (s.room.isNotEmpty) s.room, if (cls != null) tr('next class ${_days[cls.$2.day - 1]} ${_clock(cls.$2.start)}', 'próxima clase ${_days[cls.$2.day - 1].toLowerCase()} ${_clock(cls.$2.start)}')].join(' · ');
    final tabs = [('home', tr('Overview', 'Resumen')), ('topics', tr('Topics', 'Temas')), ('cards', tr('Cards', 'Tarjetas')), ('items', tr('Materials', 'Materiales')), ('exams', tr('Grades', 'Evaluación')), ('tasks', tr('Tasks', 'Tareas')), ('ai', touchUI(context) ? tr('AI', 'IA') : tr('Study with AI', 'Estudiar con IA')), ('time', tr('Time', 'Tiempo'))];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FabClaim(onTap: _fab),
        Padding(
          padding: small ? EdgeInsets.zero : EdgeInsets.fromLTRB(_px, Sp.lg, _px, 0),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              _Overhang(by: small ? TopRoom.of(context) : 0, child: ShaderMask(
                shaderCallback: (r) => _coverFade.createShader(r),
                blendMode: BlendMode.dstIn,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: _coverH(s) + 64),
                  duration: _dragH != null || reduceMotion ? Duration.zero : Mo.panel,
                  curve: Mo.settle,
                  builder: (_, h, _) => SubjectCover(key: const ValueKey('cover'), s: s, height: h + (small ? TopRoom.of(context) : 0), radius: small ? 0 : R.xl, squareBottom: true),
                ),
              )),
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
                left: small ? M.side : Sp.md,
                top: small ? Sp.sm : Sp.md,
                child: _GlassPill(photo: _subjectImage(s) != null, icon: Ic.chevronLeft, label: destIcons[widget.from]?.$2 ?? tr('Studies', 'Estudios'), onTap: widget.onBack),
              ),
              Positioned(
                right: small ? M.side : Sp.md,
                top: small ? Sp.sm : Sp.md,
                child: Builder(
                  builder: (bctx) => _GlassPill(
                    photo: _subjectImage(s) != null,
                    icon: Ic.ellipsis,
                    onTap: () async {
                      final b = bctx.findRenderObject() as RenderBox;
                      final r = await menuAt(bctx, b.localToGlobal(Offset(0, b.size.height + 4)), [
                        MenuOpt('focus', tr('Study now', 'Estudiar ahora'), icon: Ic.timer),
                        MenuOpt('ask', tr('Ask Tiqo', 'Pregúntale a Tiqo'), icon: Ic.chatAi),
                        MenuOpt('postit', tr('Add a sticky note', 'Pegar un post-it'), icon: Ic.stickyNote),
                        MenuOpt(15, tr('Log 15 min', 'Registrar 15 min'), icon: Ic.clock, divider: true),
                        MenuOpt(25, tr('Log 25 min', 'Registrar 25 min'), icon: Ic.clock),
                        MenuOpt(50, tr('Log 50 min', 'Registrar 50 min'), icon: Ic.clock),
                        MenuOpt(90, tr('Log 1 h 30 min', 'Registrar 1 h 30 min'), icon: Ic.clock),
                        MenuOpt('edit', tr('Edit subject', 'Editar asignatura'), icon: Ic.pencil, divider: true),
                        if (_subjectImage(s) != null) MenuOpt('place', tr('Reposition photo', 'Recolocar foto'), icon: Ic.gallery),
                        MenuOpt('delete', tr('Delete subject', 'Borrar asignatura'), icon: Ic.trash2, danger: true),
                      ]);
                      if (!mounted || r == null) return;
                      if (r is int) _log(r);
                      if (r == 'focus') study();
                      if (r == 'ask') askTiqo(this.context, view: _view());
                      if (r == 'postit') newPostIt(this.context, on: 's:${s.id}');
                      if (r == 'edit') editSubject(this.context, s);
                      if (r == 'place') reframePhoto(this.context, 'subject:${s.id}');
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
                left: small ? _px : 0,
                right: small ? _px : 0,
                bottom: 0,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    KeyedSubtree(key: const ValueKey('badge'), child: _IconBadge(s, size: Fs.x3 * 1.15, icon: 32)),
                    const SizedBox(width: Sp.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            s.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -1, height: 1.15),
                          ),
                          if (meta.isNotEmpty)
                            Text(
                              meta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted),
                            ),
                        ],
                      ),
                    ),
                    if (!small) ...[
                      const SizedBox(width: Sp.lg),
                      Btn(tr('Study now', 'Estudiar ahora'), icon: IcF.play, primary: true, pill: true, onTap: study),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Sp.xs),
        _Tabs(items: tabs, value: _tab, color: c, side: _px, onChanged: go),
        Expanded(
          child: EdgeFade(
            bottom: 0,
            child: AnimatedSwitcher(
              duration: reduceMotion ? Duration.zero : Mo.panel,
              reverseDuration: reduceMotion ? Duration.zero : const Duration(milliseconds: 90),
              switchInCurve: Mo.enter,
              switchOutCurve: Mo.exit,
              transitionBuilder: (c, a) => FadeTransition(opacity: a, child: AnimatedBuilder(animation: a, child: c, builder: (_, c) => Transform.translate(offset: Offset(a.status == AnimationStatus.reverse ? 0 : 28.0 * _dir * (1 - a.value), 0), child: c))),
              child: KeyedSubtree(
                key: ValueKey(_tab),
                child: switch (_tab) {
                  'topics' => _topics(c),
                  'items' => _items(),
                  'cards' => _CardsTab(this),
                  'exams' => _GradesTab(this),
                  'tasks' => _TasksTab(this),
                  'ai' => _aiTab(),
                  'time' => _TimeTab(this),
                  _ => _HomeTab(this),
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  EdgeInsets get _pad => EdgeInsets.fromLTRB(_px, Sp.lg, _px, _pb);

  Offset _below(BuildContext b) {
    final box = b.findRenderObject() as RenderBox;
    return box.localToGlobal(Offset(0, box.size.height + 4));
  }

  Widget _itemRow(StudyItem i, {bool showTopic = false, bool flush = false}) {
    Widget face(bool h) => _ItemFace(
          i,
          s: s,
          showTopic: showTopic,
          trailing: Opacity(
            opacity: h || touchUI(context) ? 1 : 0,
            child: Transform.translate(
              offset: const Offset(Sp.sm, 0),
              child: Builder(builder: (b) => IconBtn(Ic.ellipsis, size: touchUI(b) ? 40 : 28, iconSize: 16, tip: tr('Options', 'Opciones'), onTap: () => thingMenu(_Thing(i), _below(b)))),
            ),
          ),
        );
    return GestureDetector(
      onSecondaryTapUp: (d) => thingMenu(_Thing(i), d.globalPosition),
      child: flush ? _Bleed(onTap: () => _openItem(i), builder: face) : _Line(onTap: () => _openItem(i), builder: face),
    );
  }

  void _plan(Exam e) {
    final st = AppState.instance;
    final today = dateOnly(DateTime.now());
    final last = addDays(dateOnly(e.date), -1);
    final pending = s.topics.where((t) => (e.topicIds.isEmpty || e.topicIds.contains(t.id)) && t.status < 3).toList()..sort((a, b) => a.status.compareTo(b.status));
    if (pending.isEmpty || last.isBefore(today)) {
      toast(context, pending.isEmpty ? tr('Everything mastered for this exam', 'Todo dominado para este examen') : tr('The exam is too soon to spread out', 'El examen es demasiado pronto para repartir'), bad: true);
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

  Widget _tasksBox(List<Task> list, {bool dense = false, bool showDate = true, bool drag = false}) => _Box(
        padding: EdgeInsets.fromLTRB(_small(context) ? 0 : Sp.sm, _listPad(context), _small(context) ? 0 : Sp.sm, _listPad(context)),
        child: Column(children: [for (final t in list) TaskTile(key: ValueKey(t.id), task: t, dense: dense, showDate: showDate, draggable: drag, hideTag: _slug(s))]),
      );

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
            toast(context, tr('Link or create notes in Materials first', 'Enlaza o crea notas en Materiales primero'), bad: true);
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
      (
        Ic.chatAi,
        tr('I explain, you correct me', 'Yo te lo explico y tú me corriges'),
        tr('The best way to find the gaps', 'La mejor forma de ver qué falla'),
        (at) async {
          final t = await _pickTopic(at);
          if (t != null) _ai(tr('I am going to explain the topic "${t.name}" to you as if you knew nothing. Ask me one question at a time, and at the end tell me what I got wrong or left out.', 'Voy a explicarte el tema «${t.name}» como si no supieras nada. Pregúntame de una en una y, al final, dime qué he dicho mal o me he dejado.'));
        },
      ),
      (
        Ic.chartColumn,
        tr('Exercises, easy to hard', 'Ejercicios de menos a más'),
        tr('One at a time, with hints', 'De uno en uno y con pistas'),
        (at) async {
          final t = await _pickTopic(at);
          if (t != null) _ai(tr('Give me 5 exercises on "${t.name}", from easy to exam level. One at a time: wait for my answer and give me a hint before the solution.', 'Ponme 5 ejercicios de «${t.name}», de fácil a nivel de examen. De uno en uno: espera mi respuesta y dame una pista antes de la solución.'));
        },
      ),
      if (s.topics.length > 1)
        (
          Ic.link,
          tr('How the topics connect', 'Cómo se relacionan los temas'),
          tr('The subject at a glance', 'La asignatura de un vistazo'),
          (at) async {
            _ai(tr('Explain how these topics connect to each other, which one to learn first and why: ${s.topics.map((t) => t.name).take(20).join(', ')}.', 'Explícame cómo se relacionan estos temas entre sí, cuál conviene saber antes y por qué: ${s.topics.map((t) => t.name).take(20).join(', ')}.'));
          },
        ),
      (
        Ic.clock,
        tr('Ten-minute review', 'Repaso de diez minutos'),
        tr('Only what you know least', 'Solo lo que peor llevas'),
        (at) async {
          final weak = ([...s.topics]..sort((a, b) => a.status.compareTo(b.status))).take(3).map((t) => t.name).join(', ');
          _ai(tr('I have ten minutes. Give me the essentials of ${weak.isEmpty ? 'the subject' : weak}: what always comes up, the typical mistake and one quick question each.', 'Tengo diez minutos. Dame lo imprescindible de ${weak.isEmpty ? 'la asignatura' : weak}: lo que siempre cae, el error típico y una pregunta rápida de cada uno.'));
        },
      ),
    ];
    return ListView(
      padding: _pad,
      children: [
        Field(
          fill: pageFill(context),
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
        const SizedBox(height: Sp.md),
        _Box(
          padding: EdgeInsets.all(_listPad(context)),
          child: LayoutBuilder(builder: (context, c) {
            final w = c.maxWidth > 760 ? c.maxWidth / 2 : c.maxWidth;
            return Wrap(children: [for (final (icon, title, sub, run) in actions) SizedBox(width: w, child: Builder(builder: (b) => _AskRow(color: pigment(Color(s.color)), icon: icon, title: title, sub: sub, onTap: () => run(_below(b)))))]);
          }),
        ),
        Padding(
          padding: const EdgeInsets.only(top: Sp.md),
          child: Text(
            tr('Tiqo already knows your topics, how you\'re doing, your grades and when the exam is.', 'Tiqo ya sabe tus temas, cómo los llevas, tus notas y cuándo es el examen.'),
            style: TextStyle(color: C.faint, fontWeight: FontWeight.w500, fontSize: Fs.xs),
          ),
        ),
      ],
    );
  }
}

class _AskRow extends StatelessWidget {
  const _AskRow({required this.color, required this.icon, required this.title, required this.sub, required this.onTap});
  final Color color;
  final IconData icon;
  final String title;
  final String sub;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => _Line(
    onTap: onTap,
    v: Sp.md,
    builder: (h) => Row(children: [
      SizedBox(width: 24, height: 32, child: Icon(icon, size: 18, color: _label(color, .25))),
      const SizedBox(width: Sp.md),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text)),
          Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
        ]),
      ),
      AnimatedSlide(duration: Mo.fast, offset: Offset(h ? 0 : -.3, 0), child: AnimatedOpacity(duration: Mo.fast, opacity: h ? 1 : 0, child: Icon(Ic.chevronRight, size: 14, color: C.text2))),
    ]),
  );
}

extension _IfEmpty on String {
  String ifEmpty(String o) => isEmpty ? o : this;
}

class _TopicDot extends StatelessWidget {
  const _TopicDot({super.key, required this.status, required this.color, this.size = 14});
  final int status;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CustomPaint(painter: _TopicDotPainter(status, dotInk(color))));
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
        final p = Color.lerp(color, _paper, .25)!;
        canvas.drawCircle(c, r - .75, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = p);
        canvas.drawArc(Rect.fromCircle(center: c, radius: r - 2.5), pi / 2, pi, true, Paint()..color = p);
      case 2:
        canvas.drawCircle(c, r, Paint()..color = Color.lerp(color, _paper, .55)!);
      default:
        canvas.drawCircle(c, r, Paint()..color = color);
        if (r < 7) return;
        canvas.drawPath(
          Path()
            ..moveTo(c.dx - r * .4, c.dy + r * .02)
            ..lineTo(c.dx - r * .1, c.dy + r * .32)
            ..lineTo(c.dx + r * .42, c.dy - r * .28),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = max(1.4, r * .2)
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = onAccent(color),
        );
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
      return Text(tr('Add the syllabus topics to see how ready you are.', 'Añade los temas del temario para ver cómo vas.'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint));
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
