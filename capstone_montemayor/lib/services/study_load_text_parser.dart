import 'dart:math' as math;

import '../models/class_session.dart';
import 'day_code_parser.dart';
import 'positioned_text_line.dart';

/// Result of turning positioned text into [ClassSession] entries.
class StudyLoadParseResult {
  final List<ClassSession> sessions;

  /// True when a table header was found and columns were reconstructed.
  final bool usedTableLayout;

  /// Human readable note when nothing could be recognised.
  final String? warning;

  const StudyLoadParseResult({
    required this.sessions,
    required this.usedTableLayout,
    this.warning,
  });
}

/// Rebuilds a study-load table from positioned text.
///
/// Works with words from a PDF text layer and with OCR elements: both are
/// grouped into visual rows, split into columns using the header row, and then
/// parsed into schedule slots.
class StudyLoadTextParser {
  static StudyLoadParseResult parse(
    List<PositionedTextLine> fragments, {
    DateTime? now,
  }) {
    final stamp = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final pages = <int, List<PositionedTextLine>>{};
    for (final fragment in fragments) {
      if (fragment.text.trim().isEmpty) continue;
      pages
          .putIfAbsent(fragment.pageIndex, () => <PositionedTextLine>[])
          .add(fragment);
    }

    final sessions = <ClassSession>[];
    var usedTableLayout = false;
    var sequence = 0;

    final pageNumbers = pages.keys.toList()..sort();
    for (final page in pageNumbers) {
      var rows = _buildRows(pages[page]!);
      var header = _findHeader(rows);

      // PDF coordinates can be bottom-up while OCR coordinates are top-down.
      // If the header ends up in the lower half, flip the row order.
      if (header != null) {
        final headerIndex = rows.indexOf(header);
        if (headerIndex > rows.length ~/ 2) {
          rows = rows.reversed.toList();
          header = _findHeader(rows);
        }
      }

      var records = header == null
          ? _parsePlainRows(rows)
          : _parseTableRows(rows, header);
      if (header != null && records.isNotEmpty) {
        usedTableLayout = true;
      } else if (records.isEmpty) {
        // OCR sometimes loses the column boundaries. Retry the same rows as
        // plain text so a readable study load is not thrown away.
        records = _parsePlainRows(rows);
      }

      for (final record in records) {
        final recordSessions = record.toSessions(stamp, sequence);
        sessions.addAll(recordSessions);
        sequence += recordSessions.length;
      }
    }

    final unique = _dedupe(sessions);
    return StudyLoadParseResult(
      sessions: unique,
      usedTableLayout: usedTableLayout,
      warning: unique.isEmpty
          ? 'No class rows were recognised. Try a clearer copy of the study load.'
          : null,
    );
  }

  // ---------------------------------------------------------------------------
  // Row / column reconstruction
  // ---------------------------------------------------------------------------

  static List<_Row> _buildRows(List<PositionedTextLine> fragments) {
    final sorted = List<PositionedTextLine>.from(fragments)
      ..sort((a, b) => a.centerY.compareTo(b.centerY));

    final rows = <_Row>[];
    for (final fragment in sorted) {
      _Row? target;
      for (final row in rows.reversed.take(4)) {
        final tolerance = math.min(row.height, fragment.height) * 0.55;
        if ((row.center - fragment.centerY).abs() <=
            math.max(tolerance, 1.5)) {
          target = row;
          break;
        }
      }
      if (target == null) {
        target = _Row();
        rows.add(target);
      }
      target.add(fragment);
    }

    rows.sort((a, b) => a.top.compareTo(b.top));
    return rows;
  }

  static _Row? _findHeader(List<_Row> rows) {
    for (final row in rows) {
      final text = _normalize(row.text);
      final hasSubject = text.contains('SUBJECT');
      final hasScheduleOrRoom =
          text.contains('SCHEDULE') || text.contains('ROOM');
      final hasUnitsOrTitle = text.contains('UNIT') ||
          text.contains('DESCRIPTIVE') ||
          text.contains('TITLE');
      if (hasSubject && hasScheduleOrRoom && hasUnitsOrTitle) return row;
    }
    for (final row in rows) {
      final text = _normalize(row.text);
      if (text.contains('SUBJECT') &&
          (text.contains('SCHEDULE') || text.contains('ROOM'))) {
        return row;
      }
    }
    return null;
  }

