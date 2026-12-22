import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

// Phone alerts: while the app is open (or was used a moment ago) it checks the
// backend for new notifications and shows each one as an iOS banner with sound.
// This is a local notification, so it needs no Apple push certificate or Firebase.
class PhoneAlerts {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static Timer? _timer;
  static AppLifecycleListener? _lifecycle;
  static String? _lastKey; // shared_preferences key for the signed-in user
  static void Function(String type)? _onTap;
  static void Function(int unread)? _onUnread;

  // Called once from main()
  static Future<void> init() async {
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await _plugin.initialize(
      settings: const InitializationSettings(iOS: darwin),
      onDidReceiveNotificationResponse: (r) => _onTap?.call(r.payload ?? ''),
    );
  }

  // Start checking for the signed-in user.
  // onTap gets the notification type ('job', 'emergency', 'rating', 'verification').
  static Future<void> start({
    required int userId,
    required void Function(String type) onTap,
    void Function(int unread)? onUnread,
  }) async {
    stop();
    _lastKey = 'cf_last_alert_$userId';
    _onTap = onTap;
    _onUnread = onUnread;
    // Asks once ("Allow notifications?"); checking does not wait for the answer
    unawaited(_plugin
        .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, badge: true, sound: true));
    await _check();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _check());
    _lifecycle = AppLifecycleListener(onResume: _check); // check straight away when the app comes back
  }

  static void stop() {
    _timer?.cancel();
    _timer = null;
    _lifecycle?.dispose();
    _lifecycle = null;
    _onTap = null;
    _onUnread = null;
  }

  static Future<void> _check() async {
    final key = _lastKey;
    if (key == null) return;
    try {
      final data = await Api.notifications();
      final items = List<Map<String, dynamic>>.from(data['data']);
      _onUnread?.call(data['unread'] as int);
      final prefs = await SharedPreferences.getInstance();
      final lastId = prefs.getInt(key);
      final newestId = items.fold<int>(lastId ?? 0, (m, n) => (n['id'] as int) > m ? n['id'] as int : m);
      await prefs.setInt(key, newestId);
      // First run on this phone: remember where we are, don't replay old notifications
      if (lastId == null) return;

      final fresh = items.where((n) => (n['id'] as int) > lastId && n['is_read'] != true).toList().reversed;
      for (final n in fresh) {
        await _plugin.show(
          id: n['id'] as int,
          title: n['title'] as String?,
          body: n['body'] as String?,
          notificationDetails: NotificationDetails(
            iOS: DarwinNotificationDetails(
              presentAlert: true,
              presentBanner: true,
              presentList: true,
              presentSound: true,
              interruptionLevel: n['type'] == 'emergency' ? InterruptionLevel.timeSensitive : InterruptionLevel.active,
            ),
          ),
          payload: n['type'] as String? ?? '',
        );
      }
    } on ApiException {
      // offline or signed out: try again next time
    }
  }
}
