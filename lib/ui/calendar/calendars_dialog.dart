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

const calColors = C.palette;

Future<void> showCalendars(BuildContext context) => showDialog(context: context, builder: (_) => const _CalendarsDialog());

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

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final fmt = DateFormat('d MMM, HH:mm', 'es');
    return AlertDialog(
      title: const Text('Calendarios'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            for (final c in s.sources.values)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: PopupMenuButton<int>(
                  tooltip: 'Color',
                  onSelected: (v) => s.saveSource(c..color = v),
                  itemBuilder: (_) => [for (final v in calColors) PopupMenuItem(value: v, child: CircleAvatar(backgroundColor: Color(v), radius: 8))],
                  child: CircleAvatar(backgroundColor: Color(c.color), radius: 8),
                ),
                title: Text(c.name),
                subtitle: Text(
                  '${s.events.values.where((e) => e.calendar == c.id).length} eventos'
                  '${c.synced == null ? '' : ' · ${fmt.format(c.synced!)}'}${c.url.isEmpty ? ' · archivo' : ''}',
                ),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Switch(value: c.visible, onChanged: (v) => s.saveSource(c..visible = v)),
                  if (c.url.isNotEmpty)
                    IconButton(
                      tooltip: 'Sincronizar',
                      icon: const Icon(Ic.refreshCw, size: 18),
                      onPressed: () async {
                        final err = await syncSource(c);
                        if (context.mounted) toast(context, err ?? 'Sincronizado');
                      },
                    ),
                  IconButton(tooltip: 'Quitar', icon: const Icon(Ic.trash2, size: 18), onPressed: () => s.deleteSource(c)),
                ]),
              ),
            if (s.sources.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text('Pega la dirección .ics privada de Google Calendar, Outlook o iCloud para ver sus eventos aquí. '
                    'En Google: Configuración del calendario › Dirección secreta en formato iCal.'),
              ),
            const Divider(),
            TextField(controller: _name, decoration: const InputDecoration(hintText: 'Nombre (opcional)')),
            const SizedBox(height: 8),
            TextField(
              controller: _url,
              decoration: const InputDecoration(hintText: 'https://… o webcal://… (.ics)'),
              onSubmitted: (_) => _subscribe(),
            ),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: C.red))),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.icon(
                onPressed: _busy ? null : _subscribe,
                icon: _busy ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Ic.link, size: 16),
                label: const Text('Suscribirse'),
              ),
              OutlinedButton.icon(onPressed: _import, icon: const Icon(Ic.upload, size: 16), label: const Text('Importar .ics')),
              OutlinedButton.icon(onPressed: _export, icon: const Icon(Ic.download, size: 16), label: const Text('Exportar tareas .ics')),
            ]),
          ]),
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar'))],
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
