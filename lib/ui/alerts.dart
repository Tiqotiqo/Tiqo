import 'package:flutter/material.dart';

import '../app/native/drag_zone.dart' show NativeWindow;
import '../logic/system_notifications.dart';
import 'package:flutter/services.dart';

import '../app/desk/host.dart' show DeskIslandHost;
import '../app/icons.dart';
import '../app/island.dart';
import '../app/nav.dart';
import '../app/native/win_native.dart';
import '../data/app_state.dart';
import '../logic/reminders.dart';
import 'common.dart' show fmtTime;
import 'kit.dart';
import 'library/book_links.dart' show openBook;
import 'notes/notes_view.dart' show NoteNav;
import 'study/study_view.dart' show StudyNav;
import '../app/lang.dart';

void openAlert(Alert a) {
  final nav = Nav.instance;
  if (a.taskId != null) {
    nav.open(a.taskId);
  } else if (a.habitId != null) {
    nav.go(Dest.habits);
  } else if (a.noteId != null) {
    NoteNav.instance.openNote(a.noteId);
    nav.go(Dest.notes);
  } else if (a.countdownId != null) {
    nav.go(Dest.countdowns);
  } else if (a.subjectId != null) {
    StudyNav.open = a.subjectId;
    nav.go(Dest.study);
  } else if (a.bookId != null) {
    openBook(a.bookId!);
  }
  Reminders.instance.dismiss(a);
}

class AlertLayer extends StatefulWidget {
  const AlertLayer({super.key, required this.child});
  final Widget child;

  @override
  State<AlertLayer> createState() => _AlertLayerState();
}

class _AlertLayerState extends State<AlertLayer> {
  int _seen = 0;

  @override
  void initState() {
    super.initState();
    Reminders.instance.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Reminders.instance.start();
    });
    NativeWindow.onNotification(_fromSystem);
  }

  void _fromSystem(String? key, String action) {
    final r = Reminders.instance;
    final a = key == null ? null : r.pending.where((x) => x.key == key).firstOrNull;
    if (a == null) return;
    switch (action) {
      case 'done':
        r.done(a);
      case 'snooze':
        r.snooze(a, const Duration(minutes: 15));
      default:
        openAlert(a);
    }
  }

  @override
  void dispose() {
    Reminders.instance.removeListener(_changed);
    super.dispose();
  }

  final Set<String> _notified = {};

  void _changed() {
    final pending = Reminders.instance.pending;
    final n = pending.length;
    if (n > _seen && AppState.instance.setting('reminderSound', true)) {
      SystemSound.play(SystemSoundType.alert);
      flashWindow();
    }
    if (n > _seen && AppState.instance.setting('systemNotify', true) && !DeskIslandHost.showing) {
      for (final a in pending.skip(_seen)) {
        _notified.add(a.key);
        NativeWindow.notify(a.title, a.body, key: a.key, actions: a.taskId != null || a.habitId != null || a.noteId != null || a.bookId != null);
      }
    }
    final live = {for (final a in pending) a.key};
    for (final k in _notified.where((k) => !live.contains(k)).toList()) {
      _notified.remove(k);
      NativeWindow.withdraw(k);
    }
    for (final a in Reminders.instance.pending.skip(_seen)) {
      SystemNotifications.consumed(a.key);
    }
    _seen = n;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final items = Reminders.instance.pending;
    final mq = MediaQuery.of(context);
    final cardW = (mq.size.width - Sp.lg * 2).clamp(240.0, 344.0);
    if (mq.size.width < 600) {
      return Stack(children: [
        ValueListenableBuilder<bool>(
          valueListenable: AppIsland.resting,
          child: widget.child,
          builder: (_, on, child) => TweenAnimationBuilder<double>(
            tween: Tween(end: on ? AppIsland.restRoom : 0),
            duration: AppState.instance.reduceMotion ? Duration.zero : Mo.panel,
            curve: Mo.enter,
            child: child,
            builder: (context, room, child) => MediaQuery(
              data: mq.copyWith(padding: mq.padding + EdgeInsets.only(top: room), viewPadding: mq.viewPadding + EdgeInsets.only(top: room)),
              child: child!,
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: mq.viewPadding.top + Sp.xs,
          child: const Material(type: MaterialType.transparency, child: Center(child: AppIsland(onOpen: openAlert))),
        ),
      ]);
    }
    return Stack(children: [
      widget.child,
      Positioned(
        right: Sp.lg,
        bottom: Sp.lg + mq.viewPadding.bottom,
        child: Material(
          type: MaterialType.transparency,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
            if (items.length > 1)
              Padding(
                padding: const EdgeInsets.only(bottom: Sp.xs),
                child: Btn(tr('Close all ${items.length}', 'Cerrar los ${items.length}'), ghost: true, dense: true, onTap: () {
                  for (final a in [...items]) {
                    Reminders.instance.dismiss(a);
                  }
                }),
              ),
            for (final a in items.take(4)) _AlertCard(key: ValueKey(a.key), alert: a, width: cardW),
          ]),
        ),
      ),
    ]);
  }
}

