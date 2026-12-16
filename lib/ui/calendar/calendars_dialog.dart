import 'dart:convert';
import 'dart:math';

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
import '../pickers.dart';
import '../../app/lang.dart';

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
      name: _name.text.trim().isEmpty ? (Uri.tryParse(url)?.host ?? tr('Calendar', 'Calendario')) : _name.text.trim(),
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
    if (mounted) toast(context, tr('$n events imported', '$n eventos importados'));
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
    final fmt = DateFormat(Lang.es ? 'd MMM, HH:mm' : 'MMM d, HH:mm', Lang.code);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.lg, Sp.lg, Sp.lg),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          const Icon(Ic.calendar, size: 18, color: C.red),
          const SizedBox(width: Sp.sm),
          Expanded(child: Text(tr('Calendars', 'Calendarios'), style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text))),
          IconBtn(Ic.x, tip: tr('Close', 'Cerrar'), onTap: () => Navigator.pop(context)),
        ]),
        const SizedBox(height: Sp.md),
        if (s.sources.isEmpty)
          Container(
            padding: const EdgeInsets.all(Sp.md),
            decoration: sqBox(color: C.s3, r: R.md, border: C.lineSoft),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Ic.info, size: 15, color: C.blue),
              SizedBox(width: Sp.sm),
              Expanded(
                child: Text(
                  tr('Paste the private .ics address from Google Calendar, Outlook or iCloud to see its events here. In Google: Calendar settings › Secret address in iCal format.', 'Pega la dirección .ics privada de Google Calendar, Outlook o iCloud para ver sus eventos aquí. En Google: Configuración del calendario › Dirección secreta en formato iCal.'),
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
                            for (final (k, v) in calColors.indexed) MenuOpt(v, [tr('Blue', 'Azul'), tr('Slate', 'Pizarra'), tr('Pink', 'Rosa'), tr('Red', 'Rojo'), tr('Orange', 'Naranja'), tr('Yellow', 'Amarillo'), tr('Green', 'Verde'), tr('Teal', 'Verde agua'), tr('Gray', 'Gris')][k], icon: Ic.circleDashed),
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
                          '${tr('${s.events.values.where((e) => e.calendar == c.id).length} events', '${s.events.values.where((e) => e.calendar == c.id).length} eventos')}'
                          '${c.synced == null ? '' : ' · ${fmt.format(c.synced!)}'}${c.url.isEmpty ? tr(' · file', ' · archivo') : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: Fs.xs, color: C.faint),
                        ),
                      ]),
                    ),
                    if (c.url.isNotEmpty)
                      IconBtn(Ic.refreshCw, tip: tr('Sync', 'Sincronizar'), size: 28, iconSize: 14, onTap: () async {
                        final err = await syncSource(c);
                        if (context.mounted) toast(context, err ?? tr('Synced', 'Sincronizado'));
                      }),
                    IconBtn(Ic.trash2, tip: tr('Remove', 'Quitar'), size: 28, iconSize: 14, onTap: () async {
                      if (await confirmSq(context, tr('Remove "${c.name}"?', '¿Quitar «${c.name}»?'), tr('Its events will no longer show in Tiqotiqo.', 'Sus eventos dejan de verse en Tiqotiqo.'))) s.deleteSource(c);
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
          items: [(0, tr('Subscribe by URL', 'Suscribirse por URL'), Ic.link), (1, tr('.ics file', 'Archivo .ics'), Ic.upload)],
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
                    SizedBox(width: 150, child: Field(controller: _name, hint: tr('Name', 'Nombre'), dense: true)),
                    const SizedBox(width: Sp.sm),
                    Expanded(child: Field(controller: _url, hint: 'https://… o webcal://… (.ics)', dense: true, onSubmit: (_) => _subscribe())),
                  ]),
                  if (_error != null) Padding(padding: const EdgeInsets.only(top: Sp.sm), child: Text(_error!, style: const TextStyle(color: C.red, fontSize: Fs.xs))),
                  const SizedBox(height: Sp.sm),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Btn(_busy ? tr('Connecting…', 'Conectando…') : tr('Subscribe', 'Suscribirse'), icon: Ic.link, primary: true, dense: true, onTap: _busy ? null : _subscribe),
                  ),
                ])
              : Row(children: [
                  Expanded(child: Text(tr('Import the events from an .ics file once.', 'Importa una vez los eventos de un archivo .ics.'), style: TextStyle(fontSize: Fs.xs, color: C.faint))),
                  Btn(tr('Choose file', 'Elegir archivo'), icon: Ic.upload, primary: true, dense: true, onTap: _import),
                ]),
        ),
        const SizedBox(height: Sp.lg),
        const Divider(height: 1, thickness: 1, color: C.lineSoft),
        const SizedBox(height: Sp.sm),
        Row(children: [
          Btn(tr('Export tasks as .ics', 'Exportar tareas .ics'), icon: Ic.download, ghost: true, dense: true, onTap: _export),
          const Spacer(),
          Btn(tr('Done', 'Listo'), dense: true, onTap: () => Navigator.pop(context)),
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
  if (src == null && !e.id.startsWith('exam:')) return editEvent(context, e: e);
  final f = DateFormat(Lang.es ? "EEEE d 'de' MMMM, HH:mm" : "EEEE, MMMM d, HH:mm", Lang.code);
  return showSqDialog(
    context,
    width: 440,
    scroll: true,
    builder: (ctx) => SqAlert(
      title: e.title,
      actions: dialogActions(ctx, ok: tr('Create task', 'Crear tarea'), cancel: tr('Close', 'Cerrar'), onOk: () {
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
        toast(context, tr('Task created', 'Tarea creada'));
      }),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(toBeginningOfSentenceCase(e.allDay ? DateFormat(Lang.es ? "EEEE d 'de' MMMM" : "EEEE, MMMM d", Lang.code).format(e.start) : '${f.format(e.start)} - ${fmtTime(e.end)}'),
            style: const TextStyle(fontSize: Fs.sm, color: C.text2, fontWeight: FontWeight.w500)),
        if (src != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(src.name, style: TextStyle(fontSize: Fs.xs, color: Color(src.color), fontWeight: FontWeight.w500))),
        if (e.location.isNotEmpty) Padding(padding: const EdgeInsets.only(top: Sp.sm), child: Text(e.location, style: const TextStyle(fontSize: Fs.sm, color: C.muted))),
        if (e.notes.isNotEmpty) Padding(padding: const EdgeInsets.only(top: Sp.sm), child: SelectableText(e.notes, style: const TextStyle(fontSize: Fs.sm, color: C.muted, height: 1.45))),
      ]),
    ),
  );
}