  static List<_Column> _columnsFrom(_Row header) {
    final positions = <String, double>{};
    for (final fragment in header.fragments) {
      final key = _columnKey(fragment.text);
      if (key == null) continue;
      final current = positions[key];
      if (current == null || fragment.left < current) {
        positions[key] = fragment.left;
      }
    }
    final columns = positions.entries
        .map((entry) => _Column(entry.key, entry.value))
        .toList()
      ..sort((a, b) => a.left.compareTo(b.left));
    return columns;
  }

  static String? _columnKey(String raw) {
    final text = _normalize(raw);
    if (text.isEmpty) return null;
    if (text.startsWith('SUBJECT')) return 'subject';
    if (text.startsWith('SECTION')) return 'section';
    if (text.startsWith('DESCRIPTIVE') ||
        text == 'TITLE' ||
        text.startsWith('COURSETITLE')) {
      return 'title';
    }
    if (text.startsWith('UNIT')) return 'units';
    if (text.startsWith('SCHEDULE') || text.startsWith('TIME')) return 'schedule';
    if (text.startsWith('ROOM')) return 'room';
    if (text.startsWith('INSTRUCTOR') ||
        text.startsWith('TEACHER') ||
        text.startsWith('FACULTY') ||
        text.startsWith('PROFESSOR')) {
      return 'instructor';
    }
    // Fee / summary columns are deliberately ignored. Because ROOM is the last
    // recognised column, anything to its right is filtered when the room cell
    // is read.
    return null;
  }

  static double _pagePad(List<_Row> rows) {
    var minX = double.infinity;
    var maxX = double.negativeInfinity;
    for (final row in rows) {
      for (final fragment in row.fragments) {
        minX = math.min(minX, fragment.left);
        maxX = math.max(maxX, fragment.right);
      }
    }
    if (!minX.isFinite || !maxX.isFinite || maxX <= minX) return 2;
    return ((maxX - minX) * 0.01).clamp(1.0, 12.0);
  }

  static _Column? _columnFor(
    PositionedTextLine fragment,
    List<_Column> columns,
    double pad,
  ) {
    if (columns.isEmpty) return null;
    final x = fragment.centerX;
    for (var i = 0; i < columns.length; i++) {
      final next = i + 1 < columns.length
          ? columns[i + 1].left - pad
          : double.infinity;
      if (x < next) return columns[i];
    }
    return columns.last;
  }

  /// Left edge of the first unrecognised header column to the right of the
  /// last recognised one (fee/summary columns such as LAB FEE, OTHERS or
  /// Tuition). Fragments at or beyond it are not part of the table data.
  static double _contentRightBound(_Row header, List<_Column> columns) {
    if (columns.isEmpty) return double.infinity;
    final lastLeft = columns.last.left;
    var bound = double.infinity;
    for (final fragment in header.fragments) {
      if (fragment.left <= lastLeft + 1) continue;
      if (_columnKey(fragment.text) != null) continue;
      bound = math.min(bound, fragment.left);
    }
    return bound;
  }

  static Map<String, String> _cellsFor(
    _Row row,
    List<_Column> columns,
    double pad,
    double rightBound,
  ) {
    final buckets = <String, List<PositionedTextLine>>{};
    for (final fragment in row.fragments) {
      if (fragment.left >= rightBound) continue;
      final column = _columnFor(fragment, columns, pad);
      if (column == null) continue;
      buckets
          .putIfAbsent(column.key, () => <PositionedTextLine>[])
          .add(fragment);
    }

    final cells = <String, String>{};
    for (final entry in buckets.entries) {
      final ordered = List<PositionedTextLine>.from(entry.value)
        ..sort((a, b) => a.left.compareTo(b.left));
      final text = ordered
          .map((fragment) => fragment.text.trim())
          .where((value) => value.isNotEmpty)
          .join(' ');
      if (text.isNotEmpty) cells[entry.key] = text;
    }
    return cells;
  }

  // ---------------------------------------------------------------------------
  // Table parsing
  // ---------------------------------------------------------------------------

