import '../../logic/voice.dart' show saveVoice, voiceBlock;
import '../voice/voice_ui.dart' show recordVoice;
import '../pickers.dart';
import '../../mobile/m_kit.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:file_picker/file_picker.dart';

import 'package:flutter/material.dart';
import 'package:solar_icons/solar_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/back_layer.dart';
import '../../app/icons.dart';
import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart' show addDays;
import '../../data/vault.dart';
import '../../logic/nlp.dart' show parseQuick;
import '../common.dart';
import 'md_extras.dart';
import 'package:share_plus/share_plus.dart';
import '../masonry.dart';
import '../kit.dart';
import '../photo_frame.dart';
import '../motion/motion.dart' show GrowIn, markOrigin, spotOf;
import '../postits/postits.dart';
import 'graph_view.dart';
import 'caret_taps.dart';
import 'slash_menu.dart';
import '../../logic/note_refs.dart' show RefForm, RefName, onlyRefs, plainRefs, refBlock, refLink, refRe;
import 'look_picker.dart';
import 'read_paper.dart';
import 'note_refs.dart' show formsOf;
import 'ref_things.dart';
import '../../logic/note_table.dart' show tableTab;
import 'note_embeds.dart';
import 'note_columns.dart' show rawBlock, toggledCheck;
import '../../app/tree_lines.dart';
import 'note_flow.dart';
import '../../logic/note_columns.dart' show besideAbove, placeSnippet;
import 'note_history.dart';
import 'note_outline.dart';
import '../../logic/note_templates.dart';
import '../../logic/note_gaps.dart';
import 'marker_layer.dart';
import 'note_md.dart';
import 'note_move.dart';
import 'note_face.dart';
import '../../logic/emojis.dart';
import '../../logic/note_inks.dart';
import '../voice/read_aloud.dart';
import '../voice/speech.dart' show TiqoVoice;
import 'emoji_panel.dart';
import 'ink_bar.dart';
import 'note_paint.dart';
import 'note_pdf.dart';
import '../../logic/note_blocks.dart';
import '../dots.dart';
import '../library/library_view.dart' show editBook;
import '../library/book_blocks.dart' show shelfBooks;
import '../database/db_view.dart' show newDatabase;
import '../tasks/task_tile.dart' show StepDots;
import '../../logic/tiqo_context.dart';
import '../../logic/plain.dart';
import '../ai/ask_tiqo.dart';
import '../ai/tiqo_views.dart';
import '../../app/rail.dart' show PanelRow, PanelTop;
import '../../logic/note_html.dart';
import '../icon_catalog.dart' show solarAll;
import '../../app/lang.dart';

class NoteNav extends ChangeNotifier {
  NoteNav._() {
    Nav.instance.addListener(() {
      if (Nav.instance.dest != Dest.notes) _listSeen = false;
    });
  }
  static final instance = NoteNav._();
  bool _listSeen = false;
  bool _direct = false;

  void seenList() => _listSeen = true;

  void close() {
    if (_direct && Nav.instance.canBack) {
      _direct = false;
      open = null;
      Nav.instance.back();
      notifyListeners();
      return;
    }
    filter(folder: folder, tag: tag);
  }
  String? open;
  String mode = 'split';
  String? folder;
  String? tag;

  String? lastNote;
  String? fresh;

  final insert = ValueNotifier<String?>(null);

  final steps = ValueNotifier<NoteSteps?>(null);

  final jump = ValueNotifier<Heading?>(null);

  void openNote(String? id) {
    _direct = id != null && (Nav.instance.dest != Dest.notes || !_listSeen || (_direct && open != null));
    open = id;
    if (id != null) lastNote = id;
    if (id != null && mode == 'graph') mode = 'split';
    if (id != null && !Nav.instance.wide) {
      // En el móvil una nota con texto se abre para leer; una vacía o recién creada, para escribir.
      final body = Vault.instance.notes[id]?.body.trim() ?? '';
      mode = id != fresh && body.isNotEmpty ? 'read' : 'edit';
    }
    notifyListeners();
  }

  void setMode(String m) {
    mode = m;
    notifyListeners();
  }

  void filter({String? folder, String? tag}) {
    this.folder = folder;
    this.tag = tag;
    open = null;
    if (mode == 'graph') mode = 'split';
    notifyListeners();
  }
}

List<List<Color>> get coverGradients => [
  for (final (a, dark, light) in _covers) [a, C.light ? light : dark],
];

const _covers = [
  (Dk.blue, Color(0xFF2D2F3D), Color(0xFFE3ECFB)),
  (Dk.slate, Color(0xFF2F3033), Color(0xFFECEEF2)),
  (Dk.rose, Color(0xFF382F31), Color(0xFFFBE6EC)),
  (Dk.red, Color(0xFF3B2D28), Color(0xFFFBE8E4)),
  (Dk.sand, Color(0xFF392F28), Color(0xFFFBEDDC)),
  (Dk.amber, Color(0xFF3A3426), Color(0xFFFBF3D9)),
  (Dk.green, Color(0xFF33352E), Color(0xFFE3F5E6)),
  (Dk.teal, Color(0xFF2D3532), Color(0xFFDFF4F1)),
];

const customCoverBase = 1000;

List<Color> coverColors(int index) {
  if (index >= customCoverBase) {
    final h = (index - customCoverBase) % 360.0;
    return [HSVColor.fromAHSV(1, h, .78, 1).toColor(), C.light ? HSVColor.fromAHSV(1, h, .1, .98).toColor() : HSVColor.fromAHSV(1, h, .25, .22).toColor()];
  }
  return coverGradients[index % coverGradients.length];
}

final _coverCache = <String, Uint8List>{};

Uint8List? coverImage(Note n) {
  final b = Vault.instance.blob('cover:${n.id}');
  if (b == null) return null;
  return _coverCache.putIfAbsent('${n.id}:${b.length}:${b.hashCode}', () => base64Decode(b));
}

Widget noteCover(Note n, {double height = 90, double r = 16, bool placeholder = true, bool banner = false}) {
  final img = coverImage(n);
  if (img != null) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: SqClip(r: r, child: FramedPhoto(id: 'cover:${n.id}', image: MemoryImage(img), banner: banner, radius: r)),
    );
  }
  if (n.cover < 0) {
    return placeholder ? SizedBox(height: height, child: DecoratedBox(decoration: sqBox(color: C.fill, r: r))) : const SizedBox.shrink();
  }
  return NoteCover(index: n.cover, height: height, r: r);
}

Future<void> pickCover(BuildContext context, Note n) => showSqDialog(
  context,
  width: 440,
  builder: (ctx) {
    final v = Vault.instance;
    void set(int i) {
      v.setBlob('cover:${n.id}', null);
      v.updateNote(n, (x) => x.cover = i);
      Navigator.pop(ctx);
    }

    return Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(tr('Cover', 'Portada'), style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: kText, letterSpacing: -.3)),
          const SizedBox(height: 4),
          Text(tr('Choose a gradient, your own color or upload an image.', 'Elige un degradado, tu propio color o sube una imagen tuya.'), style: TextStyle(color: kMuted, fontSize: Fs.sm)),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, c) {
              final w = (c.maxWidth - 3 * 8) / 4;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < coverGradients.length; i++)
                    Hover(
                      onTap: () => set(i),
                      r: 10,
                      builder: (h) => Container(
                        width: w,
                        height: 52,
                        foregroundDecoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: n.cover == i && coverImage(n) == null ? C.text2 : (h ? C.lineStrong : Colors.transparent),
                            width: 1.5,
                          ),
                        ),
                        child: NoteCover(index: i, height: 52, r: 10),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          StatefulBuilder(builder: (ctx2, setL) {
            var hue = n.cover >= customCoverBase ? (n.cover - customCoverBase).toDouble() : 210.0;
            return StatefulBuilder(builder: (ctx3, setH) {
              return Row(children: [
                SizedBox(width: 64, child: NoteCover(index: customCoverBase + hue.round(), height: 36, r: 8)),
                const SizedBox(width: Sp.md),
                Expanded(
                  child: SizedBox(
                    height: 28,
                    child: LayoutBuilder(builder: (context, c) {
                      void at(double x) => setH(() => hue = (x / c.maxWidth * 359).clamp(0, 359));
                      return GestureDetector(
                        onTapDown: (d) => at(d.localPosition.dx),
                        onHorizontalDragUpdate: (d) => at(d.localPosition.dx),
                        child: Stack(alignment: Alignment.centerLeft, children: [
                          Container(
                            height: 12,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              gradient: LinearGradient(colors: [for (var h = 0; h <= 360; h += 30) HSVColor.fromAHSV(1, h % 360.0, .78, 1).toColor()]),
                            ),
                          ),
                          Positioned(
                            left: (hue / 359 * c.maxWidth - 9).clamp(0, c.maxWidth - 18),
                            child: Container(
                              width: 18,
                              height: 18,
                              decoration: BoxDecoration(
                                color: HSVColor.fromAHSV(1, hue, .78, 1).toColor(),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2.5),
                                boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 6)],
                              ),
                            ),
                          ),
                        ]),
                      );
                    }),
                  ),
                ),
                const SizedBox(width: Sp.md),
                Btn(tr('Use', 'Usar'), dense: true, onTap: () => set(customCoverBase + hue.round())),
              ]);
            });
          }),
          const SizedBox(height: 18),
          Row(
            children: [
              Btn(
                tr('Upload image', 'Subir imagen'),
                icon: Ic.imagePlus,
                onTap: () async {
                  final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
                  final b = r?.files.single.bytes;
                  if (b == null) return;
                  if (b.length > 6 * 1024 * 1024) {
                    if (ctx.mounted) toast(ctx, tr('The image is too large (6 MB max)', 'La imagen pesa demasiado (máximo 6 MB)'), bad: true);
                    return;
                  }
                  v.setBlob('cover:${n.id}', base64Encode(b));
                  v.updateNote(n, (x) => x.cover = x.cover < 0 ? 0 : x.cover);
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (context.mounted) await reframePhoto(context, 'cover:${n.id}');
                },
              ),
              const SizedBox(width: 8),
              Btn(tr('No cover', 'Sin portada'), icon: Ic.x, ghost: true, onTap: () => set(-1)),
            ],
          ),
        ],
      ),
    );
  },
);

class NoteCover extends StatelessWidget {
  const NoteCover({super.key, required this.index, this.height = 90, this.r = 16});
  final int index;
  final double height;
  final double r;

  @override
  Widget build(BuildContext context) {
    final g = coverColors(index);
    return SizedBox(
      height: height,
      child: SqClip(
        r: r,
        child: CustomPaint(painter: _CoverPainter(g, index), size: Size.infinite),
      ),
    );
  }
}

class _CoverPainter extends CustomPainter {
  _CoverPainter(this.g, this.seed);
  final List<Color> g;
  final int seed;
  final light = C.light;

  @override
  void paint(Canvas canvas, Size s) {
    final rect = Offset.zero & s;
    canvas.drawRect(rect, Paint()..shader = LinearGradient(colors: g, begin: Alignment.topLeft, end: Alignment.bottomRight).createShader(rect));
    final rnd = Random(seed * 7 + 3);
    final cx = s.width * (.2 + rnd.nextDouble() * .6), cy = s.height * (.3 + rnd.nextDouble() * .5);
    const cell = 7.0;
    final p = Paint()..color = light ? Colors.white.withValues(alpha: .5) : Colors.black.withValues(alpha: .38);
    for (var y = cell / 2; y < s.height; y += cell) {
      for (var x = cell / 2; x < s.width; x += cell) {
        final d = sqrt(pow(x - cx, 2) + pow((y - cy) * 1.6, 2)) / max(s.width, 1);
        final r = (cell * .5) * (.25 + d * 1.4).clamp(.15, 1.0);
        canvas.drawCircle(Offset(x, y), r, p);
      }
    }
  }

  @override
  bool shouldRepaint(_CoverPainter o) => o.seed != seed || o.g.first != g.first || o.light != light;
}

class NotesView extends StatefulWidget {
  const NotesView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  State<NotesView> createState() => _NotesViewState();
}

class _NotesViewState extends State<NotesView> {
  final _listKey = GlobalKey();
  String _q = '';

  int _sig = -1;
  List<Note> _sorted = const [];

  List<Note> _sortedNotes(Vault v) {
    var sig = v.notes.length;
    for (final n in v.notes.values) {
      sig = (sig * 31 + n.updated.microsecondsSinceEpoch + (n.pinned ? 1 : 0)) & 0x3fffffffffff;
    }
    if (sig != _sig) {
      _sig = sig;
      _sorted = v.notes.values.toList()
        ..sort((a, b) => a.pinned != b.pinned ? (a.pinned ? -1 : 1) : b.updated.compareTo(a.updated));
    }
    return _sorted;
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final nn = context.watch<NoteNav>();
    final note = nn.open == null ? null : v.notes[nn.open];
    if (note == null) nn.seenList();
    if (nn.mode == 'graph') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _TopBar(note: note, onMenu: widget.onMenu),
          Expanded(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: Mo.panel,
              curve: Mo.settle,
              builder: (_, t, child) => Opacity(opacity: t.clamp(0, 1), child: Transform.scale(scale: .97 + .03 * t, child: child)),
              child: Padding(padding: EdgeInsets.fromLTRB(pageSide(context) - (Nav.instance.wide ? 8 : 0), 0, pageSide(context) - (Nav.instance.wide ? 8 : 0), 14), child: const NoteGraph()),
            ),
          ),
        ],
      );
    }
    if (note == null && MediaQuery.sizeOf(context).width < 600) {
      return _MNotes(key: _listKey, notes: _sortedNotes(v), onMenu: widget.onMenu);
    }
    if (note == null) {
      var list = _sortedNotes(v);
      if (nn.folder != null) list = list.where((n) => n.folder == nn.folder).toList();
      if (nn.tag != null) list = list.where((n) => n.tags.contains(nn.tag)).toList();
      if (_q.isNotEmpty) {
        final q = plain(_q.trim());
        list = list.where((n) => plain(n.title).contains(q) || plain(n.body).contains(q)).toList();
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHead(
            title: nn.folder ?? (nn.tag != null ? '#${nn.tag}' : (MediaQuery.sizeOf(context).width < 600 ? tr('Notes', 'Notas') : tr('Vault', 'Bóveda'))),
            sub: tr('${v.notes.length} notes · ${v.folders.length} folders', '${v.notes.length} notas · ${v.folders.length} carpetas'),
            onMenu: widget.onMenu,
            actions: [
              SizedBox(
                width: 220,
                child: Field(hint: tr('Search notes', 'Buscar en notas'), icon: Ic.search, dense: true, onChanged: (t) => setState(() => _q = t)),
              ),
              const SizedBox(width: 8),
              Btn(tr('Graph', 'Grafo'), icon: Ic.graph, onTap: () => nn.setMode('graph')),
              const SizedBox(width: 8),
              IconBtn(Ic.upload, tip: tr('Import .md', 'Importar .md'), onTap: () => importNotesMd(context, folder: nn.folder ?? '')),
              const SizedBox(width: 8),
              Btn(tr('New note', 'Nueva nota'), icon: Ic.plus, primary: true, onTap: () => nn.openNote(v.newNote(folder: nn.folder ?? '').id)),
            ],
          ),
          Expanded(
            child: list.isEmpty
                ? EmptyState(
                    icon: _q.isNotEmpty ? Ic.search : Ic.notebook,
                    title: _q.isNotEmpty ? tr('Nothing for "$_q"', 'Nada con «$_q»') : tr('No notes here yet', 'Aún no hay notas aquí'),
                    subtitle: _q.isNotEmpty ? tr('Try another word', 'Prueba con otra palabra') : tr('Give it a title and keep writing.', 'Ponle un título y sigue escribiendo.'),
                    action: _q.isNotEmpty ? null : Btn(tr('New note', 'Nueva nota'), icon: Ic.plus, onTap: () => nn.openNote(v.newNote(folder: nn.folder ?? '').id)),
                  )
                : LayoutBuilder(
                    builder: (context, c) {
                      final cols = max(1, (c.maxWidth / 290).floor());
                      final side = pageSide(context);
                      final covers = list.any((n) => n.cover >= 0 || coverImage(n) != null);
                      // Mosaico: cada tarjeta mide lo que su nota, así una nota corta no deja un hueco vacío.
                      // Con bóvedas enormes se vuelve a la rejilla perezosa para no montar miles de tarjetas a la vez.
                      if (list.length <= 300) {
                        return SingleChildScrollView(
                          padding: EdgeInsets.fromLTRB(side, 0, side, 40),
                          child: Masonry(
                            cols: cols,
                            gap: 14,
                            children: [
                              for (var i = 0; i < list.length; i++)
                                Entrance(
                                  key: ValueKey(list[i].id),
                                  delay: Duration(milliseconds: min(i, 12) * 30),
                                  child: NoteCard(note: list[i], flow: true),
                                ),
                            ],
                          ),
                        );
                      }
                      return GridView.builder(
                        padding: EdgeInsets.fromLTRB(side, 0, side, 40),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cols,
                          mainAxisSpacing: 14,
                          crossAxisSpacing: 14,
                          mainAxisExtent: covers ? 226 : 160,
                        ),
                        itemCount: list.length,
                        itemBuilder: (_, i) => Entrance(
                          delay: Duration(milliseconds: min(i, 12) * 30),
                          child: NoteCard(note: list[i]),
                        ),
                      );
                    },
                  ),
          ),
        ],
      );
    }
    return BackLayer(
      onBack: nn.close,
      child: GrowIn(
      under: MediaQuery.sizeOf(context).width < 600 ? _MNotes(key: _listKey, notes: _sortedNotes(v), onMenu: widget.onMenu) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _TopBar(note: note, onMenu: widget.onMenu),
          Expanded(
            child: _NoteBody(key: ValueKey(note.id), note: note),
          ),
        ],
      )),
    );
  }
}

class _MNotes extends StatefulWidget {
  const _MNotes({super.key, required this.notes, this.onMenu});
  final List<Note> notes;
  final VoidCallback? onMenu;

  @override
  State<_MNotes> createState() => _MNotesState();
}

class _MNotesState extends State<_MNotes> {
  String _q = '';
  bool _search = false;

