import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../app/nav.dart';
import '../data/app_state.dart';
import '../data/vault.dart';
import '../ui/habits/habits_view.dart' show HabitNav;
import '../ui/notes/notes_view.dart' show NoteNav;
import '../ui/library/book_links.dart' show openBook;
import 'reminders.dart';
import '../app/lang.dart';

abstract final class SystemNotifications {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static const _channel = 'tiqo_reminders';
  static bool _ready = false;
  static bool _busy = false;
  static bool _again = false;
  static bool _exact = true;
  static Timer? _debounce;

  static bool get supported => Platform.isAndroid || Platform.isIOS || Platform.isMacOS;

  static const _apple = DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false);

  static Future<void> askOnce() async {
    final s = AppState.instance;
    if (!supported || s.setting('notifAsked', false)) return;
    s.setSettingQuiet('notifAsked', true);
    try {
      await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
      await _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.requestPermissions(alert: true, badge: true, sound: true);
      await _plugin.resolvePlatformSpecificImplementation<MacOSFlutterLocalNotificationsPlugin>()?.requestPermissions(alert: true, badge: true, sound: true);
    } catch (e) {
      debugPrint('Tiqo: no se pudo pedir permiso para avisar: $e');
    }
  }

  static int _id(String key) => key.hashCode & 0x7fffffff;

  static Future<void> init() async {
    if (!supported || _ready) return;
    try {
      tzdata.initializeTimeZones();
      try {
        final zone = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(zone.identifier));
      } catch (_) {}
      await _plugin.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_notify'),
          iOS: _apple,
          macOS: _apple,
        ),
        onDidReceiveNotificationResponse: _open,
      );
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(AndroidNotificationChannel(
        _channel,
        tr('Reminders', 'Recordatorios'),
        description: tr('Reminders for tasks, habits and notes', 'Avisos de tareas, hábitos y notas'),
        importance: Importance.max,
      ));
      final launch = await _plugin.getNotificationAppLaunchDetails();
      final r = launch?.notificationResponse;
      if ((launch?.didNotificationLaunchApp ?? false) && r != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _open(r));
      }
      _ready = true;
      AppState.instance.addListener(schedule);
      Vault.instance.addListener(schedule);
      schedule();
    } catch (e) {
      debugPrint('Tiqo: avisos del sistema no disponibles: $e');
    }
  }

  static void schedule() {
    if (!_ready) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 1500), _sync);
  }

  static Future<void> _sync() async {
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    try {
      final s = AppState.instance;
      final on = s.setting('systemNotify', true);
      final alerts = on ? Reminders.instance.upcoming(DateTime.now()).take(60).toList() : const <Alert>[];
      if (alerts.isNotEmpty) await askOnce();
      final want = {for (final a in alerts) _id(a.key): a};
      for (final e in want.entries) {
        await _schedule(e.key, e.value);
      }
      for (final p in await _plugin.pendingNotificationRequests()) {
        if (!want.containsKey(p.id)) await _plugin.cancel(p.id);
      }
    } catch (e) {
      debugPrint('Tiqo: no se pudieron programar los avisos: $e');
    } finally {
      _busy = false;
      if (_again) {
        _again = false;
        schedule();
      }
    }
  }

  static Future<void> _schedule(int id, Alert a) async {
    final payload = a.taskId != null
        ? 'task:${a.taskId}'
        : a.habitId != null
            ? 'habit:${a.habitId}'
            : a.noteId != null
                ? 'note:${a.noteId}'
                : a.bookId != null
                    ? 'book:${a.bookId}'
                    : 'today';
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channel,
        tr('Reminders', 'Recordatorios'),
        channelDescription: tr('Reminders for tasks, habits and notes', 'Avisos de tareas, hábitos y notas'),
        importance: Importance.max,
        priority: Priority.high,
        icon: 'ic_stat_notify',
        category: AndroidNotificationCategory.reminder,
      ),
      iOS: const DarwinNotificationDetails(interruptionLevel: InterruptionLevel.timeSensitive),
      macOS: const DarwinNotificationDetails(),
    );
    final when = tz.TZDateTime.from(a.at, tz.local);
    try {
      await _plugin.zonedSchedule(id, a.title, a.body, when, details,
          payload: payload, androidScheduleMode: _exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle);
    } on PlatformException {
      if (!_exact) rethrow;
      _exact = false;
      await _plugin.zonedSchedule(id, a.title, a.body, when, details, payload: payload, androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle);
    }
  }

  static void consumed(String key) {
    if (!_ready) return;
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
    _plugin.cancel(_id(key));
  }

  static void _open(NotificationResponse r) {
    final p = r.payload ?? '';
    final nav = Nav.instance;
    if (p.startsWith('task:')) {
      nav.open(p.substring(5));
    } else if (p.startsWith('habit:')) {
      nav.go(Dest.habits);
      HabitNav.open.value = p.substring(6);
    } else if (p.startsWith('note:')) {
      nav.go(Dest.notes);
      NoteNav.instance.openNote(p.substring(5));
    } else if (p.startsWith('book:')) {
      openBook(p.substring(5));
    } else {
      nav.go(Dest.today);
    }
  }
}
