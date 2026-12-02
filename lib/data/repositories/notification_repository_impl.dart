import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../core/firebase/firebase_bootstrap.dart';
import '../../core/strings/app_strings.dart';
import '../../domain/habit/engagement_reminder.dart';
import '../../domain/notification_types.dart';
import '../../domain/repositories/notification_repository.dart';
import '../clients/notification/notification_client.dart';

class NotificationRepositoryImpl implements NotificationRepository {
  NotificationRepositoryImpl({
    required NotificationClient notificationClient,
    this._firestore,
    this._messaging,
    FlutterLocalNotificationsPlugin? localNotifications,
    bool Function()? announcementsEnabled,
    DateTime Function()? now,
  }) : _client = notificationClient,
       _now = now ?? DateTime.now,
       _localNotifications =
           localNotifications ?? FlutterLocalNotificationsPlugin(),
       _announcementsEnabled = announcementsEnabled ?? _always;

  final NotificationClient _client;
  final FirebaseFirestore? _firestore;
  final FirebaseMessaging? _messaging;
  final FlutterLocalNotificationsPlugin _localNotifications;

  /// The player's announcements choice (Settings); read at each sync.
  final bool Function() _announcementsEnabled;

  static bool _always() => true;

  final DateTime Function() _now;

  static const _topicTimeout = Duration(seconds: 5);

  String? _lastSyncedUid;
  String? _lastSyncedToken;

  /// The signed-in player, whose uid picks their announcements bucket.
  String? _topicUid;

  FirebaseFirestore? get _db {
    if (!FirebaseBootstrap.isReady) return null;
    return _firestore ?? FirebaseFirestore.instance;
  }

  FirebaseMessaging? get _fcm {
    if (!FirebaseBootstrap.isReady) return null;
    return _messaging ?? FirebaseMessaging.instance;
  }

  @override
  Future<void> initialize() async {
    await _client.initialize();
    _client.configureForegroundNotificationPresentation();
  }

