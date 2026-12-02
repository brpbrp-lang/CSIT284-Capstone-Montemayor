import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../models/class_session.dart';
import 'day_code_parser.dart';

class StudyLoadAiException implements Exception {
  final String message;
  const StudyLoadAiException(this.message);

  @override
  String toString() => message;
}

/// Uses Gemini Vision REST API to extract class sessions from a student's
/// study load photo or screenshot.
class StudyLoadAiService {
  /// Preferred model. Google retires models over time, so the service falls
  /// back to any model the API key actually has access to when this one 404s.
  static const String _model = 'gemini-2.5-flash';
  static const List<String> _fallbackModels = [
    'gemini-2.5-flash',
    'gemini-2.0-flash',
    'gemini-flash-latest',
    'gemini-2.5-flash-lite',
    'gemini-1.5-flash',
  ];
  static const String _host = 'generativelanguage.googleapis.com';
  static const Duration _timeout = Duration(seconds: 35);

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
      late http.Response response;
      String? apiErrorMessage;
      final triedModels = <String>[];
      var model = _model;

      // Try the preferred model first, then fall back to whatever this API key
      // can actually use. A 404 almost always means the model name is retired
      // or unavailable for the key, not that the key itself is invalid.
      for (var attempt = 0; attempt < 2; attempt++) {
        triedModels.add(model);
        response = await client
            .post(
              Uri.https(_host, '/v1beta/models/$model:generateContent', {
                'key': cleanKey,
              }),
              headers: {'Content-Type': 'application/json'},
              body: json.encode(payload),
            )
            .timeout(_timeout);

        if (response.statusCode != 404) break;

        apiErrorMessage = _apiErrorMessage(response.body);
        final nextModel = await _pickAvailableModel(
          apiKey: cleanKey,
          client: client,
          alreadyTried: triedModels,
        );
        if (nextModel == null) break;
        model = nextModel;
      }

      final status = response.statusCode;
      if (status >= 400 && status != 404) {
        apiErrorMessage = _apiErrorMessage(response.body) ?? apiErrorMessage;
      }
      if (status == 400 || status == 401 || status == 403) {
        throw StudyLoadAiException(
          apiErrorMessage ??
              'Invalid or unauthorized Gemini API key. Check your key and try again.',
        );
      }
      if (status == 404) {
        throw StudyLoadAiException(
          'Gemini model unavailable (HTTP 404). '
          '${apiErrorMessage ?? 'The API key may not have access to any Gemini image model.'}'
          ' Tried: ${triedModels.join(', ')}.',
        );
      }
      if (status == 429) {
        throw const StudyLoadAiException(
          'Gemini rate limit reached. Wait a moment and try again.',
        );
      }
      if (status >= 400) {
        throw StudyLoadAiException(
          'Gemini API error (HTTP $status). '
          '${apiErrorMessage ?? 'Please try again.'}',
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

  /// Pulls a human-readable message out of a Google API error response.
  static String? _apiErrorMessage(String body) {
    if (body.trim().isEmpty) return null;
    try {
      final decoded = json.decode(body);
      if (decoded is Map && decoded['error'] is Map) {
        final message = decoded['error']['message']?.toString().trim();
        if (message != null && message.isNotEmpty) return message;
      }
    } catch (_) {
      // Not JSON, fall through.
    }
    return null;
  }

  /// Asks the API which models the key can use for `generateContent` and
  /// returns the best remaining candidate, or null when none is available.
  static Future<String?> _pickAvailableModel({
    required String apiKey,
    required http.Client client,
    required List<String> alreadyTried,
  }) async {
    final available = <String>[];
    try {
      final uri = Uri.https(_host, '/v1beta/models', {
        'key': apiKey,
        'pageSize': '200',
      });
      final response = await client.get(uri).timeout(_timeout);
      if (response.statusCode < 400) {
        final decoded = json.decode(response.body);
        final models = decoded is Map ? decoded['models'] : null;
        if (models is List) {
          for (final raw in models) {
            if (raw is! Map) continue;
            final methods = raw['supportedGenerationMethods'];
            if (methods is List && !methods.contains('generateContent')) {
              continue;
            }
            final name = raw['name']?.toString() ?? '';
            final clean = name.startsWith('models/')
                ? name.substring('models/'.length)
                : name;
            if (clean.isNotEmpty && !available.contains(clean)) {
              available.add(clean);
            }
          }
        }
      }
    } catch (_) {
      // Listing failed (offline, restricted key, ...): fall back to guesses.
    }

    final fromApi = available
        .where((m) => !alreadyTried.contains(m))
        .toList();
    fromApi.sort(_compareModelPreference);
    final ordered = <String>[
      ...fromApi,
      ..._fallbackModels.where((m) => !alreadyTried.contains(m)),
    ];
    return ordered.isEmpty ? null : ordered.first;
  }

  /// Prefers multimodal "flash" models over lite/preview/experimental ones.
  static int _compareModelPreference(String a, String b) {
    int score(String name) {
      var value = 0;
      if (name.contains('flash')) value += 20;
      if (name.contains('2.5')) value += 8;
      if (name.contains('2.0')) value += 6;
      if (name.contains('lite')) value -= 5;
      if (name.contains('preview') || name.contains('exp')) value -= 4;
      if (name.contains('thinking')) value -= 3;
      if (name.contains('image') || name.contains('tts')) value -= 10;
      return value;
    }

    final diff = score(b) - score(a);
    return diff != 0 ? diff : a.compareTo(b);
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

      final days = DayCodeParser.parseAll(map['days'] ?? map['dayOfWeek']);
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
}
