import 'package:flutter/material.dart';

import '../models/class_session.dart';
import '../theme/subject_colors.dart';

/// Bottom sheet used to fix a recognised class or to add one manually.
class ClassSessionEditorSheet extends StatefulWidget {
  final ClassSession? initial;
  final String id;

  const ClassSessionEditorSheet({
    super.key,
    required this.id,
    this.initial,
  });

  static Future<ClassSession?> show(
    BuildContext context, {
    required String id,
    ClassSession? initial,
  }) {
    return showModalBottomSheet<ClassSession>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppPalette.bgDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => ClassSessionEditorSheet(id: id, initial: initial),
    );
  }

  @override
  State<ClassSessionEditorSheet> createState() =>
      _ClassSessionEditorSheetState();
}

class _ClassSessionEditorSheetState extends State<ClassSessionEditorSheet> {
  static const List<String> _days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _codeController;
  late final TextEditingController _titleController;
  late final TextEditingController _roomController;
  late String _day;
  late TimeOfDay _start;
  late TimeOfDay _end;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _codeController = TextEditingController(text: initial?.courseCode ?? '');
    _titleController = TextEditingController(text: initial?.courseTitle ?? '');
    _roomController = TextEditingController(
      text: (initial?.room ?? '').toUpperCase() == 'TBA' ? '' : initial?.room ?? '',
    );
    _day = _days.contains(initial?.dayOfWeek) ? initial!.dayOfWeek : 'Monday';
    _start = initial == null
        ? const TimeOfDay(hour: 8, minute: 0)
        : TimeOfDay(hour: initial.startHour, minute: initial.startMinute);
    _end = initial == null
        ? const TimeOfDay(hour: 9, minute: 0)
        : TimeOfDay(hour: initial.endHour, minute: initial.endMinute);
  }

  @override
  void dispose() {
    _codeController.dispose();
    _titleController.dispose();
    _roomController.dispose();
    super.dispose();
  }

  Future<void> _pickTime({required bool isStart}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isStart ? _start : _end,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            timePickerTheme: TimePickerThemeData(
              backgroundColor: AppPalette.cardDark,
              dialBackgroundColor: AppPalette.cardElevated,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _start = picked;
      } else {
        _end = picked;
      }
    });
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final startMinutes = _start.hour * 60 + _start.minute;
    final endMinutes = _end.hour * 60 + _end.minute;
    if (endMinutes <= startMinutes) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('End time must be after the start time.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    Navigator.of(context).pop(
      ClassSession(
        id: widget.id,
        courseCode: _codeController.text.trim().toUpperCase(),
        courseTitle: _titleController.text.trim().isEmpty
            ? _codeController.text.trim().toUpperCase()
            : _titleController.text.trim(),
        dayOfWeek: _day,
        startHour: _start.hour,
        startMinute: _start.minute,
        endHour: _end.hour,
        endMinute: _end.minute,
        room: _roomController.text.trim().isEmpty
            ? 'TBA'
            : _roomController.text.trim().toUpperCase(),
        instructor: widget.initial?.instructor ?? 'TBA',
        isOverload: widget.initial?.isOverload ?? false,
        statusNote: widget.initial?.statusNote,
      ),
    );
  }

  String _formatTime(TimeOfDay time) {
    final hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
    final minute = time.minute.toString().padLeft(2, '0');
    final period = time.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour:$minute $period';
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.initial == null ? 'Add a class' : 'Edit class',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppPalette.inkWhite,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Fix anything the scanner misread, then save.',
                  style: TextStyle(fontSize: 12.5, color: AppPalette.inkMuted),
                ),
                const SizedBox(height: 16),
                _field(
                  controller: _codeController,
                  label: 'Course code',
                  hint: 'CSIT327',
                  textCapitalization: TextCapitalization.characters,
                  validator: (value) =>
                      (value == null || value.trim().isEmpty)
                          ? 'Enter a course code'
                          : null,
                ),
                const SizedBox(height: 12),
                _field(
                  controller: _titleController,
                  label: 'Descriptive title',
                  hint: 'Information Management 2',
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _day,
                  dropdownColor: AppPalette.cardDark,
                  style: const TextStyle(
                    color: AppPalette.inkWhite,
                    fontSize: 13.5,
                  ),
                  decoration: _decoration('Day'),
                  items: [
                    for (final day in _days)
                      DropdownMenuItem(value: day, child: Text(day)),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _day = value);
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _timeButton(
                        label: 'Starts',
                        time: _start,
                        onTap: () => _pickTime(isStart: true),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _timeButton(
                        label: 'Ends',
                        time: _end,
                        onTap: () => _pickTime(isStart: false),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _field(
                  controller: _roomController,
                  label: 'Room',
                  hint: 'NGE101 or ONLINE',
                  textCapitalization: TextCapitalization.characters,
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppPalette.inkWhite,
                          side: const BorderSide(color: AppPalette.borderSubtle),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        onPressed: _save,
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: const Text('Save class'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppPalette.electricBlue,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    String? hint,
    TextCapitalization textCapitalization = TextCapitalization.sentences,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      validator: validator,
      textCapitalization: textCapitalization,
      style: const TextStyle(color: AppPalette.inkWhite, fontSize: 13.5),
      decoration: _decoration(label, hint: hint),
    );
  }

  InputDecoration _decoration(String label, {String? hint}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: const TextStyle(color: AppPalette.inkMuted, fontSize: 12.5),
      hintStyle: const TextStyle(color: AppPalette.inkMuted, fontSize: 12.5),
      filled: true,
      fillColor: AppPalette.bgDark,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppPalette.borderSubtle),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppPalette.borderSubtle),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppPalette.electricBlue),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    );
  }

  Widget _timeButton({
    required String label,
    required TimeOfDay time,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: _decoration(label),
        child: Row(
          children: [
            const Icon(
              Icons.schedule_rounded,
              size: 16,
              color: AppPalette.inkMuted,
            ),
            const SizedBox(width: 8),
            Text(
              _formatTime(time),
              style: const TextStyle(
                color: AppPalette.inkWhite,
                fontSize: 13.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
