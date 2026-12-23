import 'package:intl/intl.dart';

class DateFormatter {
  static String formatTime(DateTime dateTime) {
    return DateFormat('HH:mm').format(dateTime);
  }

  static String formatChatListDate(DateTime? dateTime) {
    if (dateTime == null) return '';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dateTime.year, dateTime.month, dateTime.day);
    final diff = today.difference(target).inDays;

    if (diff == 0) {
      return DateFormat('HH:mm').format(dateTime);
    } else if (diff == 1) {
      return 'Kemarin';
    } else if (diff < 7) {
      return DateFormat('EEEE').format(dateTime);
    } else {
      return DateFormat('dd/MM/yy').format(dateTime);
    }
  }

  static String formatLastSeen(DateTime? dateTime, bool isOnline) {
    if (isOnline) return 'online';
    if (dateTime == null) return 'offline';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dateTime.year, dateTime.month, dateTime.day);
    final diff = today.difference(target).inDays;

    final timeStr = DateFormat('HH:mm').format(dateTime);
    if (diff == 0) {
      return 'terakhir dilihat hari ini pukul $timeStr';
    } else if (diff == 1) {
      return 'terakhir dilihat kemarin pukul $timeStr';
    } else {
      return 'terakhir dilihat ${DateFormat('dd/MM/yy').format(dateTime)}';
    }
  }

  static String formatStatusTime(DateTime dateTime) {
    final now = DateTime.now();
    final diff = now.difference(dateTime);
    if (diff.inMinutes < 1) {
      return 'Baru saja';
    }
    if (diff.inMinutes < 60) {
      return '${diff.inMinutes} menit yang lalu';
    }
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dateTime.year, dateTime.month, dateTime.day);
    final dayDiff = today.difference(target).inDays;
    final timeStr = DateFormat('HH:mm').format(dateTime);
    if (dayDiff == 0) {
      return 'Hari ini pukul $timeStr';
    }
    return 'Kemarin pukul $timeStr';
  }
}
