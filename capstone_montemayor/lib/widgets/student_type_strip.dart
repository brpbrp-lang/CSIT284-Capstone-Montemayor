import 'package:flutter/material.dart';

import '../models/student_type.dart';
import '../theme/subject_colors.dart';

/// A compact strip under the screen header showing the chosen student type and
/// the shortcut that type needs most.
class StudentTypeStrip extends StatelessWidget {
  final StudentType type;
  final VoidCallback? onEditSetup;
  final VoidCallback? onAddClass;

  const StudentTypeStrip({
    super.key,
    required this.type,
    this.onEditSetup,
    this.onAddClass,
  });

  @override
  Widget build(BuildContext context) {
    final showAdd = type.needsManualAdds && onAddClass != null;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onEditSetup,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          decoration: BoxDecoration(
            color: AppPalette.cardDark,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppPalette.borderSubtle),
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: type.color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(type.icon, size: 17, color: type.color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${type.label} · ${type.tagline}',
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
                      type.tip,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        height: 1.3,
                        color: AppPalette.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (showAdd) ...[
                const SizedBox(width: 6),
                TextButton.icon(
                  onPressed: onAddClass,
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Add'),
                  style: TextButton.styleFrom(
                    foregroundColor: type.color,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 34),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ] else if (onEditSetup != null) ...[
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: AppPalette.inkMuted,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