  static List<_Record> _parseTableRows(List<_Row> rows, _Row header) {
    final columns = _columnsFrom(header);
    if (columns.length < 3) return _parsePlainRows(rows);

    final pad = _pagePad(rows);
    final rightBound = _contentRightBound(header, columns);
    final headerIndex = rows.indexOf(header);
    final records = <_Record>[];
    _Record? current;

    for (var i = headerIndex + 1; i < rows.length; i++) {
      final row = rows[i];
      if (_isFooter(row.text)) break;

      final cells = _cellsFor(row, columns, pad, rightBound);
      final subjectText = cells['subject'] ?? '';
      final sectionText = cells['section'] ?? '';
      final titleText = _cleanTitle(cells['title'] ?? '');
      final scheduleText = (cells['schedule'] ?? '').trim();
      final roomText = _roomFromCell(cells['room'] ?? '');

      final code = _extractCourseCode(subjectText) ??
          _extractCourseCode(sectionText) ??
          _extractCourseCode(titleText);

      if (code != null) {
        current = _Record(code: code, title: titleText);
        records.add(current);
        if (scheduleText.isNotEmpty) {
          current.addSchedule(scheduleText, roomText);
        } else if (roomText.isNotEmpty) {
          current.room = roomText;
        }
        continue;
      }

      if (current == null) continue;

      if (titleText.isNotEmpty && !_isNoiseText(titleText)) {
        current.title = _mergeText(current.title, titleText);
      }
      if (scheduleText.isNotEmpty) {
        current.addSchedule(scheduleText, roomText);
      } else if (roomText.isNotEmpty) {
        current.mergeRoom(roomText);
      }
    }

    return records.where((record) => record.slots.isNotEmpty).toList();
  }

  static List<_Record> _parsePlainRows(List<_Row> rows) {
    final records = <_Record>[];
    _Record? current;

    for (final row in rows) {
      final text = row.text.trim();
      if (text.isEmpty || _isFooter(text)) continue;

      final code = _extractCourseCode(text, anchored: true);
      if (code != null) {
        current = _Record(
          code: code,
          title: _titleFromPlainRow(text, code),
        );
        records.add(current);
        final schedule = _firstSchedule(text);
        if (schedule != null) {
          current.addSchedule(schedule, _lastRoomToken(text, code));
        }
        continue;
      }

      if (current == null) continue;

      final schedule = _firstSchedule(text);
      if (schedule != null) {
        current.addSchedule(schedule, _lastRoomToken(text, code));
      } else {
        final title = _cleanTitle(text);
        if (title.isNotEmpty && !_isNoiseText(title)) {
          current.title = _mergeText(current.title, title);
        }
      }
    }

    return records.where((record) => record.slots.isNotEmpty).toList();
  }

  // ---------------------------------------------------------------------------
  // Cell parsing
  // ---------------------------------------------------------------------------

  static final RegExp _courseCodePattern =
      RegExp(r'\b([A-Z]{2,8}\s?-?\s?\d{2,4}[A-Z]?)\b');
  static final RegExp _anchoredCourseCodePattern =
      RegExp(r'^\s*(?:\d+\s*[.)]\s*)?([A-Z]{2,8}\s?-?\s?\d{2,4}[A-Z]?)\b');
  static final RegExp _schedulePattern = RegExp(
    r'((?:[A-Za-z]{1,5}\s*[/,]\s*)*[A-Za-z]{1,5})?\s*'
    r'(\d{1,2})(?::(\d{2}))?\s*(AM|PM)?\s*[-–—]\s*'
    r'(\d{1,2})(?::(\d{2}))?\s*(AM|PM)?',
    caseSensitive: false,
  );
  static final RegExp _roomTokenPattern =
      RegExp(r'^[A-Za-z0-9][A-Za-z0-9-]*$');
  static final RegExp _roomDigitPattern = RegExp(r'\d');
  static const Set<String> _roomWords = {
    'ONLINE',
    'TBA',
    'CASEROOM',
    'GYM',
    'LAB',
    'ROOM',
    'COURT',
    'AUDITORIUM',
    'LIBRARY',
    'AVR',
    'FIELD',
    'STUDIO',
    'COVERED',
    'GYMNASIUM',
    'GROUND',
    'HALL',
    'OFFICE',
  };

