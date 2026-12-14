import 'package:shared_preferences/shared_preferences.dart';

import 'TPRankData.dart';

/// Local calendar-day check-in. The first onboarding claim is treated as Day 1.
class TPDailyCheckIn {
  static const recordKey = 'tp_daily_check_in';
  static const _firstDayKey = 'tp_daily_check_in_day_one_date';

  const TPDailyCheckIn._(this.day, this.claimedToday);

  final int day;
  final bool claimedToday;

  int get completedDays => claimedToday ? day : day - 1;

  static bool hasStarted(SharedPreferences preferences) =>
      preferences.containsKey(recordKey) ||
      preferences.containsKey(_firstDayKey);

  static TPDailyCheckIn read(SharedPreferences preferences, DateTime now) {
    final record = preferences.getStringList(recordKey);
    final savedDay = record?.firstOrNull ?? preferences.getString(_firstDayKey);
    final savedCount = record?.length == 2 ? int.tryParse(record![1]) ?? 1 : 1;
    if (savedDay == TPUserDataManager.dayKey(now)) {
      return TPDailyCheckIn._(savedCount.clamp(1, 7), true);
    }
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    if (savedDay == TPUserDataManager.dayKey(yesterday) && savedCount < 7) {
      return TPDailyCheckIn._((savedCount + 1).clamp(1, 7), false);
    }
    return const TPDailyCheckIn._(1, false);
  }

  static Future<bool> claim(SharedPreferences preferences, DateTime now) {
    final checkIn = read(preferences, now);
    if (checkIn.claimedToday) return Future.value(false);
    return preferences.setStringList(recordKey, checkIn.recordFor(now));
  }

  List<String> recordFor(DateTime now) => [
    TPUserDataManager.dayKey(now),
    day.toString(),
  ];
}
