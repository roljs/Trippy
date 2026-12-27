import 'package:intl/intl.dart';

class DateFormatters {
  static final DateFormat dayHeader = DateFormat('EEE, MMM d'); // e.g. Mon, Oct 12
  static final DateFormat shortDate = DateFormat('MMM d'); // e.g. Oct 12
  static final DateFormat dateAndYear = DateFormat('MMM d, yyyy'); // e.g. Oct 12, 2026
  static final DateFormat fullDate = DateFormat('MMMM d, yyyy'); // e.g. October 12, 2026
  static final DateFormat monthYear = DateFormat('MMMM yyyy'); // e.g. October 2026
  static final DateFormat time12 = DateFormat('h:mm a'); // e.g. 3:30 PM
  static final DateFormat time24 = DateFormat('HH:mm'); // e.g. 15:30
  static final DateFormat dayOfWeek = DateFormat('EEEE'); // e.g. Monday
  static final DateFormat weekdayShort = DateFormat('EEE'); // e.g. Mon
  static final DateFormat weekdayAndNumber = DateFormat('EEE d'); // e.g. Mon 21

  /// Formats date range: "Oct 12 - Oct 22, 2026"
  static String formatTripDateRange(DateTime start, DateTime end) {
    if (start.year == end.year) {
      return '${shortDate.format(start)} – ${shortDate.format(end)}, ${start.year}';
    }
    return '${shortDate.format(start)}, ${start.year} – ${shortDate.format(end)}, ${end.year}';
  }

  /// "Dec 20 – 26", with the year unless it is the one of [now].
  static String tripDates(DateTime start, DateTime end, {DateTime? now}) {
    final year = (now ?? DateTime.now()).year;
    if (start.year != end.year) {
      return '${shortDate.format(start)}, ${start.year} – '
          '${shortDate.format(end)}, ${end.year}';
    }
    final to = start.month != end.month
        ? ' – ${shortDate.format(end)}'
        : start.day != end.day
            ? ' – ${end.day}'
            : '';
    return '${shortDate.format(start)}$to'
        '${start.year == year ? '' : ', ${start.year}'}';
  }

  /// Formats standard ISO or HH:mm time string into friendly 12-hour format
  static String formatTimeString(String timeStr) {
    final parts = timeStr.split(':');
    if (parts.length >= 2) {
      final hour = int.tryParse(parts[0]) ?? 0;
      final minute = int.tryParse(parts[1]) ?? 0;
      final dt = DateTime(2026, 1, 1, hour, minute);
      return time12.format(dt);
    }
    return timeStr;
  }

  /// "9:30 – 10:15 AM", or "11:30 AM – 1:00 PM". Only the start without [end].
  static String timeRange(String start, String? end) {
    final from = formatTimeString(start);
    if (end == null || end.trim().isEmpty) return from;
    final to = formatTimeString(end);
    final half = from.length - 3;
    return half > 0 &&
            to.length > 3 &&
            from.substring(half) == to.substring(to.length - 3)
        ? '${from.substring(0, half)} – $to'
        : '$from – $to';
  }

  /// Formats date and time: "Oct 12, 3:30 PM"
  static String formatDateTime(DateTime dt) {
    return '${shortDate.format(dt)}, ${time12.format(dt)}';
  }

  /// How long ago, such as "5 minutes ago", "yesterday" or "Dec 12"
  static String ago(DateTime time, {DateTime? now}) {
    final today = now ?? DateTime.now();
    final minutes = today.difference(time).inMinutes;
    if (minutes < 1) return 'just now';
    if (minutes < 60) {
      return minutes == 1 ? '1 minute ago' : '$minutes minutes ago';
    }
    final days = DateTime.utc(today.year, today.month, today.day)
        .difference(DateTime.utc(time.year, time.month, time.day))
        .inDays;
    if (days == 0) {
      final hours = minutes ~/ 60;
      return hours == 1 ? '1 hour ago' : '$hours hours ago';
    }
    if (days == 1) return 'yesterday';
    if (days < 7) return '$days days ago';
    return time.year == today.year
        ? shortDate.format(time)
        : '${shortDate.format(time)}, ${time.year}';
  }
}
