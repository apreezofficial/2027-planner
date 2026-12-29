import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'days.dart';
import 'models.dart';
import 'schedule.dart';

/// Keeps the system's scheduled notifications matched to the planner.
class Reminders {
  Reminders._();
  static final instance = Reminders._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  Timer? _timer;
  Future<void> _queue = Future.value();

  Future<void> start(void Function(String dayKey) onOpen) async {
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_reminder'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
          macOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
          windows: WindowsInitializationSettings(
            appName: '2027 Planner',
            appUserModelId: 'Apreezofficial.Planner2027',
            guid: '6f0c3a52-3f0e-4c1b-9a55-2d2027a1b7c4',
            groupName: 'reminders',
          ),
        ),
        onDidReceiveNotificationResponse: (r) {
          if (r.payload case final day?) onOpen(day);
        },
      );
      _ready = true;
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        if (launch!.notificationResponse?.payload case final day?) onOpen(day);
      }
    } catch (e) {
      // The planner must still open where notifications can't.
      debugPrint('Reminders unavailable: $e');
    }
  }

  /// Asks for permission the first time a reminder is set.
  Future<bool> allow() async {
    if (!_ready) return false;
    if (Platform.isAndroid) {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()
              ?.requestNotificationsPermission() ??
          false;
    }
    if (Platform.isIOS) {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin
              >()
              ?.requestPermissions(alert: true, sound: true) ??
          false;
    }
    return true;
  }

  /// Replaces what is scheduled, shortly after the last change.
  void sync(Iterable<Entry> Function() entries, {required bool h24}) {
    if (!_ready) return;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 400), () {
      _queue = _queue
          .then(
            (_) => _schedule(upcomingReminders(entries(), DateTime.now()), h24),
          )
          .catchError((Object e) => debugPrint('Reminders not scheduled: $e'));
    });
  }

  Future<void> _schedule(List<Entry> due, bool h24) async {
    if (Platform.isWindows) {
      await _plugin.cancelAll();
    } else {
      await _plugin.cancelAllPendingNotifications();
    }
    var mode = AndroidScheduleMode.exactAllowWhileIdle;
    if (Platform.isAndroid) {
      final exact = await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.canScheduleExactNotifications();
      if (exact != true) mode = AndroidScheduleMode.inexactAllowWhileIdle;
    }
    for (final e in due) {
      await _plugin.zonedSchedule(
        id: e.id.hashCode & 0x7fffffff,
        title: e.title,
        body: '${longDate(e.date)}, ${clock(e.start!, h24: h24)}',
        payload: keyOf(e.date),
        scheduledDate: tz.TZDateTime.from(e.remindAt!, tz.UTC),
        androidScheduleMode: mode,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'reminders',
            'Reminders',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
          macOS: DarwinNotificationDetails(),
          windows: WindowsNotificationDetails(),
        ),
      );
    }
  }
}
