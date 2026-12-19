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
import 'md_blocks.dart';
import 'md_extras.dart';
import 'package:share_plus/share_plus.dart';
import '../../app/native/win_native.dart' show openExternal;
import '../masonry.dart';
import '../kit.dart';
import 'graph_view.dart';
import 'caret_taps.dart';
import 'slash_menu.dart';
import '../library/library_view.dart' show bookLine, editBook;
import '../library/book_blocks.dart' show shelfBooks;
import '../database/db_view.dart' show newDatabase;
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

const coverGradients = [
  [C.blue, Color(0xFF2D2F3D)],
  [C.slate, Color(0xFF2F3033)],
  [C.rose, Color(0xFF382F31)],
  [C.red, Color(0xFF3B2D28)],
  [C.sand, Color(0xFF392F28)],
  [C.amber, Color(0xFF3A3426)],
  [C.green, Color(0xFF33352E)],
  [C.teal, Color(0xFF2D3532)],
];

const customCoverBase = 1000;

List<Color> coverColors(int index) {
  if (index >= customCoverBase) {
    final h = (index - customCoverBase) % 360.0;
    return [HSVColor.fromAHSV(1, h, .78, 1).toColor(), HSVColor.fromAHSV(1, h, .25, .22).toColor()];
  }
  return coverGradients[index % coverGradients.length];
}

final _coverCache = <String, Uint8List>{};

Uint8List? coverImage(Note n) {
  final b = Vault.instance.blob('cover:${n.id}');
  if (b == null) return null;
  return _coverCache.putIfAbsent('${n.id}:${b.length}:${b.hashCode}', () => base64Decode(b));
}

Widget noteCover(Note n, {double height = 90, double r = 16, bool placeholder = true}) {
  final img = coverImage(n);
  if (img != null) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: SqClip(r: r, child: Image.memory(img, fit: BoxFit.cover, gaplessPlayback: true)),
    );
  }
  if (n.cover < 0) {
    return placeholder ? SizedBox(height: height, child: DecoratedBox(decoration: sqBox(color: C.s4, r: r))) : const SizedBox.shrink();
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
                    if (ctx.mounted) toast(ctx, tr('The image is too large (6 MB max)', 'La imagen pesa demasiado (máximo 6 MB)'));
                    return;
                  }
                  v.setBlob('cover:${n.id}', base64Encode(b));
                  v.updateNote(n, (x) => x.cover = x.cover < 0 ? 0 : x.cover);
                  if (ctx.mounted) Navigator.pop(ctx);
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

  @override
  void paint(Canvas canvas, Size s) {
    final rect = Offset.zero & s;
    canvas.drawRect(rect, Paint()..shader = LinearGradient(colors: g, begin: Alignment.topLeft, end: Alignment.bottomRight).createShader(rect));
    final rnd = Random(seed * 7 + 3);
    final cx = s.width * (.2 + rnd.nextDouble() * .6), cy = s.height * (.3 + rnd.nextDouble() * .5);
    const cell = 7.0;
    final p = Paint()..color = Colors.black.withValues(alpha: .38);
    for (var y = cell / 2; y < s.height; y += cell) {
      for (var x = cell / 2; x < s.width; x += cell) {
        final d = sqrt(pow(x - cx, 2) + pow((y - cy) * 1.6, 2)) / max(s.width, 1);
        final r = (cell * .5) * (.25 + d * 1.4).clamp(.15, 1.0);
        canvas.drawCircle(Offset(x, y), r, p);
      }
    }
  }

  @override
  bool shouldRepaint(_CoverPainter o) => o.seed != seed || o.g.first != g.first;
}

class NotesView extends StatefulWidget {
  const NotesView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  State<NotesView> createState() => _NotesViewState();
}

class _NotesViewState extends State<NotesView> {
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
              child: const Padding(padding: EdgeInsets.fromLTRB(14, 0, 14, 14), child: NoteGraph()),
            ),
          ),
        ],
      );
    }
    if (note == null && MediaQuery.sizeOf(context).width < 600) {
      return _MNotes(notes: _sortedNotes(v), onMenu: widget.onMenu);
    }
    if (note == null) {
      var list = _sortedNotes(v);
      if (nn.folder != null) list = list.where((n) => n.folder == nn.folder).toList();
      if (nn.tag != null) list = list.where((n) => n.tags.contains(nn.tag)).toList();
      if (_q.isNotEmpty) {
        final q = _q.toLowerCase();
        list = list.where((n) => n.title.toLowerCase().contains(q) || n.body.toLowerCase().contains(q)).toList();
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
              Btn(tr('New note', 'Nueva nota'), icon: Ic.plus, onTap: () => nn.openNote(v.newNote(folder: nn.folder ?? '').id)),
            ],
          ),
          Expanded(
            child: list.isEmpty
                ? EmptyState(
                    icon: Ic.notebook,
                    title: _q.isNotEmpty ? tr('Nothing for "$_q"', 'Nada con «$_q»') : tr('No notes here', 'Sin notas aquí'),
                    subtitle: _q.isNotEmpty ? tr('Try another word', 'Prueba con otra palabra') : tr('Create one with the button above', 'Crea una con el botón de arriba'),
                  )
                : LayoutBuilder(
                    builder: (context, c) {
                      final cols = max(1, (c.maxWidth / 290).floor());
                      final side = c.maxWidth < 480 ? 14.0 : Sp.xl + 2;
                      final covers = list.any((n) => n.cover >= 0 || coverImage(n) != null);
                      // Mosaico: cada tarjeta mide lo que su nota, así una nota corta no deja un hueco vacío.
                      // Con bóvedas enormes se vuelve a la rejilla perezosa para no montar miles de tarjetas a la vez.
                      if (list.length <= 300) {
                        return SingleChildScrollView(
                          padding: EdgeInsets.fromLTRB(side, 6, side, 40),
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
                        padding: EdgeInsets.fromLTRB(side, 6, side, 40),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _TopBar(note: note, onMenu: widget.onMenu),
          Expanded(
            child: _NoteBody(key: ValueKey(note.id), note: note),
          ),
        ],
      ),
    );
  }
}

class _MNotes extends StatefulWidget {
  const _MNotes({required this.notes, this.onMenu});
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
      final q = _q.toLowerCase();
      list = list.where((n) => n.title.toLowerCase().contains(q) || n.body.toLowerCase().contains(q)).toList();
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
        padding: EdgeInsets.fromLTRB(M.side, Sp.sm, M.side, pad.bottom + Sp.xl),
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            MenuDots(onTap: widget.onMenu),
            const SizedBox(width: Sp.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [const SizedBox(height: M.titleNudge), 
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, letterSpacing: -1, height: 1.1, color: C.text)),
                const SizedBox(height: 2),
                MCount(list.length == 1 ? tr('1 note', '1 nota') : tr('${list.length} notes', '${list.length} notas'), style: const TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500)),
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
                for (final f in folders) _FolderChip(label: f, icon: Ic.folder, on: nn.folder == f, onTap: () => nn.filter(folder: nn.folder == f ? null : f), onLongPress: (at) => noteFolderMenu(context, f, at, onNote: () {
                        nn.filter(folder: f);
                        create();
                      }, onFolder: () => addFolder(f))),
              ]),
            ),
          ],
          if (list.isEmpty) ...[
            const SizedBox(height: 60),
            EmptyState(
              icon: Ic.notebook,
              title: _q.isNotEmpty ? tr('Nothing for "$_q"', 'Nada con «$_q»') : tr('No notes here', 'Sin notas aquí'),
              subtitle: _q.isNotEmpty ? tr('Try another word', 'Prueba con otra palabra') : tr('Tap + to write the first one', 'Toca + para escribir la primera'),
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
  const _FolderChip({required this.label, required this.on, required this.onTap, this.icon, this.onLongPress});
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
            decoration: BoxDecoration(color: on ? C.primary : M.card, borderRadius: BorderRadius.circular(18)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[Icon(icon, size: 14, color: on ? C.onPrimary : C.faint), const SizedBox(width: 6)],
              Text(label, maxLines: 1, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: on ? C.onPrimary : C.text2)),
            ]),
          ),
        ),
      );
}