  @override
  Widget build(BuildContext context) {
    final v = Vault.instance;
    final nn = NoteNav.instance;
    var list = widget.notes;
    if (nn.folder != null) list = list.where((n) => n.folder == nn.folder).toList();
    if (nn.tag != null) list = list.where((n) => n.tags.contains(nn.tag)).toList();
    if (_q.isNotEmpty) {
      final q = plain(_q.trim());
      list = list.where((n) => plain(n.title).contains(q) || plain(n.body).contains(q)).toList();
    }
    final pinned = list.where((n) => n.pinned).toList();
    final rest = list.where((n) => !n.pinned).toList();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    String bucket(DateTime d) {
      final day = DateTime(d.year, d.month, d.day);
      if (day == today) return tr('Today', 'Hoy');
      if (day == addDays(today, -1)) return tr('Yesterday', 'Ayer');
      if (today.difference(day).inDays < 7) return tr('This week', 'Esta semana');
      if (d.year == now.year && d.month == now.month) return tr('This month', 'Este mes');
      return d.year == now.year ? toBeginningOfSentenceCase(DateFormat('MMMM', Lang.code).format(d)) : '${d.year}';
    }

    final groups = <String, List<Note>>{};
    for (final n in rest) {
      groups.putIfAbsent(bucket(n.updated), () => []).add(n);
    }
    final folders = v.folders;
    final title = nn.folder ?? (nn.tag != null ? '#${nn.tag}' : tr('Notes', 'Notas'));
    final pad = MediaQuery.paddingOf(context);
    void create() {
      final id = v.newNote(folder: nn.folder ?? '').id;
      nn.fresh = id;
      if (nn.mode == 'read') nn.mode = 'edit';
      nn.openNote(id);
    }

    Future<void> addFolder(String parent) async {
      final path = await newNoteFolder(context, parent);
      if (path != null) nn.filter(folder: path);
    }

    return ColoredBox(
      color: M.bg,
      child: EdgeFade(child: ListView(
        padding: EdgeInsets.fromLTRB(M.side, M.top, M.side, pad.bottom + Sp.xl),
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            MenuDots(onTap: widget.onMenu),
            const SizedBox(width: Sp.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [const SizedBox(height: M.titleNudge), 
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, letterSpacing: -1, height: 1.1, color: C.text)),
                const SizedBox(height: 2),
                MCount(list.length == 1 ? tr('1 note', '1 nota') : tr('${list.length} notes', '${list.length} notas'), style: TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500)),
              ]),
            ),
            MRound(_search ? Ic.x : Ic.search, tip: tr('Search', 'Buscar'), onTap: () => setState(() {
                  _search = !_search;
                  if (!_search) _q = '';
                })),
            FabClaim(onTap: create),
            const SizedBox(width: 6),
            Builder(builder: (bc) => MRound(Ic.ellipsis, tip: tr('More', 'Más'), onTap: () async {
                  final box = bc.findRenderObject() as RenderBox;
                  final r = await menuAt<String>(bc, box.localToGlobal(Offset(0, box.size.height + 6)), [
                    MenuOpt('daily', tr('Today\'s note', 'Nota de hoy'), icon: Ic.sunrise),
                    MenuOpt('folder', tr('New folder', 'Nueva carpeta'), icon: Ic.folder),
                    MenuOpt('graph', tr('See the graph', 'Ver el grafo'), icon: Ic.graph),
                    MenuOpt('import', tr('Import .md', 'Importar .md'), icon: Ic.upload),
                  ]);
                  if (!context.mounted) return;
                  if (r == 'daily') openDailyNote();
                  if (r == 'folder') addFolder(nn.folder ?? '');
                  if (r == 'graph') nn.setMode('graph');
                  if (r == 'import') importNotesMd(context, folder: nn.folder ?? '');
                })),
          ]),
          AnimatedSize(
            duration: MMo.enter,
            curve: MMo.ease,
            alignment: Alignment.topCenter,
            child: _search
                ? Padding(
                    padding: const EdgeInsets.only(top: Sp.md),
                    child: Field(autofocus: true, hint: tr('Search notes', 'Buscar en notas'), icon: Ic.search, onChanged: (t) => setState(() => _q = t)),
                  )
                : const SizedBox(width: double.infinity),
          ),
          if (folders.isNotEmpty) ...[
            const SizedBox(height: Sp.md),
            SizedBox(
              height: 36,
              child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, children: [
                _FolderChip(label: tr('All', 'Todas'), on: nn.folder == null && nn.tag == null, onTap: () => nn.filter()),
                for (final f in folders) _FolderChip(label: f, icon: IcF.folder, tint: folderColor(f), on: nn.folder == f, onTap: () => nn.filter(folder: nn.folder == f ? null : f), onLongPress: (at) => noteFolderMenu(context, f, at, onNote: () {
                        nn.filter(folder: f);
                        create();
                      }, onFolder: () => addFolder(f))),
              ]),
            ),
          ],
          if (list.isEmpty) ...[
            const SizedBox(height: 60),
            EmptyState(
              icon: _q.isNotEmpty ? Ic.search : Ic.notebook,
              title: _q.isNotEmpty ? tr('Nothing for "$_q"', 'Nada con «$_q»') : tr('No notes here yet', 'Aún no hay notas aquí'),
              subtitle: _q.isNotEmpty ? tr('Try another word', 'Prueba con otra palabra') : tr('Give it a title and keep writing.', 'Ponle un título y sigue escribiendo.'),
              action: _q.isNotEmpty ? null : Btn(tr('New note', 'Nueva nota'), icon: Ic.plus, onTap: create),
            ),
          ],
          if (pinned.isNotEmpty) ...[
            MLabel(tr('Pinned', 'Fijadas')),
            LayoutBuilder(builder: (context, c) {
              final w = (c.maxWidth - 10) / 2;
              return Wrap(spacing: 10, runSpacing: 10, children: [
                for (final n in pinned) SizedBox(width: pinned.length == 1 ? c.maxWidth : w, child: _MPinned(note: n)),
              ]);
            }),
          ],
          for (final g in groups.entries) ...[
            MLabel(g.key, count: g.value.length),
            MGroup(inset: Sp.lg, children: [for (final n in g.value) _MNoteRow(key: ValueKey(n.id), note: n)]),
          ],
        ],
      )),
    );
  }
}

class _FolderChip extends StatelessWidget {
  const _FolderChip({required this.label, required this.on, required this.onTap, this.icon, this.tint, this.onLongPress});
  final Color? tint;
  final String label;
  final bool on;
  final IconData? icon;
  final VoidCallback onTap;
  final void Function(Offset at)? onLongPress;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: MPress(
          onTap: onTap,
          onLongPress: onLongPress == null
              ? null
              : () {
                  final box = context.findRenderObject() as RenderBox;
                  onLongPress!(box.localToGlobal(Offset(0, box.size.height + 6)));
                },
          haptic: true,
          radius: 18,
          scale: .95,
          child: AnimatedContainer(
            duration: MMo.base,
            curve: MMo.ease,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: on ? C.picked : M.card, borderRadius: BorderRadius.circular(18)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[Icon(icon, size: 14, color: tint ?? (on ? C.text : C.faint)), const SizedBox(width: 6)],
              Text(label, maxLines: 1, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: on ? C.text : C.text2)),
            ]),
          ),
        ),
      );
}