class _AlertCard extends StatelessWidget {
  const _AlertCard({super.key, required this.alert, this.width = 344});
  final Alert alert;
  final double width;

  Future<void> _snooze(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox;
    final at = box.localToGlobal(Offset(0, box.size.height + 4));
    final d = await menuAt<Duration>(context, at, [
      MenuOpt(Duration(minutes: 5), tr('5 minutes', '5 minutos'), icon: Ic.clock),
      MenuOpt(Duration(minutes: 15), tr('15 minutes', '15 minutos'), icon: Ic.clock),
      MenuOpt(Duration(hours: 1), tr('1 hour', '1 hora'), icon: Ic.clock),
      MenuOpt(Duration(hours: 3), tr('3 hours', '3 horas'), icon: Ic.clock),
      MenuOpt(Duration(days: 1), tr('Tomorrow', 'Mañana'), icon: Ic.sunrise),
    ]);
    if (d != null) Reminders.instance.snooze(alert, d);
  }

  @override
  Widget build(BuildContext context) {
    final r = Reminders.instance;
    final detail = [if (alert.body.trim().isNotEmpty) alert.body.trim(), fmtTime(alert.at)].join(' · ');
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Mo.slow,
      curve: Mo.settle,
      builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, (1 - v) * 12), child: child)),
      child: Container(
        width: width,
        margin: const EdgeInsets.only(top: Sp.sm),
        padding: const EdgeInsets.fromLTRB(Sp.md + 2, Sp.md + 2, Sp.sm, Sp.md),
        decoration: BoxDecoration(
          color: C.s5,
          borderRadius: BorderRadius.circular(R.lg),
          border: Border.all(color: C.line),
          boxShadow: Sh.modal,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: C.s7, shape: BoxShape.circle),
              child: Icon(alert.habitId != null ? Ic.flame : Ic.bell, size: 16, color: C.amber),
            ),
            const SizedBox(width: Sp.md),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(alert.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text, height: 1.3)),
                  const SizedBox(height: 2),
                  Text(detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
                ]),
              ),
            ),
            const SizedBox(width: Sp.xs),
            IconBtn(Ic.x, size: 26, iconSize: 14, tip: tr('Close', 'Cerrar'), onTap: () => r.dismiss(alert)),
          ]),
          const SizedBox(height: Sp.md),
          Padding(
            padding: const EdgeInsets.only(left: 44, right: Sp.xs + 2),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (alert.taskId != null || alert.noteId != null || alert.bookId != null) ...[
                Builder(builder: (bc) => Btn(tr('Snooze', 'Posponer'), icon: Ic.clock, dense: true, fill: C.light ? null : C.s7, onTap: () => _snooze(bc))),
                const SizedBox(width: Sp.xs),
              ],
              Expanded(
                child: Wrap(alignment: WrapAlignment.end, spacing: Sp.xs + 2, runSpacing: Sp.xs, children: [
              if (alert.taskId != null)
                Btn(tr('Open', 'Abrir'), ghost: true, dense: true, onTap: () {
                  Nav.instance.open(alert.taskId);
                  r.dismiss(alert);
                }),
              if (alert.habitId != null)
                Btn(tr('View', 'Ver'), ghost: true, dense: true, onTap: () {
                  Nav.instance.go(Dest.habits);
                  r.dismiss(alert);
                }),
              if (alert.noteId != null)
                Btn(tr('Open note', 'Abrir nota'), ghost: true, dense: true, onTap: () {
                  NoteNav.instance.openNote(alert.noteId);
                  Nav.instance.go(Dest.notes);
                  r.dismiss(alert);
                }),
              if (alert.countdownId != null)
                Btn(tr('View', 'Ver'), ghost: true, dense: true, onTap: () {
                  Nav.instance.go(Dest.countdowns);
                  r.dismiss(alert);
                }),
              if (alert.subjectId != null)
                Btn(tr('Open subject', 'Abrir asignatura'), ghost: true, dense: true, onTap: () {
                  StudyNav.open = alert.subjectId;
                  Nav.instance.go(Dest.study);
                  r.dismiss(alert);
                }),
              if (alert.bookId != null)
                Btn(tr('Open book', 'Abrir libro'), ghost: true, dense: true, onTap: () {
                  openBook(alert.bookId!);
                  r.dismiss(alert);
                }),
              if (alert.taskId != null || alert.habitId != null || alert.noteId != null || alert.bookId != null)
                Btn(alert.bookId != null ? tr('I read today', 'Hoy he leído') : tr('Done', 'Hecho'), icon: Ic.check, primary: true, dense: true, onTap: () => r.done(alert)),
                ]),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