String _snippet(Note n) => noteSnippet(n.body);

String noteSnippet(String body) => body
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('#'))
    .join('\n')
    .replaceAll(RegExp(r'\[[ xX]\]'), '')
    .replaceAllMapped(RegExp(r'!?\[\[([^\]|]+)(\|[^\]]*)?\]\]'), (m) => m[1]!)
    .replaceAll(RegExp(r'[#>*`\[\]_-]'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

class _MNoteRow extends StatelessWidget {
  const _MNoteRow({super.key, required this.note});
  final Note note;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final u = note.updated;
    final sameDay = u.year == now.year && u.month == now.month && u.day == now.day;
    final when = sameDay ? fmtTime(u) : DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(u);
    final snip = _snippet(note);
    final meta = [if (note.folder.isNotEmpty && NoteNav.instance.folder == null) note.folder, snip.isEmpty ? tr('Empty', 'Vacía') : snip].join(' · ');
    return GestureDetector(
      onLongPressStart: (d) => NoteCard(note: note)._menu(context, d.globalPosition),
      child: MPress(
        onTap: () => NoteNav.instance.openNote(note.id),
        scale: 1,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Sp.lg, 12, Sp.lg, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text(note.title.isEmpty ? tr('Untitled', 'Sin título') : note.title,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: C.text)),
              ),
              const SizedBox(width: Sp.sm),
              Text(when, style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
            ]),
            const SizedBox(height: 3),
            Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: C.faint, height: 1.3)),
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
    final snip = _snippet(note);
    return GestureDetector(
      onLongPressStart: (d) => NoteCard(note: note)._menu(context, d.globalPosition),
      child: MCard(
        onTap: () => NoteNav.instance.openNote(note.id),
        padding: const EdgeInsets.all(8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          noteCover(note, height: 56, r: 14, placeholder: false),
          Padding(
            padding: EdgeInsets.fromLTRB(6, note.cover < 0 && coverImage(note) == null ? 4 : 10, 6, 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(note.title.isEmpty ? tr('Untitled', 'Sin título') : note.title,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: C.text)),
              const SizedBox(height: 2),
              Text(snip.isEmpty ? tr('Empty', 'Vacía') : snip, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: C.faint, height: 1.3)),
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
    final snippet = noteSnippet(note.body);
    final links = note.links.length;
    Widget grow(Widget w) => flow ? w : Expanded(child: w);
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
      color: C.s3,
      hoverColor: C.hover,
      padding: const EdgeInsets.all(Sp.sm),
      builder: (h) => Column(
        mainAxisSize: flow ? MainAxisSize.min : MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              SizedBox(width: double.infinity, child: noteCover(note, height: 92, r: R.md, placeholder: false)),
              if (note.pinned) const Positioned(top: Sp.sm, right: Sp.sm, child: Icon(IcF.pin, size: 14, color: C.text)),
            ],
          ),
          grow(Padding(
            padding: const EdgeInsets.fromLTRB(Sp.xs, Sp.md, Sp.xs, Sp.xs),
            child: Column(
              mainAxisSize: flow ? MainAxisSize.min : MainAxisSize.max,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  note.title.isEmpty ? tr('Untitled', 'Sin título') : note.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: kText),
                ),
                const SizedBox(height: 4),
                if (flow) ...[
                  if (snippet.isNotEmpty)
                    Text(snippet, maxLines: coverImage(note) == null && note.cover < 0 ? 7 : 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: kMuted, height: 1.4)),
                  const SizedBox(height: Sp.md),
                ] else
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, c) {
                      const st = TextStyle(fontSize: Fs.sm, color: kMuted, height: 1.4);
                      final lineH = MediaQuery.textScalerOf(context).scale(Fs.sm) * 1.4;
                      final fit = (c.maxHeight / lineH).floor().clamp(1, coverImage(note) == null && note.cover < 0 ? 6 : 2);
                      return Align(alignment: Alignment.topLeft, child: SizedBox(width: c.maxWidth, child: Text(snippet.isEmpty ? tr('Empty', 'Vacía') : snippet, maxLines: fit, overflow: TextOverflow.ellipsis, style: snippet.isEmpty ? st.copyWith(color: C.dim) : st)));
                    },
                  ),
                ),
                Row(
                  children: [
                    // Carpeta y fecha ocupan lo que sobra; los enlaces van pegados al borde derecho.
                    Expanded(
                      child: Row(children: [
                    if (note.folder.isNotEmpty) ...[
                      const Icon(Ic.folder, size: 12, color: kFaint),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          note.folder,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: Fs.xs, color: kFaint, fontWeight: FontWeight.w500),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Text(
                      DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(note.updated),
                      style: const TextStyle(fontSize: Fs.xs, color: kFaint, fontFeatures: [FontFeature.tabularFigures()]),
                    ),
                      ]),
                    ),
                    if (links > 0) ...[
                      const Icon(Ic.link, size: 12, color: kFaint),
                      const SizedBox(width: 3),
                      Text(
                        '$links',
                        style: const TextStyle(fontSize: Fs.xs, color: kFaint, fontFeatures: [FontFeature.tabularFigures()]),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          ),
        ],
      ),
      ),
    );
  }

  Future<void> _menu(BuildContext context, Offset at) async {
    final v = Vault.instance;
    final r = await menuAt(context, at, [
      MenuOpt('open', tr('Open', 'Abrir'), icon: Ic.maximize2),
      MenuOpt('pin', note.pinned ? tr('Unpin', 'Desfijar') : tr('Pin', 'Fijar'), icon: Ic.pin),
      MenuOpt('cover', tr('Change cover…', 'Cambiar portada…'), icon: Ic.imagePlus),
      MenuOpt('export', tr('Export .md', 'Exportar .md'), icon: Ic.download),
      MenuOpt('delete', tr('Delete note', 'Borrar nota'), icon: Ic.trash2, danger: true, divider: true),
    ]);
    if (!context.mounted || r == null) return;
    switch (r) {
      case 'open':
        NoteNav.instance.openNote(note.id);
      case 'pin':
        v.updateNote(note, (n) => n.pinned = !n.pinned);
      case 'cover':
        await pickCover(context, note);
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
        padding: const EdgeInsets.fromLTRB(M.side, Sp.sm, M.side, Sp.sm),
        child: Row(children: [
          MRound(Ic.chevronLeft, tip: tr('Back', 'Atrás'), onTap: nn.close),
          const Spacer(),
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
    return Padding(
      padding: EdgeInsets.fromLTRB(narrow ? 8 : 16, 14, narrow ? 8 : 14, 10),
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
                      style: const TextStyle(color: kFaint, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
                if (note != null && nn.mode != 'graph') ...[
                  if (note!.folder.isNotEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      child: Icon(Ic.chevronRight, size: 12, color: kFaint),
                    ),
                  Flexible(
                    flex: 2,
                    child: Text(
                      note!.title.isEmpty ? tr('Untitled', 'Sin título') : note!.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: kText, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
                if (nn.mode == 'graph') ...[
                  const Padding(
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
            if (note!.remindAt != null)
              Builder(
                builder: (bc) => IconBtn(IcF.bell,
                    tip: tr('Reminder: ${DateFormat(Lang.es ? "EEE d MMM, $hourFmt" : "EEE, MMM d, $hourFmt", Lang.code).format(note!.remindAt!)}', 'Aviso: ${DateFormat(Lang.es ? "EEE d MMM, $hourFmt" : "EEE, MMM d, $hourFmt", Lang.code).format(note!.remindAt!)}'), color: C.amber, onTap: () => _noteReminder(bc, note!)),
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
    final r = await menuAt<String>(context, box.localToGlobal(Offset(0, box.size.height + 4)), [
      MenuOpt('insert', tr('Insert block', 'Insertar bloque'), icon: SolarIconsOutline.addSquare),
      MenuOpt('pin', n.pinned ? tr('Unpin', 'Desfijar') : tr('Pin', 'Fijar'), icon: Ic.pin),
      MenuOpt('remind', n.remindAt == null ? tr('Remind me', 'Recordármelo') : tr('Change reminder', 'Cambiar aviso'), icon: Ic.bell),
      MenuOpt('task', tr('Create task', 'Crear tarea'), icon: Ic.squareCheck),
      MenuOpt('cover', tr('Cover', 'Portada'), icon: Ic.imagePlus),
      MenuOpt('share', tr('Share', 'Compartir'), icon: Ic.upload),
      MenuOpt('export', tr('Export .md', 'Exportar .md'), icon: Ic.download),
      MenuOpt('html', tr('Publish as HTML…', 'Publicar como HTML…'), icon: Ic.globe),
      MenuOpt('delete', tr('Delete note', 'Borrar nota'), icon: Ic.trash2, danger: true, divider: true),
    ]);
    if (r == null || !context.mounted) return;
    switch (r) {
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
      case 'export':
        await exportNoteMd(context, n);
      case 'html':
        await publishNoteHtml(context, n);
      case 'delete':
        deleteNoteUndo(context, n);
    }
  }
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
  final _focus = FocusNode();
  final _titleFocus = FocusNode();
  String? _linkQuery;

  String? _slash;
  int _slashAt = -1;
  int _slashSel = 0;
  int _slashDismissed = -1;
  final _slashPortal = OverlayPortalController();

  String? _stage;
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
    NoteNav.instance.insert.addListener(_onInsert);
    _focus.onKeyEvent = _slashKey;
    _focus.addListener(() {
      if (!_focus.hasFocus && _slash != null) _closeSlash();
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
    switch (_stage) {
      case 'book':
        final books = Vault.instance.books.values.toList()..sort((a, b) => b.updated.compareTo(a.updated));
        return [
          for (final b in books.take(40)) SlashItem(Ic.book2, bookLine(b), bookLine(b), '```book\n${b.id}\n```\n‸', block: true),
          const SlashItem(Ic.plus, 'New book…', 'Nuevo libro…', '', stage: 'newbook'),
        ];
      case 'shelf':
        return [
          for (final (f, en, es) in [('reading', 'Reading now', 'Leyendo ahora'), ('toread', 'To read', 'Por leer'), ('finished', 'Finished', 'Leídos'), ('all', 'Whole library', 'Toda la biblioteca')])
            SlashItem(Ic.book, en, es, '```books\n$f\n```\n‸', block: true),
        ];
      case 'db':
        final dbs = Vault.instance.dbs.values.toList()..sort((a, b) => b.updated.compareTo(a.updated));
        return [
          const SlashItem(Ic.plus, 'New database…', 'Nueva base de datos…', '', stage: 'newdb'),
          for (final d in dbs.take(40)) SlashItem(Ic.database, d.name, d.name, '```db\n${d.id}\n```\n‸', block: true),
        ];
    }
    return _slash == null ? const [] : slashMatches(_slash!);
  }

  KeyEventResult _slashKey(FocusNode node, KeyEvent e) {
    if (_slash == null || (e is! KeyDownEvent && e is! KeyRepeatEvent)) return KeyEventResult.ignored;
    final k = e.logicalKey;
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
    if (_stage != null && k == LogicalKeyboardKey.escape) {
      setState(() {
        _stage = null;
        _slashSel = 0;
      });
      return KeyEventResult.handled;
    }
    final items = _slashItems();
    if (items.isEmpty) return KeyEventResult.ignored;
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

  void _insertTable() => _applySlash(SlashItem(Ic.columns3, 'Table', 'Tabla', tableSnippet(_tableCols, _tableRows), block: true));

  Future<void> _newBookFromSlash() async {
    final start = _slashAt, end = _body.selection.baseOffset;
    final before = Vault.instance.books.keys.toSet();
    _closeSlash();
    await editBook(context, null);
    if (!mounted) return;
    final added = Vault.instance.books.values.where((b) => !before.contains(b.id)).firstOrNull;
    if (added == null) return;
    _applySlash(SlashItem(Ic.book2, '', '', '```book\n${added.id}\n```\n‸', block: true), start: start, end: end);
  }

  Future<void> _newDbFromSlash() async {
    final start = _slashAt, end = _body.selection.baseOffset;
    _closeSlash();
    final d = await newDatabase(context);
    if (!mounted || d == null) return;
    _applySlash(SlashItem(Ic.database, '', '', '```db\n${d.id}\n```\n‸', block: true), start: start, end: end);
  }

  void _applySlash(SlashItem it, {int? start, int? end}) {
    if (it.stage == 'newbook') {
      _newBookFromSlash();
      return;
    }
    if (it.stage == 'newdb') {
      _newDbFromSlash();
      return;
    }
    if (it.stage != null && it.snippet.isEmpty) {
      setState(() {
        _stage = it.stage;
        _slashSel = 0;
      });
      return;
    }
    final t = _body.text;
    start ??= _slashAt;
    end ??= _body.selection.baseOffset;
    if (start < 0 || end < start || end > t.length) return;
    final before = t.substring(0, start), after = t.substring(end);
    final lineStart = before.isEmpty || before.endsWith('\n');
    var pre = '', post = '';
    if (it.block) {
      pre = before.isEmpty || before.endsWith('\n\n') ? '' : (before.endsWith('\n') ? '\n' : '\n\n');
      post = after.isEmpty || after.startsWith('\n') ? '' : '\n';
    } else if (!it.inline && !lineStart) {
      pre = '\n';
    }
    final snip = it.snippet.isNotEmpty && it.en != 'Today\'s date' ? it.snippet : slashSnippet(it);
    final mark = snip.indexOf('‸');
    final clean = snip.replaceFirst('‸', '');
    final text = '$before$pre$clean$post$after';
    final at = start + pre.length + (mark < 0 ? clean.length : mark);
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
    final below = re.localToGlobal(caret.bottomLeft), above = re.localToGlobal(caret.topLeft);
    final screen = MediaQuery.sizeOf(ctx);
    final bottom = screen.height - MediaQuery.viewInsetsOf(ctx).bottom - 8;
    final table = _stage == 'table';
    final h = table ? TablePicker.height : SlashPanel.heightFor(items.length, touchUI(ctx));
    final w = table ? TablePicker.width : SlashPanel.width;
    final top = below.dy + 6 + h > bottom ? above.dy - h - 6 : below.dy + 6;
    return Positioned(
      left: (below.dx - 10).clamp(8.0, screen.width - w - 8),
      top: top.clamp(8.0, screen.height - h - 8),
      child: table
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
              title: switch (_stage) { 'book' => tr('Choose a book', 'Elige un libro'), 'shelf' => tr('Which books?', '¿Qué libros?'), 'db' => tr('Choose a database', 'Elige una base de datos'), _ => null },
              selected: _slashSel.clamp(0, items.isEmpty ? 0 : items.length - 1),
              onHover: (i) => setState(() => _slashSel = i),
              onPick: _applySlash,
            ),
    );
  }

  void _onInsert() {
    final add = NoteNav.instance.insert.value;
    if (add == null) return;
    NoteNav.instance.insert.value = null;
    final t = _body.text;
    final sel = _body.selection.isValid ? _body.selection : TextSelection.collapsed(offset: t.length);
    final before = t.substring(0, sel.start);
    final pre = before.isEmpty || before.endsWith('\n\n') ? '' : (before.endsWith('\n') ? '\n' : '\n\n');
    final mark = add.indexOf('‸');
    final clean = add.replaceFirst('‸', '');
    final text = '$before$pre$clean\n${t.substring(sel.end)}';
    final at = before.length + pre.length + (mark < 0 ? clean.length : mark);
    _body.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: at));
    _save();
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  void _onBody() {
    final sel = _body.selection;
    String? q;
    if (sel.isValid && sel.isCollapsed) {
      final before = _body.text.substring(0, sel.baseOffset);
      final m = RegExp(r'\[\[([^\]\n]*)$').firstMatch(before);
      q = m?.group(1);
    }
    if (q != _linkQuery) setState(() => _linkQuery = q);

    String? sq;
    var at = -1;
    if (sel.isValid && sel.isCollapsed && sel.baseOffset <= _body.text.length) {
      final before = _body.text.substring(0, sel.baseOffset);
      final ls = before.lastIndexOf('\n') + 1;
      final m = RegExp(r'(^|\s)/([\p{L}\d]{0,20})$', unicode: true).firstMatch(before.substring(ls));
      if (m != null) {
        at = ls + m.start + m.group(1)!.length;
        sq = m.group(2);
      }
    }
    if (sq != null && (at == _slashDismissed || slashMatches(sq).isEmpty)) sq = null;
    if (sq == null && at != _slashDismissed) _slashDismissed = -1;
    if (sq != _slash || at != _slashAt) {
      setState(() {
        if (sq != _slash) {
          _slashSel = 0;
          _stage = null;
        }
        _slash = sq;
        _slashAt = at;
      });
      if (sq != null && !_slashPortal.isShowing) _slashPortal.show();
      if (sq == null && _slashPortal.isShowing) _slashPortal.hide();
    }
  }

  @override
  void dispose() {
    flushSaves('n:${widget.note.id}');
    final before = _titleBefore;
    if (before != null && before != widget.note.title && Vault.instance.notes.containsKey(widget.note.id)) {
      Vault.instance.renameLinks(before, widget.note.title);
    }
    _body.removeListener(_onBody);
    NoteNav.instance.insert.removeListener(_onInsert);
    final n = widget.note;
    if (_title.text.trim().isEmpty && _body.text.trim().isEmpty && n.title.trim().isEmpty && n.body.trim().isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final v = Vault.instance;
        if (v.notes.containsKey(n.id) && v.notes[n.id]!.title.trim().isEmpty && v.notes[n.id]!.body.trim().isEmpty) v.deleteNote(n);
      });
    }
    _titleFocus.dispose();
    _title.dispose();
    _body.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _setBody(String text, int offset) {
    _body.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: offset.clamp(0, text.length)));
    _lastText = text;
    _save();
    setState(() {});
  }

  void _wrapSel(String m) {
    final t = _body.text, sel = _body.selection;
    if (!sel.isValid) return;
    final inside = sel.textInside(t);
    _setBody(t.replaceRange(sel.start, sel.end, '$m$inside$m'), inside.isEmpty ? sel.start + m.length : sel.end + m.length * 2);
  }

  void _insertAt(String x) {
    final t = _body.text, sel = _body.selection;
    final at = sel.isValid ? sel.start : t.length;
    _setBody(t.replaceRange(at, sel.isValid ? sel.end : at, x), at + x.length);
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
    final m = RegExp(r'^(\s*)([-*+] \[[ xX]\] |[-*+] |(\d+)\. )').firstMatch(line);
    if (m == null) return;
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
    saveSoon('n:${widget.note.id}', () => Vault.instance.updateNote(widget.note, (n) {
          n.title = title;
          n.body = body;
        }));
  }

  void _insertLink(String title) {
    final sel = _body.selection.baseOffset;
    final before = _body.text.substring(0, sel);
    final start = before.lastIndexOf('[[');
    final after = _body.text.substring(sel);
    final closes = after.startsWith(']]');
    final t = '${_body.text.substring(0, start)}[[$title]]${closes ? after.substring(2) : after}';
    _body.value = TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: start + title.length + 4),
    );
    _save();
    _focus.requestFocus();
  }

  void _toggleCheck(int idx) {
    final re = RegExp(r'^(\s*[-*] \[)( |x|X)(\])', multiLine: true);
    final ms = re.allMatches(_body.text).toList();
    if (idx >= ms.length) return;
    final m = ms[idx];
    final on = m.group(2) != ' ';
    final t = _body.text.replaceRange(m.start + m.group(1)!.length, m.start + m.group(1)!.length + 1, on ? ' ' : 'x');
    _body.text = t;
    haptic(!on);
    _save();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final nn = context.watch<NoteNav>();
    final v = context.watch<Vault>();
    final n = widget.note;
    final mode = nn.mode;
    final suggestions = _linkQuery == null
        ? const <Note>[]
        : (v.notes.values.where((o) => o.id != n.id && o.title.toLowerCase().contains(_linkQuery!.toLowerCase())).take(6).toList());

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
            style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w600, color: kText, letterSpacing: -.8),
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
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            _Meta(Ic.folder, n.folder.isEmpty ? tr('No folder', 'Sin carpeta') : n.folder, onTap: () => _pickFolder(context)),
            _Meta(Ic.clock, DateFormat(Lang.es ? "d MMM, $hourFmt" : "MMM d, $hourFmt", Lang.code).format(n.updated)),
            _Meta(Ic.alignLeft, tr('${n.words} words', '${n.words} palabras')),
          ],
        ),
        const SizedBox(height: 24),
        AnimatedSize(
          duration: springMs,
          curve: spring,
          child: suggestions.isEmpty && _linkQuery == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final s in suggestions) Chip2(s.title.isEmpty ? tr('Untitled', 'Sin título') : s.title, icon: Ic.notebook, onTap: () => _insertLink(s.title)),
                      if (_linkQuery != null && _linkQuery!.trim().isNotEmpty && v.byTitle(_linkQuery!) == null)
                        Chip2(
                          tr('Create "${_linkQuery!.trim()}"', 'Crear «${_linkQuery!.trim()}»'),
                          icon: Ic.plus,
                          color: Tq.of(context).accent,
                          on: true,
                          onTap: () {
                            v.newNote(title: _linkQuery!.trim(), folder: n.folder);
                            _insertLink(_linkQuery!.trim());
                          },
                        ),
                    ],
                  ),
                ),
        ),
        Expanded(
          child: Shortcuts(
            shortcuts: const {
              SingleActivator(LogicalKeyboardKey.keyB, control: true): _WrapIntent('**'),
              SingleActivator(LogicalKeyboardKey.keyI, control: true): _WrapIntent('*'),
              SingleActivator(LogicalKeyboardKey.keyE, control: true): _WrapIntent('`'),
              SingleActivator(LogicalKeyboardKey.keyX, control: true, shift: true): _WrapIntent('~~'),
            },
            child: Actions(
              actions: {
                _WrapIntent: CallbackAction<_WrapIntent>(
                  onInvoke: (i) {
                    final s = _body.selection;
                    if (!s.isValid) return null;
                    final t = _body.text.replaceRange(s.start, s.end, '${i.mark}${s.textInside(_body.text)}${i.mark}');
                    _body.value = TextEditingValue(
                      text: t,
                      selection: TextSelection.collapsed(offset: s.end + i.mark.length * 2),
                    );
                    _save();
                    return null;
                  },
                ),
              },
              child: OverlayPortal(
                controller: _slashPortal,
                overlayChildBuilder: _slashOverlay,
                child: CaretTaps(
                child: TextField(
                controller: _body,
                focusNode: _focus,
                onChanged: (_) {
                  _continueList();
                  _save();
                  if (mode != 'edit') setState(() {});
                },
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                style: const TextStyle(fontSize: Fs.base, height: 1.6, color: kText, fontWeight: FontWeight.w500),
                cursorColor: C.text,
                cursorWidth: 1.6,
                cursorHeight: 19,
                cursorRadius: const Radius.circular(1),
                decoration: InputDecoration(
                  hintText: touchUI(context) ? tr('Write here, or / for blocks…', 'Escribe aquí, o / para bloques…') : tr('Write in Markdown. / for blocks, [[ to link, # to tag…', 'Escribe en Markdown. / para bloques, [[ para enlazar, # para etiquetar…'),
                  hintStyle: const TextStyle(color: C.dim),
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
                        border: Border.all(color: Colors.white.withValues(alpha: .06)),
                        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 6))],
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
                                children: [
                                  _FmtBtn(SolarIconsOutline.checkSquare, tr('Checkbox', 'Casilla'), () => _linePrefix('- [ ] ')),
                                  _FmtBtn(Icons.format_list_bulleted_rounded, tr('List', 'Lista'), () => _linePrefix('- ')),
                                  _FmtBtn(Icons.format_list_numbered_rounded, tr('Numbered list', 'Lista numerada'), () => _linePrefix('1. ')),
                                  _FmtBtn(SolarIconsOutline.text, tr('Title', 'Título'), () => _linePrefix('## ')),
                                  _FmtBtn(SolarIconsOutline.textBold, tr('Bold', 'Negrita'), () => _wrapSel('**')),
                                  _FmtBtn(SolarIconsOutline.textItalic, tr('Italic', 'Cursiva'), () => _wrapSel('*')),
                                  _FmtBtn(SolarIconsOutline.textCross, tr('Strikethrough', 'Tachado'), () => _wrapSel('~~')),
                                  _FmtBtn(Icons.format_quote_rounded, tr('Quote', 'Cita'), () => _linePrefix('> ')),
                                  _FmtBtn(Icons.code_rounded, tr('Code', 'Código'), () => _wrapSel('`')),
                                  _FmtBtn(Icons.functions_rounded, tr('Formula (LaTeX)', 'Fórmula (LaTeX)'), () => _wrapSel('\$')),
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
                        const SizedBox(width: 1, height: 26, child: ColoredBox(color: C.active)),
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

    var checkIdx = 0;
    final preview = ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        if (mode == 'read') ...[
          if (n.cover >= 0 || coverImage(n) != null) ...[
            _CoverEdit(note: n),
            const SizedBox(height: 18),
          ],
          Text(
            n.title.isEmpty ? tr('Untitled', 'Sin título') : n.title,
            style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w600, color: kText, letterSpacing: -.8),
          ),
          const SizedBox(height: 14),
        ],
        MarkdownBody(
          data: prepRich(_linkify(prepEmbeds(_body.text))),
          selectable: false,
          softLineBreak: true,
          builders: {'pre': RichBlockBuilder(styleSheet: mdStyle(context)), 'math': InlineMathBuilder(), 'icon': IconBuilder()},
          inlineSyntaxes: [InlineMathSyntax(), IconSyntax()],
          imageBuilder: (uri, title, alt) => noteImage(context, uri, title, alt),
          onTapLink: (text, href, title) {
            if (href == null) return;
            if (openBlobLink(context, href)) return;
            if (href.startsWith('tiqo-file:')) {
              openNoteFile(context, Uri.decodeComponent(href.substring(10)));
              return;
            }
            if (href.startsWith('http://') || href.startsWith('https://') || href.startsWith('mailto:')) {
              openExternal(href);
              return;
            }
            if (href.startsWith('tiqo:')) {
              final name = Uri.decodeComponent(href.substring(5));
              final target = v.byTitle(name) ?? v.newNote(title: name, folder: n.folder);
              nn.openNote(target.id);
            }
          },
          checkboxBuilder: (on) {
            final idx = checkIdx++;
            return GestureDetector(
              onTap: () => _toggleCheck(idx),
              child: Padding(
                padding: const EdgeInsets.only(right: 8, top: 2),
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: sqBox(color: on ? Tq.of(context).accent : Colors.transparent, r: 5, border: on ? null : Colors.white38, bw: 1.6),
                  child: on ? Icon(Ic.check, size: 12, color: onAccent(Tq.of(context).accent)) : null,
                ),
              ),
            );
          },
          styleSheet: mdStyle(context),
        ),
        const SizedBox(height: 26),
        _Links(note: n),
      ],
    );

    final narrow = MediaQuery.sizeOf(context).width < 720;
    final Widget view;
    if (narrow) {
      view = mode == 'read'
          ? Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: EdgeFade(bottom: 0, child: preview))
          : Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: editor);
    } else {
    final pad = EdgeInsets.fromLTRB(mode == 'read' ? 0 : 28, 4, 28, 0);
    view = switch (mode) {
      'edit' => Padding(
        padding: pad,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Center(
                child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 820), child: editor),
              ),
            ),
            const SizedBox(width: 20),
            SizedBox(
              width: 240,
              child: SingleChildScrollView(child: _Links(note: n)),
            ),
          ],
        ),
      ),
      'read' => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 28), child: preview),
        ),
      ),
      _ => Padding(
        padding: const EdgeInsets.fromLTRB(28, 4, 14, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: Padding(padding: const EdgeInsets.only(top: 18), child: editor)),
            const SizedBox(width: 18),
            Expanded(
              child: Panel(padding: const EdgeInsets.fromLTRB(22, 18, 22, 0), child: preview),
            ),
          ],
        ),
      ),
    };
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 360),
      reverseDuration: const Duration(milliseconds: 200),
      switchInCurve: const Cubic(0.22, 1, 0.36, 1),
      switchOutCurve: Mo.enter,
      layoutBuilder: (cur, prev) => Stack(fit: StackFit.expand, children: [...prev, ?cur]),
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: SlideTransition(position: Tween(begin: const Offset(0, .015), end: Offset.zero).animate(a), child: child),
      ),
      child: KeyedSubtree(key: ValueKey(mode), child: view),
    );
  }

  Future<void> _pickFolder(BuildContext context) async {
    final v = Vault.instance;
    final ctrl = TextEditingController(text: widget.note.folder);
    await showSqDialog(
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
            Field(controller: ctrl, hint: tr('Name (use / for subfolders)', 'Nombre (usa / para subcarpetas)'), autofocus: true, icon: Ic.folder, onSubmit: (_) => Navigator.pop(ctx)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final f in v.folders) Chip2(f, icon: Ic.folder, onTap: () => ctrl.text = f)],
            ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerRight,
              child: Btn(tr('Save', 'Guardar'), primary: true, onTap: () => Navigator.pop(ctx)),
            ),
          ],
        ),
      ),
    );
    final f = ctrl.text.trim();
    ctrl.dispose();
    if (f != widget.note.folder && v.notes.containsKey(widget.note.id)) v.updateNote(widget.note, (n) => n.folder = f);
  }
}