class _MNoteRow extends StatelessWidget {
  const _MNoteRow({super.key, required this.note});
  final Note note;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final u = note.updated;
    final sameDay = u.year == now.year && u.month == now.month && u.day == now.day;
    final when = sameDay ? fmtTime(u) : DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(u);
    final snip = noteGist(note);
    return GestureDetector(
      onLongPressStart: (d) => NoteCard(note: note)._menu(context, d.globalPosition),
      child: MPress(
        onTap: () {
          markOrigin(spotOf(context));
          NoteNav.instance.openNote(note.id);
        },
        scale: 1,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Sp.lg, 12, Sp.lg, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text(note.title.isEmpty ? tr('Untitled', 'Sin título') : note.title,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: C.text)),
              ),
              const SizedBox(width: Sp.sm),
              Text(when, style: TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
            ]),
            const SizedBox(height: 3),
            Row(children: [
              if (note.folder.isNotEmpty && NoteNav.instance.folder == null) ...[
                Container(width: 7, height: 7, decoration: BoxDecoration(color: folderColor(note.folder), shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Text(note.folder.split('/').last, maxLines: 1, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.muted, height: 1.3)),
                const SizedBox(width: Sp.sm),
              ],
              Expanded(child: Text(snip.isEmpty ? tr('Blank page', 'En blanco') : snip, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, color: snip.isEmpty ? C.dim : C.faint, height: 1.3))),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _MPinned extends StatelessWidget {
  const _MPinned({required this.note});
  final Note note;

  @override
  Widget build(BuildContext context) {
    final snip = noteGist(note);
    return GestureDetector(
      onLongPressStart: (d) => NoteCard(note: note)._menu(context, d.globalPosition),
      child: MCard(
        onTap: () {
          markOrigin(spotOf(context));
          NoteNav.instance.openNote(note.id);
        },
        padding: const EdgeInsets.all(8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          noteCover(note, height: 56, r: 14, placeholder: false),
          Padding(
            padding: EdgeInsets.fromLTRB(6, note.cover < 0 && coverImage(note) == null ? 4 : 10, 6, 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(note.title.isEmpty ? tr('Untitled', 'Sin título') : note.title,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: C.text)),
              const SizedBox(height: 2),
              Text(snip.isEmpty ? tr('Blank page', 'En blanco') : snip, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, color: C.faint, height: 1.3)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class NoteCard extends StatelessWidget {
  const NoteCard({super.key, required this.note, this.flow = false});
  final Note note;

  /// En el mosaico la tarjeta toma la altura de su contenido; en la rejilla, la de la celda.
  final bool flow;

  @override
  Widget build(BuildContext context) {
    final links = note.links.length;
    final color = folderColor(note.folder);
    final lines = faceLines(note.id, note.body);
    final todos = lines.where((l) => l.kind == FaceKind.todo || l.kind == FaceKind.done).length;
    final done = lines.where((l) => l.kind == FaceKind.done).length;
    final onlyLinks = lines.isNotEmpty && lines.every((l) => l.kind == FaceKind.link);
    final covered = coverImage(note) != null || note.cover >= 0;
    final tags = note.tags.toSet().take(2).toList();
    final small = TextStyle(fontSize: Fs.xs, height: 1.3, color: C.faint, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()]);
    final face = NoteFace(id: note.id, body: note.body, max: covered ? 3 : 7);
    return GestureDetector(
      onSecondaryTapUp: (d) => _menu(context, d.globalPosition),
      onLongPressStart: (d) => _menu(context, d.globalPosition),
      child: Hover(
        onTap: () {
          NoteNav.instance.openNote(note.id);
          // Desde fuera de la Bóveda (Inicio), además hay que ir a ella.
          if (Nav.instance.dest != Dest.notes) Nav.instance.go(Dest.notes);
        },
        r: R.lg,
        color: Color.alphaBlend(tintBg(color, .045), C.s3),
        hoverColor: tintBg(color, .06),
        padding: const EdgeInsets.all(Sp.lg),
        builder: (h) => Column(
          mainAxisSize: flow ? MainAxisSize.min : MainAxisSize.max,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (covered) Padding(padding: const EdgeInsets.only(bottom: Sp.md), child: noteCover(note, height: 92, r: R.sm, placeholder: false)),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Text(note.title.isEmpty ? tr('Untitled', 'Sin título') : note.title,
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.base, height: 1.3, fontWeight: FontWeight.w600, letterSpacing: -.2, color: C.text)),
              ),
              if (note.pinned) Padding(padding: EdgeInsets.only(left: Sp.sm, top: 3), child: Icon(IcF.pin, size: 13, color: C.amber)),
            ]),
            const SizedBox(height: Sp.sm - 2),
            if (flow) face else Expanded(child: IgnorePointer(child: EdgeFade(top: 0, bottom: 28, child: ListView(padding: EdgeInsets.zero, physics: const NeverScrollableScrollPhysics(), children: [face])))),
            if (tags.isNotEmpty && flow) ...[
              const SizedBox(height: Sp.md),
              Text(tags.map((t) => '#$t').join('  '), maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
            ],
            const SizedBox(height: Sp.md),
            Row(children: [
              Expanded(
                child: Row(children: [
                  if (note.folder.isNotEmpty) ...[
                    Icon(IcF.folder, size: 13, color: C.tone(color)),
                    const SizedBox(width: 5),
                    Flexible(child: Text(note.folder.split('/').last, maxLines: 1, overflow: TextOverflow.ellipsis, style: small.copyWith(color: C.muted))),
                    const SizedBox(width: Sp.sm + 2),
                  ],
                  Text(DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(note.updated).replaceAll('.', ''), style: small),
                ]),
              ),
              if (todos > 0)
                StepDots(done, todos)
              else if (links > 0 && !onlyLinks) ...[
                Icon(Ic.link, size: 12, color: C.faint),
                const SizedBox(width: 4),
                Text('$links', style: small),
              ],
            ]),
          ],
        ),
      ),
    );
  }

  Future<void> _menu(BuildContext context, Offset at) async {
    final v = Vault.instance;
    final r = await menuAt(context, at, [
      MenuOpt('open', tr('Open', 'Abrir'), icon: Ic.maximize2),
      MenuOpt('ask', tr('Ask Tiqo', 'Pregúntale a Tiqo'), icon: Ic.chatAi),
      MenuOpt('pin', note.pinned ? tr('Unpin', 'Desfijar') : tr('Pin', 'Fijar'), icon: Ic.pin, divider: true),
      MenuOpt('cover', tr('Change cover…', 'Cambiar portada…'), icon: Ic.imagePlus),
      MenuOpt('dup', tr('Duplicate', 'Duplicar'), icon: Ic.copy),
      MenuOpt('move', tr('Move to folder…', 'Mover a carpeta…'), icon: Ic.folderInput),
      MenuOpt('export', tr('Export .md', 'Exportar .md'), icon: Ic.download),
      MenuOpt('delete', tr('Delete note', 'Borrar nota'), icon: Ic.trash2, danger: true, divider: true),
    ]);
    if (!context.mounted || r == null) return;
    switch (r) {
      case 'open':
        NoteNav.instance.openNote(note.id);
      case 'ask':
        await askTiqo(context, view: noteView(note));
      case 'pin':
        v.updateNote(note, (n) => n.pinned = !n.pinned);
      case 'cover':
        await pickCover(context, note);
      case 'dup':
        duplicateNote(context, note);
      case 'move':
        await moveNote(context, note);
      case 'export':
        await exportNoteMd(context, note);
      case 'delete':
        deleteNoteUndo(context, note);
    }
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.note, this.onMenu});
  final Note? note;
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    final nn = context.watch<NoteNav>();
    final v = Vault.instance;
    return LayoutBuilder(builder: (context, c) {
    final narrow = c.maxWidth < 760;
    if (c.maxWidth < 600 && note != null && nn.mode != 'graph') {
      return Padding(
        padding: const EdgeInsets.fromLTRB(M.side, M.top, M.side, Sp.sm),
        child: Row(children: [
          MRound(Ic.chevronLeft, tip: tr('Back', 'Atrás'), onTap: nn.close),
          const Spacer(),
          UndoRedoBtns(nn.steps),
          const SizedBox(width: 6),
          SizedBox(
            width: 112,
            child: SegTabs<String>(
              items: [('edit', '', Ic.pencil), ('read', '', Ic.book)],
              value: nn.mode == 'read' ? 'read' : 'edit',
              onChanged: nn.setMode,
            ),
          ),
          const SizedBox(width: 6),
          Builder(builder: (bc) => MRound(Ic.ellipsis, tip: tr('More', 'Más'), onTap: () => _more(bc, note!))),
        ]),
      );
    }
    if (c.maxWidth < 600 && nn.mode == 'graph' && MediaQuery.sizeOf(context).width < 600) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(M.side, M.top, M.side, Sp.md),
        child: Row(children: [
          MRound(Ic.chevronLeft, tip: tr('Back', 'Atrás'), onTap: nn.close),
          const SizedBox(width: Sp.md),
          Expanded(
            child: Text(tr('Graph', 'Grafo'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, letterSpacing: -1, height: 1.1, color: C.text)),
          ),
          MRound(Ic.plus, tip: tr('New note', 'Nueva nota'), onTap: () => nn.openNote(v.newNote(folder: nn.folder ?? '').id)),
        ]),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(kSide - 8, 14, kSide - 8, 10),
      child: Row(
        children: [
          if (onMenu != null) MenuDots(onTap: onMenu),
          IconBtn(
            Ic.chevronLeft,
            tip: tr('Back', 'Atrás'),
            onTap: nn.close,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: LayoutBuilder(builder: (context, box) => box.maxWidth < 48 ? const SizedBox.shrink() : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (note == null || nn.mode == 'graph')
                  Flexible(
                    child: Text(
                      tr('Vault', 'Bóveda'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: kFaint, fontWeight: FontWeight.w500),
                    ),
                  ),
                if (note != null && nn.mode != 'graph' && note!.folder.isNotEmpty) ...[
                  Flexible(
                    child: Text(
                      note!.folder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: kFaint, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
                if (note != null && nn.mode != 'graph') ...[
                  if (note!.folder.isNotEmpty)
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      child: Icon(Ic.chevronRight, size: 12, color: kFaint),
                    ),
                  Flexible(
                    flex: 2,
                    child: Text(
                      note!.title.isEmpty ? tr('Untitled', 'Sin título') : note!.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: kText, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
                if (nn.mode == 'graph') ...[
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6),
                    child: Icon(Ic.chevronRight, size: 12, color: kFaint),
                  ),
                  Flexible(
                    child: Text(
                      tr('Graph', 'Grafo'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: kText, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ],
            )),
          ),
          SizedBox(width: narrow ? 6 : 12),
          if (note != null && nn.mode != 'graph') ...[UndoRedoBtns(nn.steps), SizedBox(width: narrow ? 4 : 8)],
          PillTabs<String>(
            items: narrow
                ? [PillTab('edit', tr('Edit', 'Editar'), Ic.pencil), PillTab('read', tr('Read', 'Leer'), Ic.book), PillTab('graph', tr('Graph', 'Grafo'), Ic.graph)]
                : [
                    PillTab('edit', tr('Edit', 'Editar'), Ic.pencil),
                    PillTab('split', tr('Split', 'Dividir'), Ic.daysCols),
                    PillTab('read', tr('Read', 'Leer'), Ic.book),
                    PillTab('graph', tr('Graph', 'Grafo'), Ic.graph),
                  ],
            value: narrow && nn.mode == 'split' ? 'edit' : nn.mode,
            onChanged: (m) {
              if (m != 'graph' && note == null) {
                final last = nn.lastNote == null ? null : v.notes[nn.lastNote];
                nn.openNote(last?.id ?? (v.notes.isEmpty ? v.newNote(folder: nn.folder ?? '').id : v.notes.values.first.id));
              }
              nn.setMode(m);
            },
          ),
          if (note != null) ...[
            SizedBox(width: narrow ? 4 : 8),
            if (!narrow)
              Builder(
                builder: (bc) => IconBtn(SolarIconsOutline.microphone, tip: tr('Record a voice note', 'Grabar una nota de voz'), onTap: () async {
                  final t = await recordVoiceBlock(bc);
                  if (t == null) return;
                  final nn = NoteNav.instance;
                  if (nn.mode == 'read' || nn.mode == 'graph') nn.setMode('split');
                  WidgetsBinding.instance.addPostFrameCallback((_) => nn.insert.value = '$t‸');
                }),
              ),
            if (!narrow) ReadNoteBtn(note!),
            if (note!.remindAt != null)
              Builder(
                builder: (bc) => IconBtn(IcF.bell,
                    tip: tr('Reminder: ${DateFormat(Lang.es ? "EEE d MMM, $hourFmt" : "EEE, MMM d, $hourFmt", Lang.code).format(note!.remindAt!)}', 'Aviso: ${DateFormat(Lang.es ? "EEE d MMM, $hourFmt" : "EEE, MMM d, $hourFmt", Lang.code).format(note!.remindAt!)}'), color: C.text2, onTap: () => _noteReminder(bc, note!)),
              ),
            Builder(builder: (bc) => IconBtn(Ic.ellipsis, tip: tr('Pin, reminder, task, cover, export, publish…', 'Fijar, aviso, tarea, portada, exportar, publicar…'), onTap: () => _more(bc, note!))),
          ],
          IconBtn(
            Ic.plus,
            tip: tr('New note', 'Nueva nota'),
            onTap: () => nn.openNote(v.newNote(folder: note?.folder ?? nn.folder ?? '').id),
          ),
        ],
      ),
    );
    });
  }

  Future<void> _more(BuildContext context, Note n) async {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    flushSaves('n:${n.id}');
    final heads = NoteNav.instance.mode == 'graph' ? const <Heading>[] : noteHeadings(n.body);
    final r = await menuAt<String>(context, box.localToGlobal(Offset(0, box.size.height + 4)), [
      MenuOpt('ask', tr('Ask Tiqo', 'Pregúntale a Tiqo'), icon: Ic.chatAi),
      if (TiqoVoice.can && n.body.trim().isNotEmpty) MenuOpt('speak', ReadAloud.instance.reads(n.id) ? tr('Stop reading', 'Dejar de leer') : tr('Read aloud', 'Leer en voz alta'), icon: Ic.volume2),
      MenuOpt('insert', tr('Insert block', 'Insertar bloque'), icon: SolarIconsOutline.addSquare, divider: true),
      if (heads.length > 1) MenuOpt('outline', tr('Go to a heading', 'Ir a un título'), icon: Ic.list),
      MenuOpt('pin', n.pinned ? tr('Unpin', 'Desfijar') : tr('Pin', 'Fijar'), icon: Ic.pin),
      MenuOpt('remind', n.remindAt == null ? tr('Remind me', 'Recordármelo') : tr('Change reminder', 'Cambiar aviso'), icon: Ic.bell),
      MenuOpt('task', tr('Create task', 'Crear tarea'), icon: Ic.squareCheck),
      MenuOpt('cover', tr('Cover', 'Portada'), icon: Ic.imagePlus),
      MenuOpt('dup', tr('Duplicate', 'Duplicar'), icon: Ic.copy),
      MenuOpt('move', tr('Move to folder…', 'Mover a carpeta…'), icon: Ic.folderInput),
      MenuOpt('share', tr('Share', 'Compartir'), icon: Ic.upload),
      MenuOpt('export', tr('Export .md', 'Exportar .md'), icon: Ic.download),
      MenuOpt('pdf', tr('Export PDF', 'Exportar PDF'), icon: Ic.pdf),
      MenuOpt('html', tr('Publish as HTML…', 'Publicar como HTML…'), icon: Ic.globe),
      if (!isTemplateFolder(n.folder)) MenuOpt('template', tr('Save as template', 'Guardar como plantilla'), icon: Ic.bookmark),
      MenuOpt('delete', tr('Delete note', 'Borrar nota'), icon: Ic.trash2, danger: true, divider: true),
    ]);
    if (r == null || !context.mounted) return;
    switch (r) {
      case 'ask':
        await askTiqo(context);
      case 'outline':
        final h = await pickOneSq<Heading>(context, tr('Go to', 'Ir a'), [for (final h in heads) PickOpt(h, '${'    ' * (h.level - 1).clamp(0, 3)}${h.text}')]);
        if (h != null) NoteNav.instance.jump.value = h;
      case 'share':
        await shareNote(context, n);
      case 'insert':
        if (context.mounted) await insertBlockMenu(context);
      case 'pin':
        Vault.instance.updateNote(n, (x) => x.pinned = !x.pinned);
      case 'remind':
        await _noteReminder(context, n);
      case 'task':
        await noteToTask(context, n);
      case 'cover':
        await pickCover(context, n);
      case 'dup':
        duplicateNote(context, n);
      case 'move':
        await moveNote(context, n);
      case 'export':
        await exportNoteMd(context, n);
      case 'pdf':
        await exportNotePdf(context, n);
      case 'speak':
        readNote(n);
      case 'html':
        await publishNoteHtml(context, n);
      case 'template':
        saveNoteTemplate(context, n);
      case 'delete':
        deleteNoteUndo(context, n);
    }
  }
}

void readNote(Note n) {
  final r = ReadAloud.instance;
  if (r.reads(n.id)) return r.stop();
  flushSaves('n:${n.id}');
  if (r.start(n.id, n.body) && NoteNav.instance.mode == 'edit') NoteNav.instance.setMode('read');
}

class ReadNoteBtn extends StatelessWidget {
  const ReadNoteBtn(this.note, {super.key});
  final Note note;

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
        future: TiqoVoice.check(),
        initialData: TiqoVoice.can,
        builder: (_, s) => s.data != true
            ? const SizedBox.shrink()
            : ListenableBuilder(
                listenable: ReadAloud.instance,
                builder: (_, _) {
                  final on = ReadAloud.instance.reads(note.id);
                  return IconBtn(Ic.volume2, on: on, tip: on ? tr('Stop reading', 'Dejar de leer') : tr('Read aloud', 'Leer en voz alta'), onTap: () => readNote(note));
                },
              ),
      );
}

Future<void> _noteReminder(BuildContext context, Note n) async {
  final box = context.findRenderObject() as RenderBox?;
  if (box == null) return;
  final now = DateTime.now();
  final tomorrow9 = DateTime(now.year, now.month, now.day + 1, 9);
  final v = await menuAt<String>(context, box.localToGlobal(Offset(0, box.size.height + 4)), [
    MenuOpt('1h', tr('In 1 hour', 'Dentro de 1 hora'), icon: Ic.clock),
    MenuOpt('eve', tr('This evening (6 pm)', 'Esta tarde (18:00)'), icon: Ic.sun),
    MenuOpt('tom', tr('Tomorrow at 9 am', 'Mañana a las 9:00'), icon: Ic.calendar),
    MenuOpt('pick', tr('Pick date and time…', 'Elegir día y hora…'), icon: Ic.calendarDays),
    if (n.remindAt != null) MenuOpt('off', tr('Remove reminder', 'Quitar aviso'), icon: Ic.x, danger: true, divider: true),
  ]);
  if (v == null || !context.mounted) return;
  DateTime? at;
  switch (v) {
    case '1h':
      at = now.add(const Duration(hours: 1));
    case 'eve':
      at = now.hour < 18 ? DateTime(now.year, now.month, now.day, 18) : DateTime(now.year, now.month, now.day + 1, 18);
    case 'tom':
      at = tomorrow9;
    case 'pick':
      final d = await pickDateSq(context: context, firstDate: DateTime(now.year, now.month, now.day), lastDate: DateTime(now.year + 5), initialDate: n.remindAt ?? tomorrow9);
      if (d == null || !context.mounted) return;
      final t = await pickTimeSq(context: context, initialTime: TimeOfDay.fromDateTime(n.remindAt ?? tomorrow9));
      at = DateTime(d.year, d.month, d.day, t?.hour ?? 9, t?.minute ?? 0);
    case 'off':
      Vault.instance.setNoteReminder(n, null);
      toast(context, tr('Reminder removed', 'Aviso quitado'));
      return;
  }
  Vault.instance.setNoteReminder(n, at);
  if (context.mounted) toast(context, tr('I\'ll remind you ${DateFormat("EEEE d 'at' $hourFmt", 'en').format(at!)}', 'Te aviso ${DateFormat(Lang.es ? "EEEE d 'a las' $hourFmt" : "EEEE d 'at' $hourFmt", Lang.code).format(at)}'));
}

class _NoteBody extends StatefulWidget {
  const _NoteBody({super.key, required this.note});
  final Note note;

  @override
  State<_NoteBody> createState() => _NoteBodyState();
}

class _NoteBodyState extends State<_NoteBody> {
  late final _title = TextEditingController(text: widget.note.title);
  late final _body = MdController(text: widget.note.body);
  late final _history = NoteHistory(_body);
  late final _steps = NoteSteps(_history, () => _step(_history.undo), () => _step(_history.redo));
  final _sheet = ScrollController();

  bool _step(bool Function() go) {
    if (!go()) return false;
    _lastText = _body.text;
    _save();
    setState(() {});
    return true;
  }
  final _focus = FocusNode();
  final _flow = GlobalKey<NoteFlowState>();
  final _at = ValueNotifier<int>(0);

  void _onJump() {
    final h = NoteNav.instance.jump.value;
    if (h == null) return;
    NoteNav.instance.jump.value = null;
    _goTo(h);
  }

  void _goTo(Heading h) {
    if (_mode != 'edit') _flow.currentState?.goTo(h.start);
    if (_mode == 'read') return;
    final end = _body.text.indexOf('\n', h.start);
    _body.selection = TextSelection.collapsed(offset: end < 0 ? _body.text.length : end);
    _focus.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.context?.findAncestorStateOfType<EditableTextState>()?.bringIntoView(TextPosition(offset: h.start));
    });
  }
  final _titleFocus = FocusNode();
  String? _slash;
  int _slashAt = -1;
  int _slashSel = 0;
  int _slashDismissed = -1;
  final _slashPortal = OverlayPortalController();

  String? _stage;

  int _slashSkip = 0;
  (String, String)? _picked;
  RefName _lookName = RefName.live;
  int _tableCols = 3, _tableRows = 3;
  String? _titleBefore;
  late String _lastText = _body.text;

  @override
  void initState() {
    super.initState();
    if (NoteNav.instance.fresh == widget.note.id) {
      NoteNav.instance.fresh = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _titleFocus.requestFocus();
      });
    }
    _body.addListener(_onBody);
    _history;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) NoteNav.instance.steps.value = _steps;
    });
    TiqoContext.show(this, () => noteView(widget.note, body: _body.text));
    _known = widget.note.body;
    Vault.instance.addListener(_onOutside);
    NoteNav.instance.insert.addListener(_onInsert);
    NoteNav.instance.jump.addListener(_onJump);
    unawaited(TiqoVoice.check());
    ReadAloud.instance.addListener(_onReading);
    _focus.onKeyEvent = (n, e) => _emoji != null ? _emojiKey(e) : _slashKey(n, e);
    _focus.addListener(() {
      if (!_focus.hasFocus && _slash != null) _closeSlash();
      if (!_focus.hasFocus) {
        _closeEmoji();
        _aimInk();
      }
    });
  }


  String? _emoji;
  int _emojiAt = -1, _emojiSel = 0, _emojiGone = -1;
  List<Emoji> _emojiHits = const [];
  final _emojiPortal = OverlayPortalController();

  void _closeEmoji() {
    if (_emoji == null) return;
    if (_emojiPortal.isShowing) _emojiPortal.hide();
    if (mounted) setState(() => _emoji = null);
  }

  void _findEmoji(String t, int off) {
    final q = off < 0 || _slash != null ? null : emojiQuery(t, off);
    if (q == null) _emojiGone = -1;
    final hits = q == null || q.$1 == _emojiGone ? const <Emoji>[] : findEmoji(q.$2, es: Lang.es, recent: recentEmojis());
    if (hits.isEmpty) return _closeEmoji();
    if (_emoji == q!.$2 && _emojiAt == q.$1) return;
    setState(() {
      _emoji = q.$2;
      _emojiAt = q.$1;
      _emojiSel = 0;
      _emojiHits = hits;
    });
    if (!_emojiPortal.isShowing) _emojiPortal.show();
  }

  void _emojiHere() {
    final sel = _body.selection;
    if (_emoji != null) return _closeEmoji();
    setState(() {
      _emoji = '';
      _emojiAt = sel.isValid ? sel.end : _body.text.length;
      _emojiSel = 0;
      _emojiHits = findEmoji('', es: Lang.es, recent: recentEmojis(), max: 400);
    });
    if (!sel.isValid) _body.selection = TextSelection.collapsed(offset: _body.text.length);
    _emojiPortal.show();
  }

  void _putEmoji(Emoji e) {
    final end = _body.selection.isValid ? _body.selection.end : _body.text.length, at = _emojiAt;
    _closeEmoji();
    if (at < 0 || at > end) return;
    usedEmoji(e);
    _setBody(_body.text.replaceRange(at, end, e.text), at + e.text.length);
    _focus.requestFocus();
  }

  KeyEventResult _emojiKey(KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey, n = _emojiHits.length;
    final by = k == LogicalKeyboardKey.arrowRight
        ? 1
        : k == LogicalKeyboardKey.arrowLeft
            ? -1
            : k == LogicalKeyboardKey.arrowDown
                ? EmojiPanel.cols
                : k == LogicalKeyboardKey.arrowUp
                    ? -EmojiPanel.cols
                    : 0;
    if (by != 0) {
      setState(() => _emojiSel = by.abs() == 1 ? (_emojiSel + by) % n : (_emojiSel + by).clamp(0, n - 1));
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter || k == LogicalKeyboardKey.tab) {
      _putEmoji(_emojiHits[_emojiSel]);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.escape) {
      _emojiGone = _emojiAt;
      _closeEmoji();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _emojiOverlay(BuildContext ctx) {
    final re = _focus.context?.findAncestorStateOfType<EditableTextState>()?.renderEditable;
    if (_emoji == null || re == null || !re.attached || !_body.selection.isValid) return const SizedBox.shrink();
    final caret = re.getLocalRectForCaret(TextPosition(offset: _emojiAt.clamp(0, _body.text.length)));
    final below = re.localToGlobal(caret.bottomLeft) + Offset(0, touchUI(ctx) ? 24 : 0), above = re.localToGlobal(caret.topLeft);
    final screen = MediaQuery.sizeOf(ctx), h = EmojiPanel.heightFor(_emojiHits.length);
    final bottom = screen.height - MediaQuery.viewInsetsOf(ctx).bottom - 8 - (touchUI(ctx) ? 60 : 0);
    final top = below.dy + 6 + h > bottom ? above.dy - h - 6 : below.dy + 6;
    return Positioned(
      left: (below.dx - 10).clamp(8.0, max(8.0, screen.width - EmojiPanel.width - 8)),
      top: top.clamp(8.0, max(8.0, screen.height - h - 8)),
      child: _MenuGrow(
        key: ValueKey(_emojiAt),
        up: top < below.dy,
        child: EmojiPanel(items: _emojiHits, selected: _emojiSel, onPick: _putEmoji, onHover: (i) => setState(() => _emojiSel = i)),
      ),
    );
  }


  final _inkPortal = OverlayPortalController();
  Timer? _inkSoon;
  TextSelection? _inked;
  bool _inkRow = false;

  void _aimInk() {
    final sel = _body.selection;
    if (sel == _inked && _focus.hasFocus) return;
    _inked = sel;
    _inkSoon?.cancel();
    if (_inkPortal.isShowing) _inkPortal.hide();
    if (!mounted || !_focus.hasFocus || !sel.isValid || sel.isCollapsed || touchUI(context) || sel.textInside(_body.text).trim().isEmpty) return;
    _inkSoon = Timer(Mo.slow, () {
      if (mounted && _focus.hasFocus && _body.selection == sel) _inkPortal.show();
    });
  }

  Widget _inkOverlay(BuildContext ctx) {
    final re = _focus.context?.findAncestorStateOfType<EditableTextState>()?.renderEditable, sel = _body.selection;
    if (re == null || !re.attached || !sel.isValid || sel.isCollapsed) return const SizedBox.shrink();
    final a = re.getLocalRectForCaret(TextPosition(offset: sel.start)), z = re.getLocalRectForCaret(TextPosition(offset: sel.end));
    final box = re.localToGlobal(Offset.zero) & re.size, screen = MediaQuery.sizeOf(ctx);
    final from = re.localToGlobal(a.topLeft), to = re.localToGlobal(z.bottomLeft);
    if (to.dy < box.top || from.dy > box.bottom) return const SizedBox.shrink();
    final over = from.dy - InkBar.height - 8, up = over >= 8;
    final x = (a.top - z.top).abs() < 4 ? (from.dx + to.dx) / 2 : from.dx + InkBar.width / 2;
    return Positioned(
      left: (x - InkBar.width / 2).clamp(8.0, max(8.0, screen.width - InkBar.width - 8)),
      top: up ? over : (to.dy + 8).clamp(8.0, max(8.0, screen.height - InkBar.height - 8)),
      child: _MenuGrow(key: ValueKey(sel), up: up, child: InkBar(onWrap: _wrapInk, onInk: _ink, onSpeak: TiqoVoice.can ? _speakSel : null)),
    );
  }

  void _wrapInk(String m) {
    final sel = _body.selection;
    if (!sel.isValid) return;
    final (text, a, z) = wrapRange(_body.text, sel.start, sel.end, m, switch (m) { '[[' => ']]', '{{' => '}}', _ => m });
    _body.value = TextEditingValue(text: text, selection: TextSelection(baseOffset: a, extentOffset: z));
    _lastText = text;
    _save();
    setState(() {});
    _focus.requestFocus();
  }

  void _ink(Color? color, Color? back) {
    final sel = _body.selection;
    if (!sel.isValid || sel.isCollapsed) return;
    final (text, a, z) = paintRange(_body.text, sel.start, sel.end, color: color, back: back);
    _body.value = TextEditingValue(text: text, selection: TextSelection(baseOffset: a, extentOffset: z));
    _lastText = text;
    _save();
    setState(() {});
    _focus.requestFocus();
  }

  void _speakSel() {
    final sel = _body.selection;
    if (_inkPortal.isShowing) _inkPortal.hide();
    if (!ReadAloud.instance.start(widget.note.id, _body.text, from: sel.start, to: sel.end)) toast(context, tr('Nothing to read there', 'Ahí no hay nada que leer'), bad: true);
  }

  int _readAt = -1;

  void _onReading() {
    final r = ReadAloud.instance, at = r.reads(widget.note.id) ? r.now?.start ?? -1 : -1;
    if (at == _readAt) return;
    _readAt = at;
    if (at < 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _readAt == at && _mode != 'edit') _flow.currentState?.goTo(at);
    });
  }

  void _closeSlash() {
    if (_slashPortal.isShowing) _slashPortal.hide();
    if (mounted && _slash != null) {
      setState(() {
        _slash = null;
        _stage = null;
      });
    }
  }

  List<SlashItem> _slashItems() {
    if (_slash == null) return const [];
    final v = Vault.instance;
    List<T> recent<T>(Iterable<T> l, DateTime Function(T) at) => l.toList()..sort((a, b) => at(b).compareTo(at(a)));
    switch (_stage) {
      case 'shelf':
        return pickMatches([
          for (final (f, en, es) in [('reading', 'Reading now', 'Leyendo ahora'), ('toread', 'To read', 'Por leer'), ('finished', 'Finished', 'Leídos'), ('all', 'Whole library', 'Toda la biblioteca')])
            SlashItem(Ic.book, en, es, '```books\n$f\n```\n‸', block: true),
        ], _slash!);
      case 'template':
        return pickMatches([
          for (final n in noteTemplates())
            if (n.id != widget.note.id) SlashItem(Ic.bookmark, n.title, n.title, fillTemplate(n.body, title: widget.note.title), block: true),
          for (final b in noteBlocks.skip(8)) SlashItem(Ic.notebook, b.$2.split(': ').last, b.$2.split(': ').last, fillTemplate(b.$3, title: widget.note.title), block: true),
          SlashItem(Ic.plus, 'Save this note as a template', 'Guardar esta nota como plantilla', '', stage: 'newtemplate'),
        ], _slash!);
      case 'lang':
        return [for (final l in codeChoices(_recent('slashLang'))) if (_slash!.trim().isEmpty || slashMatches(_slash!).contains(l) || pickMatches([l], _slash!).isNotEmpty) l];
      case 'task':
        final q = _slash!.trim(), s = AppState.instance, now = DateTime.now();
        final p = q.isEmpty ? null : parseQuick(q, now, listNames: [for (final l in s.activeLists) l.name]);
        return [
          if (p != null) SlashItem(Ic.plus, 'Create "${p.title.isEmpty ? q : p.title}"', 'Crear «${p.title.isEmpty ? q : p.title}»', '', stage: 'newtask'),
          ...pickMatches([
            for (final t in recent(s.tasks.values.where((t) => t.isOpen && !t.inTrash && t.title.trim().isNotEmpty), (t) => t.updatedAt))
              SlashItem(Ic.circleCheck, t.title, t.title, '', ref: ('task', t.id), keys: s.lists[t.listId]?.name ?? '', sub: t.due == null ? null : fmtDue(t, now)),
          ], q).take(p == null ? 6 : 4),
        ];
      case 'timer':
        final n = int.tryParse(RegExp(r'\d+').stringMatch(_slash!) ?? '');
        return [for (final m in n == null ? const [5, 10, 15, 25, 45, 60] : [n.clamp(1, 600)]) SlashItem(Ic.timer, '$m min', '$m min', '${refLink('timer', '$m', '$m min')}‸', inline: true)];
      case 'progress':
        final n = int.tryParse(RegExp(r'\d+').stringMatch(_slash!) ?? '');
        return [for (final p in n == null ? const [0, 25, 50, 75, 100] : [n.clamp(0, 100)]) SlashItem(Ic.chartColumn, '$p %', '$p %', '${refLink('progress', '$p', '$p %')}‸', inline: true)];
      case 'link':
        final q = _slash!.trim();
        return [
          ...pickMatches([
            for (final n in recent(v.notes.values, (n) => n.updated))
              if (n.id != widget.note.id && n.title.trim().isNotEmpty) SlashItem(Ic.notebook, n.title, n.title, '[[${n.title}]]‸', inline: true, sub: n.folder.isEmpty ? null : n.folder),
          ], q).take(40),
          if (q.isNotEmpty && v.byTitle(q) == null) SlashItem(Ic.plus, 'Create "$q"', 'Crear «$q»', '', stage: 'newnote'),
        ];
      case final String kind when refKindOf(kind) != null:
        final k = refKindOf(kind)!, q = _slash!.trim();
        return [
          ...pickMatches([
            for (final t in refChoices(kind, not: widget.note.id))
              SlashItem(k.icon, kind == 'exam' ? '${t.name} · ${t.folder}' : t.name, kind == 'exam' ? '${t.name} · ${t.folder}' : t.name, '',
                  ref: (kind, t.id), keys: '${t.folder} ${t.search} ${t.fact}', sub: kind == 'note' || kind == 'book' ? t.folder : t.fact, lead: () => Center(child: RefFace(t, width: t.pictured ? 24 : 20, height: t.pictured ? 18 : 20))),
          ], q).take(60),
          if (q.isEmpty && !const {'book', 'db', 'board', 'sketch', 'note', 'task'}.contains(kind) && refChoices(kind).isEmpty)
            SlashItem(k.icon, 'Go and create the first one', 'Ir a crear el primero', '', stage: 'goto'),
          if (kind == 'book') const SlashItem(Ic.plus, 'New book…', 'Nuevo libro…', '', stage: 'newbook'),
          if (kind == 'db') const SlashItem(Ic.plus, 'New database…', 'Nueva base de datos…', '', stage: 'newdb'),
          if (kind == 'board') const SlashItem(Ic.plus, 'New canvas', 'Nuevo tablero', '', stage: 'newboard'),
          if (kind == 'sketch') const SlashItem(Ic.plus, 'New sketch', 'Nuevo lienzo', '', stage: 'newsketch'),
          if (kind == 'note' && q.isNotEmpty && v.byTitle(q) == null) SlashItem(Ic.plus, 'Create "$q"', 'Crear «$q»', '', stage: 'newnote'),
        ];
    }
    if (_dash) return dashMatches(_slash!);
    return slashMatches(_slash!, recent: _slash!.isEmpty ? slashTop(_recent('slashRecent')) : _recent('slashRecent'));
  }

  bool get _dash => _slashAt >= 0 && _slashAt < _body.text.length && _body.text[_slashAt] == '-';

  List<String> _recent(String key) => AppState.instance.setting<List>(key, const []).cast<String>();

  void _used(String key, String name) => AppState.instance.setSettingQuiet(key, withRecent(_recent(key), name));

  KeyEventResult _slashKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (_slash == null) {
      final sel = _body.selection;
      if (k != LogicalKeyboardKey.tab || !sel.isValid || !sel.isCollapsed) return KeyEventResult.ignored;
      final to = tableTab(_body.text, sel.baseOffset, back: HardwareKeyboard.instance.isShiftPressed);
      if (to == null) return KeyEventResult.ignored;
      _setBody(to.text, to.at);
      return KeyEventResult.handled;
    }
    if (_stage == 'table') {
      final dc = k == LogicalKeyboardKey.arrowRight ? 1 : (k == LogicalKeyboardKey.arrowLeft ? -1 : 0);
      final dr = k == LogicalKeyboardKey.arrowDown ? 1 : (k == LogicalKeyboardKey.arrowUp ? -1 : 0);
      if (dc != 0 || dr != 0) {
        setState(() {
          _tableCols = (_tableCols + dc).clamp(1, TablePicker.maxCols);
          _tableRows = (_tableRows + dr).clamp(2, TablePicker.maxRows);
        });
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter || k == LogicalKeyboardKey.tab) {
        _insertTable();
        return KeyEventResult.handled;
      }
    }
    final picked = _stage == 'look' ? _pickedThing : null;
    if (picked != null) {
      final forms = formsOf(picked.kind), names = LookPicker.namesOf(picked);
      if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.arrowUp) {
        setState(() => _slashSel = (_slashSel + (k == LogicalKeyboardKey.arrowDown ? 1 : -1)) % forms.length);
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.tab) {
        setState(() => _lookName = names[(names.indexOf(_lookName) + 1) % names.length]);
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter) {
        _applyLook(forms[_slashSel.clamp(0, forms.length - 1)]);
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.escape) {
        setState(() {
          _stage = picked.kind;
          _slashSel = 0;
        });
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (_stage != null && _stage != 'link' && _slashSkip == 0 && !_dash && k == LogicalKeyboardKey.escape) {
      setState(() {
        _stage = null;
        _slashSel = 0;
      });
      return KeyEventResult.handled;
    }
    final items = _slashItems();
    if (items.isEmpty && k != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
    if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.arrowUp) {
      setState(() => _slashSel = (_slashSel + (k == LogicalKeyboardKey.arrowDown ? 1 : -1)) % items.length);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter || k == LogicalKeyboardKey.tab) {
      _applySlash(items[_slashSel.clamp(0, items.length - 1)]);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.escape) {
      _slashDismissed = _slashAt;
      _closeSlash();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _insertTable() => _applySlash(SlashItem(Ic.table, 'Table', 'Tabla', tableSnippet(_tableCols, _tableRows), block: true));

  Future<void> _newBookFromSlash() async {
    final start = _slashAt, end = _body.selection.baseOffset;
    final before = Vault.instance.books.keys.toSet();
    _closeSlash();
    await editBook(context, null);
    if (!mounted) return;
    final added = Vault.instance.books.values.where((b) => !before.contains(b.id)).firstOrNull;
    if (added == null) return;
    _insertRef('book', added.id, lastLook('book'), start: start, end: end);
  }

  Future<void> _newDbFromSlash() async {
    final start = _slashAt, end = _body.selection.baseOffset;
    _closeSlash();
    final d = await newDatabase(context);
    if (!mounted || d == null) return;
    _insertRef('db', d.id, lastLook('db'), start: start, end: end);
  }

  RefThing? get _pickedThing => _picked == null ? null : refThing(_picked!.$1, _picked!.$2);

  void _insertRef(String kind, String id, RefForm form, {RefName name = RefName.live, String? label, int? start, int? end}) {
    final t = refThing(kind, id);
    if (t == null) return _closeSlash();
    final shown = label ?? (name == RefName.folder ? t.folder : t.name);
    final whole = form == RefForm.block ? refBlock(kind, id, t.name) : null;
    final before = _body.text.substring(0, max(0, start ?? _slashAt));
    final row = form == RefForm.big && onlyRefs(before.substring(before.lastIndexOf('\n') + 1));
    final link = refLink(kind, id, shown, form: form == RefForm.block ? RefForm.big : form, name: name);
    _applySlash(SlashItem(Ic.link, '', '', whole != null ? '$whole\n‸' : '$link‸', block: form == RefForm.block || form == RefForm.big && !row, inline: form != RefForm.block), start: start, end: end);
  }

  Future<void> _applyLook(RefForm form) async {
    final t = _pickedThing;
    if (t == null) return _closeSlash();
    keepLook(t.kind, form);
    if (_lookName != RefName.own || form == RefForm.block && refBlock(t.kind, '', '') != null) return _insertRef(t.kind, t.id, form, name: _lookName);
    final start = _slashAt, end = _body.selection.baseOffset;
    _closeSlash();
    final typed = await askText(context, tr('Name shown', 'Nombre a la vista'), initial: t.name, ok: tr('Insert', 'Insertar'));
    if (!mounted) return;
    final label = typed?.trim() ?? '';
    if (typed == null) return _focus.requestFocus();
    _insertRef(t.kind, t.id, form, name: label.isEmpty ? RefName.live : RefName.own, label: label.isEmpty ? null : label, start: start, end: end);
  }

  void _applySlash(SlashItem it, {int? start, int? end}) {
    final v = Vault.instance;
    if (it.ref case final (String, String) r) {
      final look = formsOf(r.$1).indexOf(lastLook(r.$1));
      setState(() {
        _picked = r;
        _stage = 'look';
        _slashSel = max(0, look);
        _lookName = RefName.live;
      });
      return;
    }
    if (slashItems.contains(it)) _used('slashRecent', it.en);
    if (slashLangs.contains(it)) {
      _used('slashLang', it.en);
      _used('slashRecent', 'Code');
    }
    switch (it.stage) {
      case 'newtask':
        final s = AppState.instance, q = _slash!.trim(), name = widget.note.title.trim();
        final p = parseQuick(q, DateTime.now(), listNames: [for (final l in s.activeLists) l.name]);
        if (p.title.isEmpty) p.title = q;
        final t = s.addParsed(p, context: const Sel.smart(SmartList.inbox));
        if (name.isNotEmpty) s.update(t, (x) => x.notes = [if (x.notes.isNotEmpty) x.notes, tr('Note: [[$name]]', 'Nota: [[$name]]')].join('\n\n'), label: tr('Link note', 'Enlazar nota'));
        return _insertRef('task', t.id, lastLook('task'));
      case 'newnote':
        final title = _slash!.trim(), n = v.newNote(title: title, folder: widget.note.folder);
        return _stage == 'note' ? _insertRef('note', n.id, lastLook('note')) : _applySlash(SlashItem(Ic.notebook, '', '', '[[$title]]‸', inline: true));
      case 'newtemplate':
        final from = _slashAt, to = _body.selection.baseOffset;
        _closeSlash();
        if (from >= 0 && to >= from) {
          _body.value = TextEditingValue(text: _body.text.replaceRange(from, to, ''), selection: TextSelection.collapsed(offset: from));
          _lastText = _body.text;
          _save();
        }
        flushSaves('n:${widget.note.id}');
        saveNoteTemplate(context, widget.note);
        return;
      case 'beside':
        final from = _slashAt, to = _body.selection.baseOffset;
        _closeSlash();
        if (from < 0 || to < from) return;
        final (text, at) = besideAbove(_body.text.replaceRange(from, to, ''), from);
        if (at < 0) {
          _setBody(_body.text.replaceRange(from, to, ''), from);
          toast(context, tr('There is no block above to put it beside', 'No hay un bloque encima al que ponerlo al lado'), bad: true);
        } else {
          _setBody(text, at);
        }
        return _focus.requestFocus();
      case 'goto':
        final k = refKindOf(_stage), from = _slashAt, to = _body.selection.baseOffset;
        _closeSlash();
        if (from >= 0 && to >= from) _setBody(_body.text.replaceRange(from, to, ''), from);
        if (k?.kind == 'chat') v.newChat();
        if (k != null) Nav.instance.go(k.dest);
        return;
      case 'newboard' || 'newsketch':
        final sketch = it.stage == 'newsketch';
        final id = sketch ? v.newSketch().id : v.newBoard().id;
        return _insertRef(sketch ? 'sketch' : 'board', id, lastLook(sketch ? 'sketch' : 'board'));
    }
    if (it.stage == 'newbook') {
      _newBookFromSlash();
      return;
    }
    if (it.stage == 'newdb') {
      _newDbFromSlash();
      return;
    }
    if (it.stage != null && it.snippet.isEmpty) {
      _stage = it.stage;
      _slashSel = 0;
      _slashSkip = 0;
      final sel = _body.selection.baseOffset;
      if (sel > _slashAt + 1) {
        _body.value = TextEditingValue(text: _body.text.replaceRange(_slashAt + 1, sel, ''), selection: TextSelection.collapsed(offset: _slashAt + 1));
      }
      setState(() => _slash = '');
      return;
    }
    final t = _body.text;
    start ??= _slashAt;
    end ??= _body.selection.baseOffset;
    if (start < 0 || end < start || end > t.length) return;
    if (_stage == 'link' && t.startsWith(']]', end)) end += 2;
    final snip = it.snippet.isNotEmpty ? it.snippet : slashSnippet(it);
    final (text, at) = placeSnippet(t, start, end, snip, block: it.block, inline: it.inline);
    _slash = null;
    _stage = null;
    if (_slashPortal.isShowing) _slashPortal.hide();
    _body.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: at));
    _lastText = text;
    _save();
    setState(() {});
    _focus.requestFocus();
  }

  Widget _slashOverlay(BuildContext ctx) {
    final q = _slash;
    final re = _focus.context?.findAncestorStateOfType<EditableTextState>()?.renderEditable;
    if (q == null || re == null || !re.attached || !_body.selection.isValid) return const SizedBox.shrink();
    final items = _slashItems();
    final caret = re.getLocalRectForCaret(TextPosition(offset: _body.selection.baseOffset));
    final below = re.localToGlobal(caret.bottomLeft) + Offset(0, touchUI(ctx) ? 24 : 0), above = re.localToGlobal(caret.topLeft);
    final from = re.localToGlobal(re.getLocalRectForCaret(TextPosition(offset: _slashAt.clamp(0, _body.text.length))).topLeft).dx;
    final screen = MediaQuery.sizeOf(ctx);
    final bottom = screen.height - MediaQuery.viewInsetsOf(ctx).bottom - 8;
    final table = _stage == 'table', look = _stage == 'look' ? _pickedThing : null;
    final recents = _stage == null && q.isEmpty && !_dash ? slashTop(_recent('slashRecent')).length : null;
    final h = look != null ? LookPicker.heightFor(look.kind) : table ? TablePicker.height : SlashPanel.heightFor(items.length, touchUI(ctx), SlashPanel.groupsIn(items, recents));
    final w = look != null ? LookPicker.width : table ? TablePicker.width : SlashPanel.width;
    final top = below.dy + 6 + h > bottom ? above.dy - h - 6 : below.dy + 6;
    return Positioned(
      left: (from - 10).clamp(8.0, screen.width - w - 8),
      top: top.clamp(8.0, screen.height - h - 8),
      child: _MenuGrow(
        key: ValueKey('$_slashAt$_stage'),
        up: top < below.dy,
        child: look != null
          ? LookPicker(
              thing: look,
              selected: _slashSel.clamp(0, formsOf(look.kind).length - 1),
              name: _lookName,
              onHover: (i) => setState(() => _slashSel = i),
              onPick: _applyLook,
              onName: (n) => setState(() => _lookName = n),
            )
          : table
          ? TablePicker(
              cols: _tableCols,
              rows: _tableRows,
              onHover: (c, r) => setState(() {
                _tableCols = c;
                _tableRows = r;
              }),
              onPick: _insertTable,
            )
          : SlashPanel(
              items: items,
              recents: recents,
              empty: _stage == null ? null : q.trim().isNotEmpty ? tr('Nothing with that name', 'Nada con ese nombre') : switch (_stage) { 'task' => tr('Write it: lab report friday 17:00', 'Escríbela: entregar práctica viernes 17:00'), 'exam' => tr('No exams coming up', 'No hay exámenes a la vista'), _ => tr('Nothing here yet', 'Aún no hay nada aquí') },
              title: switch (_stage) { 'lang' => tr('Which language?', '¿Qué lenguaje?'), 'task' => q.trim().isEmpty ? tr('Write it: lab report friday 17:00', 'Escríbela: entregar práctica viernes 17:00') : _taskWhen(q), 'link' => tr('Link to a note', 'Enlazar una nota'), 'shelf' => tr('Which books?', '¿Qué libros?'), 'timer' => tr('How long? Or write the minutes', '¿Cuánto? O escribe los minutos'), 'progress' => tr('How far along?', '¿Cuánto llevas?'), _ => refKindOf(_stage)?.label },
              selected: _slashSel.clamp(0, items.isEmpty ? 0 : items.length - 1),
              onHover: (i) => setState(() => _slashSel = i),
              onPick: _applySlash,
            ),
      ),
    );
  }

  String _taskWhen(String q) {
    final p = parseQuick(q, DateTime.now()), d = p.due;
    return d == null ? tr('Task without a date', 'Tarea sin fecha') : '${fmtDay(d, DateTime.now())}${p.hasTime ? ', ${fmtTime(d)}' : ''}';
  }

  void _onInsert() {
    final add = NoteNav.instance.insert.value;
    if (add == null) return;
    NoteNav.instance.insert.value = null;
    final t = _body.text;
    final sel = _body.selection.isValid ? _body.selection : TextSelection.collapsed(offset: t.length);
    final (text, at) = placeSnippet(t, sel.start, sel.end, add, block: true, roomy: true);
    _body.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: at));
    _save();
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  void _onBody() {
    final sel = _body.selection, t = _body.text;
    if (_mode == 'edit' && sel.isValid) _at.value = sel.baseOffset;
    final off = sel.isValid && sel.isCollapsed && sel.baseOffset <= t.length ? sel.baseOffset : -1;

    if (_slash != null && _stage != null && _stage != 'link') {
      final typed = off > _slashAt && _slashAt < t.length && '/-'.contains(t[_slashAt]) && off > _slashAt + _slashSkip ? t.substring(_slashAt + 1 + _slashSkip, off) : null;
      if (typed == null || typed.contains('\n') || typed.length > 60) return _closeSlash();
      if (typed == _slash) return;
      if (_stage != 'table') {
        setState(() {
          if (_stage == 'look') _stage = _picked?.$1;
          _slash = typed;
          _slashSel = 0;
        });
        return;
      }
    }

    String? sq, stage;
    var at = -1;
    if (off >= 0) {
      final before = t.substring(0, off);
      final link = RegExp(r'\[\[([^\]\n\|]*)$').firstMatch(before);
      if (link != null) {
        at = link.start;
        sq = link.group(1);
        stage = 'link';
      } else {
        final ls = before.lastIndexOf('\n') + 1;
        final line = before.substring(ls), m = slashQuery.firstMatch(line), dash = m == null ? dashQuery.firstMatch(line) : null;
        final go = m == null || slashMatches(m[2]!).isEmpty ? slashStaged(line) : null;
        if (go != null && ls + go.at != _slashDismissed) {
          if (_slash != null && _slashAt == ls + go.at && _stage == go.stage) return;
          setState(() {
            _slashAt = ls + go.at;
            _slashSkip = go.skip;
            _stage = go.stage;
            _slash = go.query;
            _slashSel = 0;
          });
          if (!_slashPortal.isShowing) _slashPortal.show();
          return;
        }
        if (dash != null && dashMatches(dash[2]!).isNotEmpty && '\n```'.allMatches('\n$before').length.isEven) {
          at = ls + dash.start + dash[1]!.length;
          sq = dash[2];
        }
        if (m != null) {
          at = ls + m.start + m.group(1)!.length;
          sq = m.group(2);
        }
      }
    }
    if (sq != null && (at == _slashDismissed || (stage == null && t[at] == '/' && slashMatches(sq).isEmpty))) sq = null;
    if (sq == null && at != _slashDismissed) _slashDismissed = -1;
    if (sq != _slash || at != _slashAt) {
      setState(() {
        if (sq != _slash) _slashSel = 0;
        _stage = sq == null ? null : stage;
        _slash = sq;
        _slashAt = at;
        _slashSkip = 0;
      });
      if (sq != null && !_slashPortal.isShowing) _slashPortal.show();
      if (sq == null && _slashPortal.isShowing) _slashPortal.hide();
    }
    if (_emoji != '' || off != _emojiAt) _findEmoji(t, off);
    _aimInk();
  }

  String _known = '';

  void _onOutside() {
    final now = widget.note.body, was = _known;
    if (!mounted || now == was) return;
    _known = now;
    if (now == _body.text) return;
    if (_body.text == was) {
      _swapText(now);
    } else if (now.startsWith(was)) {
      _swapText('${_body.text}${now.substring(was.length)}');
    }
  }

  @override
  void dispose() {
    TiqoContext.hide(this);
    Vault.instance.removeListener(_onOutside);
    _inkSoon?.cancel();
    ReadAloud.instance.removeListener(_onReading);
    if (ReadAloud.instance.reads(widget.note.id)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => ReadAloud.instance.stop());
    }
    closeSaves('n:${widget.note.id}');
    final before = _titleBefore;
    if (before != null && before != widget.note.title && Vault.instance.notes.containsKey(widget.note.id)) {
      Vault.instance.whileClosing(() => Vault.instance.renameLinks(before, widget.note.title));
    }
    _body.removeListener(_onBody);
    NoteNav.instance.insert.removeListener(_onInsert);
    NoteNav.instance.jump.removeListener(_onJump);
    _at.dispose();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (NoteNav.instance.steps.value == _steps) NoteNav.instance.steps.value = null;
      _history.dispose();
      _body.dispose();
    });
    _sheet.dispose();
    final n = widget.note;
    if (_title.text.trim().isEmpty && _body.text.trim().isEmpty && n.title.trim().isEmpty && n.body.trim().isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final v = Vault.instance;
        if (v.notes.containsKey(n.id) && v.notes[n.id]!.title.trim().isEmpty && v.notes[n.id]!.body.trim().isEmpty) v.deleteNote(n);
      });
    }
    _titleFocus.dispose();
    _title.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _setBody(String text, int offset) {
    _body.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: offset.clamp(0, text.length)));
    _lastText = text;
    _save();
    setState(() {});
  }

  void _insertAt(String x) {
    final t = _body.text, sel = _body.selection;
    final at = sel.isValid ? sel.start : t.length;
    _setBody(t.replaceRange(at, sel.isValid ? sel.end : at, x), at + x.length);
  }

  List<Widget> _inkButtons() => [
        _FmtBtn(Ic.chevronLeft, tr('Back', 'Atrás'), () => setState(() => _inkRow = false)),
        for (final back in [false, true])
          for (var i = 0; i < textInks.length; i++) Center(child: InkSwatch(i, back: back, size: 44, onTap: () => _ink(back ? null : textInks[i], back ? textInks[i] : null))),
        Center(child: MarkerSwatch(size: 44, onTap: () => _wrapInk('=='))),
        _FmtBtn(SolarIconsOutline.eraser, tr('No color', 'Sin color'), () => _ink(null, null)),
      ];

  void _slashHere() {
    final sel = _body.selection, t = _body.text;
    final at = sel.isValid ? sel.start : t.length;
    _slashDismissed = -1;
    _insertAt(at == 0 || RegExp(r'\s').hasMatch(t[at - 1]) ? '/' : ' /');
  }

  void _linePrefix(String p) {
    final t = _body.text, sel = _body.selection;
    final at = sel.isValid ? sel.start : t.length;
    final start = at == 0 ? 0 : t.lastIndexOf('\n', at - 1) + 1;
    final line = t.substring(start);
    final m = RegExp(r'^(- \[[ xX]\] |[-*+] |#{1,6} |\d+\. )').firstMatch(line);
    if (m != null && m.group(0) == p) {
      _setBody(t.replaceRange(start, start + p.length, ''), at - p.length);
    } else if (m != null) {
      final old = m.group(0)!;
      _setBody(t.replaceRange(start, start + old.length, p), at - old.length + p.length);
    } else {
      _setBody(t.replaceRange(start, start, p), at + p.length);
    }
  }

  void _continueList() {
    final t = _body.text, old = _lastText;
    _lastText = t;
    final sel = _body.selection;
    if (!sel.isValid || !sel.isCollapsed || t.length != old.length + 1) return;
    final at = sel.baseOffset;
    if (at < 1 || t[at - 1] != '\n') return;
    final lineStart = t.lastIndexOf('\n', at - 2) + 1;
    final line = t.substring(lineStart, at - 1);
    final m = RegExp(r'^(\s*)([-*+] \[[ xX]\] |[-*+] |(\d+)\. |> )').firstMatch(line);
    if (m == null || line == '> ' && t.startsWith('>', at)) return;
    if (line.trim() == m.group(0)!.trim()) {
      final text = '${t.substring(0, lineStart)}\n${t.substring(at)}';
      _body.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: lineStart + 1));
      _lastText = text;
      return;
    }
    var marker = m.group(2)!;
    if (marker.contains('[')) marker = '${marker.substring(0, marker.indexOf('['))}[ ] ';
    final num = m.group(3);
    if (num != null) marker = '${int.parse(num) + 1}. ';
    final add = '${m.group(1)}$marker';
    final text = t.substring(0, at) + add + t.substring(at);
    _body.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: at + add.length));
    _lastText = text;
  }

  void _save() {
    final title = _title.text.trim(), body = _body.text;
    saveSoon('n:${widget.note.id}', () {
      if (!Vault.instance.notes.containsKey(widget.note.id)) return;
      _known = body;
      Vault.instance.updateNote(widget.note, (n) {
        n.title = title;
        n.body = body;
      });
    });
  }

  void _toggleCheck(int block, int idx) {
    final bs = splitBlocks(_body.text);
    if (block < 0 || block >= bs.length) return;
    final next = toggledCheck(bs[block].source, idx);
    if (next == null) return;
    _swapText(_body.text.replaceRange(bs[block].start, bs[block].end, next));
    haptic();
  }

  void _swapText(String text) {
    final at = _body.selection.isValid ? min(_body.selection.baseOffset, text.length) : 0;
    _setBody(text, at);
  }

  void _sourceChange(int block, String source, String? label) {
    final bs = splitBlocks(_body.text);
    if (block < 0 || block >= bs.length) return;
    final text = _body.text.replaceRange(bs[block].start, bs[block].end, source);
    label == null ? _swapText(text) : _blockChange(text, label);
  }

  void _blockChange(String text, String label) {
    final before = _body.text;
    _swapText(text);
    toast(context, label, onUndo: () {
      if (!mounted || _body.text != text) return;
      if (!_steps.undo()) _swapText(before);
    });
  }

  void _moveHere(int by) {
    final t = _body.text, at = _body.selection.baseOffset;
    if (at < 0) return;
    final bs = splitBlocks(t);
    final i = bs.lastIndexWhere((b) => b.start <= at);
    if (i < 0) return;
    final next = moveBlock(t, i, by < 0 ? i - 1 : i + 2);
    if (next == null) return;
    final to = splitBlocks(next)[i + by];
    _setBody(next, to.start + min(at - bs[i].start, to.end - to.start));
  }

  void _editAt(NoteBlock b) {
    if (NoteNav.instance.mode == 'read') NoteNav.instance.setMode(Nav.instance.wide ? 'split' : 'edit');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      final at = min(b.end, _body.text.length), line = _body.text.substring(0, at).split('\n').last;
      if (line == '>') return _setBody(_body.text.replaceRange(at, at, ' '), at + 1);
      _body.selection = TextSelection.collapsed(offset: at);
    });
  }

  String? _mode;
  bool _wrote = false;

  @override
  Widget build(BuildContext context) {
    final nn = context.watch<NoteNav>();
    context.watch<Vault>();
    final n = widget.note;
    final narrow = MediaQuery.sizeOf(context).width < 720;
    final mode = narrow && nn.mode == 'split' ? 'edit' : nn.mode;
    if (mode != 'read') _wrote = true;
    if (_mode != null && _mode != mode && mode == 'read') WidgetsBinding.instance.addPostFrameCallback((_) => _focus.unfocus());
    _mode = mode;

    final meta = _NoteMeta(note: n, body: _body.text, onFolder: () => _pickFolder(context));
    final editor = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Focus(
          onFocusChange: (on) {
            if (!on) flushSaves('n:${widget.note.id}');
            if (on) {
              _titleBefore = widget.note.title;
            } else if (_titleBefore != null && _titleBefore != widget.note.title) {
              final n = Vault.instance.renameLinks(_titleBefore!, widget.note.title);
              if (n > 0) toast(context, tr('Links updated in $n ${n == 1 ? 'note' : 'notes'}', 'Enlaces actualizados en $n ${n == 1 ? 'nota' : 'notas'}'));
              _titleBefore = null;
            }
          },
          child: TextField(
            controller: _title,
            focusNode: _titleFocus,
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => _focus.requestFocus(),
            onChanged: (_) => _save(),
            style: _titleStyle,
            cursorColor: Tq.of(context).accent,
            decoration: InputDecoration(
              hintText: tr('Title', 'Título'),
              hintStyle: TextStyle(color: C.dim),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              isDense: true,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ),
        const SizedBox(height: 6),
        meta,
        PostItStrip(place: 'n:${widget.note.id}', row: true),
        const SizedBox(height: 20),
        Expanded(
          child: Shortcuts(
            shortcuts: const {
              SingleActivator(LogicalKeyboardKey.keyB, control: true): _WrapIntent('**'),
              SingleActivator(LogicalKeyboardKey.keyI, control: true): _WrapIntent('*'),
              SingleActivator(LogicalKeyboardKey.keyE, control: true): _WrapIntent('`'),
              SingleActivator(LogicalKeyboardKey.keyX, control: true, shift: true): _WrapIntent('~~'),
              SingleActivator(LogicalKeyboardKey.keyH, control: true, shift: true): _WrapIntent('=='),
              SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): _MoveIntent(-1),
              SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): _MoveIntent(1),
            },
            child: Actions(
              actions: {
                UndoTextIntent: CallbackAction<UndoTextIntent>(onInvoke: (_) => _steps.undo()),
                RedoTextIntent: CallbackAction<RedoTextIntent>(onInvoke: (_) => _steps.redo()),
                _MoveIntent: CallbackAction<_MoveIntent>(onInvoke: (i) {
                  _moveHere(i.by);
                  return null;
                }),
                _WrapIntent: CallbackAction<_WrapIntent>(
                  onInvoke: (i) {
                    _wrapInk(i.mark);
                    return null;
                  },
                ),
              },
              child: OverlayPortal(
                controller: _slashPortal,
                overlayChildBuilder: _slashOverlay,
                child: OverlayPortal(
                controller: _emojiPortal,
                overlayChildBuilder: _emojiOverlay,
                child: OverlayPortal(
                controller: _inkPortal,
                overlayChildBuilder: _inkOverlay,
                child: NotificationListener<ScrollUpdateNotification>(
                onNotification: (_) {
                  if (_inkPortal.isShowing || _emoji != null) setState(() {});
                  return false;
                },
                child: MarkerLayer(
                repaint: Listenable.merge([_body, _sheet]),
                child: CaretTaps(
                child: TextField(
                controller: _body,
                scrollController: _sheet,
                focusNode: _focus,
                onChanged: (_) {
                  _continueList();
                  _save();
                  if (mode != 'edit') setState(() {});
                },
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                style: TextStyle(fontSize: Fs.base, height: 1.6, color: kText, fontWeight: FontWeight.w500),
                strutStyle: StrutStyle.disabled,
                cursorColor: C.text,
                cursorWidth: 1.6,
                cursorHeight: 19,
                cursorRadius: const Radius.circular(1),
                decoration: InputDecoration(
                  hintText: touchUI(context) ? tr('Write here, or / for blocks…', 'Escribe aquí, o / para bloques…') : tr('Write in Markdown. / for blocks, : for emoji, [[ to link, # to tag…', 'Escribe en Markdown. / para bloques, : para emojis, [[ para enlazar, # para etiquetar…'),
                  hintStyle: TextStyle(color: C.dim),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              ),
              ),
              ),
              ),
              ),
              ),
            ),
          ),
        ),
        if (touchUI(context))
          ListenableBuilder(
            listenable: _focus,
            builder: (context, _) => !_focus.hasFocus
                ? const SizedBox.shrink()
                : TextFieldTapRegion(child: Padding(
                    padding: EdgeInsets.only(top: 8, bottom: 8 + (MediaQuery.viewInsetsOf(context).bottom > 0 ? 0 : MediaQuery.viewPaddingOf(context).bottom)),
                    child: Container(
                      height: 50,
                      decoration: BoxDecoration(
                        color: M.card2,
                        borderRadius: BorderRadius.circular(25),
                        border: Border.all(color: C.line),
                        boxShadow: Sh.float,
                      ),
                      child: Row(children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: const BorderRadius.horizontal(left: Radius.circular(25)),
                            child: EdgeFade(
                              horizontal: true,
                              top: 24,
                              bottom: 32,
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                children: _inkRow ? _inkButtons() : [
                                  _FmtBtn(Ic.plus, tr('Insert block', 'Insertar bloque'), _slashHere),
                                  _FmtBtn(Ic.smiley, tr('Emoji and stickers', 'Emojis y pegatinas'), _emojiHere),
                                  _FmtBtn(Ic.palette, tr('Colour', 'Color'), () => setState(() => _inkRow = true)),
                                  _FmtBtn(SolarIconsOutline.checkSquare, tr('Checkbox', 'Casilla'), () => _linePrefix('- [ ] ')),
                                  _FmtBtn(Icons.format_list_bulleted_rounded, tr('List', 'Lista'), () => _linePrefix('- ')),
                                  _FmtBtn(Icons.format_list_numbered_rounded, tr('Numbered list', 'Lista numerada'), () => _linePrefix('1. ')),
                                  _FmtBtn(SolarIconsOutline.text, tr('Title', 'Título'), () => _linePrefix('## ')),
                                  _FmtBtn(SolarIconsOutline.textBold, tr('Bold', 'Negrita'), () => _wrapInk('**')),
                                  _FmtBtn(SolarIconsOutline.textItalic, tr('Italic', 'Cursiva'), () => _wrapInk('*')),
                                  _FmtBtn(SolarIconsOutline.textCross, tr('Strikethrough', 'Tachado'), () => _wrapInk('~~')),
                                  _FmtBtn(SolarIconsOutline.penNewRound, tr('Highlight', 'Subrayar'), () => _wrapInk('==')),
                                  _FmtBtn(Icons.format_quote_rounded, tr('Quote', 'Cita'), () => _linePrefix('> ')),
                                  _FmtBtn(Icons.code_rounded, tr('Code', 'Código'), () => _wrapInk('`')),
                                  _FmtBtn(Icons.functions_rounded, tr('Formula (LaTeX)', 'Fórmula (LaTeX)'), () => _wrapInk('\$')),
                                  _FmtBtn(SolarIconsOutline.microphone, tr('Voice note', 'Nota de voz'), () async {
                                    final t = await recordVoiceBlock(context);
                                    if (t != null && mounted) _insertAt(t);
                                  }),
                                  _FmtBtn(SolarIconsOutline.hashtag, tr('Tag', 'Etiqueta'), () => _insertAt('#')),
                                  _FmtBtn(SolarIconsOutline.linkMinimalistic, tr('Link note', 'Enlazar nota'), () => _insertAt('[[')),
                                ],
                              ),
                            ),
                          ),
                        ),
                        SizedBox(width: 1, height: 26, child: ColoredBox(color: C.active)),
                        Padding(
                          padding: const EdgeInsets.only(left: 2, right: 4),
                          child: _FmtBtn(Icons.keyboard_hide_rounded, tr('Hide keyboard', 'Ocultar teclado'), () => _focus.unfocus()),
                        ),
                      ]),
                    ),
                  )),
          ),
      ],
    );

    Widget preview({double left = 28, double right = 28, bool title = true, bool links = true}) => NoteFlow(
          key: _flow,
          at: _at,
          text: _body.text,
          left: left,
          right: right,
          onChange: _blockChange,
          onEdit: _editAt,
          header: !title
              ? const SizedBox(height: 14)
              : Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 20),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (n.cover >= 0 || coverImage(n) != null) ...[_CoverEdit(note: n, shown: mode == 'read'), const SizedBox(height: Sp.lg)],
                    Text(_title.text.trim().isEmpty ? tr('Untitled', 'Sin título') : _title.text.trim(), style: _titleStyle),
                    const SizedBox(height: 6),
                    meta,
                    PostItStrip(place: 'n:${n.id}', row: true),
                  ]),
                ),
          footer: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_body.text.trim().isEmpty) _WriteHere(onTap: () => nn.setMode(narrow ? 'edit' : 'split')),
            const SizedBox(height: Sp.x2),
            if (links) _Links(note: n),
          ]),
          block: (b, index) => b.kind == BlockKind.front
              ? NoteProps(b.source)
              : SpokenBlock(note: n.id, start: () => b.start, child: NoteMd(
                  b.source,
                  folder: n.folder,
                  trail: {n.id},
                  raw: rawBlock(b),
                  onCheck: (i) => _toggleCheck(index(), i),
                  onSource: (s, label) => _sourceChange(index(), s, label),
                )),
        );

    return NoteFeet(notes: footnotesOf(_body.text), child: Stack(fit: StackFit.expand, children: [
      LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth, h = c.maxHeight;
      final covered = n.cover >= 0 || coverImage(n) != null;
      if (narrow) {
        final tall = covered && h > 460 && MediaQuery.viewInsetsOf(context).bottom == 0 ? 84.0 : 0.0;
        return Stack(children: [
          if (_wrote)
            _Pane(
              tick: mode,
              show: mode != 'read',
              from: -18,
              rect: Rect.fromLTWH(M.side, 4, w - M.side * 2, h - 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [if (covered) _CoverTop(note: n, height: tall, shown: mode != 'read'), Expanded(child: editor)]),
            ),
          _Pane(tick: mode, show: mode == 'read', from: 18, rect: Rect.fromLTWH(0, 0, w, h), child: preview(left: M.side, right: M.side)),
        ]);
      }
      const side = kSide, gap = Sp.xl;
      final links = mode != 'split' && w >= 860;
      final half = (w - side * 2 - gap) / 2;
      final room = w - side * 2 - (links ? 240 + gap : 0);
      final col = min(760.0, room), x = side + (room - col) / 2;
      final tall = !covered || h < 420 ? 0.0 : (h < 640 ? 72.0 : 112.0), top = tall == 0 ? 4.0 : 4 + tall + Sp.lg;
      final editRect = mode == 'edit' ? Rect.fromLTWH(x, top, col, h - top) : Rect.fromLTWH(side, top, half, h - top);
      final readRect = mode == 'split' ? Rect.fromLTWH(side + half + gap, top, half, h - top - 14) : Rect.fromLTWH(x - side, 0, col + side * 2, h);
      return Stack(children: [
        if (tall > 0 && mode != 'read')
          AnimatedPositioned(
            key: const ValueKey('cover-top'),
            duration: reduceMotion ? Duration.zero : Mo.panel,
            curve: Mo.settle,
            left: mode == 'edit' ? x : side,
            top: 4,
            width: mode == 'edit' ? col : w - side * 2,
            height: tall,
            child: _CoverEdit(note: n, height: tall),
          ),
        if (_wrote) _Pane(tick: mode, show: mode != 'read', from: -28, rect: editRect, child: EdgeFade(top: 0, bottom: 40, child: editor)),
        _Pane(
          tick: mode,
          show: mode != 'edit',
          from: 28,
          rect: readRect,
          child: mode == 'split'
              ? ReadPaper(child: preview(right: 22, title: false))
              : preview(left: side, right: side, links: !links),
        ),
        if (links)
          Positioned(
            right: side,
            top: 12,
            width: 240,
            bottom: 0,
            child: EdgeFade(child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: Sp.xl),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [NoteOutline(body: _body, at: _at, onGo: _goTo), _Links(note: n)]),
            )),
          ),
      ]);
      }),
      Positioned(left: 0, right: 0, bottom: Sp.lg + (narrow ? MediaQuery.viewPaddingOf(context).bottom : 0), child: Center(child: ReadAloudBar(note: n.id))),
    ]));
  }

  Future<void> _pickFolder(BuildContext context) async {
    final v = Vault.instance;
    final ctrl = TextEditingController(text: widget.note.folder);
    final done = await showSqDialog<bool>(
      context,
      width: 400,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr('Folder', 'Carpeta'),
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: kText),
            ),
            const SizedBox(height: 12),
            Field(controller: ctrl, hint: tr('Name (use / for subfolders)', 'Nombre (usa / para subcarpetas)'), autofocus: true, icon: Ic.folder, onSubmit: (_) => Navigator.pop(ctx, true)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final f in v.folders) Chip2(f, icon: Ic.folder, onTap: () => ctrl.text = f)],
            ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerRight,
              child: Btn(tr('Save', 'Guardar'), primary: true, onTap: () => Navigator.pop(ctx, true)),
            ),
          ],
        ),
      ),
    );
    final f = ctrl.text.trim();
    Future.delayed(Mo.slow + const Duration(milliseconds: 200), ctrl.dispose);
    if (done != true) return;
    if (f != widget.note.folder && v.notes.containsKey(widget.note.id)) v.updateNote(widget.note, (n) => n.folder = f);
  }
}

