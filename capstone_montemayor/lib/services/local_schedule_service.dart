import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/class_session.dart';
import '../models/student_type.dart';

/// Persists the user's personal imported schedule, student type and Gemini API
/// key locally.
class LocalScheduleService {
  static const String _scheduleKey = 'personal_schedule_v1';
  static const String _apiKeyPref = 'gemini_api_key_v1';
  static const String _studentTypeKey = 'student_type_v1';
  static const String _setupCompleteKey = 'setup_complete_v1';

  /// Optional build-time API key passed via `--dart-define=GEMINI_API_KEY=...`.
  static const String envGeminiApiKey = String.fromEnvironment(
    'GEMINI_API_KEY',
  );

  Future<List<ClassSession>?> loadSchedule() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_scheduleKey);
    if (raw == null || raw.trim().isEmpty) return null;

    try {
      final decoded = json.decode(raw);
      if (decoded is! List) return null;

      final sessions = <ClassSession>[];
      for (var i = 0; i < decoded.length; i++) {
        final item = decoded[i];
        if (item is Map) {
          final map = Map<String, dynamic>.from(item);
          final id = map['id']?.toString().trim();
          sessions.add(
            ClassSession.fromMap(
              (id == null || id.isEmpty) ? 'personal_$i' : id,
              map,
            ),
          );
        }
      }
      return sessions;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSchedule(List<ClassSession> classes) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = json.encode([
      for (final c in classes) {'id': c.id, ...c.toMap()},
    ]);
    await prefs.setString(_scheduleKey, encoded);
  }

  Future<void> clearSchedule() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_scheduleKey);
  }

  /// The student type picked during setup, or null if the user skipped it.
  Future<StudentType?> loadStudentType() async {
    final prefs = await SharedPreferences.getInstance();
    return StudentType.tryParse(prefs.getString(_studentTypeKey));
  }

  Future<void> saveStudentType(StudentType type) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_studentTypeKey, type.key);
  }

  /// True once setup has been completed or dismissed ("Set up later"). Kept
  /// separate from the schedule so an empty timetable does not re-open setup
  /// on every launch.
  Future<bool> isSetupComplete() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_setupCompleteKey) ?? false;
  }

  Future<void> markSetupComplete() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_setupCompleteKey, true);
  }

  /// Clears the setup answers without touching the saved schedule or API key.
  Future<void> clearSetup() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_studentTypeKey);
    await prefs.remove(_setupCompleteKey);
  }

  Future<String> loadApiKey() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_apiKeyPref)?.trim() ?? '';
    if (saved.isNotEmpty) return saved;
    return envGeminiApiKey.trim();
  }

  Future<void> saveApiKey(String apiKey) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      await prefs.remove(_apiKeyPref);
    } else {
      await prefs.setString(_apiKeyPref, trimmed);
    }
  }
}
