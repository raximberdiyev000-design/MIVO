import 'package:intl/intl.dart';

String formatChatTime(DateTime t) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return DateFormat.Hm().format(t);
  if (diff == 1) return 'Yesterday';
  if (diff < 7) return DateFormat.E().format(t);
  return DateFormat('dd.MM.yy').format(t);
}

/// Chatdagi sana ajratgichi: "Today", "Yesterday", "December 6" (yil boshqa bo'lsa yili bilan).
String formatDayLabel(DateTime t) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  return t.year == now.year
      ? DateFormat('MMMM d').format(t)
      : DateFormat('MMMM d, y').format(t);
}

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String formatLastSeen(DateTime t) {
  final diff = DateTime.now().difference(t);
  if (diff.inMinutes < 1) return 'last seen just now';
  if (diff.inHours < 1) return 'last seen ${diff.inMinutes} min ago';
  if (diff.inDays < 1) return 'last seen today at ${DateFormat.Hm().format(t)}';
  if (diff.inDays < 2) return 'last seen yesterday';
  return 'last seen ${DateFormat('dd.MM.yy').format(t)}';
}