class _MoveIntent extends Intent {
  const _MoveIntent(this.by);
  final int by;
}

class _WrapIntent extends Intent {
  const _WrapIntent(this.mark);
  final String mark;
}

TextStyle get _titleStyle => TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -1, height: 1.2);

class _Pane extends StatefulWidget {
  const _Pane({required this.tick, required this.show, required this.from, required this.rect, required this.child});
  final String tick;
  final bool show;
  final double from;
  final Rect rect;
  final Widget child;

  @override
  State<_Pane> createState() => _PaneState();
}

class _PaneState extends State<_Pane> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: Mo.panel, value: 1);
  double _dx = 0;
  bool _fade = false;

  @override
  void didUpdateWidget(_Pane old) {
    super.didUpdateWidget(old);
    if (old.tick == widget.tick || !widget.show || reduceMotion) return;
    _fade = !old.show;
    _dx = old.show ? old.rect.left - widget.rect.left : widget.from;
    if (_dx != 0 || _fade) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Positioned.fromRect(
        rect: widget.rect,
        child: Offstage(
          offstage: !widget.show,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, child) {
              final t = Mo.settle.transform(_c.value);
              return Opacity(opacity: _fade ? Mo.enter.transform(_c.value) : 1, child: Transform.translate(offset: Offset(_dx * (1 - t), 0), child: child));
            },
            child: widget.child,
          ),
        ),
      );
}

