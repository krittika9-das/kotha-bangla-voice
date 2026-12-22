import 'package:flutter/material.dart';
import '../core/bangla_formatter.dart';
import '../core/theme.dart';
import '../data/models/task_item.dart';

class TaskEditorResult {
  const TaskEditorResult({
    required this.title,
    required this.hour,
    required this.minute,
    required this.repeatMode,
    required this.scheduledDate,
    required this.repeatTwice,
    required this.isEnabled,
    this.delete = false,
  });

  final String title;
  final int hour;
  final int minute;
  final TaskRepeatMode repeatMode;
  final String? scheduledDate;
  final bool repeatTwice;
  final bool isEnabled;
  final bool delete;
}

class TaskEditorSheet extends StatefulWidget {
  const TaskEditorSheet({
    super.key,
    this.existing,
    this.defaultRepeatTwice = true,
  });

  final TaskItem? existing;
  final bool defaultRepeatTwice;

  @override
  State<TaskEditorSheet> createState() => _TaskEditorSheetState();
}

class _TaskEditorSheetState extends State<TaskEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late int _hour;
  late int _minute;
  late TaskRepeatMode _repeatMode;
  late DateTime _selectedDate;
  late bool _repeatTwice;
  late bool _isEnabled;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final now = DateTime.now().add(const Duration(minutes: 5));
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _hour = e?.hour ?? now.hour;
    _minute = e?.minute ?? now.minute;
    _repeatMode = e?.repeatMode ?? TaskRepeatMode.once;
    _selectedDate = e?.scheduledDate != null
        ? (DateTime.tryParse(e!.scheduledDate!) ?? now)
        : now;
    _repeatTwice = e?.repeatTwice ?? widget.defaultRepeatTwice;
    _isEnabled = e?.isEnabled ?? true;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  String _dateIso(DateTime dt) {
    return '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _hour, minute: _minute),
    );
    if (picked != null && mounted) {
      setState(() {
        _hour = picked.hour;
        _minute = picked.minute;
      });
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate.isBefore(DateTime(now.year, now.month, now.day))
          ? now
          : _selectedDate,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 2),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(
      TaskEditorResult(
        title: _titleCtrl.text.trim(),
        hour: _hour,
        minute: _minute,
        repeatMode: _repeatMode,
        scheduledDate:
            _repeatMode == TaskRepeatMode.once ? _dateIso(_selectedDate) : null,
        repeatTwice: _repeatTwice,
        isEnabled: _isEnabled,
      ),
    );
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Reminder?'),
        content: const Text('This voice reminder and its scheduled alarm will be removed.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      Navigator.of(context).pop(
        TaskEditorResult(
          title: _titleCtrl.text.trim(),
          hour: _hour,
          minute: _minute,
          repeatMode: _repeatMode,
          scheduledDate: null,
          repeatTwice: _repeatTwice,
          isEnabled: false,
          delete: true,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                widget.existing == null
                    ? 'New Voice Reminder'
                    : 'Edit Voice Reminder',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _titleCtrl,
                style: KothaTheme.bengali(fontSize: 15, fontWeight: FontWeight.w600),
                maxLength: 140,
                decoration: const InputDecoration(
                  labelText: 'Reminder text (Bengali / বাংলা)',
                  hintText: 'যেমন: সকাল ৭টায় ট্রেনে উঠব',
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'অনুগ্রহ করে কাজের বিবরণ লিখুন।';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickTime,
                      icon: const Icon(Icons.access_time_rounded, size: 18),
                      label: Text(
                        BanglaFormatter.formatTime12h(_hour, _minute),
                        style: KothaTheme.tabular(const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ),
                  if (_repeatMode == TaskRepeatMode.once) ...<Widget>[
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickDate,
                        icon: const Icon(Icons.calendar_today_rounded, size: 16),
                        label: Text(
                          _dateIso(_selectedDate),
                          style: KothaTheme.tabular(const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'Repeat Schedule',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: TaskRepeatMode.values.map((mode) {
                  final selected = mode == _repeatMode;
                  return ChoiceChip(
                    label: Text(mode.label),
                    selected: selected,
                    onSelected: (_) => setState(() => _repeatMode = mode),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Repeat Voice 2 Times (2s delay)',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  'Replays cached audio locally without extra API cost',
                  style: TextStyle(fontSize: 12),
                ),
                value: _repeatTwice,
                onChanged: (v) => setState(() => _repeatTwice = v),
              ),
              if (widget.existing != null)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Reminder Enabled',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  value: _isEnabled,
                  onChanged: (v) => setState(() => _isEnabled = v),
                ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  if (widget.existing != null) ...<Widget>[
                    IconButton(
                      onPressed: _confirmDelete,
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      tooltip: 'Delete',
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: FilledButton(
                      onPressed: _save,
                      child: Text(widget.existing == null ? 'Save Reminder' : 'Update Reminder'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