  /// Day prefixes that can be mistaken for a course code when a plain-text
  /// row starts with a schedule ("TH 10:30 AM - 12:00 PM").
  static const Set<String> _dayCodeWords = {
    'M',
    'T',
    'W',
    'TH',
    'F',
    'S',
    'SU',
    'MW',
    'MWF',
    'TTH',
    'TF',
    'WS',
    'MTH',
    'WF',
    'MTWTH',
    'MTWTHF',
    'TTHS',
    'MWTH',
    'SAT',
    'SUN',
    'MON',
    'TUE',
    'WED',
    'THU',
    'FRI',
  };

  static String? _extractCourseCode(String raw, {bool anchored = false}) {
    final upper = raw.toUpperCase();
    final match = (anchored ? _anchoredCourseCodePattern : _courseCodePattern)
        .firstMatch(upper);
    if (match == null) return null;
    final rawCode = match.group(1)!;
    // "TH 10" at the start of a plain-text row is a day plus a time, not a
    // subject code. Real codes with a space ("CSIT 327") are unaffected.
    if (anchored && rawCode.contains(RegExp(r'\s'))) {
      final letters = rawCode.replaceAll(RegExp(r'[^A-Z]'), '');
      if (_dayCodeWords.contains(letters)) return null;
    }
    final code = rawCode.replaceAll(RegExp(r'[\s-]'), '');
    if (!RegExp(r'^[A-Z]{2,8}\d{2,4}[A-Z]?$').hasMatch(code)) return null;
    return code;
  }

