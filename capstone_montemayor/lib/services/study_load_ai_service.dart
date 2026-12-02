import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../models/class_session.dart';

class StudyLoadAiException implements Exception {
  final String message;
  const StudyLoadAiException(this.message);

  @override
  String toString() => message;
}

/// Uses Gemini Vision REST API to extract class sessions from a student's
/// study load photo or screenshot.
class StudyLoadAiService {
  static const String _model = 'gemini-2.5-flash';
  static const Duration _timeout = Duration(seconds: 35);

  static const Map<String, String> _dayAliases = {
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

  final http.Client? httpClient;

  StudyLoadAiService({this.httpClient});

  static String inferMimeType(String filename) {
    final lower = filename.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.heic')) return 'image/heic';
    return 'image/jpeg';
  }

  Future<List<ClassSession>> extractScheduleFromImage({
    required Uint8List imageBytes,
    required String mimeType,
    required String apiKey,
  }) async {
    final cleanKey = apiKey.trim();
    if (cleanKey.isEmpty) {
      throw const StudyLoadAiException(
        'Please enter your Gemini API key first.',
      );
    }

    final uri = Uri.https(
      'generativelanguage.googleapis.com',
      '/v1beta/models/$_model:generateContent',
      {'key': cleanKey},
    );

    const prompt = '''
Extract the student's class schedule from this study load image.
Return ONLY a JSON array of objects. Each object must have:
- "courseCode": string (e.g. "CSIT321")
- "courseTitle": string (e.g. "Application Development")
- "days": array of full weekday names from ["Monday","Tuesday","Wednesday","Thursday","Friday","Saturday","Sunday"]. Expand combined codes like MWF -> ["Monday","Wednesday","Friday"] and TTh -> ["Tuesday","Thursday"].
- "startHour": integer 0-23 (24-hour format)
- "startMinute": integer 0-59
- "endHour": integer 0-23 (24-hour format)
- "endMinute": integer 0-59
- "room": string (use "Online" if online, or "TBA" if not shown)
- "instructor": string (use "TBA" if not shown)

If a subject has different times on different days (like Lec vs Lab), output separate objects for each schedule slot.
If no classes are readable, return [].
''';

    final payload = {
      'contents': [
        {
          'parts': [
            {'text': prompt},
            {
              'inline_data': {
                'mime_type': mimeType,
                'data': base64Encode(imageBytes),
              },
            },
          ],
        },
      ],
      'generationConfig': {
        'responseMimeType': 'application/json',
        'temperature': 0.1,
      },
    };

    final client = httpClient ?? http.Client();
    final ownsClient = httpClient == null;

    try {
      final response = await client
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: json.encode(payload),
          )
          .timeout(_timeout);

      if (response.statusCode == 400 ||
          response.statusCode == 401 ||
          response.statusCode == 403) {
        throw const StudyLoadAiException(
          'Invalid or unauthorized Gemini API key. Check your key and try again.',
        );
      }
      if (response.statusCode == 429) {
        throw const StudyLoadAiException(
          'Gemini rate limit reached. Wait a moment and try again.',
        );
      }
      if (response.statusCode >= 400) {
        throw StudyLoadAiException(
          'Gemini API error (HTTP ${response.statusCode}). Please try again.',
        );
      }

      final decoded = json.decode(response.body);
      final candidates = decoded['candidates'] as List?;
      if (candidates == null || candidates.isEmpty) {
        throw const StudyLoadAiException(
          'AI returned an empty response. Try a clearer photo of your study load.',
        );
      }

      final parts = candidates.first['content']?['parts'] as List?;
      final text = parts?.first?['text']?.toString() ?? '';
      if (text.trim().isEmpty) {
        throw const StudyLoadAiException(
          'Could not read any schedule text from that image.',
        );
      }

      final sessions = parseAiScheduleJson(text);
      if (sessions.isEmpty) {
        throw const StudyLoadAiException(
          'No class sessions were detected. Crop closer to the schedule table and retry.',
        );
      }
      return sessions;
    } on StudyLoadAiException {
      rethrow;
    } catch (e) {
      throw StudyLoadAiException('Failed to scan study load: $e');
    } finally {
      if (ownsClient) {
        client.close();
      }
    }
  }

  /// Parses raw JSON text returned by Gemini into [ClassSession] entries.
  static List<ClassSession> parseAiScheduleJson(String rawText) {
    var cleaned = rawText.trim();
    if (cleaned.startsWith('```')) {
      cleaned = cleaned
          .replaceFirst(RegExp(r'^```(?:json)?\s*'), '')
          .replaceFirst(RegExp(r'\s*```$'), '')
          .trim();
    }

    final dynamic decoded = json.decode(cleaned);
    final List<dynamic> items;
    if (decoded is List) {
      items = decoded;
    } else if (decoded is Map && decoded['classes'] is List) {
      items = decoded['classes'] as List;
    } else {
      return [];
    }

    final result = <ClassSession>[];
    final stamp = DateTime.now().millisecondsSinceEpoch;

    for (var i = 0; i < items.length; i++) {
      final raw = items[i];
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);

      final days = _extractDays(map['days'] ?? map['dayOfWeek']);
      if (days.isEmpty) continue;

      for (final day in days) {
        final sessionMap = <String, dynamic>{
          ...map,
          'dayOfWeek': day,
        };
        result.add(
          ClassSession.fromMap('ai_${stamp}_${i}_${day.toLowerCase()}', sessionMap),
        );
      }
    }

    return result;
  }

  static List<String> _extractDays(dynamic rawDays) {
    final normalized = <String>[];

    void addToken(String token) {
      final clean = token.trim().toLowerCase();
      final mapped = _dayAliases[clean];
      if (mapped != null && !normalized.contains(mapped)) {
        normalized.add(mapped);
      }
    }

    void parseDayString(String value) {
      final beforeCount = normalized.length;
      final parts = value.split(RegExp(r'[,/\s]+'));
      for (final p in parts) {
        addToken(p);
      }
      if (normalized.length == beforeCount) {
        // Handle compact codes like "MWF" or "TTH"
        final upper = value.trim().toUpperCase();
        var idx = 0;
        while (idx < upper.length) {
          if (idx + 1 < upper.length && upper.substring(idx, idx + 2) == 'TH') {
            addToken('TH');
            idx += 2;
          } else if (idx + 1 < upper.length &&
              upper.substring(idx, idx + 2) == 'SU') {
            addToken('SU');
            idx += 2;
          } else {
            addToken(upper[idx]);
            idx += 1;
          }
        }
      }
    }

    if (rawDays is List) {
      for (final item in rawDays) {
        parseDayString(item.toString());
      }
      return normalized;
    }

    if (rawDays is String) {
      parseDayString(rawDays);
    }

    return normalized;
  }
}
