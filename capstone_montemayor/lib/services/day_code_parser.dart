/// Expands the day codes used on Philippine study loads ("MWF", "TTh", "M",
/// "TH", ...) into full weekday names understood by [ClassSession].
class DayCodeParser {
  static const Map<String, String> _aliases = {
    'm': 'Monday',
    'mon': 'Monday',
    'monday': 'Monday',
    't': 'Tuesday',
    'tue': 'Tuesday',
    'tues': 'Tuesday',
    'tuesday': 'Tuesday',
    'w': 'Wednesday',
    'wed': 'Wednesday',
    'wednesday': 'Wednesday',
    'th': 'Thursday',
    'thu': 'Thursday',
    'thur': 'Thursday',
    'thurs': 'Thursday',
    'thursday': 'Thursday',
    'f': 'Friday',
    'fri': 'Friday',
    'friday': 'Friday',
    's': 'Saturday',
    'sat': 'Saturday',
    'saturday': 'Saturday',
    'su': 'Sunday',
    'sun': 'Sunday',
    'sunday': 'Sunday',
  };

  /// Parses a single day token or a compact code such as "MWF" / "TTh".
  static List<String> parse(String raw) {
    final days = <String>[];
    final cleaned = raw.trim();
    if (cleaned.isEmpty) return days;

    void add(String token) {
      final day = _aliases[token.trim().toLowerCase()];
      if (day != null && !days.contains(day)) days.add(day);
    }

    // Try the simple case first: separated tokens like "M, W, F" or "Monday".
    for (final part in cleaned.split(RegExp(r'[,/\s]+'))) {
      add(part);
    }
    if (days.isNotEmpty) return days;

    // Compact codes: MWF, TTh, MTh, Su, TH.
    final upper = cleaned.toUpperCase().replaceAll(RegExp(r'[^A-Z]'), '');
    var index = 0;
    while (index < upper.length) {
      final two = index + 1 < upper.length
          ? upper.substring(index, index + 2)
          : '';
      if (two == 'TH' || two == 'SU') {
        add(two);
        index += 2;
      } else {
        add(upper[index]);
        index += 1;
      }
    }
    return days;
  }

  /// Parses either a list of day values or a single string.
  static List<String> parseAll(dynamic raw) {
    final days = <String>[];
    void addAll(Iterable<String> parsed) {
      for (final day in parsed) {
        if (!days.contains(day)) days.add(day);
      }
    }

    if (raw is List) {
      for (final item in raw) {
        addAll(parse(item.toString()));
      }
      return days;
    }
    if (raw is String) {
      addAll(parse(raw));
    }
    return days;
  }
}
