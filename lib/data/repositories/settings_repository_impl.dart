import 'package:shared_preferences/shared_preferences.dart';

import '../../core/haptics/haptics_service.dart';
import '../../core/sfx/sfx_service.dart';
import '../../domain/entities/reminder_settings.dart';
import '../../domain/notification_types.dart';
import '../../domain/repositories/settings_repository.dart';

/// Reminders live in shared_preferences. Sound and vibration go through
/// [SfxService] and [HapticsService], which keep the flag they gate on and
/// store it through the existing sfx and haptics repositories (the same
/// keys Profile used).
class SettingsRepositoryImpl implements SettingsRepository {
  SettingsRepositoryImpl(
    this._prefs, {
    required this._sfx,
    required this._haptics,
  });

  final SharedPreferences _prefs;
  final SfxService _sfx;
  final HapticsService _haptics;

  static const _streakAtRiskKey = 'notif_streak_at_risk_enabled';
  static const _weeklyRecapKey = 'notif_weekly_recap_enabled';
  static const _announcementsKey = 'notif_announcements_enabled';
  static const _streakMinutesKey = 'notif_streak_reminder_minutes';

  /// Set by the first save of this version. Before it, a stored streak
  /// time of the old default is the default (every save wrote every
  /// field), not a choice, so it reads as the new one.
  static const _streakTimeSavedKey = 'notif_streak_time_saved_v2';
  static const _legacyStreakMinutes =
      NotificationTypes.legacyStreakAtRiskHour * 60;

  /// For readers created before this repository in DI (the notification
  /// repository's topic sync).
  static bool announcementsEnabledIn(SharedPreferences prefs) =>
      prefs.getBool(_announcementsKey) ?? true;

  @override
  bool get soundEnabled => _sfx.isEnabled;

  @override
  Future<void> setSoundEnabled(bool value) => _sfx.setEnabled(value);

  @override
  bool get vibrationEnabled => _haptics.isEnabled;

  @override
  Future<void> setVibrationEnabled(bool value) => _haptics.setEnabled(value);

  @override
  ReminderSettings get reminders {
    const defaults = ReminderSettings();
    return ReminderSettings(
      streakAtRiskEnabled:
          _prefs.getBool(_streakAtRiskKey) ?? defaults.streakAtRiskEnabled,
      weeklyRecapEnabled:
          _prefs.getBool(_weeklyRecapKey) ?? defaults.weeklyRecapEnabled,
      announcementsEnabled: announcementsEnabledIn(_prefs),
      streakReminderMinutes: ReminderSettings.clampMinutes(
        _storedStreakMinutes() ?? defaults.streakReminderMinutes,
      ),
    );
  }

  int? _storedStreakMinutes() {
    final stored = _prefs.getInt(_streakMinutesKey);
    final chosen = _prefs.getBool(_streakTimeSavedKey) ?? false;
    if (stored == _legacyStreakMinutes && !chosen) return null;
    return stored;
  }

  @override
  Future<void> saveReminders(ReminderSettings settings) async {
    await _prefs.setBool(_streakAtRiskKey, settings.streakAtRiskEnabled);
    await _prefs.setBool(_weeklyRecapKey, settings.weeklyRecapEnabled);
    await _prefs.setBool(_announcementsKey, settings.announcementsEnabled);
    await _prefs.setInt(
      _streakMinutesKey,
      ReminderSettings.clampMinutes(settings.streakReminderMinutes),
    );
    await _prefs.setBool(_streakTimeSavedKey, true);
  }
}
