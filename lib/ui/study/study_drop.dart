part of 'study_view.dart';

const _maxFile = 25 * 1024 * 1024;

/// Guarda archivos como material de la asignatura (y del tema). El texto entra como nota: se lee, se busca y sus
/// tarjetas cuentan. Devuelve cuántos han entrado y los que pesan demasiado.
(int, List<String>) addStudyFiles(Subject s, List<(String, Uint8List)> files, {String? topicId}) {
  final v = Vault.instance;
  var n = 0;
  final heavy = <String>[];
  for (final (name, bytes) in files) {
    if (bytes.length > _maxFile) {
      heavy.add(name);
      continue;
    }
    final dot = name.lastIndexOf('.');
    final ext = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
    if (ext == 'md' || ext == 'txt' || ext == 'markdown') {
      final note = v.newNote(title: name.substring(0, dot), folder: 'Estudios/${s.name}', body: utf8.decode(bytes, allowMalformed: true));
      s.items.add(StudyItem(id: v.newId(), kind: 'note', title: note.title, ref: note.id, topicId: topicId));
    } else {
      final id = v.newId();
      v.setBlob('item:$id', base64Encode(bytes));
      s.items.add(StudyItem(id: id, kind: 'file', title: name, ref: 'item:$id', topicId: topicId, size: bytes.length));
    }
    n++;
  }
  if (n > 0) v.saveSubject(s);
  return (n, heavy);
}

void _tellAdded(BuildContext context, Subject s, (int, List<String>) r, {String? topicId}) {
  if (r.$2.isNotEmpty) toast(context, r.$2.length == 1 ? tr('${r.$2.first} is larger than 25 MB', '${r.$2.first} pesa más de 25 MB') : tr('${r.$2.length} files are larger than 25 MB', '${r.$2.length} archivos pesan más de 25 MB'));
  if (r.$1 == 0) return;
  final where = s.topics.where((t) => t.id == topicId).firstOrNull?.name ?? s.name;
  toast(context, r.$1 == 1 ? tr('1 file added to $where', '1 archivo añadido a $where') : tr('${r.$1} files added to $where', '${r.$1} archivos añadidos a $where'));
}

/// Zona donde soltar archivos. [topicAt] dice sobre qué tema se está, para dejarlos ahí.
class _DropZone extends StatefulWidget {
  const _DropZone({super.key, required this.s, required this.child, this.enabled = true, this.topicId, this.topicAt, this.onTopic, this.radius = 0, this.small = false});
  final Subject s;
  final Widget child;
  final bool enabled;
  final String? topicId;
  final String? Function(Offset global)? topicAt;

  /// Avisa del tema señalado mientras se arrastra; con él encima no hace falta el cartel.
  final ValueChanged<String?>? onTopic;
  final double radius;
  final bool small;

  @override
  State<_DropZone> createState() => _DropZoneState();
}

class _DropZoneState extends State<_DropZone> {
  bool _over = false;
  String? _topic;

  void _move(Offset at) {
    // Encima de Tiqo, o con su panel abierto, el archivo es para él.
    if (TiqoTalk.takes) return _leave();
    final t = widget.topicAt?.call(at);
    if (_over && t == _topic) return;
    setState(() {
      _over = true;
      _topic = t;
    });
    widget.onTopic?.call(t);
  }

  void _leave() {
    if (!mounted || (!_over && _topic == null)) return;
    setState(() {
      _over = false;
      _topic = null;
    });
    widget.onTopic?.call(null);
  }

  Future<void> _done(DropDoneDetails d) async {
    if (TiqoTalk.takes) return _leave();
    final topic = widget.topicAt?.call(d.globalPosition) ?? widget.topicId;
    _leave();
    final files = <(String, Uint8List)>[];
    final heavy = <String>[];
    for (final f in d.files) {
      try {
        if (await FileSystemEntity.isDirectory(f.path)) continue;
        if (await f.length() > _maxFile) {
          heavy.add(f.name);
          continue;
        }
        files.add((f.name, await f.readAsBytes()));
      } catch (_) {
        continue;
      }
    }
    if (!mounted) return;
    if (files.isEmpty && heavy.isEmpty) {
      toast(context, tr('Couldn\'t read that. Drop files, not folders.', 'No se ha podido leer. Suelta archivos, no carpetas.'));
      return;
    }
    final (n, more) = addStudyFiles(widget.s, files, topicId: topic);
    haptic(true);
    _tellAdded(context, widget.s, (n, [...heavy, ...more]), topicId: topic);
  }

  @override
  Widget build(BuildContext context) {
    final c = Color(widget.s.color);
    final name = widget.s.topics.where((t) => t.id == (_topic ?? widget.topicId)).firstOrNull?.name ?? widget.s.name;
    final sign = Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Ic.upload, size: 18, color: c),
      const SizedBox(width: Sp.sm),
      Flexible(child: Text(tr('Drop it in $name', 'Suéltalo en $name'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text))),
    ]);
    return DropTarget(
      enable: widget.enabled,
      onDragEntered: (d) => _move(d.globalPosition),
      onDragUpdated: (d) => _move(d.globalPosition),
      onDragExited: (_) => _leave(),
      onDragDone: _done,
      child: Stack(fit: StackFit.passthrough, children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedOpacity(
              duration: Mo.base,
              opacity: _over ? 1 : 0,
              child: !_over
                  ? null
                  : Container(
                      padding: EdgeInsets.all(widget.small ? Sp.sm : Sp.xl),
                      alignment: widget.small ? Alignment.center : Alignment.bottomCenter,
                      decoration: BoxDecoration(
                        color: _tint(c, .1, C.s2).withValues(alpha: widget.small ? .9 : (_topic == null ? .72 : .2)),
                        borderRadius: BorderRadius.circular(widget.radius),
                      ),
                      child: widget.small
                          ? sign
                          : Container(
                              height: 52,
                              padding: const EdgeInsets.symmetric(horizontal: Sp.xl),
                              decoration: BoxDecoration(color: _tint(c, .22), borderRadius: BorderRadius.circular(R.pill), boxShadow: Sh.float),
                              child: sign,
                            ),
                    ),
            ),
          ),
        ),
      ]),
    );
  }
}