class _MenuGrow extends StatelessWidget {
  const _MenuGrow({super.key, required this.up, required this.child});
  final bool up;
  final Widget child;

  @override
  Widget build(BuildContext context) => reduceMotion
      ? child
      : TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: Mo.base,
          curve: Mo.settle,
          builder: (_, t, child) => Opacity(opacity: t, child: Transform.scale(scale: .94 + .06 * t, alignment: up ? Alignment.bottomLeft : Alignment.topLeft, child: child)),
          child: child,
        );
}

class _WriteHere extends StatelessWidget {
  const _WriteHere({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Transform.translate(
          offset: const Offset(-10, 0),
          child: Hover(
            onTap: onTap,
            r: R.sm,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            builder: (h) => Text(tr('This page is blank. Start writing', 'Esta página está en blanco. Empieza a escribir'), style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w500, color: h ? C.text2 : C.dim)),
          ),
        ),
      );
}

MarkdownStyleSheet mdStyle(BuildContext context) {
  final a = Tq.of(context).accent;
  final base = TextStyle(fontSize: Fs.base, height: 1.65, color: kText, fontWeight: FontWeight.w500);
  return MarkdownStyleSheet(
    p: base,
    h1: base.copyWith(fontSize: Fs.x2, fontWeight: FontWeight.w700, height: 1.3, letterSpacing: -.5),
    h2: base.copyWith(fontSize: Fs.xl, fontWeight: FontWeight.w700, height: 1.3, letterSpacing: -.3),
    h3: base.copyWith(fontSize: 18, fontWeight: FontWeight.w600),
    h4: base.copyWith(fontSize: Fs.lg, fontWeight: FontWeight.w600),
    strong: const TextStyle(fontWeight: FontWeight.w700),
    del: TextStyle(decoration: TextDecoration.lineThrough, color: kMuted),
    em: const TextStyle(fontStyle: FontStyle.italic),
    a: TextStyle(color: a, fontWeight: FontWeight.w500, decoration: TextDecoration.underline, decorationColor: a.withValues(alpha: .4)),
    code: TextStyle(fontFamily: 'GeistMono', fontSize: Fs.sm, color: Color.lerp(a, C.text, .5), backgroundColor: C.veil(.07)),
    codeblockDecoration: const BoxDecoration(),
    codeblockPadding: EdgeInsets.zero,
    blockquoteDecoration: BoxDecoration(border: Border(left: BorderSide(color: C.picked, width: 3))),
    blockquotePadding: const EdgeInsets.fromLTRB(16, 2, 10, 2),
    blockquote: base.copyWith(color: kMuted),
    listBullet: base.copyWith(color: kMuted),
    horizontalRuleDecoration: BoxDecoration(
      border: Border(top: BorderSide(color: C.active, width: 1.5)),
    ),
    tableBorder: TableBorder(horizontalInside: BorderSide(color: C.line)),
    tableHeadAlign: TextAlign.left,
    tableCellsPadding: const EdgeInsets.fromLTRB(0, 9, 16, 9),
    tableHead: base.copyWith(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.faint),
    tableBody: base,
  );
}