Future<void> editEvent(BuildContext context, {CalEvent? e, DateTime? start, bool allDay = false, String title = ''}) =>
    showSqDialog(context, width: 440, builder: (_) => _EventEditor(event: e, start: start, allDay: allDay, title: title));

class _EventEditor extends StatefulWidget {
  const _EventEditor({this.event, this.start, this.allDay = false, this.title = ''});
  final CalEvent? event;
  final String title;
  final DateTime? start;
  final bool allDay;
  @override
  State<_EventEditor> createState() => _EventEditorState();
}

class _EventEditorState extends State<_EventEditor> {
  late final _title = TextEditingController(text: widget.event?.title ?? widget.title);
  late DateTime _day;
  late TimeOfDay _from;
  late TimeOfDay _to;
  late bool _allDay;
  late int _color;

  @override
  void initState() {
    super.initState();
    final e = widget.event;
    final now = DateTime.now();
    final s = e?.start ?? widget.start ?? DateTime(now.year, now.month, now.day, now.hour + 1);
    _day = dateOnly(s);
    _allDay = e?.allDay ?? widget.allDay;
    _from = TimeOfDay(hour: s.hour, minute: s.minute);
    final end = e?.end ?? s.add(const Duration(hours: 1));
    _to = dateOnly(end) == _day ? TimeOfDay(hour: end.hour, minute: end.minute) : const TimeOfDay(hour: 23, minute: 59);
    if (_mins(_to) <= _mins(_from)) _to = TimeOfDay(hour: min(23, _from.hour + 1), minute: _from.hour >= 23 ? 59 : _from.minute);
    _color = e?.color ?? calColors[0];
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  int _mins(TimeOfDay t) => t.hour * 60 + t.minute;
  DateTime _at(TimeOfDay t) => DateTime(_day.year, _day.month, _day.day, t.hour, t.minute);

  void _save() {
    final t = _title.text.trim();
    if (t.isEmpty) return;
    final s = AppState.instance;
    final old = widget.event;
    final start = _allDay ? _day : _at(_from);
    var end = _allDay ? addDays(_day, 1) : _at(_to);
    if (!end.isAfter(start)) end = start.add(const Duration(minutes: 30));
    s.saveEvent(CalEvent(
      id: old?.id ?? newId(),
      title: t,
      start: start,
      end: end,
      allDay: _allDay,
      calendar: old?.calendar ?? '',
      location: old?.location ?? '',
      notes: old?.notes ?? '',
      color: _color,
    ));
    Navigator.pop(context);
    toast(context, old == null ? tr('Event created', 'Evento creado') : tr('Saved', 'Guardado'));
  }

  Future<void> _delete() async {
    final e = widget.event!;
    Navigator.pop(context);
    AppState.instance.deleteEvent(e);
    toast(context, tr('Event deleted', 'Evento borrado'), undo: true);
  }

  Future<void> _pickDay() async {
    final d = await pickDateSq(context: context, initialDate: _day, firstDate: DateTime(2000), lastDate: DateTime(2100), locale: Locale(Lang.code));
    if (d != null) setState(() => _day = dateOnly(d));
  }

  Future<void> _pickTime(bool from) async {
    final t = await pickTimeSq(context: context, initialTime: from ? _from : _to);
    if (t == null) return;
    setState(() {
      if (from) {
        final len = _mins(_to) - _mins(_from);
        _from = t;
        final int e = min(23 * 60 + 59, _mins(t) + max(15, len)).toInt();
        _to = TimeOfDay(hour: e ~/ 60, minute: e % 60);
      } else {
        _to = t;
      }
    });
  }

  Widget _pick(String label, IconData icon, VoidCallback onTap) => Hover(
        onTap: onTap,
        r: R.sm,
        color: C.s4,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        builder: (h) => Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 15, color: h ? C.text : C.muted),
          const SizedBox(width: 8),
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, color: C.text, fontWeight: FontWeight.w500))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final editing = widget.event != null;
    final dayLabel = toBeginningOfSentenceCase(DateFormat(Lang.es ? "EEE d 'de' MMM y" : "EEE, MMM d, y", Lang.code).format(_day));
    return Padding(
      padding: const EdgeInsets.all(Sp.xl),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(editing ? tr('Edit event', 'Editar evento') : tr('New event', 'Nuevo evento'), style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3))),
            if (editing) IconBtn(Ic.trash2, tip: tr('Delete event', 'Borrar evento'), onTap: _delete),
          ]),
          const SizedBox(height: Sp.lg),
          Field(controller: _title, hint: tr('Title', 'Título'), autofocus: !editing, onSubmit: (_) => _save()),
          const SizedBox(height: Sp.md),
          _pick(dayLabel, Ic.calendar, _pickDay),
          const SizedBox(height: Sp.sm),
          Row(children: [
            Expanded(child: Text(tr('All day', 'Todo el día'), style: TextStyle(fontSize: Fs.md, color: C.text2))),
            Toggle(_allDay, (v) => setState(() => _allDay = v)),
          ]),
          if (!_allDay) ...[
            const SizedBox(height: Sp.sm),
            Row(children: [
              Expanded(child: _pick(fmtTime(_at(_from)), Ic.clock, () => _pickTime(true))),
              const Padding(padding: EdgeInsets.symmetric(horizontal: Sp.sm), child: Text('a', style: TextStyle(color: C.faint))),
              Expanded(child: _pick(fmtTime(_at(_to)), Ic.clock, () => _pickTime(false))),
            ]),
          ],
          const SizedBox(height: Sp.md),
          LayoutBuilder(builder: (context, box) {
            final d = min(32.0, box.maxWidth / calColors.length - 8);
            return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              for (final c in calColors)
                Hover(
                  onTap: () => setState(() => _color = c),
                  r: 20,
                  padding: const EdgeInsets.all(3),
                  builder: (_) => Container(
                    width: d,
                    height: d,
                    decoration: BoxDecoration(color: Color(c), shape: BoxShape.circle, border: Border.all(color: _color == c ? C.text : Colors.transparent, width: 2)),
                    child: _color == c ? Icon(Ic.mCheck, size: d * .5, color: Color(c).computeLuminance() > .45 ? Colors.black : Colors.white) : null,
                  ),
                ),
            ]);
          }),
          const SizedBox(height: Sp.xl),
          dialogActions(context, ok: editing ? tr('Save', 'Guardar') : tr('Create', 'Crear'), onOk: _save),
        ]),
      ),
    );
  }
}
