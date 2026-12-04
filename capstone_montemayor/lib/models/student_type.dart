import 'package:flutter/material.dart';

import '../theme/subject_colors.dart';

/// How the student is enrolled. Chosen during the first-run setup and used to
/// tailor the copy and shortcuts shown around the timetable.
enum StudentType {
  regular(
    key: 'regular',
    label: 'Regular',
    tagline: 'Fixed block section',
    description: 'You follow one block section, so your subjects come as a complete set.',
    tip: 'Your block section load is set. Your PDF should match this list.',
    icon: Icons.groups_rounded,
  ),
  irregular(
    key: 'irregular',
    label: 'Irregular',
    tagline: 'Subjects across sections',
    description: 'You take subjects from different sections or year levels, so gaps in your week are normal.',
    tip: 'Irregular loads mix sections. Use + Add class for subjects outside your block.',
    icon: Icons.alt_route_rounded,
  ),
  shiftee(
    key: 'shiftee',
    label: 'Shiftee',
    tagline: 'Credited + new subjects',
    description: 'You shifted programs, so your load mixes credited subjects with new ones.',
    tip: 'Credited subjects can sit beside new ones. Add any missing class with +.',
    icon: Icons.swap_horiz_rounded,
  );

  const StudentType({
    required this.key,
    required this.label,
    required this.tagline,
    required this.description,
    required this.tip,
    required this.icon,
  });

  final String key;
  final String label;
  final String tagline;
  final String description;
  final String tip;
  final IconData icon;

  /// Irregular and shiftee students routinely need to add a subject that is
  /// not part of a block section, so the shortcut is surfaced for them.
  bool get needsManualAdds => this != StudentType.regular;

  Color get color => switch (this) {
    StudentType.regular => AppPalette.electricBlue,
    StudentType.irregular => AppPalette.vibrantYellow,
    StudentType.shiftee => AppPalette.emeraldGreen,
  };

  static StudentType? tryParse(String? raw) {
    final value = raw?.trim().toLowerCase();
    if (value == null || value.isEmpty) return null;
    for (final type in values) {
      if (type.key == value) return type;
    }
    return null;
  }
}