class _WrapIntent extends Intent {
  const _WrapIntent(this.mark);
  final String mark;
}

String _linkify(String body) => body.replaceAllMapped(Note.linkRe, (m) {
  final target = m.group(1)!.trim();
  final label = (m.group(2)?.substring(1) ?? target).trim();
  if (looksLikeFile(target)) return '[$label](tiqo-file:${Uri.encodeComponent(target)})';
  return '[$label](tiqo:${Uri.encodeComponent(target)})';
});

MarkdownStyleSheet mdStyle(BuildContext context) {
  final a = Tq.of(context).accent;
  const base = TextStyle(fontSize: Fs.base, height: 1.65, color: kText, fontWeight: FontWeight.w500);
  return MarkdownStyleSheet(
    p: base,
    h1: base.copyWith(fontSize: 28, fontWeight: FontWeight.w600, height: 1.3, letterSpacing: -.5),
    h2: base.copyWith(fontSize: 22, fontWeight: FontWeight.w600, height: 1.3),
    h3: base.copyWith(fontSize: 18, fontWeight: FontWeight.w600),
    h4: base.copyWith(fontSize: Fs.lg, fontWeight: FontWeight.w600),
    strong: const TextStyle(fontWeight: FontWeight.w700),
    del: const TextStyle(decoration: TextDecoration.lineThrough, color: kMuted),
    em: const TextStyle(fontStyle: FontStyle.italic),
    a: TextStyle(color: a, fontWeight: FontWeight.w500, decoration: TextDecoration.underline, decorationColor: a.withValues(alpha: .4)),
    code: TextStyle(fontFamily: 'GeistMono', fontSize: Fs.sm, color: Color.lerp(a, Colors.white, .5), backgroundColor: Colors.white.withValues(alpha: .07)),
    codeblockDecoration: const BoxDecoration(),
    codeblockPadding: EdgeInsets.zero,
    blockquoteDecoration: BoxDecoration(
      border: Border(left: BorderSide(color: a, width: 3)),
      color: a.withValues(alpha: .06),
    ),
    blockquotePadding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
    blockquote: base.copyWith(color: kMuted),
    listBullet: base.copyWith(color: kMuted),
    horizontalRuleDecoration: const BoxDecoration(
      border: Border(top: BorderSide(color: kLine, width: 1.5)),
    ),
    tableBorder: TableBorder.all(color: kLine),
    tableHead: base.copyWith(fontWeight: FontWeight.w600),
    tableBody: base,
    h1Padding: const EdgeInsets.only(top: 8, bottom: 2),
    h2Padding: const EdgeInsets.only(top: 10),
  );
}

