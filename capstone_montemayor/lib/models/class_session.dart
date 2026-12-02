class ClassSession {
  final String id;
  final String courseCode;
  final String courseTitle;
  final String dayOfWeek; // "Monday" .. "Sunday"
  final int startHour; // 24-hour format (e.g., 13 = 1:00 PM)
  final int startMinute;
  final int endHour;
  final int endMinute;
  final String room;
  final String instructor;
  final bool isOverload; // True if student added an overload/extra subject
  final String? statusNote; // Teacher announcements (e.g. room change, online)

  const ClassSession({
    required this.id,
    required this.courseCode,
    required this.courseTitle,
    required this.dayOfWeek,
    required this.startHour,
    required this.startMinute,
    required this.endHour,
    required this.endMinute,
    required this.room,
    required this.instructor,
    this.isOverload = false,
    this.statusNote,
  });

  /// Formats 24-hour ints into readable time like "9:00 AM - 10:30 AM".
  String get formattedTime {
    String fmt(int h, int m) {
      final safeH = h.clamp(0, 23);
      final safeM = m.clamp(0, 59);
      final period = safeH >= 12 ? 'PM' : 'AM';
      final hour12 = safeH % 12 == 0 ? 12 : safeH % 12;
      final minStr = safeM.toString().padLeft(2, '0');
      return '$hour12:$minStr $period';
    }

    return '${fmt(startHour, startMinute)} - ${fmt(endHour, endMinute)}';
  }

  /// Helper values used for sorting classes and checking if a class is "Ongoing".
  int get startTotalMinutes => startHour * 60 + startMinute;
  int get endTotalMinutes => endHour * 60 + endMinute;

  /// Duration in minutes, clamped cleanly to avoid negative/absurd values.
  int get durationMinutes => (endTotalMinutes - startTotalMinutes).clamp(0, 600);

  /// Human-readable duration label such as "3h" or "1h 30m".
  String get formattedDuration {
    final mins = durationMinutes;
    if (mins >= 60) {
      final h = mins ~/ 60;
      final m = mins % 60;
      return m == 0 ? '${h}h' : '${h}h ${m}m';
    }
    return '$mins min';
  }

  /// True when [statusNote] has non-whitespace content.
  bool get hasStatusNote => statusNote != null && statusNote!.trim().isNotEmpty;

  ClassSession copyWith({
    String? id,
    String? courseCode,
    String? courseTitle,
    String? dayOfWeek,
    int? startHour,
    int? startMinute,
    int? endHour,
    int? endMinute,
    String? room,
    String? instructor,
    bool? isOverload,
    String? statusNote,
  }) {
    return ClassSession(
      id: id ?? this.id,
      courseCode: courseCode ?? this.courseCode,
      courseTitle: courseTitle ?? this.courseTitle,
      dayOfWeek: dayOfWeek ?? this.dayOfWeek,
      startHour: startHour ?? this.startHour,
      startMinute: startMinute ?? this.startMinute,
      endHour: endHour ?? this.endHour,
      endMinute: endMinute ?? this.endMinute,
      room: room ?? this.room,
      instructor: instructor ?? this.instructor,
      isOverload: isOverload ?? this.isOverload,
      statusNote: statusNote ?? this.statusNote,
    );
  }

  /// Converts a Firebase Realtime Database entry into a [ClassSession] object.
  factory ClassSession.fromMap(String id, Map<String, dynamic> map) {
    int parseBoundedInt(dynamic raw, int fallback, int min, int max) {
      int? parsed;
      if (raw is num) {
        parsed = raw.toInt();
      } else if (raw is String) {
        parsed = int.tryParse(raw.trim());
      }
      return (parsed ?? fallback).clamp(min, max);
    }

    String parseString(dynamic raw, String fallback) {
      final text = raw?.toString().trim() ?? '';
      return text.isEmpty ? fallback : text;
    }

    final rawNote = map['statusNote']?.toString().trim();

    return ClassSession(
      id: id,
      courseCode: parseString(map['courseCode'], ''),
      courseTitle: parseString(map['courseTitle'], 'Untitled Class'),
      dayOfWeek: parseString(map['dayOfWeek'], 'Monday'),
      startHour: parseBoundedInt(map['startHour'], 8, 0, 23),
      startMinute: parseBoundedInt(map['startMinute'], 0, 0, 59),
      endHour: parseBoundedInt(map['endHour'], 9, 0, 23),
      endMinute: parseBoundedInt(map['endMinute'], 0, 0, 59),
      room: parseString(map['room'], 'TBA'),
      instructor: parseString(map['instructor'], 'TBA'),
      isOverload: map['isOverload'] == true,
      statusNote: (rawNote == null || rawNote.isEmpty) ? null : rawNote,
    );
  }

  /// Converts a [ClassSession] object into a Map for Firebase upload.
  Map<String, dynamic> toMap() => {
        'courseCode': courseCode,
        'courseTitle': courseTitle,
        'dayOfWeek': dayOfWeek,
        'startHour': startHour,
        'startMinute': startMinute,
        'endHour': endHour,
        'endMinute': endMinute,
        'room': room,
        'instructor': instructor,
        'isOverload': isOverload,
        if (hasStatusNote) 'statusNote': statusNote!.trim(),
      };
}
