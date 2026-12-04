import 'package:flutter/material.dart';

import '../models/class_session.dart';
import '../models/student_type.dart';
import '../services/local_schedule_service.dart';
import '../services/study_load_import_service.dart';
import '../theme/subject_colors.dart';
import '../widgets/study_load_import_sheet.dart';

class OnboardingResult {
  const OnboardingResult({required this.type, required this.classes});

  final StudentType type;
  final List<ClassSession> classes;
}

/// First-run setup: pick a student type, add a study load (PDF, photo or
/// manual) and review it before opening the timetable.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.storageService,
    required this.importService,
    required this.onFinished,
    required this.onSkipped,
    this.initialType,
    this.initialClasses = const <ClassSession>[],
    this.isRedo = false,
  });

  final LocalScheduleService storageService;
  final StudyLoadImportService importService;
  final ValueChanged<OnboardingResult> onFinished;
  final ValueChanged<StudentType?> onSkipped;
  final StudentType? initialType;
  final List<ClassSession> initialClasses;
  final bool isRedo;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  late StudentType? _type;
  late List<ClassSession> _sessions;
  int _step = 0;

  @override
  void initState() {
    super.initState();
    _type = widget.initialType;
    _sessions = List<ClassSession>.from(widget.initialClasses);
  }

  void _skip() {
    widget.onSkipped(_type);
  }

  void _next() {
    if (_step == 0) {
      if (_type == null) return;
      setState(() => _step = 1);
      return;
    }
    if (_step == 1) {
      if (_sessions.isEmpty) return;
      setState(() => _step = 2);
      return;
    }
    widget.onFinished(
      OnboardingResult(
        type: _type ?? StudentType.regular,
        classes: List<ClassSession>.from(_sessions),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_step > 0) setState(() => _step -= 1);
      },
      child: Scaffold(
        backgroundColor: AppPalette.bgDark,
        body: SafeArea(
          child: Column(
            children: [
              _buildHeader(),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: KeyedSubtree(
                    key: ValueKey<int>(_step),
                    child: switch (_step) {
                      0 => _buildTypeStep(),
                      1 => _buildLoadStep(),
                      _ => _buildSummaryStep(),
                    },
                  ),
                ),
              ),
              _buildFooter(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
      child: Row(
        children: [
          if (_step > 0)
            IconButton(
              tooltip: 'Back',
              onPressed: () => setState(() => _step -= 1),
              icon: const Icon(
                Icons.arrow_back_rounded,
                size: 20,
                color: AppPalette.inkMuted,
              ),
            )
          else
            const SizedBox(width: 8),
          Expanded(
            child: Row(
              children: [
                for (var i = 0; i < 3; i++) ...[
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: i == _step ? 22 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: i <= _step
                          ? AppPalette.electricBlue
                          : AppPalette.borderSubtle,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  if (i != 2) const SizedBox(width: 6),
                ],
              ],
            ),
          ),
          TextButton(
            onPressed: _skip,
            style: TextButton.styleFrom(
              foregroundColor: AppPalette.inkMuted,
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            child: Text(widget.isRedo ? 'Cancel' : 'Set up later'),
          ),
        ],
      ),
    );
  }

  Widget _buildTypeStep() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      children: [
        Container(
          width: 52,
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppPalette.electricBlue.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(18),
          ),
          child: const Icon(
            Icons.calendar_month_rounded,
            size: 26,
            color: AppPalette.electricBlue,
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Set up your timetable',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w900,
            height: 1.1,
            color: AppPalette.inkWhite,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'No username or password. Just tell us how you are enrolled and '
          'add your study load.',
          style: TextStyle(
            fontSize: 13.5,
            height: 1.45,
            color: AppPalette.inkMuted,
          ),
        ),
        const SizedBox(height: 22),
        const Text(
          'What kind of student are you?',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.2,
            color: AppPalette.inkWhite,
          ),
        ),
        const SizedBox(height: 10),
        for (final type in StudentType.values) ...[
          _buildTypeCard(type),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 4),
        const Row(
          children: [
            Icon(
              Icons.lock_outline_rounded,
              size: 14,
              color: AppPalette.inkMuted,
            ),
            SizedBox(width: 6),
            Expanded(
              child: Text(
                'Stored only on this device. You can change it later.',
                style: TextStyle(fontSize: 11.5, color: AppPalette.inkMuted),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTypeCard(StudentType type) {
    final selected = _type == type;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => setState(() => _type = type),
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected
                ? type.color.withValues(alpha: 0.10)
                : AppPalette.cardDark,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? type.color : AppPalette.borderSubtle,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: type.color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(type.icon, size: 19, color: type.color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          type.label,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppPalette.inkWhite,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            type.tagline,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: type.color,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      type.description,
                      style: const TextStyle(
                        fontSize: 11.5,
                        height: 1.35,
                        color: AppPalette.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 20,
                color: selected ? type.color : AppPalette.borderSubtle,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLoadStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 4, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Add your study load',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                  color: AppPalette.inkWhite,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'Import a PDF or a photo, or add classes one by one. '
                'Everything is read on this device.',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: AppPalette.inkMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: StudyLoadImportSheet(
            storageService: widget.storageService,
            importService: widget.importService,
            hasPersonalSchedule: false,
            embedded: true,
            saveLabel: _sessions.isEmpty
                ? 'Use these classes'
                : 'Update classes',
            initialSessions: _sessions.isEmpty ? null : _sessions,
            onScheduleImported: (classes) async {
              if (!mounted) return;
              setState(() {
                _sessions = List<ClassSession>.from(classes);
                _step = 2;
              });
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryStep() {
    final type = _type ?? StudentType.regular;
    final days = _sessions.map((s) => s.dayOfWeek).toSet().length;
    final totalMinutes = _sessions.fold<int>(
      0,
      (sum, session) => sum + session.durationMinutes,
    );
    final hours = totalMinutes / 60;
    final hoursLabel = hours == hours.roundToDouble()
        ? '${hours.round()}h'
        : '${hours.toStringAsFixed(1)}h';

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      children: [
        Container(
          width: 54,
          height: 54,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppPalette.emeraldGreen.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(18),
          ),
          child: const Icon(
            Icons.check_rounded,
            size: 28,
            color: AppPalette.emeraldGreen,
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          "You're all set",
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w900,
            color: AppPalette.inkWhite,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _sessions.isEmpty
              ? 'Add at least one class to start.'
              : '${_sessions.length} class session${_sessions.length == 1 ? '' : 's'} '
                    'ready for your timetable.',
          style: const TextStyle(
            fontSize: 13.5,
            height: 1.45,
            color: AppPalette.inkMuted,
          ),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppPalette.cardDark,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppPalette.borderSubtle),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: type.color.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(type.icon, size: 18, color: type.color),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          type.label,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: AppPalette.inkWhite,
                          ),
                        ),
                        Text(
                          type.tagline,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppPalette.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Divider(height: 1, color: AppPalette.borderSubtle),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _SummaryStat(
                      value: '${_sessions.length}',
                      label: 'Sessions',
                    ),
                  ),
                  Expanded(
                    child: _SummaryStat(value: '$days', label: 'Days'),
                  ),
                  Expanded(
                    child: _SummaryStat(value: hoursLabel, label: 'Per week'),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_sessions.isNotEmpty) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
            decoration: BoxDecoration(
              color: AppPalette.cardDark,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppPalette.borderSubtle),
            ),
            child: Column(
              children: [
                for (var i = 0; i < _sessions.length && i < 5; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${_sessions[i].courseCode} · ${_sessions[i].courseTitle}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppPalette.inkWhite,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${_sessions[i].dayOfWeek} · '
                                '${_sessions[i].formattedTime} · '
                                '${_sessions[i].room}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppPalette.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                if (_sessions.length > 5)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'and ${_sessions.length - 5} more…',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppPalette.inkMuted,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: TextButton.icon(
              onPressed: () => setState(() => _step = 1),
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('Back to edit'),
              style: TextButton.styleFrom(foregroundColor: AppPalette.inkMuted),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFooter() {
    if (_step == 1) return const SizedBox(height: 8);

    final enabled = _step == 0 ? _type != null : _sessions.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: enabled ? _next : null,
          style: FilledButton.styleFrom(
            backgroundColor: AppPalette.electricBlue,
            foregroundColor: Colors.white,
            disabledBackgroundColor: AppPalette.cardElevated,
            disabledForegroundColor: AppPalette.inkMuted,
            padding: const EdgeInsets.symmetric(vertical: 15),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            textStyle: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          child: Text(_step == 0 ? 'Continue' : 'Open my schedule'),
        ),
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  final String value;
  final String label;

  const _SummaryStat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w900,
            color: AppPalette.inkWhite,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppPalette.inkMuted),
        ),
      ],
    );
  }
}
