import 'package:flutter_test/flutter_test.dart';
import 'package:winklo/domain/entities/reminder_settings.dart';

void main() {
  test('defaults: everything on, the streak reminder at 21:00', () {
    const settings = ReminderSettings();
    expect(settings.streakAtRiskEnabled, isTrue);
    expect(settings.weeklyRecapEnabled, isTrue);
    expect(settings.announcementsEnabled, isTrue);
    // An hour after the automatic evening push (20:00 in India).
    expect(settings.streakReminderMinutes, 21 * 60);
  });

  test('the weekly recap is half an hour before the streak reminder', () {
    // 20:30: clear of the automatic 20:00 push.
    expect(const ReminderSettings().weeklyRecapMinutes, 20 * 60 + 30);
    expect(
      const ReminderSettings(
        streakReminderMinutes: 22 * 60 + 15,
      ).weeklyRecapMinutes,
      21 * 60 + 45,
    );
  });

  test('a streak time before 00:30 puts the recap at 00:00', () {
    expect(
      const ReminderSettings(streakReminderMinutes: 10).weeklyRecapMinutes,
      0,
    );
  });

  test('clampMinutes keeps a time within the day', () {
    expect(ReminderSettings.clampMinutes(-5), 0);
    expect(ReminderSettings.clampMinutes(24 * 60), 24 * 60 - 1);
    expect(ReminderSettings.clampMinutes(615), 615);
  });

  test('copyWith and equality', () {
    const settings = ReminderSettings();
    final changed = settings.copyWith(
      weeklyRecapEnabled: false,
      streakReminderMinutes: 22 * 60,
    );
    expect(changed.weeklyRecapEnabled, isFalse);
    expect(changed.streakReminderMinutes, 22 * 60);
    expect(changed.streakAtRiskEnabled, settings.streakAtRiskEnabled);
    expect(changed, isNot(settings));
    expect(settings.copyWith(), settings);
    expect(settings.copyWith().hashCode, settings.hashCode);
  });
}
