import 'dart:async';
import 'dart:developer' as developer;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  static const String _userNotificationCollection = 'user_notifications';

  static const int _punchInReminderId = 1001;
  static const int _punchOutReminderId = 1002;

  static const AndroidNotificationDetails _alertAndroidDetails =
      AndroidNotificationDetails(
    'attendance_alerts',
    'Attendance Alerts',
    channelDescription:
        'Leave status aur salary finalized jaise important alerts.',
    importance: Importance.max,
    priority: Priority.high,
  );

  static const AndroidNotificationDetails _reminderAndroidDetails =
      AndroidNotificationDetails(
    'attendance_reminders',
    'Punch Reminders',
    channelDescription: 'Daily punch in/punch out reminders.',
    importance: Importance.high,
    priority: Priority.high,
  );

  static const DarwinNotificationDetails _iosAlertDetails =
      DarwinNotificationDetails(
    presentAlert: true,
    presentBadge: true,
    presentSound: true,
  );

  static const NotificationDetails _alertNotificationDetails =
      NotificationDetails(
    android: _alertAndroidDetails,
    iOS: _iosAlertDetails,
    macOS: _iosAlertDetails,
  );

  static const NotificationDetails _reminderNotificationDetails =
      NotificationDetails(
    android: _reminderAndroidDetails,
    iOS: _iosAlertDetails,
    macOS: _iosAlertDetails,
  );

  static bool _initialized = false;
  static String? _activeUserId;
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
      _notificationSubscription;
  static StreamSubscription<String>? _fcmTokenRefreshSubscription;
  static final Set<String> _processingDocIds = <String>{};

  static bool get _supportsNotificationRuntime {
    if (kIsWeb) {
      return false;
    }
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }

  static Future<void> initialize() async {
    if (_initialized) {
      return;
    }

    if (!_supportsNotificationRuntime) {
      _initialized = true;
      return;
    }

    try {
      tz.initializeTimeZones();
      try {
        final timeZoneName = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(timeZoneName));
      } catch (_) {
        tz.setLocalLocation(tz.getLocation('UTC'));
      }

      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
        macOS: DarwinInitializationSettings(),
      );

      await _localNotifications.initialize(settings);

      final androidPlugin =
          _localNotifications.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestNotificationsPermission();

      final iosPlugin =
          _localNotifications.resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>();
      await iosPlugin?.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );

      final macPlugin =
          _localNotifications.resolvePlatformSpecificImplementation<
              MacOSFlutterLocalNotificationsPlugin>();
      await macPlugin?.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
    } catch (error, stack) {
      developer.log(
        'Notification initialize failed',
        name: 'attendance_app',
        error: error,
        stackTrace: stack,
      );
    } finally {
      // Even if notification setup fails on a device, app must keep running.
      _initialized = true;
    }
  }

  static Future<void> startForCurrentUser() async {
    if (!_supportsNotificationRuntime) {
      return;
    }

    try {
      await initialize();

      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        await stop();
        return;
      }

      if (_activeUserId == user.uid && _notificationSubscription != null) {
        return;
      }

      await _notificationSubscription?.cancel();
      _processingDocIds.clear();

      _activeUserId = user.uid;
      await _registerPushTokenForUser(user.uid);

      await _schedulePunchReminders();

      _notificationSubscription = _db
          .collection(_userNotificationCollection)
          .where('userId', isEqualTo: user.uid)
          .where('isRead', isEqualTo: false)
          .snapshots()
          .listen((snapshot) async {
        final docs = snapshot.docs.toList();
        docs.sort((a, b) {
          final aTs = a.data()['createdAt'];
          final bTs = b.data()['createdAt'];
          final aMs = aTs is Timestamp ? aTs.millisecondsSinceEpoch : 0;
          final bMs = bTs is Timestamp ? bTs.millisecondsSinceEpoch : 0;
          return aMs.compareTo(bMs);
        });

        for (final doc in docs) {
          if (_processingDocIds.contains(doc.id)) {
            continue;
          }

          _processingDocIds.add(doc.id);

          try {
            final data = doc.data();
            final title = (data['title'] as String?)?.trim();
            final body = (data['body'] as String?)?.trim();

            if (title != null && title.isNotEmpty) {
              await _showAlert(
                id: _notificationIdFromDoc(doc.id),
                title: title,
                body: body == null || body.isEmpty ? '-' : body,
              );
            }

            await doc.reference.set({
              'isRead': true,
              'readAt': FieldValue.serverTimestamp(),
            }, SetOptions(merge: true));
          } catch (_) {
            // Ignore single notification failures and continue processing.
          } finally {
            _processingDocIds.remove(doc.id);
          }
        }
      });
    } catch (error, stack) {
      developer.log(
        'Notification listener start failed',
        name: 'attendance_app',
        error: error,
        stackTrace: stack,
      );
    }
  }

  static Future<void> stop() async {
    _activeUserId = null;
    _processingDocIds.clear();

    await _notificationSubscription?.cancel();
    _notificationSubscription = null;
    await _fcmTokenRefreshSubscription?.cancel();
    _fcmTokenRefreshSubscription = null;

    try {
      await _localNotifications.cancel(_punchInReminderId);
      await _localNotifications.cancel(_punchOutReminderId);
    } catch (_) {
      // Ignore cancel failures to keep logout flow stable.
    }
  }

  static Future<void> createUserNotification({
    required String userId,
    required String type,
    required String title,
    required String body,
    Map<String, dynamic>? data,
  }) async {
    await _db.collection(_userNotificationCollection).add({
      'userId': userId,
      'type': type,
      'title': title.trim(),
      'body': body.trim(),
      'data': data ?? <String, dynamic>{},
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  static int _notificationIdFromDoc(String id) {
    return id.hashCode & 0x7fffffff;
  }

  static bool get _supportsFcmPushRegistration {
    return _supportsNotificationRuntime;
  }

  static Future<void> _registerPushTokenForUser(String userId) async {
    if (!_supportsFcmPushRegistration) {
      return;
    }

    try {
      await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      final token = await _messaging.getToken();
      await _upsertFcmToken(userId, token);
    } catch (error, stack) {
      developer.log(
        'FCM token bootstrap failed',
        name: 'attendance_app',
        error: error,
        stackTrace: stack,
      );
    }

    await _fcmTokenRefreshSubscription?.cancel();
    _fcmTokenRefreshSubscription = _messaging.onTokenRefresh.listen(
      (token) {
        unawaited(_upsertFcmToken(userId, token));
      },
      onError: (Object error) {
        developer.log(
          'FCM token refresh listener failed',
          name: 'attendance_app',
          error: error,
        );
      },
    );
  }

  static Future<void> _upsertFcmToken(String userId, String? rawToken) async {
    final token = (rawToken ?? '').trim();
    if (token.isEmpty) {
      return;
    }
    final platformName = kIsWeb ? 'web' : defaultTargetPlatform.name;
    await _db.collection('users').doc(userId).set({
      'fcmToken': token,
      'fcmTokens': FieldValue.arrayUnion(<String>[token]),
      'fcmTokenUpdatedAt': FieldValue.serverTimestamp(),
      'fcmTokenPlatform': platformName,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  static Future<void> _showAlert({
    required int id,
    required String title,
    required String body,
  }) async {
    await _localNotifications.show(
      id,
      title,
      body,
      _alertNotificationDetails,
    );
  }

  static tz.TZDateTime _nextInstanceAt(int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );

    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }

    return scheduled;
  }

  static Future<void> _schedulePunchReminders() async {
    try {
      await _localNotifications.cancel(_punchInReminderId);
      await _localNotifications.cancel(_punchOutReminderId);

      await _localNotifications.zonedSchedule(
        _punchInReminderId,
        'Punch In Reminder',
        'Aaj ka punch in mark karna na bhoolen.',
        _nextInstanceAt(9, 15),
        _reminderNotificationDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
        payload: 'punch_in_reminder',
      );

      await _localNotifications.zonedSchedule(
        _punchOutReminderId,
        'Punch Out Reminder',
        'Punch out mark karke aaj ka day close karein.',
        _nextInstanceAt(18, 0),
        _reminderNotificationDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
        payload: 'punch_out_reminder',
      );
    } catch (error, stack) {
      developer.log(
        'Notification reminder schedule failed',
        name: 'attendance_app',
        error: error,
        stackTrace: stack,
      );
    }
  }
}
