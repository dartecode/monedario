import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../domain/models/payment_due.dart';

class ExpenseReminders {
  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
  final _plugin = FlutterLocalNotificationsPlugin();
  static Future<void> _queue = Future.value();
  static const _base = 42000;
  static const _limit = 60;

  Future<void> _initialize() async {
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_bill'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
  }

  Future<bool> enable() async {
    await _initialize();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    return await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, sound: true) ??
        false;
  }

  Future<bool> _permitted() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return await android.areNotificationsEnabled() ?? false;
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    return (await ios?.checkPermissions())?.isEnabled ?? false;
  }

  Future<void> replace(Iterable<PaymentDue> dues) {
    if (!supported) return Future.value();
    final work = _queue.then((_) => _replace(dues));
    _queue = work.catchError((Object _) {});
    return work;
  }

  Future<void> _replace(Iterable<PaymentDue> dues) async {
    await _initialize();
    final allowed = await _permitted();
    final now = DateTime.now();
    final alerts = [
      if (allowed)
        for (final due in dues)
          for (final at in due.reminders(now)) (at: at, due: due),
    ]..sort((a, b) => a.at.compareTo(b.at));
    final existing = {
      for (final entry in await _plugin.pendingNotificationRequests())
        if (entry.id >= _base && entry.id < _base + _limit)
          entry.id: entry.payload,
    };
    // Keep unchanged alarms in place and cancel obsolete ones before adding new ones.
    final wanted = {
      for (final alert in alerts.take(_limit))
        '${alert.due.id}/${alert.due.date.toIso8601String()}/${alert.at.toIso8601String()}/${alert.due.title}':
            alert,
    };
    final free = <int>[];
    for (var id = _base; id < _base + _limit; id++) {
      if (wanted.remove(existing[id]) != null) continue;
      if (existing.containsKey(id)) await _plugin.cancel(id: id);
      free.add(id);
    }
    for (final entry in wanted.entries) {
      final alert = entry.value;
      final date = alert.due.date;
      await _plugin.zonedSchedule(
        id: free.removeLast(),
        title: alert.due.title,
        body: 'Vence el ${date.day}/${date.month}/${date.year}.',
        payload: entry.key,
        scheduledDate: tz.TZDateTime.from(alert.at, tz.UTC),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'recurring',
            'Vencimientos de pagos',
          ),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }
}