class _Links extends StatelessWidget {
  const _Links({required this.note});
  final Note note;

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final back = v.backlinks(note);
    final out = note.links.toSet().toList();
    if (touchUI(context) && back.isEmpty && out.isEmpty && note.tags.isEmpty) return const SizedBox.shrink();
    final tags = note.tags.toSet().toList();
    Widget head(String t, int n) => Padding(
      padding: const EdgeInsets.only(bottom: Sp.sm, top: Sp.xs),
      child: Text.rich(
        TextSpan(children: [
          TextSpan(text: t),
          TextSpan(text: '  $n', style: const TextStyle(color: C.dim, fontFeatures: [FontFeature.tabularFigures()])),
        ]),
        style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        head(tr('Backlinks', 'Enlaces entrantes'), back.length),
        if (back.isEmpty) Text(tr('No note links here yet. Write [[title]] in another note.', 'Ninguna nota enlaza aquí todavía. Escribe [[título]] en otra nota.'), style: TextStyle(color: kFaint, fontSize: Fs.sm, height: 1.4)),
        for (final b in back)
          Hover(
            onTap: () => NoteNav.instance.openNote(b.id),
            r: 10,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            builder: (h) => Row(
              children: [
                Icon(Ic.cornerLeftUp, size: 14, color: Tq.of(context).accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    b.title.isEmpty ? tr('Untitled', 'Sin título') : b.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w500, color: kText),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 14),
        head(tr('Outgoing links', 'Enlaces salientes'), out.length),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final l in out)
              Chip2(
                l,
                icon: v.byTitle(l) == null ? Ic.circleDashed : Ic.link,
                onTap: () {
                  final t = v.byTitle(l) ?? v.newNote(title: l, folder: note.folder);
                  NoteNav.instance.openNote(t.id);
                },
              ),
          ],
        ),
        if (tags.isNotEmpty) ...[
          const SizedBox(height: 14),
          head(tr('Tags', 'Etiquetas'), tags.length),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final t in tags)
                Chip2(
                  t,
                  icon: Ic.hash,
                  color: tagColor(t),
                  onTap: () => NoteNav.instance.filter(tag: t),
                ),
            ],
          ),
        ],
      ],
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
          style: const TextStyle(fontSize: Fs.xs, color: kMuted, fontWeight: FontWeight.w500),
        ),
      ],
    ),
  );
}

