import 'package:flutter/material.dart';

import '../models/reminder.dart';
import '../services/notification_service.dart';
import '../services/reminder_store.dart';
import '../widgets/reminder_widgets.dart';
import 'edit_page.dart';
import 'lock_setup_page.dart';

enum StatusFilter { all, today, upcoming, late, done }

enum ModeFilter { all, sound, silent }

const _statusLabels = <StatusFilter, String>{
  StatusFilter.all: 'الكل',
  StatusFilter.today: 'اليوم',
  StatusFilter.upcoming: 'القادمة',
  StatusFilter.late: 'الفائتة',
  StatusFilter.done: 'المكتملة',
};

const _modeLabels = <ModeFilter, String>{
  ModeFilter.all: 'كل الأنواع',
  ModeFilter.sound: 'بصوت',
  ModeFilter.silent: 'إشعار فقط',
};

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final _store = ReminderStore();
  final _notifications = NotificationService.instance;

  List<Reminder> _items = [];
  StatusFilter _status = StatusFilter.all;
  ModeFilter _mode = ModeFilter.all;
  ReminderCategory? _category; // null = الكل
  ReminderPriority? _priority; // null = الكل
  String _query = '';
  bool _showWeek = false;
  bool _showFilters = false;
  bool _askedExactAlarm = false;
  DateTime _selectedDay = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkOverlay());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // قد تكون شاشة التنبيه (Kotlin) عدّلت البيانات أثناء غياب التطبيق.
    if (state == AppLifecycleState.resumed) _load();
  }

  // ───────────────────────── البيانات ─────────────────────────

  Future<void> _load() async {
    final loaded = await _store.load();
    if (!mounted) return;
    setState(() => _items = loaded);
    // إعادة جدولة للتأكد (نفس الأرقام فلا يتكرر الإشعار).
    for (final r in loaded) {
      await _notifications.schedule(r);
    }
  }

  Future<void> _persist() => _store.save(_items);

  // ───────────────────────── الإذونات ─────────────────────────

  Future<void> _checkOverlay() async {
    if (await _notifications.canDrawOverlay() || !mounted) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إذن مطلوب لإضاءة الشاشة'),
        content: const Text(
            'لتضيء الشاشة وتظهر شاشة التذكير فوق القفل، فعّل "الظهور فوق التطبيقات الأخرى" للتطبيق ثم ارجع.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('لاحقًا')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('فتح الإعدادات')),
        ],
      ),
    );
    if (go == true) await _notifications.openOverlaySettings();
  }

  // ───────────────────────── الفلاتر ─────────────────────────

  bool _matches(Reminder r, DateTime now) {
    final statusOk = switch (_status) {
      StatusFilter.all => true,
      StatusFilter.today => !r.done && r.occursOn(now),
      StatusFilter.upcoming => !r.done && r.nextTime(now) != null,
      StatusFilter.late => r.isLateAt(now),
      StatusFilter.done => r.done,
    };
    if (!statusOk) return false;
    if (_mode == ModeFilter.sound && r.silent) return false;
    if (_mode == ModeFilter.silent && !r.silent) return false;
    if (_category != null && r.category != _category) return false;
    if (_priority != null && r.priority != _priority) return false;
    if (_showWeek && !r.occursOn(_selectedDay)) return false;
    final q = _query.trim().toLowerCase();
    return q.isEmpty || '${r.title} ${r.note}'.toLowerCase().contains(q);
  }

  List<Reminder> _visible(DateTime now) {
    final list = _items.where((r) => _matches(r, now)).toList();
    list.sort((a, b) => a.displayTime(now).compareTo(b.displayTime(now)));
    return list;
  }

  /// أيام الأسبوع الحالي بدءًا من السبت.
  List<DateTime> _weekDays(DateTime now) {
    final sinceSaturday = (now.weekday + 1) % 7;
    return [
      for (var i = 0; i < 7; i++)
        DateTime(now.year, now.month, now.day - sinceSaturday + i),
    ];
  }

  // ───────────────────────── الإجراءات ─────────────────────────

  Future<void> _openEditor([Reminder? existing]) async {
    final result = await Navigator.of(context).push<Reminder>(
      MaterialPageRoute(builder: (_) => EditPage(existing: existing)),
    );
    if (result == null) return;

    if (existing == null) {
      _items.add(result);
    } else {
      final i = _items.indexWhere((e) => e.id == existing.id);
      if (i >= 0) _items[i] = result;
    }
    await _notifications.schedule(result);
    await _persist();
    if (!mounted) return;
    setState(() {});

    if (result.nextTime() == null) {
      _snack('الوقت في الماضي، لن يصل إشعار لهذا التذكير');
    } else if (!_askedExactAlarm) {
      _askedExactAlarm = true;
      await _notifications.ensureExactAlarmPermission();
    }
  }

  Future<void> _toggleDone(Reminder r) async {
    setState(() => r.done = !r.done);
    await _notifications.schedule(r);
    await _persist();
  }

  Future<void> _snooze(Reminder r) async {
    final minutes = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('غفوة التذكير',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
              const SizedBox(height: 14),
              for (final m in const [5, 10, 15])
                ListTile(
                  leading: const Icon(Icons.snooze_rounded),
                  title: Text('بعد $m دقائق'),
                  onTap: () => Navigator.pop(ctx, m),
                ),
            ],
          ),
        ),
      ),
    );
    if (minutes == null || !mounted) return;

    // الغفوة لا تلمس r.at: التذكير المتكرر يبقى على موعده الأصلي.
    r.snoozedUntil = DateTime.now().add(Duration(minutes: minutes));
    if (r.repeat == Repeat.none) r.done = false;
    await _notifications.schedule(r);
    await _persist();
    if (!mounted) return;
    setState(() {});
    _snack('تم تأجيل «${r.title}» لمدة $minutes دقائق');
  }

  Future<void> _delete(Reminder r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف التذكير؟'),
        content: Text(r.title),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حذف')),
        ],
      ),
    );
    if (ok != true) return;
    await _notifications.cancel(r.id);
    if (!mounted) return;
    setState(() => _items.removeWhere((e) => e.id == r.id));
    await _persist();
  }

  void _onAction(Reminder r, ReminderAction action) {
    switch (action) {
      case ReminderAction.snooze:
        _snooze(r);
      case ReminderAction.toggleDone:
        _toggleDone(r);
      case ReminderAction.edit:
        _openEditor(r);
      case ReminderAction.delete:
        _delete(r);
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(text)));
  }

  // ───────────────────────── الواجهة ─────────────────────────

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final cs = Theme.of(context).colorScheme;
    final list = _visible(now);
    final weekDays = _weekDays(now);

    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('منبّه المهام',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 21)),
            Text('خطّط ليومك بثقة',
                style:
                    TextStyle(fontSize: 12, fontWeight: FontWeight.normal)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'قفل التطبيق',
            icon: const Icon(Icons.lock_outline),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const LockSetupPage()),
            ),
          ),
          IconButton(
            tooltip: 'إذن إضاءة الشاشة',
            icon: const Icon(Icons.lightbulb_outline),
            onPressed: _notifications.openOverlaySettings,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('تذكير جديد'),
      ),
      body: Column(
        children: [
          SummaryCard(
            now: now,
            todayCount:
                _items.where((r) => !r.done && r.occursOn(now)).length,
            doneCount: _items.where((r) => r.done).length,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                    value: false,
                    icon: Icon(Icons.view_agenda_outlined),
                    label: Text('القائمة')),
                ButtonSegment(
                    value: true,
                    icon: Icon(Icons.calendar_view_week),
                    label: Text('الأسبوع')),
              ],
              selected: {_showWeek},
              onSelectionChanged: (v) => setState(() => _showWeek = v.first),
            ),
          ),
          if (_showWeek)
            WeekStrip(
              days: weekDays,
              counts: [
                for (final d in weekDays)
                  _items.where((r) => !r.done && r.occursOn(d)).length,
              ],
              selected: _selectedDay,
              onSelect: (d) => setState(() => _selectedDay = d),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: 'ابحث في تذكيراتك…',
                      filled: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                IconButton(
                  tooltip: 'المزيد من الفلاتر',
                  isSelected: _showFilters,
                  icon: const Icon(Icons.filter_list),
                  selectedIcon: const Icon(Icons.filter_list_off),
                  onPressed: () =>
                      setState(() => _showFilters = !_showFilters),
                ),
              ],
            ),
          ),
          ChipRow<StatusFilter>(
            options: _statusLabels,
            selected: _status,
            onSelected: (v) => setState(() => _status = v),
          ),
          if (_showFilters) ...[
            ChipRow<ModeFilter>(
              title: 'التنبيه:',
              options: _modeLabels,
              selected: _mode,
              onSelected: (v) => setState(() => _mode = v),
            ),
            ChipRow<ReminderCategory?>(
              title: 'التصنيف:',
              options: <ReminderCategory?, String>{
                null: 'الكل',
                ...categoryLabels,
              },
              selected: _category,
              onSelected: (v) => setState(() => _category = v),
            ),
            ChipRow<ReminderPriority?>(
              title: 'الأولوية:',
              options: <ReminderPriority?, String>{
                null: 'الكل',
                ...priorityLabels,
              },
              selected: _priority,
              onSelected: (v) => setState(() => _priority = v),
            ),
          ],
          Expanded(
            child: list.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.event_available_rounded,
                            size: 54, color: cs.outline),
                        const SizedBox(height: 10),
                        const Text('لا توجد تذكيرات في هذا العرض'),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
                    itemCount: list.length,
                    itemBuilder: (context, i) {
                      final r = list[i];
                      return ReminderCard(
                        key: ValueKey(r.id),
                        reminder: r,
                        onTap: () => _openEditor(r),
                        onAction: (a) => _onAction(r, a),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
