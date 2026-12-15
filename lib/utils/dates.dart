import 'package:intl/intl.dart';

/// هل التاريخان في نفس اليوم؟
bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// التاريخ بدون الساعة والدقيقة.
DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// تنسيق كامل بالعربية: اليوم، التاريخ، الساعة.
String formatFull(DateTime d) =>
    DateFormat('EEEE d MMMM yyyy – h:mm a', 'ar').format(d);