class MdController extends TextEditingController {
  MdController({super.text});

  static final _inline = RegExp(r'(\[\[[^\]]+\]\])|(\*\*[^*\n]+\*\*)|(`[^`\n]+`)|((?<![\w#])#[\p{L}\d_/-]+)|(\*[^*\n]+\*)', unicode: true);

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final a = Tq.of(context).accent;
    final base = style ?? const TextStyle();
    final spans = <InlineSpan>[];
    final lines = text.split('\n');
    for (var li = 0; li < lines.length; li++) {
      final line = lines[li];
      var ls = base;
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
    var i = 0;
    for (final m in _inline.allMatches(s)) {
      if (m.start > i) out.add(TextSpan(text: s.substring(i, m.start), style: st));
      final t = m.group(0)!;
      final TextStyle x;
      if (m.group(1) != null) {
        x = st.copyWith(color: a, fontWeight: FontWeight.w600, backgroundColor: a.withValues(alpha: .1));
      } else if (m.group(2) != null) {
        x = st.copyWith(fontWeight: FontWeight.w600);
      } else if (m.group(3) != null) {
        x = st.copyWith(fontFamily: 'GeistMono', fontSize: Fs.md, color: Color.lerp(a, Colors.white, .5), backgroundColor: Colors.white.withValues(alpha: .07));
      } else if (m.group(4) != null) {
        x = st.copyWith(color: tagColor(t.substring(1)), fontWeight: FontWeight.w600);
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

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final nn = context.watch<NoteNav>();
    final tq = Tq.of(context);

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
        (g) => _TreeRow(
          guide: g,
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
          (g) => _TreeRow(
            guide: g,
            depth: depth,
            icon: open ? IcF.folderOpen : IcF.folder,
            iconColor: C.amber,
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
    final rows = <Widget>[for (final (i, sp) in specs.indexed) sp.$3(_guideFor(specs, i, tq.accent))];
    if (_tab != 'folders') {
      final ts = tags.keys.toList()..sort();
      for (final t in ts) {
        rows.add(
          _TreeRow(
            guide: const _Guide(),
            depth: 0,
            icon: Ic.hash,
            iconColor: tagColor(t),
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
            padding: EdgeInsets.all(16),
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
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 20, 10, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    tr('Vault', 'Bóveda'),
                    style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.2),
                  ),
                ),
                IconBtn(Ic.sunrise, tip: tr('Today\'s note', 'Nota de hoy'), onTap: openDailyNote),
                IconBtn(Ic.graph, tip: tr('Graph', 'Grafo'), onTap: () => nn.setMode('graph')),
                IconBtn(Ic.panelLeftClose, tip: tr('Hide panel', 'Ocultar panel'), onTap: Nav.instance.toggleSidebar),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: _NewNoteBtn(onTap: () => nn.openNote(v.newNote(folder: nn.folder ?? '').id)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: SegTabs<String>(
              dense: true,
              items: [('folders', tr('Folders', 'Carpetas'), Ic.folder), ('tags', tr('Tags', 'Etiquetas'), Ic.hash)],
              value: _tab,
              onChanged: (t) => setState(() => _tab = t),
            ),
          ),
          Expanded(
            child: EdgeFade(
              top: 6,
              bottom: 30,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onSecondaryTapUp: _tab == 'folders' ? (d) => _rootMenu(context, d.globalPosition) : null,
                child: ListView.builder(padding: const EdgeInsets.fromLTRB(6, 4, 6, 20), itemCount: rows.length, itemBuilder: (_, i) => rows[i]),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(62, 4, 14, 16),
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    tr('${v.notes.length} notes · ${v.notes.values.fold<int>(0, (a, n) => a + n.links.length)} links', '${v.notes.length} notas · ${v.notes.values.fold<int>(0, (a, n) => a + n.links.length)} enlaces'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: Fs.xs, color: kFaint, fontFeatures: [FontFeature.tabularFigures()]),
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
      case 'export':
        await exportNoteMd(context, n);
      case 'delete':
        deleteNoteUndo(context, n);
    }
  }
}

typedef _Row = (int depth, bool on, _TreeRow Function(_Guide));

class _Guide {
  const _Guide({this.pass = const {}, this.last = true, this.lit = const {}, this.litElbow = false, this.accent = Colors.white});
  final Set<int> pass;
  final bool last;
  final Set<int> lit;
  final bool litElbow;
  final Color accent;
}

_Guide _guideFor(List<_Row> rows, int i, Color accent) {
  final d = rows[i].$1;
  bool continues(int level) {
    for (var j = i + 1; j < rows.length; j++) {
      if (rows[j].$1 < level) return false;
      if (rows[j].$1 == level) return true;
    }
    return false;
  }

  final lit = <int>{};
  var litElbow = false;
  final active = rows.indexWhere((r) => r.$2);
  if (active >= 0 && rows[active].$1 > 0) {
    final da = rows[active].$1;
    var parent = active - 1;
    while (parent >= 0 && rows[parent].$1 >= da) {
      parent--;
    }
    if (i > parent && i < active && d > da - 1) lit.add(da);
    if (i == active) litElbow = true;
  }
  return _Guide(
    pass: {
      for (var l = 1; l < d; l++)
        if (continues(l)) l,
    },
    last: !continues(d),
    lit: lit,
    litElbow: litElbow,
    accent: accent,
  );
}

class _GuidePainter extends CustomPainter {
  _GuidePainter(this.depth, this.g);
  final int depth;
  final _Guide g;

  static const indent = 20.0;
  static double x(int level) => indent * (level - 1) + 33;

  @override
  void paint(Canvas canvas, Size size) {
    if (depth == 0) return;
    double px(double v) => v.roundToDouble() + .5;
    final base = Path(), lit = Path();
    final mid = px(size.height / 2);
    for (final l in g.pass) {
      (g.lit.contains(l) ? lit : base)
        ..moveTo(px(x(l)), 0)
        ..lineTo(px(x(l)), size.height);
    }
    final lx = px(x(depth));
    const r = 6.0;
    final endX = indent * depth + 22;
    final through = g.lit.contains(depth);
    (through || g.litElbow ? lit : base)
      ..moveTo(lx, 0)
      ..lineTo(lx, mid - r);
    if (!g.last) {
      (through ? lit : base)
        ..moveTo(lx, mid - r)
        ..lineTo(lx, size.height);
    }
    (g.litElbow ? lit : base)
      ..moveTo(lx, mid - r)
      ..quadraticBezierTo(lx, mid, lx + r, mid)
      ..lineTo(endX, mid);
    canvas.drawPath(
      base,
      Paint()
        ..color = C.lineStrong
        ..strokeWidth = 1
        ..style = PaintingStyle.stroke,
    );
    canvas.drawPath(
      lit,
      Paint()
        ..color = g.accent
        ..strokeWidth = 1
        ..style = PaintingStyle.stroke,
    );
    if (g.litElbow) canvas.drawCircle(Offset(endX + 1, mid), 2, Paint()..color = g.accent);
  }

  @override
  bool shouldRepaint(_GuidePainter o) => true;
}

class _TreeRow extends StatelessWidget {
  const _TreeRow({
    required this.guide,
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
  final _Guide guide;
  final int depth;
  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;
  final VoidCallback? onDouble;
  final int? count;
  final Color? iconColor;
  final bool? chevron;

  bool get leaf => depth > 0 && chevron == null;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTap: onDouble,
      onSecondaryTapUp: onSecondary == null ? null : (d) => onSecondary!(d.globalPosition),
      onLongPressStart: onSecondary == null ? null : (d) => onSecondary!(d.globalPosition),
      child: CustomPaint(
        painter: _GuidePainter(depth, guide),
        child: Padding(
          padding: EdgeInsets.only(left: leaf ? _GuidePainter.indent * depth + 20 : _GuidePainter.indent * depth),
          child: Hover(
        onTap: onTap,
        on: on,
        r: R.sm,
        padding: EdgeInsets.fromLTRB(leaf ? 5 : 6, 0, 8, 0),
        builder: (h) => SizedBox(
            height: touchUI(context) ? 40 : 34,
            child: Row(
              children: [
                if (leaf)
                  const SizedBox.shrink()
                else if (chevron != null)
                  AnimatedRotation(
                    turns: chevron! ? 0 : -.25,
                    duration: springMs,
                    curve: spring,
                    child: const Icon(Ic.mExpandMoreRounded, size: 13, color: kFaint),
                  )
                else
                  const SizedBox(width: 13),
                if (!leaf) const SizedBox(width: 6),
                Icon(icon, size: 16, color: iconColor ?? (on ? C.text2 : C.faint)),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: Fs.sm,
                      fontWeight: FontWeight.w500,
                      color: on || h ? C.text : C.text2,
                    ),
                  ),
                ),
                if (count != null)
                  Container(
                    constraints: const BoxConstraints(minWidth: 20),
                    height: 18,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(color: C.s4, borderRadius: BorderRadius.circular(R.xs)),
                    child: Text(
                      '$count',
                      style: const TextStyle(fontSize: Fs.xxs, fontWeight: FontWeight.w500, color: C.faint, height: 1, fontFeatures: [FontFeature.tabularFigures()]),
                    ),
                  ),
              ],
            ),
          ),
          ),
        ),
      ),
    );
  }
}

class _NewNoteBtn extends StatefulWidget {
  const _NewNoteBtn({required this.onTap});
  final VoidCallback onTap;
  @override
  State<_NewNoteBtn> createState() => _NewNoteBtnState();
}

class _NewNoteBtnState extends State<_NewNoteBtn> {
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
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: Sp.md),
        decoration: BoxDecoration(
          color: _h ? C.hover : Colors.transparent,
          borderRadius: BorderRadius.circular(R.sm),
          border: Border.all(color: _h ? C.lineStrong : C.line),
        ),
        child: Row(
          children: [
            Icon(Ic.squarePen, size: 16, color: _h ? C.text : C.faint),
            const SizedBox(width: Sp.sm + 2),
            Expanded(
              child: Text(tr('New note', 'Nueva nota'), style: TextStyle(fontWeight: FontWeight.w500, color: C.text, fontSize: Fs.sm)),
            ),
          ],
        ),
      ),
    ),
  );
}

