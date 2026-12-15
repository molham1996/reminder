import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/reminder.dart';
import '../services/notification_service.dart';
import '../widgets/reminder_widgets.dart';

/// شاشة إضافة / تعديل تذكير. تُرجع [Reminder] عبر Navigator.pop.
class EditPage extends StatefulWidget {
  const EditPage({super.key, this.existing});

  /// التذكير المراد تعديله (null عند الإضافة).
  final Reminder? existing;

  @override
  State<EditPage> createState() => _EditPageState();
}

class _EditPageState extends State<EditPage> {
  late final TextEditingController _title;
  late final TextEditingController _note;
  late DateTime _at;
  late Repeat _repeat;
  late bool _withSound;
  late String _sound;
  late ReminderCategory _category;
  late ReminderPriority _priority;
  late bool _private;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _title = TextEditingController(text: e?.title ?? '');
    _note = TextEditingController(text: e?.note ?? '');
    final soon = DateTime.now().add(const Duration(minutes: 10));
    _at = e?.at ?? DateTime(soon.year, soon.month, soon.day, soon.hour, soon.minute);
    _repeat = e?.repeat ?? Repeat.none;
    _withSound = e == null ? true : !e.silent;
    _sound = (e != null && !e.silent) ? e.sound : 'bell';
    _category = e?.category ?? ReminderCategory.personal;
    _priority = e?.priority ?? ReminderPriority.medium;
    _private = e?.isPrivate ?? false;
  }

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  bool get _isPast => _repeat == Repeat.none && !_at.isAfter(DateTime.now());

  Future<void> _pickDate() async {
    final now = DateTime.now();
    // firstDate يجب ألا يكون بعد initialDate، وإلا ينهار منتقي التاريخ
    // (يحدث عند تعديل تذكير قديم جدًا).
    final oneYearAgo = DateTime(now.year - 1);
    final first = _at.isBefore(oneYearAgo)
        ? DateTime(_at.year, _at.month, _at.day)
        : oneYearAgo;
    final last = _at.year > now.year + 5 ? DateTime(_at.year + 1) : DateTime(now.year + 5);

    final d = await showDatePicker(
      context: context,
      initialDate: _at,
      firstDate: first,
      lastDate: last,
    );
    if (d != null) {
      setState(() => _at = DateTime(d.year, d.month, d.day, _at.hour, _at.minute));
    }
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_at),
    );
    if (t != null) {
      setState(() => _at = DateTime(_at.year, _at.month, _at.day, t.hour, t.minute));
    }
  }

  /// يبني التذكير من القيم المدخلة. التعديل يُلغي أي غفوة سابقة.
  Reminder _build() => Reminder(
        id: widget.existing?.id ?? Reminder.newId(),
        title: _title.text.trim(),
        note: _note.text.trim(),
        at: _at,
        repeat: _repeat,
        sound: _withSound ? _sound : silentSound,
        category: _category,
        priority: _priority,
        isPrivate: _private,
      );

  void _save() {
    if (_title.text.trim().isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('اكتب عنوان التذكير')));
      return;
    }
    Navigator.of(context).pop(_build());
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.existing == null;
    return Scaffold(
      appBar: AppBar(title: Text(isNew ? 'تذكير جديد' : 'تعديل التذكير')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _title,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'ما الشيء المهم؟',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'ملاحظة (اختياري)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_today),
                  label: Text(DateFormat('d MMMM yyyy', 'ar').format(_at)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickTime,
                  icon: const Icon(Icons.access_time),
                  label: Text(DateFormat('h:mm a', 'ar').format(_at)),
                ),
              ),
            ],
          ),
          if (_isPast)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'هذا الموعد في الماضي، لن يصل إشعار.',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 12),
          ChoiceField<Repeat>(
            label: 'التكرار',
            value: _repeat,
            options: repeatLabels,
            onChanged: (v) => setState(() => _repeat = v),
          ),
          const SizedBox(height: 12),
          ChoiceField<ReminderCategory>(
            label: 'التصنيف',
            value: _category,
            options: categoryLabels,
            onChanged: (v) => setState(() => _category = v),
          ),
          const SizedBox(height: 12),
          ChoiceField<ReminderPriority>(
            label: 'الأولوية',
            value: _priority,
            options: priorityLabels,
            onChanged: (v) => setState(() => _priority = v),
          ),
          const SizedBox(height: 16),
          const Text('طريقة التنبيه'),
          const SizedBox(height: 6),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(
                value: false,
                icon: Icon(Icons.notifications_off_outlined),
                label: Text('إشعار فقط'),
              ),
              ButtonSegment(
                value: true,
                icon: Icon(Icons.volume_up_outlined),
                label: Text('إشعار + صوت'),
              ),
            ],
            selected: {_withSound},
            onSelectionChanged: (s) => setState(() => _withSound = s.first),
          ),
          if (_withSound) ...[
            const SizedBox(height: 12),
            ChoiceField<String>(
              label: 'النغمة',
              value: _sound,
              options: soundLabels,
              onChanged: (v) => setState(() => _sound = v),
            ),
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.visibility_off_outlined),
            title: const Text('تذكير خاص'),
            subtitle: const Text('يخفي العنوان والملاحظة من الإشعار وشاشة القفل'),
            value: _private,
            onChanged: (v) => setState(() => _private = v),
          ),
          const SizedBox(height: 4),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => NotificationService.instance.showTest(_build()),
              icon: const Icon(Icons.play_arrow),
              label: const Text('تجربة الإشعار الآن'),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _save,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(isNew ? 'إضافة التذكير' : 'حفظ'),
            ),
          ),
        ],
      ),
    );
  }
}