  static String _cleanTitle(String raw) {
    return raw
        .replaceAll(RegExp(r'^[\s.,;:•·\-]+'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String _mergeText(String current, String next) {
    final a = current.trim();
    final b = next.trim();
    if (a.isEmpty) return b;
    if (b.isEmpty) return a;
    if (a.endsWith('-')) return '$a$b';
    return '$a $b';
  }

  static bool _isNoiseText(String text) {
    final normalized = _normalize(text);
    if (normalized.isEmpty) return true;
    return normalized.startsWith('TOTALUNITS') ||
        normalized.startsWith('ENGR') ||
        normalized.startsWith('NOTE') ||
        normalized.contains('DATEPRINTED') ||
        normalized.contains('UNIVERSITYREGISTRAR');
  }

  static bool _isFooter(String raw) {
    final text = _normalize(raw);
    if (text.startsWith('TOTALUNITS') ||
        text.contains('TOTALUNITSENROLLED') ||
        text.contains('DATEPRINTED') ||
        text.contains('UNIVERSITYREGISTRAR') ||
        text.startsWith('NOTE') ||
        text.contains('MAXALLOWABLEUNITS')) {
      return true;
    }
    // "Engr." is the registrar's title on the footer, but ENGR 101 is also a
    // valid course code. Only stop when the row is not a course row.
    return text.startsWith('ENGR') && _extractCourseCode(raw) == null;
  }

  static String? _firstSchedule(String raw) {
    for (final match in _schedulePattern.allMatches(raw)) {
      if (_parseScheduleMatch(match) != null) {
        return raw.substring(match.start, match.end).trim();
      }
    }
    return null;
  }

  static List<_Slot> _parseSchedule(String raw) {
    final slots = <_Slot>[];
    for (final match in _schedulePattern.allMatches(raw)) {
      final parsed = _parseScheduleMatch(match);
      if (parsed == null) continue;
      slots.addAll(parsed);
    }
    return slots;
  }

  static List<_Slot>? _parseScheduleMatch(RegExpMatch match) {
    final days = DayCodeParser.parse(match.group(1) ?? '');
    if (days.isEmpty) return null;

    final startHour = int.parse(match.group(2)!);
    final startMinute = int.tryParse(match.group(3) ?? '') ?? 0;
    final endHour = int.parse(match.group(5)!);
    final endMinute = int.tryParse(match.group(6) ?? '') ?? 0;

    final startMarker = match.group(4)?.toUpperCase();
    final endMarker = match.group(7)?.toUpperCase();

    var startTotal = _toMinutes(
      startHour,
      startMinute,
      startMarker,
      otherMarker: endMarker,
    );
    var endTotal = _toMinutes(
      endHour,
      endMinute,
      endMarker,
      otherMarker: startMarker,
    );

    // "11:00 AM - 12:30" (no marker on the end) and similar cases.
    if (endTotal <= startTotal && endHour <= 12) {
      final adjusted = endTotal + 12 * 60;
      if (adjusted > startTotal) endTotal = adjusted;
    }
    if (endTotal <= startTotal) return null;

    final slots = <_Slot>[];
    for (final day in days) {
      slots.add(
        _Slot(
          day: day,
          startHour: startTotal ~/ 60,
          startMinute: startTotal % 60,
          endHour: endTotal ~/ 60,
          endMinute: endTotal % 60,
        ),
      );
    }
    return slots;
  }

  static int _toMinutes(
    int hour,
    int minute,
    String? marker, {
    String? otherMarker,
  }) {
    var h = hour;
    final current = marker?.toUpperCase();
    if (current == 'AM') {
      if (h == 12) h = 0;
    } else if (current == 'PM') {
      if (h != 12) h += 12;
    } else {
      final other = otherMarker?.toUpperCase();
      if (other == 'PM') {
        if (h < 12) h += 12;
      } else if (other == 'AM') {
        if (h == 12) h = 0;
      } else if (h >= 1 && h <= 6) {
        // No AM/PM anywhere: 1:00-6:00 on a study load means the afternoon.
        h += 12;
      }
    }
    return h * 60 + minute;
  }

  static String _roomFromCell(String raw) {
    final tokens = raw
        .split(RegExp(r'\s+'))
        .map((token) => token.trim())
        .where((token) => token.isNotEmpty)
        .toList();
    final parts = <String>[];

    for (var i = 0; i < tokens.length; i++) {
      final token = tokens[i];
      if (parts.isEmpty) {
        // Rooms are sometimes split into "NGE 102" by the text extractor.
        if (i + 1 < tokens.length &&
            RegExp(r'^[A-Za-z]{2,6}$').hasMatch(token) &&
            RegExp(r'^\d{1,4}[A-Za-z]?$').hasMatch(tokens[i + 1])) {
          parts.add('$token${tokens[i + 1]}');
          i++;
          continue;
        }
        if (_isRoomToken(token)) parts.add(token);
        continue;
      }

      // Once a room has started, only clearly room-like tokens may follow.
      // This keeps fee/summary text ("PRE-FINAL", "TUITION") out of the room.
      if (!_isRoomToken(token) || !_isRoomContinuation(token)) break;
      parts.add(token);
    }
    return _joinRoomParts(parts);
  }

  static String _lastRoomToken(String raw, String? code) {
    final tokens = raw.split(RegExp(r'\s+'));
    for (final token in tokens.reversed) {
      if (!_isRoomToken(token)) continue;
      final clean = token.replaceAll(RegExp(r'[^A-Za-z0-9-]'), '');
      if (code != null && clean.toUpperCase() == code) continue;
      return clean;
    }
    return '';
  }

  static bool _isRoomToken(String token) {
    final clean = token.trim();
    if (clean.isEmpty || clean.length < 3) return false;
    if (!_roomTokenPattern.hasMatch(clean)) return false;
    final upper = clean.toUpperCase();
    if (_roomWords.contains(upper)) return true;
    if (_roomDigitPattern.hasMatch(upper)) return true;
    return upper.contains('-');
  }

  static bool _isRoomContinuation(String token) {
    final upper = token.trim().toUpperCase();
    if (_roomWords.contains(upper)) return true;
    return _roomDigitPattern.hasMatch(upper);
  }

  static String _joinRoomParts(List<String> parts) {
    var result = '';
    for (final part in parts) {
      if (result.isEmpty) {
        result = part;
      } else if (result.endsWith('-')) {
        result = '$result$part';
      } else {
        result = '$result $part';
      }
    }
    return result.trim();
  }

  static String _titleFromPlainRow(String text, String code) {
    var value = text;
    final codeIndex = value.toUpperCase().indexOf(code);
    if (codeIndex >= 0) {
      value = value.substring(codeIndex + code.length);
    }
    final schedule = _firstSchedule(value);
    if (schedule != null) {
      value = value.replaceFirst(schedule, ' ');
    }
    value = value
        .replaceAll(RegExp(r'\b\d{1,2}:\d{2}\s*(?:AM|PM)?\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\b\d+\.\d+\b'), ' ')
        .replaceAll(RegExp(r'\b(?:AM|PM)\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\b[A-Z]{2,6}-?\d{2,4}[A-Z]?\b'), ' ');
    return _cleanTitle(value);
  }

  static String _normalize(String raw) =>
      raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  static List<ClassSession> _dedupe(List<ClassSession> sessions) {
    const dayOrder = {
      'Monday': 0,
      'Tuesday': 1,
      'Wednesday': 2,
      'Thursday': 3,
      'Friday': 4,
      'Saturday': 5,
      'Sunday': 6,
    };
    final seen = <String>{};
    final unique = <ClassSession>[];
    for (final session in sessions) {
      final key = '${session.courseCode}|${session.dayOfWeek}|'
          '${session.startTotalMinutes}|${session.endTotalMinutes}';
      if (seen.add(key)) unique.add(session);
    }
    unique.sort((a, b) {
      final dayCompare = (dayOrder[a.dayOfWeek] ?? 7)
          .compareTo(dayOrder[b.dayOfWeek] ?? 7);
      if (dayCompare != 0) return dayCompare;
      return a.startTotalMinutes.compareTo(b.startTotalMinutes);
    });
    return unique;
  }
}

// -----------------------------------------------------------------------------
// Internal models
// -----------------------------------------------------------------------------

class _Row {
  final List<PositionedTextLine> fragments = <PositionedTextLine>[];
  double top = double.infinity;
  double bottom = double.negativeInfinity;

  void add(PositionedTextLine fragment) {
    fragments.add(fragment);
    top = math.min(top, fragment.top);
    bottom = math.max(bottom, fragment.bottom);
  }

  double get height => math.max(bottom - top, 1);
  double get center => (top + bottom) / 2;

  String get text {
    final ordered = List<PositionedTextLine>.from(fragments)
      ..sort((a, b) => a.left.compareTo(b.left));
    return ordered
        .map((fragment) => fragment.text.trim())
        .where((value) => value.isNotEmpty)
        .join(' ');
  }
}

class _Column {
  final String key;
  final double left;

  const _Column(this.key, this.left);
}

class _Slot {
  final String day;
  final int startHour;
  final int startMinute;
  final int endHour;
  final int endMinute;

  const _Slot({
    required this.day,
    required this.startHour,
    required this.startMinute,
    required this.endHour,
    required this.endMinute,
  });
}

class _SlotDraft {
  final String schedule;
  String room;

  _SlotDraft({required this.schedule, required this.room});
}

class _Record {
  final String code;
  String title;
  String room = '';
  final List<_SlotDraft> slots = <_SlotDraft>[];

  _Record({required this.code, required this.title});

  void addSchedule(String schedule, String roomText) {
    slots.add(_SlotDraft(schedule: schedule, room: roomText));
    if (room.isEmpty && roomText.isNotEmpty) room = roomText;
  }

  void mergeRoom(String text) {
    if (text.isEmpty) return;
    if (slots.isNotEmpty) {
      final slot = slots.last;
      slot.room = _mergeRoomText(slot.room, text);
    } else {
      room = _mergeRoomText(room, text);
    }
  }

  List<ClassSession> toSessions(int stamp, int startSequence) {
    final sessions = <ClassSession>[];
    for (final slot in slots) {
      for (final parsed in StudyLoadTextParser._parseSchedule(slot.schedule)) {
        final room = slot.room.trim().isEmpty ? this.room : slot.room;
        sessions.add(
          ClassSession(
            id: 'imported_${stamp}_${startSequence + sessions.length}',
            courseCode: code,
            courseTitle: title.trim().isEmpty ? code : title.trim(),
            dayOfWeek: parsed.day,
            startHour: parsed.startHour,
            startMinute: parsed.startMinute,
            endHour: parsed.endHour,
            endMinute: parsed.endMinute,
            room: room.trim().isEmpty ? 'TBA' : room.trim(),
            instructor: 'TBA',
          ),
        );
      }
    }
    return sessions;
  }

  static String _mergeRoomText(String current, String next) {
    final a = current.trim();
    final b = next.trim();
    if (a.isEmpty) return b;
    if (b.isEmpty) return a;
    if (a.endsWith('-')) return '$a$b';
    if (a.toUpperCase() == b.toUpperCase()) return a;
    return '$a $b';
  }
}