class _CoverEdit extends StatefulWidget {
  const _CoverEdit({required this.note});
  final Note note;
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
        noteCover(widget.note, height: 160, r: R.lg),
        Positioned(
          right: 10,
          bottom: 10,
          child: AnimatedOpacity(
            opacity: _h || touchUI(context) ? 1 : 0,
            duration: Mo.fast,
            child: Container(
              decoration: BoxDecoration(color: C.s5.withValues(alpha: .9), borderRadius: BorderRadius.circular(R.sm), border: Border.all(color: C.line)),
              child: Btn(tr('Change cover', 'Cambiar portada'), icon: Ic.imagePlus, dense: true, ghost: true, onTap: () => pickCover(context, widget.note)),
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
        Text(tr('It stays linked to "$title". You can add a date: "tomorrow 6pm", "friday"…', 'Queda enlazada a «$title». Puedes poner fecha: «mañana 18:00», «el viernes»…'), style: const TextStyle(fontSize: Fs.xs, color: C.faint, height: 1.4)),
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
  c.dispose();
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
  _undoToast(context, tr('Note deleted', 'Nota borrada'), () {
    if (v.notes.containsKey(n.id)) return;
    v.notes[n.id] = n;
    v.setNoteReminder(n, n.remindAt);
  });
}

OverlayEntry? _undoEntry;
Timer? _undoTimer;

void _undoToast(BuildContext context, String text, VoidCallback onUndo) {
  OverlayState? overlay;
  try {
    if (context.mounted) overlay = Overlay.maybeOf(context, rootOverlay: true);
  } catch (_) {}
  overlay ??= Nav.instance.navigatorKey.currentState?.overlay;
  if (overlay == null) return;
  void close() {
    _undoTimer?.cancel();
    _undoEntry?.remove();
    _undoEntry = null;
  }

  close();
  final e = OverlayEntry(
    builder: (_) => Positioned(
      left: 16,
      right: 16,
      bottom: 28,
      child: Center(
        child: Entrance(
          child: Material(
            type: MaterialType.transparency,
            child: Container(
              padding: const EdgeInsets.fromLTRB(Sp.lg, 6, 6, 6),
              decoration: sqBox(color: C.s5, r: 999, border: C.line, shadow: kDepth),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Ic.trash2, size: 13, color: C.amber),
                const SizedBox(width: Sp.sm),
                Flexible(
                  child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.text, fontSize: Fs.sm, fontWeight: FontWeight.w500)),
                ),
                const SizedBox(width: Sp.md),
                Hover(
                  onTap: () {
                    close();
                    onUndo();
                  },
                  r: 999,
                  color: C.amber.withValues(alpha: .14),
                  hoverColor: C.amber.withValues(alpha: .24),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  builder: (_) => Text(tr('Undo', 'Deshacer'), style: TextStyle(color: C.amber, fontSize: Fs.sm, fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
          ),
        ),
      ),
    ),
  );
  _undoEntry = e;
  overlay.insert(e);
  _undoTimer = Timer(const Duration(milliseconds: 4500), close);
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
  String line(Book b) => '**${b.title}**${b.author.isEmpty ? '' : ' · ${b.author}'}';
  String? block(String lang, String code) {
    final v = Vault.instance;
    if (lang == 'book') {
      final b = v.books[code.trim()];
      return b == null ? '' : line(b);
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
  if (r == 'copy') {
    final head = '# ${n.title.trim()}';
    final body = n.title.trim().isNotEmpty && md.startsWith(head) ? md.substring(head.length).trimLeft() : md;
    await Clipboard.setData(ClipboardData(text: noteBodyHtml(body, isIcon: isIcon, block: block)));
    if (context.mounted) toast(context, tr('HTML copied', 'HTML copiado'));
    return;
  }
  final page = noteHtmlPage(n.title, md, lang: Lang.code, isIcon: isIcon, block: block);
  final name = _fileName(n).replaceFirst(RegExp(r'\.md$'), '.html');
  try {
    final path = await FilePicker.platform.saveFile(fileName: name, bytes: utf8.encode(page));
    if (path != null && context.mounted) toast(context, tr('Page saved', 'Página guardada'));
  } catch (_) {
    if (context.mounted) toast(context, tr('Couldn\'t save', 'No se pudo guardar'));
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
    if (context.mounted) toast(context, tr('Couldn\'t export', 'No se pudo exportar'));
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
  ('class', tr('Template: class notes', 'Plantilla: apuntes de clase'), tr('## Topic: ‸\n\n**Date:** \n\n### Key ideas\n- \n\n### Questions to ask\n- [ ] \n\n> [!SUMMARY] Summary in 3 lines\n> ', '## Tema: ‸\n\n**Fecha:** \n\n### Ideas clave\n- \n\n### Dudas para preguntar\n- [ ] \n\n> [!SUMMARY] Resumen en 3 líneas\n> ')),
  ('meeting', tr('Template: meeting', 'Plantilla: reunión'), tr('## Meeting: ‸\n\n**With:** \n\n### Topics\n- \n\n### Decisions\n- \n\n### Tasks\n- [ ] ', '## Reunión: ‸\n\n**Con:** \n\n### Temas\n- \n\n### Acuerdos\n- \n\n### Tareas\n- [ ] ')),
  ('lesson', tr('Template: plan a class', 'Plantilla: preparar una clase'), tr('## Class: ‸\n\n**Group:** \n**Goal:** \n\n### Plan\n1. \n\n### Materials\n- \n\n### After class\n- [ ] Grade \n- [ ] Note who was absent', '## Clase: ‸\n\n**Grupo:** \n**Objetivo:** \n\n### Plan\n1. \n\n### Material\n- \n\n### Después de clase\n- [ ] Corregir \n- [ ] Apuntar quién faltó')),
  ('journal', tr('Template: journal', 'Plantilla: diario'), tr('## Today ‸\n\n**How I feel:** \n\n### Best part of the day\n- \n\n### Tomorrow I want to\n- [ ] ', '## Hoy ‸\n\n**Cómo estoy:** \n\n### Lo mejor del día\n- \n\n### Mañana quiero\n- [ ] ')),
];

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
    case 'icon':
      return put(await insertIcon(context));
  }
  if (!context.mounted) return;
  final icons = {
    'code': Ic.code, 'diagram': SolarIconsOutline.structure, 'math': SolarIconsOutline.calculator, 'imath': Icons.functions_rounded, 'callout': Ic.info, 'table': Ic.squaresFour,
    'todo': Ic.listChecks, 'rule': SolarIconsOutline.minusSquare, 'class': SolarIconsOutline.squareAcademicCap, 'meeting': SolarIconsOutline.usersGroupRounded,
    'lesson': SolarIconsOutline.notebook, 'journal': SolarIconsOutline.notebookMinimalistic,
  };
  final r = await menuAt<String>(context, at, [
    for (final (i, b) in noteBlocks.indexed) MenuOpt(b.$1, b.$2, icon: icons[b.$1], divider: i == 8),
  ]);
  if (r == null) return;
  final nn = NoteNav.instance;
  if (nn.mode == 'read' || nn.mode == 'graph') nn.setMode('split');
  WidgetsBinding.instance.addPostFrameCallback((_) => nn.insert.value = noteBlocks.firstWhere((b) => b.$1 == r).$3);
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