  @override
  Future<bool> requestPermission() async {
    final fcm = _fcm;
    if (fcm == null) return false;
    try {
      final settings = await fcm.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      final authorized =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;

      final android = _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android != null) {
        await android.requestNotificationsPermission();
      }
      return authorized;
    } catch (e) {
      debugPrint('requestPermission failed: $e');
      return false;
    }
  }

  @override
  Future<bool> areNotificationsEnabled() async {
    final fcm = _fcm;
    if (fcm == null) return false;
    try {
      final settings = await fcm.getNotificationSettings();
      return settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> syncTokenForUser(String uid) async {
    _topicUid = uid;
    if (!FirebaseBootstrap.isReady) return;
    try {
      await requestPermission();
      final token = await _client.getDeviceToken();
      final db = _db;
      if (token != null && db != null) {
        // Avoid rewrite storms: fcmUpdatedAt is a server timestamp, so every
        // write would otherwise retrigger users/{uid} listeners forever.
        if (_lastSyncedUid != uid || _lastSyncedToken != token) {
          await db.collection('users').doc(uid).set({
            'fcmToken': token,
            'fcmUpdatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
          _lastSyncedUid = uid;
          _lastSyncedToken = token;
        }
      }
      // Join first, then leave, so a device is never between topics.
      final topics = topicsForSync(uid);
      for (final topic in topics) {
        await _client.subscribeToTopic(topic);
      }
      for (final topic in topicsToLeave(uid)) {
        await _client.unsubscribeFromTopic(topic);
      }
    } catch (e) {
      debugPrint('syncTokenForUser failed: $e');
    }
  }

  /// Topics [uid]'s device joins: app updates always; while announcements
  /// are on in Settings, their bucket and then the announcements topic
  /// (bucket first, so a device on the announcements topic always has
  /// its bucket and gets the daily pushes).
  @visibleForTesting
  List<String> topicsForSync(String uid) => [
    if (_announcementsEnabled()) ..._announcementTopicsFor(uid),
    NotificationTypes.topicAppUpdates,
  ];

  /// Topics [uid]'s device leaves at sync: the legacy announcements topic
  /// always (the server sends there only for older versions), and their
  /// announcements topics while announcements are off.
  @visibleForTesting
  List<String> topicsToLeave(String uid) => [
    NotificationTypes.topicAnnouncements,
    if (!_announcementsEnabled()) ..._announcementTopicsFor(uid),
  ];

  static List<String> _announcementTopicsFor(String uid) => [
    NotificationTypes.announcementBucketTopic(
      NotificationTypes.announcementBucketFor(uid),
    ),
    NotificationTypes.topicAnnouncementsV2,
  ];

  @override
  Future<void> setAnnouncementsSubscribed(bool subscribed) async {
    try {
      final uid = _topicUid;
      final Future<void> change;
      if (!subscribed) {
        change = _leaveAnnouncements();
      } else if (uid == null) {
        // No player yet to pick a bucket: the legacy topic still gets
        // every broadcast, and the next sync moves the device over.
        change = _client.subscribeToTopic(NotificationTypes.topicAnnouncements);
      } else {
        change = () async {
          for (final topic in _announcementTopicsFor(uid)) {
            await _client.subscribeToTopic(topic);
          }
          await _client.unsubscribeFromTopic(
            NotificationTypes.topicAnnouncements,
          );
        }();
      }
      await change.timeout(_topicTimeout);
    } catch (e) {
      debugPrint('setAnnouncementsSubscribed($subscribed) failed: $e');
    }
  }

  /// Leaves every announcements topic, whichever bucket the device was in.
  Future<void> _leaveAnnouncements() => Future.wait([
    for (final topic in NotificationTypes.allAnnouncementTopics)
      _client.unsubscribeFromTopic(topic),
  ]);

  @override
  Future<void> clearTokenOnSignOut({String? uid}) async {
    _topicUid = null;
    // Firestore clear must finish while still signed in (rules: isOwner).
    // Topic unsubscribe / token delete often hang on emulators with flaky GMS —
    // never block sign-out on those.
    try {
      final db = _db;
      if (uid != null && db != null) {
        await db.collection('users').doc(uid).set({
          'fcmToken': FieldValue.delete(),
          'fcmUpdatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
      _lastSyncedUid = null;
      _lastSyncedToken = null;
    } catch (e) {
      debugPrint('clearTokenOnSignOut firestore failed: $e');
    }
    unawaited(_detachLocalFcm());
  }

  Future<void> _detachLocalFcm() async {
    try {
      await _leaveAnnouncements().timeout(const Duration(seconds: 3));
      await _client
          .unsubscribeFromTopic(NotificationTypes.topicAppUpdates)
          .timeout(const Duration(seconds: 3));
      await _client.regenerateFcmToken().timeout(const Duration(seconds: 3));
    } catch (e) {
      debugPrint('detachLocalFcm failed: $e');
    }
  }

  @override
  Future<void> replaceEngagementSchedules(
    List<EngagementReminder> reminders,
  ) async {
    try {
      for (final id in NotificationTypes.engagementScheduleIds) {
        await _client.cancelNotification(id);
      }
    } catch (e) {
      debugPrint('replaceEngagementSchedules cancel failed: $e');
      return;
    }
    for (final reminder in reminders) {
      // The plan was made a moment ago; a one-off whose time has passed
      // since would be refused by the plugin. A daily repeat moves on to
      // its next time by itself.
      if (!reminder.repeatsDaily && !reminder.when.isAfter(_now())) continue;
      final copy = engagementCopy(reminder);
      try {
        await _client.scheduleNotification(
          id: reminder.id,
          title: copy.title,
          body: copy.body,
          when: reminder.when,
          type: reminder.type,
          data: {'route': '/'},
          repeatsDaily: reminder.repeatsDaily,
        );
      } catch (e) {
        // One refused reminder must not drop the rest.
        debugPrint('schedule ${reminder.type} (${reminder.id}) failed: $e');
      }
    }
  }

  /// The words of [reminder].
  static ({String title, String body}) engagementCopy(
    EngagementReminder reminder,
  ) => switch (reminder) {
    DailyReadyReminder() => (
      title: AppStrings.notifDailyReadyTitle,
      body: AppStrings.notifDailyReadyBody,
    ),
    StreakAtRiskReminder(:final gameId, :final days, :final others) => (
      title: AppStrings.notifStreakAtRiskTitle,
      body: AppStrings.notifStreakEndsTonight(gameId, days, others: others),
    ),
    WeeklyRecapReminder(:final recap) => (
      title: AppStrings.notifWeeklyRecapTitle,
      body: AppStrings.weeklyRecapLine(recap),
    ),
  };

  @override
  Stream<NotificationTap> watchTaps() {
    return _client.onNotificationTapped.map(
      (message) => NotificationTap(type: message.type, route: message.route),
    );
  }
}
