import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Android channel used for alert pushes. It must match the manifest's
/// `default_notification_channel_id` and, ideally, the `channel_id` n8n sends.
const alertsChannelId = 'electrolink_alerts';

/// Topic n8n publishes to: literally `store_<storeId>` (the storeId keeps its
/// own `store-` prefix, e.g. `store_store-97d2...`).
String storeTopic(String storeId) => 'store_$storeId';

/// Registered in `main()` before `runApp()`. Notification messages are shown by
/// the system tray in background/terminated state; this only logs for debug.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint(
    '[FCM] background message ${message.messageId} '
    '"${message.notification?.title}"',
  );
}

/// Wires FCM: permission, topic subscription, foreground banners and taps.
class PushNotifications {
  PushNotifications({
    FirebaseMessaging? messaging,
    FlutterLocalNotificationsPlugin? local,
  }) : _messaging = messaging ?? FirebaseMessaging.instance,
       _local = local ?? FlutterLocalNotificationsPlugin();

  final FirebaseMessaging _messaging;
  final FlutterLocalNotificationsPlugin _local;

  /// Bumps every time the user taps a notification.
  final ValueNotifier<int> alertTaps = ValueNotifier(0);
  bool _pendingTap = false;
  String? _topic;
  int _nextId = 0;
  bool _started = false;

  /// True once if a tap happened before any listener could navigate (cold start).
  bool takePendingTap() {
    final pending = _pendingTap;
    _pendingTap = false;
    return pending;
  }

  void _tapped() {
    _pendingTap = true;
    alertTaps.value++;
  }

  /// Call once after `Firebase.initializeApp()`.
  Future<void> start() async {
    if (_started) return;
    _started = true;

    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      ),
      onDidReceiveNotificationResponse: (_) => _tapped(),
    );
    final android = _local
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        alertsChannelId,
        'Alertas',
        description: 'Alertas de fuga y emergencias de la tienda',
        importance: Importance.max,
      ),
    );

    // iOS: show the system banner even while the app is open.
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

    FirebaseMessaging.onMessage.listen(_showForeground);
    FirebaseMessaging.onMessageOpenedApp.listen((_) => _tapped());
    final initial = await _messaging.getInitialMessage();
    if (initial != null) _tapped();
    final launch = await _local.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) _tapped();
  }

  Future<void> _showForeground(RemoteMessage message) async {
    final notification = message.notification;
    debugPrint(
      '[FCM] foreground message ${message.messageId} '
      '"${notification?.title}" / "${notification?.body}"',
    );
    if (notification == null) return;
    await _local.show(
      id: _nextId++ & 0x7fffffff,
      title: notification.title,
      body: notification.body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          alertsChannelId,
          'Alertas',
          importance: Importance.max,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
    );
  }

  /// Requests permission and subscribes to the store topic. Switches topic if
  /// the store changed. Never throws: push is best-effort.
  Future<void> subscribe(String storeId) async {
    final topic = storeTopic(storeId);
    if (_topic == topic) return;
    try {
      final settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      debugPrint('[FCM] permission: ${settings.authorizationStatus}');
      // ignore: deprecated_member_use
      debugPrint('[FCM] token: ${await _messaging.getToken()}');
      final previous = _topic;
      if (previous != null) await _messaging.unsubscribeFromTopic(previous);
      await _messaging.subscribeToTopic(topic);
      _topic = topic;
      debugPrint('[FCM] subscribed to topic: $topic');
    } on Exception catch (error) {
      debugPrint('[FCM] subscribe failed for $topic: $error');
    }
  }

  /// Call on logout so the device stops receiving the store's alerts.
  Future<void> unsubscribe() async {
    final topic = _topic;
    if (topic == null) return;
    _topic = null;
    try {
      await _messaging.unsubscribeFromTopic(topic);
      debugPrint('[FCM] unsubscribed from topic: $topic');
    } on Exception catch (error) {
      debugPrint('[FCM] unsubscribe failed for $topic: $error');
    }
  }
}
