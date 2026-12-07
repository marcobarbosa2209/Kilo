/// Clock and date text shared by the workout screens.
abstract final class WorkoutFormat {
  /// 768 s -> "12:48"; an hour or more -> "1:02:03".
  static String clock(Duration d) {
    final s = d.inSeconds < 0 ? 0 : d.inSeconds;
    final h = s ~/ 3600;
    final m = (s % 3600) ~/ 60;
    final sec = (s % 60).toString().padLeft(2, '0');
    return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$sec' : '$m:$sec';
  }

  static const _days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static String weekday(DateTime d) => _days[d.weekday - 1];

  /// "Thursday 26 Nov"
  static String date(DateTime d) =>
      '${weekday(d)} ${d.day} ${_months[d.month - 1]}';
}
