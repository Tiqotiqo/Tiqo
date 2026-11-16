import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/nav.dart';
import '../study/study_view.dart' show StudyNav;
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../logic/calendars.dart';
import '../../logic/ics.dart';
import '../common.dart';
import '../kit.dart';

const calColors = C.palette;

Future<void> showCalendars(BuildContext context) => showSqDialog(context, width: 520, builder: (_) => const _CalendarsDialog());

class _CalendarsDialog extends StatefulWidget {
  const _CalendarsDialog();
  @override
  State<_CalendarsDialog> createState() => _CalendarsDialogState();
}

class _CalendarsDialogState extends State<_CalendarsDialog> {
  final _url = TextEditingController();
  final _name = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _subscribe() async {
    final url = _url.text.trim();
    if (url.isEmpty) return;
    final s = AppState.instance;
    final c = CalSource(
      id: newId(),
      name: _name.text.trim().isEmpty ? (Uri.tryParse(url)?.host ?? 'Calendario') : _name.text.trim(),
      url: url,
      color: calColors[s.sources.length % calColors.length],
    );
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await syncSource(c);
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    s.saveSource(c);
    _url.clear();
    _name.clear();
  }

  Future<void> _import() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['ics'], withData: true);
    final f = r?.files.single;
    if (f?.bytes == null) return;
    final s = AppState.instance;
    final c = CalSource(id: newId(), name: f!.name.replaceAll('.ics', ''), color: calColors[s.sources.length % calColors.length]);
    s.saveSource(c);
    final n = loadIcsInto(c, utf8.decode(f.bytes!, allowMalformed: true));
    if (mounted) toast(context, '$n eventos importados');
  }

  Future<void> _export() async {
    final s = AppState.instance;
    final text = exportIcs(s.tasks.values.where((t) => t.deletedAt == null && !t.isNote && !t.template && t.due != null));
    await FilePicker.platform.saveFile(fileName: 'tiqo.ics', bytes: utf8.encode(text));
  }

  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final fmt = DateFormat('d MMM, HH:mm', 'es');
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.lg, Sp.lg, Sp.lg),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          const Icon(Ic.calendar, size: 18, color: C.red),
          const SizedBox(width: Sp.sm),
          const Expanded(child: Text('Calendarios', style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text))),
          IconBtn(Ic.x, tip: 'Cerrar', onTap: () => Navigator.pop(context)),
        ]),
        const SizedBox(height: Sp.md),
        if (s.sources.isEmpty)
          Container(
            padding: const EdgeInsets.all(Sp.md),
            decoration: sqBox(color: C.s3, r: R.md, border: C.lineSoft),
            child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Ic.info, size: 15, color: C.blue),
              SizedBox(width: Sp.sm),
              Expanded(
                child: Text(
                  'Pega la dirección .ics privada de Google Calendar, Outlook o iCloud para ver sus eventos aquí. En Google: Configuración del calendario › Dirección secreta en formato iCal.',
                  style: TextStyle(fontSize: Fs.xs, color: C.muted, height: 1.45),
                ),
              ),
            ]),
          )
        else
          Container(
            decoration: sqBox(color: C.s3, r: R.md, border: C.lineSoft),
            child: Column(children: [
              for (final (i, c) in s.sources.values.indexed) ...[
                if (i > 0) const Divider(height: 1, thickness: 1, color: C.lineSoft),
                SizedBox(
                  height: 48,
                  child: Row(children: [
                    const SizedBox(width: Sp.md),
                    Builder(
                      builder: (bc) => Hover(
                        r: 999,
                        onTap: () async {
                          final box = bc.findRenderObject() as RenderBox;
                          final v = await menuAt<int>(bc, box.localToGlobal(Offset(0, box.size.height + 4)), [
                            for (final (k, v) in calColors.indexed) MenuOpt(v, ['Azul', 'Pizarra', 'Rosa', 'Rojo', 'Naranja', 'Amarillo', 'Verde', 'Verde agua', 'Gris'][k], icon: Ic.circleDashed),
                          ]);
                          if (v != null) s.saveSource(c..color = v);
                        },
                        padding: const EdgeInsets.all(4),
                        builder: (_) => Container(width: 12, height: 12, decoration: BoxDecoration(color: Color(c.color), shape: BoxShape.circle)),
                      ),
                    ),
                    const SizedBox(width: Sp.sm),
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text)),
                        const SizedBox(height: 1),
                        Text(
                          '${s.events.values.where((e) => e.calendar == c.id).length} eventos'
                          '${c.synced == null ? '' : ' · ${fmt.format(c.synced!)}'}${c.url.isEmpty ? ' · archivo' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: Fs.xs, color: C.faint),
                        ),
                      ]),
                    ),
                    if (c.url.isNotEmpty)
                      IconBtn(Ic.refreshCw, tip: 'Sincronizar', size: 28, iconSize: 14, onTap: () async {
                        final err = await syncSource(c);
                        if (context.mounted) toast(context, err ?? 'Sincronizado');
                      }),
                    IconBtn(Ic.trash2, tip: 'Quitar', size: 28, iconSize: 14, onTap: () async {
                      if (await confirmSq(context, '¿Quitar «${c.name}»?', 'Sus eventos dejan de verse en Tiqo.')) s.deleteSource(c);
                    }),
                    const SizedBox(width: Sp.sm),
                    Toggle(c.visible, (v) => s.saveSource(c..visible = v)),
                    const SizedBox(width: Sp.md),
                  ]),
                ),
              ],
            ]),
          ),
        const SizedBox(height: Sp.lg),
        SegTabs<int>(
          dense: true,
          items: const [(0, 'Suscribirse por URL', Ic.link), (1, 'Archivo .ics', Ic.upload)],
          value: _tab,
          onChanged: (v) => setState(() => _tab = v),
        ),
        const SizedBox(height: Sp.md),
        AnimatedSize(
          duration: Mo.base,
          curve: Mo.settle,
          alignment: Alignment.topCenter,
          child: _tab == 0
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    SizedBox(width: 150, child: Field(controller: _name, hint: 'Nombre', dense: true)),
                    const SizedBox(width: Sp.sm),
                    Expanded(child: Field(controller: _url, hint: 'https://… o webcal://… (.ics)', dense: true, onSubmit: (_) => _subscribe())),
                  ]),
                  if (_error != null) Padding(padding: const EdgeInsets.only(top: Sp.sm), child: Text(_error!, style: const TextStyle(color: C.red, fontSize: Fs.xs))),
                  const SizedBox(height: Sp.sm),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Btn(_busy ? 'Conectando…' : 'Suscribirse', icon: Ic.link, primary: true, dense: true, onTap: _busy ? null : _subscribe),
                  ),
                ])
              : Row(children: [
                  const Expanded(child: Text('Importa una vez los eventos de un archivo .ics.', style: TextStyle(fontSize: Fs.xs, color: C.faint))),
                  Btn('Elegir archivo', icon: Ic.upload, primary: true, dense: true, onTap: _import),
                ]),
        ),
        const SizedBox(height: Sp.lg),
        const Divider(height: 1, thickness: 1, color: C.lineSoft),
        const SizedBox(height: Sp.sm),
        Row(children: [
          Btn('Exportar tareas .ics', icon: Ic.download, ghost: true, dense: true, onTap: _export),
          const Spacer(),
          Btn('Listo', dense: true, onTap: () => Navigator.pop(context)),
        ]),
      ]),
    );
  }
}

