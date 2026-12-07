import '../notification_types.dart';

/// Which engagement notifications the player wants, and when. Times are
/// minutes after local midnight.
class ReminderSettings {
  const ReminderSettings({
    this.streakAtRiskEnabled = true,
    this.weeklyRecapEnabled = true,
    this.announcementsEnabled = true,
    this.streakReminderMinutes = defaultStreakReminderMinutes,
  });

  static const minutesPerDay = 24 * 60;
  static const defaultStreakReminderMinutes =
      NotificationTypes.streakAtRiskHour * 60;

  /// The weekly recap comes this long before the streak reminder: with the
  /// 21:00 default that's 20:30, clear of the automatic 20:00 push.
  static const weeklyRecapLead = 30;

  final bool streakAtRiskEnabled;
  final bool weeklyRecapEnabled;

  /// The `announcements` FCM topic (news). App updates stay on.
  final bool announcementsEnabled;
  final int streakReminderMinutes;

  /// Sunday's recap time: [weeklyRecapLead] before the streak reminder,
  /// never before midnight.
  int get weeklyRecapMinutes {
    final minutes = streakReminderMinutes - weeklyRecapLead;
    return minutes < 0 ? 0 : minutes;
  }

  static int clampMinutes(int minutes) =>
      minutes.clamp(0, minutesPerDay - 1).toInt();

  ReminderSettings copyWith({
    bool? streakAtRiskEnabled,
    bool? weeklyRecapEnabled,
    bool? announcementsEnabled,
    int? streakReminderMinutes,
  }) {
    return ReminderSettings(
      streakAtRiskEnabled: streakAtRiskEnabled ?? this.streakAtRiskEnabled,
      weeklyRecapEnabled: weeklyRecapEnabled ?? this.weeklyRecapEnabled,
      announcementsEnabled: announcementsEnabled ?? this.announcementsEnabled,
      streakReminderMinutes:
          streakReminderMinutes ?? this.streakReminderMinutes,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ReminderSettings &&
      other.streakAtRiskEnabled == streakAtRiskEnabled &&
      other.weeklyRecapEnabled == weeklyRecapEnabled &&
      other.announcementsEnabled == announcementsEnabled &&
      other.streakReminderMinutes == streakReminderMinutes;

  @override
  int get hashCode => Object.hash(
    streakAtRiskEnabled,
    weeklyRecapEnabled,
    announcementsEnabled,
    streakReminderMinutes,
  );
}