class _Links extends StatelessWidget {
  const _Links({required this.note});
  final Note note;

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final back = v.backlinks(note);
    final out = note.links.where((l) => !looksLikeFile(l)).toSet().toList();
    final tags = note.tags.toSet().toList();
    if (back.isEmpty && out.isEmpty && tags.isEmpty) {
      if (touchUI(context)) return const SizedBox.shrink();
      return Text(tr('On its own for now. Write [[ to connect it with another note.', 'De momento va por libre. Escribe [[ para unirla con otra nota.'), style: TextStyle(color: C.dim, fontSize: Fs.sm, height: 1.45));
    }
    Widget head(String t, int n) => Padding(
      padding: const EdgeInsets.only(bottom: Sp.sm),
      child: Text.rich(
        TextSpan(children: [
          TextSpan(text: t),
          TextSpan(text: '  $n', style: TextStyle(color: C.dim, fontFeatures: [FontFeature.tabularFigures()])),
        ]),
        style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint),
      ),
    );
    final parts = [
      if (back.isNotEmpty)
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          head(tr('Mentioned in', 'La mencionan'), back.length),
          for (final b in back)
            Transform.translate(
              offset: const Offset(-10, 0),
              child: Hover(
                onTap: () => NoteNav.instance.openNote(b.id),
                r: R.sm,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                builder: (h) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(b.title.isEmpty ? tr('Untitled', 'Sin título') : b.title,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: h ? C.text : C.text2)),
                  if (_mention(b) case final m when m.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(m, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: C.faint, height: 1.4)),
                    ),
                ]),
              ),
            ),
        ]),
      if (out.isNotEmpty)
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          head(tr('Links to', 'Enlaza a'), out.length),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final l in out)
              Chip2(l, icon: v.byTitle(l) == null ? Ic.circleDashed : Ic.link, onTap: () => NoteNav.instance.openNote((v.byTitle(l) ?? v.newNote(title: l, folder: note.folder)).id)),
          ]),
        ]),
      if (tags.isNotEmpty)
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          head(tr('Tags', 'Etiquetas'), tags.length),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final t in tags) Chip2(t, icon: Ic.hash, color: tagColor(t), onTap: () => NoteNav.instance.filter(tag: t)),
          ]),
        ]),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, p) in parts.indexed) Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : Sp.lg + 2), child: p),
    ]);
  }

  String _mention(Note b) {
    final t = note.title.toLowerCase();
    for (final l in b.body.split('\n')) {
      if (!Note.linkRe.allMatches(l).any((m) => m[1]!.trim().toLowerCase() == t)) continue;
      final p = plainLine(l.replaceFirst(RegExp(r'^\s*(#+|>|[-*+]|\d+[.)])\s+(\[[ xX]\]\s+)?'), ''));
      return p.toLowerCase() == t ? '' : p;
    }
    return '';
  }
}

class _NoteMeta extends StatelessWidget {
  const _NoteMeta({required this.note, required this.body, required this.onFolder});
  final Note note;
  final String body;
  final VoidCallback onFolder;

  @override
  Widget build(BuildContext context) {
    final all = checksIn(body), done = checksDone(body);
    final words = note.words;
    return Transform.translate(
      offset: const Offset(-6, 0),
      child: Wrap(spacing: 6, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
        _Meta(Ic.folder, note.folder.isEmpty ? tr('No folder', 'Sin carpeta') : note.folder, onTap: onFolder),
        _Meta(Ic.clock, DateFormat(Lang.es ? "d MMM, $hourFmt" : "MMM d, $hourFmt", Lang.code).format(note.updated)),
        _Meta(Ic.alignLeft, tr('$words ${words == 1 ? 'word' : 'words'}', '$words ${words == 1 ? 'palabra' : 'palabras'}')),
        if (all > 0)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(width: dotsWidth(min(all, 12), 6), child: DotTrack.count(done, all, dot: 6)),
              const SizedBox(width: 4),
              Text(tr('$done of $all', '$done de $all'), style: TextStyle(fontSize: Fs.xs, color: C.muted, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()])),
            ]),
          ),
      ]),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta(this.icon, this.text, {this.onTap});
  final IconData icon;
  final String text;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Hover(
    onTap: onTap,
    r: 8,
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
    builder: (h) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: kFaint),
        const SizedBox(width: 5),
        Text(
          text,
          style: TextStyle(fontSize: Fs.xs, color: kMuted, fontWeight: FontWeight.w500),
        ),
      ],
    ),
  );
}

class MdController extends TextEditingController {
  MdController({super.text});