Future<void> showEvent(BuildContext context, CalEvent e) async {
  if (e.id.startsWith('exam:')) {
    StudyNav.open = e.id.split(':')[1];
    Nav.instance.go(Dest.study);
    return;
  }
  final s = AppState.instance;
  final src = s.sources[e.calendar];
  final f = DateFormat("EEEE d 'de' MMMM, HH:mm", 'es');
  return showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(e.title),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(e.allDay ? DateFormat("EEEE d 'de' MMMM", 'es').format(e.start) : '${f.format(e.start)} - ${fmtTime(e.end)}'),
        if (src != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(src.name, style: TextStyle(color: Color(src.color)))),
        if (e.location.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(e.location)),
        if (e.notes.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: SelectableText(e.notes)),
      ]),
      actions: [
        TextButton(
          onPressed: () {
            final now = DateTime.now();
            s.addTask(Task(
              id: newId(),
              title: e.title,
              notes: [e.location, e.notes].where((x) => x.isNotEmpty).join('\n\n'),
              due: e.start,
              hasTime: !e.allDay,
              duration: e.allDay ? null : e.end.difference(e.start).inMinutes.clamp(5, 24 * 60),
              createdAt: now,
              updatedAt: now,
            ));
            Navigator.pop(ctx);
            toast(context, 'Tarea creada');
          },
          child: const Text('Crear tarea'),
        ),
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
      ],
    ),
  );
}
