/// Notification type / topic / local schedule id constants.
abstract final class NotificationTypes {
  static const streakAtRisk = 'streak_at_risk';
  static const weeklyRecap = 'weekly_recap';
  static const announcement = 'announcement';
  static const appUpdate = 'app_update';

  /// The announcements topic of app versions before buckets. Current
  /// versions leave it: the server still sends there for players who
  /// haven't updated.
  static const topicAnnouncements = 'announcements';
  static const topicAppUpdates = 'app_updates';

  /// Announcements, current versions: every broadcast reaches this topic.
  static const topicAnnouncementsV2 = 'announcements_v2';

  /// The automatic daily pushes give each bucket topic its own line, so
  /// players don't all get the same one. Mirrors the admin worker's
  /// `ANNOUNCEMENT_BUCKETS` and topic names; change both or neither.
  static const announcementBuckets = 5;

  static String announcementBucketTopic(int bucket) =>
      '${topicAnnouncementsV2}_$bucket';

  /// [uid]'s bucket: FNV-1a over its UTF-16 code units, so it stays the
  /// same on every device and app start.
  static int announcementBucketFor(String uid) {
    var hash = 0x811c9dc5;
    for (final unit in uid.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash % announcementBuckets;
  }

  /// Every announcements topic a device may be on, legacy included.
  static List<String> get allAnnouncementTopics => [
    topicAnnouncements,
    topicAnnouncementsV2,
    for (var b = 0; b < announcementBuckets; b++) announcementBucketTopic(b),
  ];

  /// The morning "Today's puzzles are ready" reminder of app versions up to
  /// 1.3.1. No longer scheduled (the automatic morning push covers it), but
  /// still cancelled with the rest, so an update clears it from the device.
  static const scheduleIdDailyReady = 1001;

  /// Tonight's streak reminder (or the next evening's, when tonight has
  /// nothing at stake).
  static const scheduleIdStreakAtRisk = 1002;
  static const scheduleIdWeeklyRecap = 1003;

  /// The evening after, in case the app isn't opened in between.
  static const scheduleIdStreakAtRiskTomorrow = 1004;

  /// Every local engagement schedule; each refresh cancels them all first.
  static const engagementScheduleIds = [
    scheduleIdDailyReady,
    scheduleIdStreakAtRisk,
    scheduleIdWeeklyRecap,
    scheduleIdStreakAtRiskTomorrow,
  ];

  /// Default; players choose their own time in Settings. An hour after the
  /// automatic evening push (20:00 in India), so the two don't land
  /// together.
  static const streakAtRiskHour = 21;

  /// The default up to app 1.3.1; a player still on it moves to
  /// [streakAtRiskHour] (SettingsRepositoryImpl).
  static const legacyStreakAtRiskHour = 20;
}