  static final _inline = RegExp('$_marks|(${MarkSyntax.source})|(\\\$(?![\\s\$])[^\$\\n]+\\\$)|(?:$inkSource)|($stickerSource|\\[\\^[^\\]\\s]+\\])', unicode: true);
  static const _marks = r'(\[\[[^\]]+\]\])|(\*\*[^*\n]+\*\*)|(`[^`\n]+`)|((?<![\w#])#[\p{L}\d_/-]+)|(\*[^*\n]+\*)|(\{\{[^{}\n]+\}\})';

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final a = Tq.of(context).accent;
    final base = style ?? const TextStyle();
    final spans = <InlineSpan>[];
    final lines = text.split('\n');
    var fence = false;
    for (var li = 0; li < lines.length; li++) {
      final line = lines[li];
      var ls = base;
      final edge = line.trimLeft().startsWith('```');
      if (edge) fence = !fence;
      if (fence && !edge) {
        spans.add(TextSpan(text: line, style: base.copyWith(fontFamily: 'GeistMono', fontSize: Fs.md)));
        if (li < lines.length - 1) spans.add(TextSpan(text: '\n', style: base));
        continue;
      }
      final h = RegExp(r'^(#{1,6}) ').firstMatch(line);
      if (h != null) {
        final lvl = h.group(1)!.length;
        ls = base.copyWith(fontSize: [26.0, 21.0, 18.0, 16.5, 16.0, 15.5][lvl - 1], fontWeight: FontWeight.w600, height: 1.4);
        spans.add(
          TextSpan(
            text: h.group(0),
            style: ls.copyWith(color: kFaint),
          ),
        );
        _inlineSpans(line.substring(h.end), ls, a, spans);
      } else if (line.startsWith('> ')) {
        spans.add(
          TextSpan(
            text: '> ',
            style: base.copyWith(color: a, fontWeight: FontWeight.w600),
          ),
        );
        _inlineSpans(line.substring(2), base.copyWith(color: kMuted, fontStyle: FontStyle.italic), a, spans);
      } else if (RegExp(r'^\s*[-*] \[( |x|X)\] ').hasMatch(line)) {
        final m = RegExp(r'^\s*[-*] \[( |x|X)\] ').firstMatch(line)!;
        final done = m.group(1) != ' ';
        spans.add(
          TextSpan(
            text: m.group(0),
            style: base.copyWith(color: a, fontFamily: 'GeistMono', fontSize: Fs.md),
          ),
        );
        _inlineSpans(
          line.substring(m.end),
          done ? base.copyWith(color: kMuted, decoration: TextDecoration.lineThrough, decorationColor: kMuted) : base,
          a,
          spans,
        );
      } else if (RegExp(r'^\s*([-*]|\d+\.) ').hasMatch(line)) {
        final m = RegExp(r'^\s*([-*]|\d+\.) ').firstMatch(line)!;
        spans.add(
          TextSpan(
            text: m.group(0),
            style: base.copyWith(color: a, fontWeight: FontWeight.w600),
          ),
        );
        _inlineSpans(line.substring(m.end), base, a, spans);
      } else if (line.startsWith('```')) {
        spans.add(
          TextSpan(
            text: line,
            style: base.copyWith(fontFamily: 'GeistMono', color: kFaint, fontSize: Fs.sm),
          ),
        );
      } else {
        _inlineSpans(line, base, a, spans);
      }
      if (li < lines.length - 1) spans.add(TextSpan(text: '\n', style: base));
    }
    return TextSpan(style: base, children: spans);
  }

  void _inlineSpans(String s, TextStyle st, Color a, List<InlineSpan> out) {
    if (s.contains('](tiqo-')) {
      final m = refRe.firstMatch(s);
      if (m != null) {
        final dim = st.copyWith(color: C.ghost, fontSize: Fs.micro);
        _inlineSpans(s.substring(0, m.start), st, a, out);
        out
          ..add(TextSpan(text: '[', style: dim))
          ..add(TextSpan(text: m[1], style: st.copyWith(fontWeight: FontWeight.w600)))
          ..add(TextSpan(text: ']', style: dim))
          ..add(TextSpan(text: s.substring(m.start + 2 + m[1]!.length, m.end), style: dim.copyWith(fontSize: .1, letterSpacing: 0, color: Colors.transparent)));
        return _inlineSpans(s.substring(m.end), st, a, out);
      }
    }
    var i = 0;
    for (final m in _inline.allMatches(s)) {
      if (m.start > i) out.add(TextSpan(text: s.substring(i, m.start), style: st));
      final t = m.group(0)!;
      if (m.group(6) != null) {
        out
          ..add(TextSpan(text: '{{', style: st.copyWith(color: C.dim)))
          ..add(TextSpan(text: t.substring(2, t.length - 2), style: st.copyWith(backgroundColor: C.veil(.07))))
          ..add(TextSpan(text: '}}', style: st.copyWith(color: C.dim)));
        i = m.end;
        continue;
      }
      if (m.group(9) != null) {
        out.add(TextSpan(text: t, style: st));
        i = m.end;
        continue;
      }
      if (m.group(10) != null) {
        final c = inkColor(m[10]!) ?? C.text, back = m[11] == 'mark';
        final from = out.fold(0, (n, x) => n + ((x as TextSpan).text?.length ?? 0)), at = selection.isCollapsed ? selection.baseOffset : -1;
        TextSpan tag(String t, int from) => TextSpan(text: t, style: at > from && at < from + t.length ? st.copyWith(color: C.faint, fontSize: Fs.xs) : st.copyWith(color: C.veil(0), fontSize: .01, letterSpacing: 0));
        out.add(tag(m[10]!, from));
        _inlineSpans(m[12]!, back ? st.copyWith(backgroundColor: inkTag(c)) : st.copyWith(color: inkOn(c)), a, out);
        out.add(tag(m[13]!, from + m[10]!.length + m[12]!.length));
        i = m.end;
        continue;
      }
      if (m.group(14) != null) {
        out.add(TextSpan(text: t, style: st.copyWith(color: C.faint)));
        i = m.end;
        continue;
      }
      if (m.group(7) != null) {
        final ink = st.copyWith(backgroundColor: markerTag);
        out.add(TextSpan(text: '==', style: ink.copyWith(color: C.faint)));
        _inlineSpans(m.group(8)!, ink, a, out);
        out.add(TextSpan(text: '==', style: ink.copyWith(color: C.faint)));
        i = m.end;
        continue;
      }
      final TextStyle x;
      if (m.group(1) != null) {
        x = st.copyWith(color: a, fontWeight: FontWeight.w600, backgroundColor: a.withValues(alpha: .1));
      } else if (m.group(2) != null) {
        x = st.copyWith(fontWeight: FontWeight.w600);
      } else if (m.group(3) != null) {
        x = st.copyWith(fontFamily: 'GeistMono', fontSize: Fs.md, color: Color.lerp(a, C.text, .5), backgroundColor: C.veil(.07));
      } else if (m.group(4) != null) {
        x = st.copyWith(color: C.ink(tagColor(t.substring(1))), fontWeight: FontWeight.w600);
      } else {
        x = st.copyWith(fontStyle: FontStyle.italic);
      }
      out.add(TextSpan(text: t, style: x));
      i = m.end;
    }
    if (i < s.length) out.add(TextSpan(text: s.substring(i), style: st));
  }
}

Future<String?> newNoteFolder(BuildContext context, String parent) async {
  final leaf = parent.split('/').last;
  final name = await askText(context, parent.isEmpty ? tr('New folder', 'Nueva carpeta') : tr('New folder in $leaf', 'Nueva carpeta en $leaf'), hint: tr('Name', 'Nombre'), ok: tr('Create', 'Crear'));
  final clean = (name ?? '').split('/').map((x) => x.trim()).where((x) => x.isNotEmpty).join('/');
  if (clean.isEmpty) return null;
  final path = parent.isEmpty ? clean : '$parent/$clean';
  Vault.instance.addNoteFolder(path);
  return path;
}

Future<void> noteFolderMenu(BuildContext context, String f, Offset at, {required VoidCallback onNote, required VoidCallback onFolder}) async {
  final v = Vault.instance;
  final r = await menuAt(context, at, [
    MenuOpt('note', tr('New note here', 'Nueva nota aquí'), icon: Ic.squarePen),
    MenuOpt('folder', tr('New subfolder', 'Nueva subcarpeta'), icon: Ic.folder),
    MenuOpt('rename', tr('Rename', 'Renombrar'), icon: Ic.pencil, divider: true),
    MenuOpt('delete', tr('Delete folder', 'Borrar carpeta'), icon: Ic.trash2, danger: true),
  ]);
  if (!context.mounted) return;
  switch (r) {
    case 'note':
      onNote();
    case 'folder':
      onFolder();
    case 'rename':
      final name = await askText(context, tr('Rename folder', 'Renombrar carpeta'), initial: f.split('/').last, ok: tr('Rename', 'Renombrar'));
      if (name == null || name.trim().isEmpty) return;
      final parent = f.contains('/') ? f.substring(0, f.lastIndexOf('/')) : '';
      final to = parent.isEmpty ? name.trim() : '$parent/${name.trim()}';
      v.renameNoteFolder(f, to);
      if (NoteNav.instance.folder == f) NoteNav.instance.filter(folder: to);
    case 'delete':
      final n = v.notes.values.where((x) => x.folder == f || x.folder.startsWith('$f/')).length;
      if (n == 0 || await confirmSq(context, tr('Delete the folder ${f.split('/').last}?', '¿Borrar la carpeta ${f.split('/').last}?'), tr('Its $n notes aren\'t deleted: they move to the parent folder.', 'Sus $n notas no se borran: pasan a la carpeta de arriba.'))) {
        v.deleteNoteFolder(f);
        if (NoteNav.instance.folder == f) NoteNav.instance.filter();
      }
  }
}

class VaultPanel extends StatefulWidget {
  const VaultPanel({super.key, this.onPicked});
  final VoidCallback? onPicked;

  @override
  State<VaultPanel> createState() => _VaultPanelState();
}

class _VaultPanelState extends State<VaultPanel> {
  String _tab = 'folders';
  final Set<String> _closed = {};
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final nn = context.watch<NoteNav>();

    final byFolder = <String, List<Note>>{for (final f in v.folders) f: []};
    for (final n in v.notes.values) {
      byFolder.putIfAbsent(n.folder, () => []).add(n);
    }
    for (final l in byFolder.values) {
      l.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    }
    final folders = byFolder.keys.where((f) => f.isNotEmpty).toList()..sort();
    final tags = <String, int>{};
    for (final n in v.notes.values) {
      for (final t in n.tags.toSet()) {
        tags[t] = (tags[t] ?? 0) + 1;
      }
    }

    _Row noteRow(Note n, int depth) {
      final on = nn.open == n.id;
      return (
        depth,
        on,
        _TreeRow(
          depth: depth,
          // Una hoja con líneas: se lee como «documento» a la primera, y la abierta va rellena.
          icon: on ? IcF.fileText : Ic.fileText,
          label: n.title.isEmpty ? tr('Untitled', 'Sin título') : n.title,
          on: on,
          onSecondary: (at) => _noteMenu(context, n, at),
          onTap: () {
            nn.openNote(n.id);
            Nav.instance.go(Dest.notes);
            widget.onPicked?.call();
          },
        ),
      );
    }

    final specs = <_Row>[];
    if (_tab == 'folders') {
      for (final f in folders) {
        final open = !_closed.contains(f);
        final depth = '/'.allMatches(f).length;
        final on = nn.folder == f && nn.open == null;
        specs.add((
          depth,
          on,
          _TreeRow(
            depth: depth,
            icon: open ? IcF.folderOpen : IcF.folder,
            iconColor: folderColor(f),
            label: f.split('/').last,
            count: byFolder[f]!.length,
            on: on,
            chevron: open,
            onTap: () => setState(() => open ? _closed.add(f) : _closed.remove(f)),
            onDouble: () => nn.filter(folder: f),
            onSecondary: (at) => _folderMenu(context, f, at),
          ),
        ));
        if (open) {
          for (final n in byFolder[f]!) {
            specs.add(noteRow(n, depth + 1));
          }
        }
      }
      for (final n in byFolder[''] ?? const <Note>[]) {
        specs.add(noteRow(n, 0));
      }
    }
    final rows = <Widget>[for (final sp in specs) sp.$3];
    if (_tab != 'folders') {
      final ts = tags.keys.toList()..sort();
      for (final t in ts) {
        rows.add(
          _TreeRow(
            depth: 0,
            icon: Ic.hash,
            iconColor: C.ink(tagColor(t)),
            label: t,
            count: tags[t],
            on: nn.tag == t,
            onTap: () {
              nn.filter(tag: t);
              Nav.instance.go(Dest.notes);
            },
          ),
        );
      }
      if (ts.isEmpty) {
        rows.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(PanelRow.padL, 14, PanelRow.padL, 0),
            child: Text(tr('Write #tag in a note', 'Escribe #etiqueta en una nota'), style: TextStyle(color: kFaint)),
          ),
        );
      }
    }

    return ColoredBox(
      color: Colors.transparent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelTop(
            title: tr('Vault', 'Bóveda'),
            actions: [
              IconBtn(Ic.sunrise, size: 28, iconSize: 16, tip: tr('Today\'s note', 'Nota de hoy'), onTap: openDailyNote),
              IconBtn(Ic.graph, size: 28, iconSize: 16, tip: tr('Graph', 'Grafo'), onTap: () => nn.setMode('graph')),
            ],
            create: tr('New note', 'Nueva nota'),
            onCreate: () => nn.openNote(v.newNote(folder: nn.folder ?? '').id),
            tabs: [('folders', tr('Folders', 'Carpetas'), null), ('tags', tr('Tags', 'Etiquetas'), null)],
            tab: _tab,
            onTab: (t) => setState(() => _tab = t),
          ),
          Expanded(
            child: EdgeFade(
              top: 6,
              bottom: 30,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onSecondaryTapUp: _tab == 'folders' ? (d) => _rootMenu(context, d.globalPosition) : null,
                child: TreeGuides(
                  depths: _tab == 'folders' ? [for (final sp in specs) sp.$1] : const [],
                  active: specs.indexWhere((sp) => sp.$2),
                  scroll: _scroll,
                  top: 4,
                  left: PanelRow.gutter,
                  child: ListView.builder(controller: _scroll, padding: const EdgeInsets.fromLTRB(PanelRow.gutter, 4, PanelRow.gutter, 20), itemCount: rows.length, itemBuilder: (_, i) => rows[i]),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(PanelRow.gutter + PanelRow.padL, 6, PanelRow.gutter, 16),
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    tr('${v.notes.length} notes · ${v.notes.values.fold<int>(0, (a, n) => a + n.links.length)} links', '${v.notes.length} notas · ${v.notes.values.fold<int>(0, (a, n) => a + n.links.length)} enlaces'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: Fs.xs, color: kFaint, fontFeatures: [FontFeature.tabularFigures()]),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

extension on _VaultPanelState {
  void _openNew(String folder) {
    final v = Vault.instance;
    NoteNav.instance.openNote(v.newNote(folder: folder).id);
    Nav.instance.go(Dest.notes);
    widget.onPicked?.call();
  }

  Future<void> _newFolder(String parent) async {
    if (await newNoteFolder(context, parent) == null || !mounted) return;
    // ignore: invalid_use_of_protected_member
    setState(() => _closed.remove(parent));
  }

  Future<void> _rootMenu(BuildContext context, Offset at) async {
    final r = await menuAt(context, at, [
      MenuOpt('note', tr('New note', 'Nueva nota'), icon: Ic.squarePen),
      MenuOpt('folder', tr('New folder', 'Nueva carpeta'), icon: Ic.folder),
      MenuOpt('import', tr('Import .md', 'Importar .md'), icon: Ic.upload, divider: true),
    ]);
    if (!context.mounted) return;
    if (r == 'note') _openNew('');
    if (r == 'folder') await _newFolder('');
    if (r == 'import' && context.mounted) await importNotesMd(context);
  }

  Future<void> _folderMenu(BuildContext context, String f, Offset at) =>
      noteFolderMenu(context, f, at, onNote: () => _openNew(f), onFolder: () => _newFolder(f));

  Future<void> _noteMenu(BuildContext context, Note n, Offset at) async {
    final r = await menuAt(context, at, [
      MenuOpt('open', tr('Open', 'Abrir'), icon: Ic.maximize2),
      MenuOpt('sibling', tr('New note in this folder', 'Nueva nota en esta carpeta'), icon: Ic.squarePen),
      MenuOpt('dup', tr('Duplicate', 'Duplicar'), icon: Ic.copy),
      MenuOpt('move', tr('Move to folder…', 'Mover a carpeta…'), icon: Ic.folderInput),
      MenuOpt('export', tr('Export .md', 'Exportar .md'), icon: Ic.download),
      MenuOpt('delete', tr('Delete note', 'Borrar nota'), icon: Ic.trash2, danger: true, divider: true),
    ]);
    if (!context.mounted) return;
    switch (r) {
      case 'open':
        NoteNav.instance.openNote(n.id);
        Nav.instance.go(Dest.notes);
      case 'sibling':
        _openNew(n.folder);
      case 'dup':
        duplicateNote(context, n);
      case 'move':
        await moveNote(context, n);
      case 'export':
        await exportNoteMd(context, n);
      case 'delete':
        deleteNoteUndo(context, n);
    }
  }
}

typedef _Row = (int depth, bool on, _TreeRow row);

class _TreeRow extends StatelessWidget {
  const _TreeRow({
    required this.depth,
    required this.icon,
    required this.label,
    required this.on,
    required this.onTap,
    this.count,
    this.iconColor,
    this.chevron,
    this.onDouble,
    this.onSecondary,
  });
  final void Function(Offset at)? onSecondary;
  final int depth;
  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;
  final VoidCallback? onDouble;
  final int? count;
  final Color? iconColor;
  final bool? chevron;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTap: onDouble,
      onSecondaryTapUp: onSecondary == null ? null : (d) => onSecondary!(d.globalPosition),
      onLongPressStart: onSecondary == null ? null : (d) => onSecondary!(d.globalPosition),
      child: Padding(
          padding: EdgeInsets.only(left: PanelRow.indent * depth),
          child: Hover(
        onTap: onTap,
        on: on,
        r: R.sm,
        padding: const EdgeInsets.only(left: PanelRow.padL, right: PanelRow.gap),
        builder: (h) => SizedBox(
            height: PanelRow.heightOf(context),
            child: Row(
              children: [
                Icon(icon, size: PanelRow.iconW, color: iconColor ?? (on ? C.text2 : C.faint)),
                const SizedBox(width: PanelRow.gap),
                Expanded(
                  child: Row(children: [
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: Fs.sm,
                          height: 1.2,
                          fontWeight: FontWeight.w500,
                          color: on || h ? C.text : C.text2,
                        ),
                      ),
                    ),
                    if (chevron != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 3),
                        child: AnimatedRotation(
                          turns: chevron! ? 0 : -.25,
                          duration: Mo.base,
                          curve: Mo.ease,
                          child: Icon(Ic.mExpandMoreRounded, size: 14, color: C.faint),
                        ),
                      ),
                  ]),
                ),
                if (count != null)
                  SizedBox(
                    width: 24,
                    child: Text(
                      '$count',
                      textAlign: TextAlign.end,
                      style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint, fontFeatures: [FontFeature.tabularFigures()]),
                    ),
                  ),
              ],
            ),
          ),
          ),
        ),
    );
  }
}

class _CoverTop extends StatelessWidget {
  const _CoverTop({required this.note, required this.height, required this.shown});
  final bool shown;
  final Note note;
  final double height;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: reduceMotion ? Duration.zero : Mo.slow,
    curve: Mo.settle,
    height: height == 0 ? 0 : height + Sp.md,
    clipBehavior: Clip.hardEdge,
    decoration: const BoxDecoration(),
    child: OverflowBox(alignment: Alignment.bottomCenter, minHeight: 84 + Sp.md, maxHeight: 84 + Sp.md, child: Padding(padding: const EdgeInsets.only(bottom: Sp.md), child: _CoverEdit(note: note, height: 84, shown: shown))),
  );
}

class _CoverEdit extends StatefulWidget {
  const _CoverEdit({required this.note, this.height = 160, this.shown = true});

  final bool shown;
  final Note note;
  final double height;
  @override
  State<_CoverEdit> createState() => _CoverEditState();
}

