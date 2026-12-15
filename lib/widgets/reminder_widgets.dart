import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/reminder.dart';
import '../utils/dates.dart';

// ───────────────────────── بطاقة الملخص ─────────────────────────

class SummaryCard extends StatelessWidget {
  const SummaryCard({
    super.key,
    required this.now,
    required this.todayCount,
    required this.doneCount,
  });

  final DateTime now;
  final int todayCount;
  final int doneCount;

  static const _dark = Color(0xFF263D78);
  static const _light = Color(0xFF5577D9);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [_dark, _light],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: _dark.withAlpha(46),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    DateFormat('EEEE، d MMMM', 'ar').format(now),
                    style: const TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 7),
                  const Text(
                    'إنجازاتك تبدأ بخطوة',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      _Stat(value: '$todayCount', label: 'مهام اليوم'),
                      const SizedBox(width: 20),
                      _Stat(value: '$doneCount', label: 'مكتملة'),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.auto_awesome_rounded,
                color: Colors.white70, size: 48),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value,
            style: const TextStyle(
                color: Colors.white, fontSize: 23, fontWeight: FontWeight.bold)),
        const SizedBox(width: 5),
        Text(label,
            style: const TextStyle(color: Colors.white70, fontSize: 12)),
      ],
    );
  }
}

// ───────────────────────── شريط الأسبوع ─────────────────────────

class WeekStrip extends StatelessWidget {
  const WeekStrip({
    super.key,
    required this.days,
    required this.counts,
    required this.selected,
    required this.onSelect,
  });

  /// 7 أيام بالترتيب.
  final List<DateTime> days;

  /// عدد التذكيرات غير المنجزة لكل يوم (بنفس ترتيب [days]).
  final List<int> counts;
  final DateTime selected;
  final ValueChanged<DateTime> onSelect;

  static const _accent = Color(0xFF5577D9);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      height: 88,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        itemCount: days.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final day = days[i];
          final isSelected = sameDay(day, selected);
          return InkWell(
            onTap: () => onSelect(day),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              width: 54,
              decoration: BoxDecoration(
                color: isSelected ? _accent : Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color: isSelected ? _accent : cs.outlineVariant),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    DateFormat('EEE', 'ar').format(day),
                    style: TextStyle(
                        color: isSelected ? Colors.white70 : cs.outline,
                        fontSize: 11),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${day.day}',
                    style: TextStyle(
                        color: isSelected ? Colors.white : cs.onSurface,
                        fontWeight: FontWeight.bold,
                        fontSize: 17),
                  ),
                  Text(
                    '${counts[i]}',
                    style: TextStyle(
                        color: isSelected ? Colors.white : cs.primary,
                        fontSize: 10),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ───────────────────────── صف فلاتر ─────────────────────────

class ChipRow<T> extends StatelessWidget {
  const ChipRow({
    super.key,
    this.title,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  final String? title;
  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Center(child: Text(title!)),
            ),
          for (final e in options.entries)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: ChoiceChip(
                label: Text(e.value),
                selected: selected == e.key,
                onSelected: (_) => onSelected(e.key),
              ),
            ),
        ],
      ),
    );
  }
}

// ───────────────────────── بطاقة التذكير ─────────────────────────

enum ReminderAction { snooze, toggleDone, edit, delete }

class ReminderCard extends StatelessWidget {
  const ReminderCard({
    super.key,
    required this.reminder,
    required this.onTap,
    required this.onAction,
  });

  final Reminder reminder;
  final VoidCallback onTap;
  final ValueChanged<ReminderAction> onAction;

  String get _toggleLabel {
    if (reminder.repeat == Repeat.none) {
      return reminder.done ? 'إلغاء الإنجاز' : 'تم الإنجاز';
    }
    return reminder.done ? 'تفعيل التكرار' : 'إيقاف التكرار';
  }

  @override
  Widget build(BuildContext context) {
    final r = reminder;
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: ListTile(
          onTap: onTap,
          leading: Container(
            width: 5,
            height: 62,
            decoration: BoxDecoration(
              color: priorityColor(r.priority),
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          title: Text(
            r.title,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              decoration: r.done ? TextDecoration.lineThrough : null,
            ),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (r.note.isNotEmpty) Text(r.note),
                // عند الغفوة نعرض الموعد الأصلي (أو القادم للمتكرر) وتحته موعد الغفوة
                Text(
                    '📅 ${formatFull(r.isSnoozed ? (r.nextOccurrence() ?? r.at) : r.displayTime())}'),
                if (r.isSnoozed)
                  Text(
                    '⏰ مؤجلة حتى ${DateFormat('h:mm a', 'ar').format(r.snoozedUntil!)}',
                    style: TextStyle(color: cs.tertiary),
                  ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 5,
                  runSpacing: 4,
                  children: [
                    TagChip(categoryLabels[r.category]!, cs.primary),
                    TagChip('أولوية ${priorityLabels[r.priority]}',
                        priorityColor(r.priority)),
                    TagChip(repeatLabels[r.repeat]!, cs.outline),
                    if (r.isPrivate) TagChip('خاص', cs.secondary),
                    if (r.isLate) const TagChip('فائتة', Color(0xFFE45B68)),
                    if (r.isSnoozed) TagChip('مؤجلة', cs.tertiary),
                    if (r.paused) TagChip('متوقفة', cs.outline),
                  ],
                ),
              ],
            ),
          ),
          trailing: PopupMenuButton<ReminderAction>(
            onSelected: onAction,
            itemBuilder: (_) => [
              const PopupMenuItem(
                  value: ReminderAction.snooze, child: Text('غفوة / تأجيل')),
              PopupMenuItem(
                  value: ReminderAction.toggleDone, child: Text(_toggleLabel)),
              const PopupMenuItem(
                  value: ReminderAction.edit, child: Text('تعديل')),
              const PopupMenuItem(
                  value: ReminderAction.delete, child: Text('حذف')),
            ],
          ),
        ),
      ),
    );
  }
}

class TagChip extends StatelessWidget {
  const TagChip(this.label, this.color, {super.key});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(26),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style:
            TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w600),
      ),
    );
  }
}

// ───────────────────────── قائمة اختيار ─────────────────────────

/// قائمة منسدلة بإطار. نستعمل DropdownButton داخل InputDecorator بدل
/// DropdownButtonFormField لأن بارامتر value فيها تغيّر بين إصدارات فلاتر.
class ChoiceField<T> extends StatelessWidget {
  const ChoiceField({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          items: [
            for (final e in options.entries)
              DropdownMenuItem<T>(value: e.key, child: Text(e.value)),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }
}
