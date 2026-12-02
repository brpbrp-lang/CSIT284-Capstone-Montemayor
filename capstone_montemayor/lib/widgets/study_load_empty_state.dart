import 'package:flutter/material.dart';

import '../theme/subject_colors.dart';

/// Shown on Today/Schedule when the user has not added a study load yet
/// (for example after tapping "Set up later" during first-run setup).
class StudyLoadEmptyState extends StatelessWidget {
  final VoidCallback onStartSetup;
  final VoidCallback onAddClass;
  final VoidCallback onPreviewSample;

  const StudyLoadEmptyState({
    super.key,
    required this.onStartSetup,
    required this.onAddClass,
    required this.onPreviewSample,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 110),
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: AppPalette.cardDark,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppPalette.borderSubtle),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.school_rounded,
                    size: 15,
                    color: AppPalette.electricBlue,
                  ),
                  SizedBox(width: 6),
                  Text(
                    'My Schedule',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppPalette.inkWhite,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          decoration: BoxDecoration(
            color: AppPalette.cardDark,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: AppPalette.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: AppPalette.electricBlue.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Icon(
                  Icons.event_note_rounded,
                  size: 27,
                  color: AppPalette.electricBlue,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'No study load yet',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: AppPalette.inkWhite,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Add your study load from a PDF, a photo, or type it in '
                'manually. Everything is read on this device — no account '
                'or API key needed.',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: AppPalette.inkMuted,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: onStartSetup,
                  icon: const Icon(Icons.add_rounded, size: 19),
                  label: const Text('Add study load'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppPalette.electricBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: onAddClass,
                  icon: const Icon(Icons.playlist_add_rounded, size: 19),
                  label: const Text('Add one class manually'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppPalette.inkWhite,
                    side: const BorderSide(color: AppPalette.borderSubtle),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppPalette.cardDark,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppPalette.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'How setup works',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: AppPalette.inkWhite,
                ),
              ),
              const SizedBox(height: 12),
              _StepRow(
                number: '1',
                label: 'Pick your student type',
                detail: 'Regular, irregular or shiftee.',
              ),
              const SizedBox(height: 10),
              _StepRow(
                number: '2',
                label: 'Add your study load',
                detail: 'PDF, photo, screenshot or manual entry.',
              ),
              const SizedBox(height: 10),
              _StepRow(
                number: '3',
                label: 'Review and start',
                detail: 'Fix anything before saving to your timetable.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: TextButton.icon(
            onPressed: onPreviewSample,
            icon: const Icon(Icons.visibility_outlined, size: 17),
            label: const Text('Preview sample schedule'),
            style: TextButton.styleFrom(foregroundColor: AppPalette.inkMuted),
          ),
        ),
      ],
    );
  }
}

class _StepRow extends StatelessWidget {
  final String number;
  final String label;
  final String detail;

  const _StepRow({
    required this.number,
    required this.label,
    required this.detail,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppPalette.cardElevated,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            number,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: AppPalette.electricBlue,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppPalette.inkWhite,
                ),
              ),
              Text(
                detail,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppPalette.inkMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