class _CoverEditState extends State<_CoverEdit> {
  bool _h = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _h = true),
    onExit: (_) => setState(() => _h = false),
    child: Stack(
      children: [
        noteCover(widget.note, height: widget.height, r: R.lg, banner: widget.shown),
        Positioned(
          right: 10,
          bottom: 10,
          child: ValueListenableBuilder(
            valueListenable: livePhotoFrame,
            builder: (_, live, child) => AnimatedOpacity(opacity: live == null && (_h || touchUI(context)) ? 1 : 0, duration: Mo.fast, child: child),
            child: Container(
              decoration: BoxDecoration(color: C.s5.withValues(alpha: .9), borderRadius: BorderRadius.circular(R.sm), border: Border.all(color: C.line)),
              child: Row(mainAxisSize: MainAxisSize.min, children: touchUI(context) ? [
                if (coverImage(widget.note) != null) IconBtn(Ic.gallery, color: C.text, tip: tr('Reposition', 'Recolocar'), onTap: () => reframePhoto(context, 'cover:${widget.note.id}')),
                IconBtn(Ic.imagePlus, color: C.text, tip: tr('Change cover', 'Cambiar portada'), onTap: () => pickCover(context, widget.note)),
              ] : [
                if (coverImage(widget.note) != null) Btn(tr('Reposition', 'Recolocar'), icon: Ic.gallery, dense: true, ghost: true, onTap: () => reframePhoto(context, 'cover:${widget.note.id}')),
                Btn(tr('Change cover', 'Cambiar portada'), icon: Ic.imagePlus, dense: true, ghost: true, onTap: () => pickCover(context, widget.note)),
              ]),
            ),
          ),
        ),
      ],
    ),
  );
}

Future<void> noteToTask(BuildContext context, Note n) async {
  final title = n.title.isEmpty ? tr('Untitled', 'Sin título') : n.title;
  final c = TextEditingController(text: tr('Review $title ', 'Repasar $title '));
  final text = await showSqDialog<String>(
    context,
    width: 440,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(Sp.lg),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('Create task', 'Crear tarea'), style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text)),
        const SizedBox(height: 4),
        Text(tr('It stays linked to "$title". You can add a date: "tomorrow 6pm", "friday"…', 'Queda enlazada a «$title». Puedes poner fecha: «mañana 18:00», «el viernes»…'), style: TextStyle(fontSize: Fs.xs, color: C.faint, height: 1.4)),
        const SizedBox(height: Sp.md),
        Field(controller: c, icon: Ic.squareCheck, autofocus: true, onSubmit: (t) => Navigator.pop(ctx, t)),
        const SizedBox(height: Sp.lg),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          Btn(tr('Cancel', 'Cancelar'), ghost: true, onTap: () => Navigator.pop(ctx)),
          const SizedBox(width: Sp.sm),
          Btn(tr('Create task', 'Crear tarea'), primary: true, onTap: () => Navigator.pop(ctx, c.text)),
        ]),
      ]),
    ),
  );
  Future.delayed(Mo.slow + const Duration(milliseconds: 200), c.dispose);
  if (text == null || text.trim().isEmpty) return;
  final s = AppState.instance;
  final p = parseQuick(text.trim(), DateTime.now(), listNames: [for (final l in s.activeLists) l.name]);
  final t = s.addParsed(p, context: const Sel.smart(SmartList.inbox));
  s.update(t, (x) => x.notes = [if (x.notes.isNotEmpty) x.notes, tr('Note: [[$title]]', 'Nota: [[$title]]')].join('\n\n'), label: tr('Link note', 'Enlazar nota'));
  if (context.mounted) toast(context, p.due == null ? tr('Task created in the inbox', 'Tarea creada en la bandeja') : tr('Task created for ${DateFormat("EEEE d", 'en').format(p.due!)}', 'Tarea creada para ${DateFormat("EEEE d", Lang.code).format(p.due!)}'));
}

void deleteNoteUndo(BuildContext context, Note n) {
  final v = Vault.instance;
  flushSaves('n:${n.id}');
  final nav = NoteNav.instance;
  if (nav.open == n.id) nav.openNote(null);
  v.deleteNote(n);
  toast(context, tr('Note deleted', 'Nota borrada'), many: (n) => n == 1 ? tr('Note deleted', 'Nota borrada') : tr('$n notes deleted', '$n notas borradas'), onUndo: () {
    if (!v.notes.containsKey(n.id)) v.restoreNote(n);
  });
}

String _fileName(Note n) {
  final t = n.title.trim().replaceAll(RegExp(r'[\\/:*?"<>|\n\r]'), ' ').trim();
  return '${t.isEmpty ? 'nota' : t}.md';
}

String portableMd(Note n) {
  final head = n.title.trim();
  var body = n.body.replaceAllMapped(RegExp(r'!\[([^\]]*)\]\(tiqo-img:([^)]+)\)'), (m) {
    final b = Vault.instance.blob(Uri.decodeComponent(m.group(2)!));
    final alt = m.group(1)!.split('|').first;
    return b == null ? '![$alt]()' : '![$alt](data:image/png;base64,$b)';
  });
  body = body.replaceAllMapped(RegExp(r'\[([^\]]*)\]\(tiqo-blob:[^)]+\)'), (m) => m.group(1)!);
  body = plainRefs(body, (kind, id, title, form) {
    if (form != RefForm.big) return null;
    final t = refThing(kind, id);
    if (t == null) return null;
    final v = t.value;
    if (v is Sketch && v.thumb != null) return '![$title](data:image/png;base64,${v.thumb})';
    return '**$title**${t.fact.isEmpty ? '' : ' · ${t.fact}'}';
  });
  return head.isEmpty || body.trimLeft().startsWith('# ') ? body : '# $head\n\n$body';
}

Future<void> shareNote(BuildContext context, Note n) async {
  flushSaves('n:${n.id}');
  final text = portableMd(n);
  try {
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(utf8.encode(text), mimeType: 'text/markdown', name: _fileName(n))],
      fileNameOverrides: [_fileName(n)],
      subject: n.title,
    ));
  } catch (_) {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) toast(context, tr('Copied to clipboard', 'Copiada al portapapeles'));
  }
}

String? noteBlockMd(String lang, String code) {
  final v = Vault.instance;
  String line(Book b) => '**${b.title}**${b.author.isEmpty ? '' : ' · ${b.author}'}';
  if (lang == 'book') {
    final b = v.books[code.trim()];
    return b == null ? '' : line(b);
  }
  if (DrawingBlock.langs.containsKey(lang) && !code.contains(' ')) {
    final k = v.sketches[code.trim()], name = v.boards[code.trim()]?.title ?? k?.title;
    if (k?.thumb case final String png) return '![$name](data:image/png;base64,$png)';
    return name == null ? '' : '*$name*';
  }
  if (lang == 'books') return [for (final b in shelfBooks(v, code)) '- ${line(b)}'].join('\n');
  if (lang == 'db' || lang == 'database') {
    final ls = code.trim().split('\n');
    final d = v.dbs[ls.first.trim()];
    if (d == null) return '';
    return '**${d.name}**\n\n${dbMarkdown(d, d.view(ls.length > 1 ? ls[1].trim() : null))}';
  }
  return null;
}

Future<void> publishNoteHtml(BuildContext context, Note n) async {
  flushSaves('n:${n.id}');
  final box = context.findRenderObject() as RenderBox?;
  final at = box == null ? (TapOrigin.last ?? Offset.zero) : box.localToGlobal(Offset(0, box.size.height + 4));
  final r = await menuAt<String>(context, at, [
    MenuOpt('copy', tr('Copy HTML', 'Copiar HTML'), icon: Ic.copy),
    MenuOpt('save', tr('Save .html page', 'Guardar página .html'), icon: Ic.download),
  ], title: tr('Publish as HTML', 'Publicar como HTML'), sub: tr('Clean HTML to paste into your blog or website', 'HTML limpio para pegar en tu blog o web'));
  if (r == null || !context.mounted) return;
  final md = portableMd(n);
  bool isIcon(String name) => solarAll.containsKey(name);
  if (r == 'copy') {
    final head = '# ${n.title.trim()}';
    final body = n.title.trim().isNotEmpty && md.startsWith(head) ? md.substring(head.length).trimLeft() : md;
    await Clipboard.setData(ClipboardData(text: noteBodyHtml(body, isIcon: isIcon, block: noteBlockMd)));
    if (context.mounted) toast(context, tr('HTML copied', 'HTML copiado'));
    return;
  }
  final page = noteHtmlPage(n.title, md, lang: Lang.code, isIcon: isIcon, block: noteBlockMd);
  final name = _fileName(n).replaceFirst(RegExp(r'\.md$'), '.html');
  try {
    final path = await FilePicker.platform.saveFile(fileName: name, bytes: utf8.encode(page));
    if (path != null && context.mounted) toast(context, tr('Page saved', 'Página guardada'));
  } catch (_) {
    if (context.mounted) toast(context, tr('Couldn\'t save', 'No se pudo guardar'), bad: true);
  }
}

Note openDailyNote({DateTime? day}) {
  final v = Vault.instance;
  final d = day ?? DateTime.now();
  final title = DateFormat('yyyy-MM-dd').format(d);
  var n = v.byTitle(title);
  if (n == null) {
    final long = DateFormat(Lang.es ? "EEEE, d 'de' MMMM" : 'EEEE, MMMM d', Lang.code).format(d);
    n = v.newNote(title: title, folder: tr('Daily', 'Diario'), body: '*${long[0].toUpperCase()}${long.substring(1)}*\n\n');
  }
  NoteNav.instance.openNote(n.id);
  Nav.instance.go(Dest.notes);
  return n;
}

Future<void> exportNoteMd(BuildContext context, Note n) async {
  flushSaves('n:${n.id}');
  final text = portableMd(n);
  try {
    final path = await FilePicker.platform.saveFile(fileName: _fileName(n), bytes: utf8.encode(text));
    if (path != null && context.mounted) toast(context, tr('Note exported', 'Nota exportada'));
  } catch (_) {
    if (context.mounted) toast(context, tr('Couldn\'t export', 'No se pudo exportar'), bad: true);
  }
}

Future<void> importNotesMd(BuildContext context, {String folder = ''}) async {
  FilePickerResult? r;
  try {
    r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['md', 'markdown', 'txt'], withData: true, allowMultiple: true);
  } catch (_) {}
  if (r == null || r.files.isEmpty) return;
  final v = Vault.instance;
  Note? last;
  var count = 0;
  for (final f in r.files) {
    final bytes = f.bytes;
    if (bytes == null) continue;
    var body = utf8.decode(bytes, allowMalformed: true).replaceAll('\r\n', '\n');
    var title = f.name.replaceAll(RegExp(r'\.(md|markdown|txt)$', caseSensitive: false), '');
    final m = RegExp(r'^\s*# (.+)\n?').firstMatch(body);
    if (m != null) {
      title = m.group(1)!.trim();
      body = body.substring(m.end).replaceFirst(RegExp(r'^\n+'), '');
    }
    last = v.newNote(title: title, body: body, folder: folder);
    count++;
  }
  if (last == null) return;
  NoteNav.instance.openNote(last.id);
  if (context.mounted) toast(context, count == 1 ? tr('Note imported', 'Nota importada') : tr('$count notes imported', '$count notas importadas'));
}

final noteBlocks = <(String, String, String)>[
  ('code', tr('Code block', 'Bloque de código'), '```python\n‸\n```'),
  ('diagram', tr('Flowchart', 'Diagrama de flujo'), tr('```mermaid\ngraph TD\n  A[Start] --> B{Does it work?}\n  B -->|Yes| C[Continue]\n  B -->|No| D[Review]\n  D --> B\n```‸', '```mermaid\ngraph TD\n  A[Empezar] --> B{¿Funciona?}\n  B -->|Sí| C[Seguir]\n  B -->|No| D[Revisar]\n  D --> B\n```‸')),
  ('math', tr('Block formula (LaTeX)', 'Fórmula en bloque (LaTeX)'), '\$\$\n‸\n\$\$'),
  ('imath', tr('Inline formula (LaTeX)', 'Fórmula en línea (LaTeX)'), '\$‸\$'),
  ('callout', tr('Callout', 'Aviso'), '> [!TIP] ‸\n> '),
  ('table', tr('Table', 'Tabla'), tr('| Column | Column |\n| --- | --- |\n| ‸ |  |\n|  |  |', '| Columna | Columna |\n| --- | --- |\n| ‸ |  |\n|  |  |')),
  ('todo', tr('Task list', 'Lista de tareas'), '- [ ] ‸\n- [ ] '),
  ('rule', tr('Divider', 'Separador'), '---\n‸'),
  ('class', tr('Template: class notes', 'Plantilla: apuntes de clase'), tr('## Topic: ‸\n\n**Date:** {{date}}\n\n### Key ideas\n- \n\n### Questions to ask\n- [ ] \n\n> [!SUMMARY] Summary in 3 lines\n> ', '## Tema: ‸\n\n**Fecha:** {{fecha}}\n\n### Ideas clave\n- \n\n### Dudas para preguntar\n- [ ] \n\n> [!SUMMARY] Resumen en 3 líneas\n> ')),
  ('meeting', tr('Template: meeting', 'Plantilla: reunión'), tr('## Meeting: ‸\n\n**With:** \n\n### Topics\n- \n\n### Decisions\n- \n\n### Tasks\n- [ ] ', '## Reunión: ‸\n\n**Con:** \n\n### Temas\n- \n\n### Acuerdos\n- \n\n### Tareas\n- [ ] ')),
  ('lesson', tr('Template: plan a class', 'Plantilla: preparar una clase'), tr('## Class: ‸\n\n**Group:** \n**Goal:** \n\n### Plan\n1. \n\n### Materials\n- \n\n### After class\n- [ ] Grade \n- [ ] Note who was absent', '## Clase: ‸\n\n**Grupo:** \n**Objetivo:** \n\n### Plan\n1. \n\n### Material\n- \n\n### Después de clase\n- [ ] Corregir \n- [ ] Apuntar quién faltó')),
  ('journal', tr('Template: journal', 'Plantilla: diario'), tr('## Today ‸\n\n**How I feel:** \n\n### Best part of the day\n- \n\n### Tomorrow I want to\n- [ ] ', '## Hoy ‸\n\n**Cómo estoy:** \n\n### Lo mejor del día\n- \n\n### Mañana quiero\n- [ ] ')),
];

void saveNoteTemplate(BuildContext context, Note n) {
  final t = saveAsNoteTemplate(n);
  toast(context, tr('Template saved in ${t.folder}. {{date}}, {{time}} and {{title}} fill themselves in.', 'Plantilla guardada en ${t.folder}. {{fecha}}, {{hora}} y {{título}} se rellenan solos.'));
}

Future<String?> recordVoiceBlock(BuildContext context) async {
  final r = await recordVoice(context, transcribeFirst: true);
  if (r == null) return null;
  return '\n${voiceBlock(saveVoice(r.clip), r.clip, transcript: r.transcript)}\n';
}

Future<void> insertBlockMenu(BuildContext context) async {
  final box = context.findRenderObject() as RenderBox?;
  final at = box == null ? (TapOrigin.last ?? Offset.zero) : box.localToGlobal(Offset(0, box.size.height + 4));
  final media = await menuAt<String>(context, at, [
    MenuOpt('voice', tr('Voice note', 'Nota de voz'), icon: SolarIconsOutline.microphone),
    MenuOpt('image', tr('Image', 'Imagen'), icon: Ic.imagePlus),
    MenuOpt('file', tr('Link a file or PDF', 'Enlazar un archivo o PDF'), icon: Ic.pdf),
    MenuOpt('embed', tr('Embed another note', 'Incrustar otra nota'), icon: Ic.notebook),
    MenuOpt('board', tr('Embed a canvas', 'Incrustar un tablero'), icon: Ic.board),
    MenuOpt('sketch', tr('Embed a sketch', 'Incrustar un lienzo'), icon: Ic.sketch),
    MenuOpt('icon', tr('Icon', 'Icono'), icon: Ic.sparkle),
    MenuOpt('blocks', tr('Blocks and templates…', 'Bloques y plantillas…'), icon: Ic.squaresFour, divider: true),
  ], title: tr('Insert', 'Insertar'));
  if (media == null || !context.mounted) return;
  final nn0 = NoteNav.instance;
  void put(String? t) {
    if (t == null) return;
    if (nn0.mode == 'read' || nn0.mode == 'graph') nn0.setMode('split');
    WidgetsBinding.instance.addPostFrameCallback((_) => nn0.insert.value = '$t‸');
  }

  switch (media) {
    case 'voice':
      return put(await recordVoiceBlock(context));
    case 'image':
      return put(await insertImage(context));
    case 'file':
      return put(await insertFileLink(context));
    case 'embed':
      final e = await insertNoteEmbed(context);
      return put(e == null ? null : '\n$e\n');
    case 'board' || 'sketch':
      return put(await insertDrawing(context, sketch: media == 'sketch'));
    case 'icon':
      return put(await insertIcon(context));
  }
  if (!context.mounted) return;
  final icons = {
    'code': Ic.code, 'diagram': SolarIconsOutline.structure, 'math': SolarIconsOutline.calculator, 'imath': Icons.functions_rounded, 'callout': Ic.info, 'table': Ic.squaresFour,
    'todo': Ic.listChecks, 'rule': SolarIconsOutline.minusSquare, 'class': SolarIconsOutline.squareAcademicCap, 'meeting': SolarIconsOutline.usersGroupRounded,
    'lesson': SolarIconsOutline.notebook, 'journal': SolarIconsOutline.notebookMinimalistic,
  };
  final own = noteTemplates();
  final r = await menuAt<String>(context, at, [
    for (final (i, b) in noteBlocks.indexed) MenuOpt(b.$1, b.$2, icon: icons[b.$1], divider: i == 8),
    for (final (i, n) in own.indexed) MenuOpt('own:${n.id}', n.title, icon: Ic.bookmark, divider: i == 0),
  ]);
  if (r == null) return;
  final nn = NoteNav.instance, v = Vault.instance;
  final mine = r.startsWith('own:') ? v.notes[r.substring(4)] : null;
  if (r.startsWith('own:') && mine == null) return;
  if (nn.mode == 'read' || nn.mode == 'graph') nn.setMode('split');
  WidgetsBinding.instance.addPostFrameCallback((_) => nn.insert.value = mine != null ? fillTemplate(mine.body, title: v.notes[nn.open]?.title ?? '') : fillTemplate(noteBlocks.firstWhere((b) => b.$1 == r).$3, title: ''));
}

class _FmtBtn extends StatelessWidget {
  const _FmtBtn(this.icon, this.tip, this.onTap);
  final IconData icon;
  final String tip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: tip,
        child: MPress(
          onTap: onTap,
          scale: .88,
          child: SizedBox(width: 44, height: 44, child: Center(child: Icon(icon, size: 21, color: C.text2))),
        ),
      );
}
