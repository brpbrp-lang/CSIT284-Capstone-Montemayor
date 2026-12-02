import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:capstone_montemayor/data/dummy_data.dart';
import 'package:capstone_montemayor/main.dart';
import 'package:capstone_montemayor/models/class_session.dart';
import 'package:capstone_montemayor/screens/today_screen.dart';
import 'package:capstone_montemayor/screens/weekly_screen.dart';
import 'package:capstone_montemayor/services/local_schedule_service.dart';
import 'package:capstone_montemayor/services/notification_service.dart';
import 'package:capstone_montemayor/services/study_load_ai_service.dart';
import 'package:capstone_montemayor/theme/subject_colors.dart';
import 'package:capstone_montemayor/widgets/class_details_sheet.dart';

void main() {
  testWidgets(
    'TimetableApp displays BSIT 3 - G1 navigation and switches to Schedule',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const TimetableApp(
          initialClasses: kDummySchedule,
          enableNotifications: false,
        ),
      );
      await tester.pump();

      expect(find.text('BSIT 3 - G1'), findsWidgets);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Schedule'), findsWidgets);

      await tester.tap(find.text('Schedule').last);
      await tester.pumpAndSettle();

      expect(find.text('Weekly Overview'), findsOneWidget);
    },
  );

  testWidgets(
    'HomeShell seeds Firebase when schedule node is null',
    (WidgetTester tester) async {
      var putCalled = false;
      final mockClient = MockClient((request) async {
        if (request.method == 'GET') {
          return http.Response('null', 200);
        }
        if (request.method == 'PUT') {
          putCalled = true;
          final body = json.decode(request.body) as Map<String, dynamic>;
          expect(body.length, kDummySchedule.length);
          return http.Response(request.body, 200);
        }
        return http.Response('Method not allowed', 405);
      });

      await tester.pumpWidget(
        TimetableApp(
          httpClient: mockClient,
          enableNotifications: false,
        ),
      );
      await tester.pumpAndSettle();

      expect(putCalled, isTrue);
      expect(find.text('Daily Goal'), findsOneWidget);
    },
  );

  testWidgets(
    'HomeShell shows retry and offline fallback on HTTP error',
    (WidgetTester tester) async {
      final mockClient = MockClient(
        (_) async => http.Response('Server Error', 500),
      );

      await tester.pumpWidget(
        TimetableApp(
          httpClient: mockClient,
          enableNotifications: false,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Use Offline Schedule'), findsOneWidget);

      await tester.tap(find.text('Use Offline Schedule'));
      await tester.pumpAndSettle();

      expect(find.text('Daily Goal'), findsOneWidget);
    },
  );

  testWidgets(
    'TodayScreen tracks live ongoing class, end-minute transition, and search',
    (WidgetTester tester) async {
      // Monday, Nov 23, 2026 at 11:00 AM (during CSIT321 10:30 AM - 1:30 PM)
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TodayScreen(
              allClasses: kDummySchedule,
              nowProvider: () => DateTime(2026, 11, 23, 11, 0),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Remaining · CSIT321'), findsOneWidget);
      expect(find.text('ONGOING'), findsOneWidget);
      expect(find.text('UPCOMING'), findsOneWidget);

      // Search filters to RIZAL031
      await tester.enterText(find.byType(TextField), 'Rizal');
      await tester.pump();

      expect(find.text('Life and Works of Rizal'), findsOneWidget);
      expect(find.text('Application Development'), findsNothing);

      // At exact end minute (1:30 PM), CSIT321 should be DONE, focus moves to RIZAL031
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TodayScreen(
              allClasses: kDummySchedule,
              nowProvider: () => DateTime(2026, 11, 23, 13, 30),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Starts in · RIZAL031'), findsOneWidget);
    },
  );

  testWidgets(
    'WeeklyScreen filters classes case-insensitively and omits cls counts',
    (WidgetTester tester) async {
      const lowercaseDayClasses = [
        ClassSession(
          id: 'mon_lower',
          courseCode: 'CSIT321',
          courseTitle: 'Application Development',
          dayOfWeek: 'monday',
          startHour: 10,
          startMinute: 30,
          endHour: 12,
          endMinute: 0,
          room: 'NGE204',
          instructor: 'CIT-U Faculty',
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WeeklyScreen(
              allClasses: lowercaseDayClasses,
              nowProvider: () => DateTime(2026, 11, 23, 9, 0), // Monday
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Application Development'), findsOneWidget);
      expect(find.text('1h 30m'), findsOneWidget);
      expect(find.textContaining('cls'), findsNothing);
      expect(find.text('1 class'), findsNothing);
    },
  );

  test('ClassSession serializes to/from Map and formats 12-hour time', () {
    const session = ClassSession(
      id: 'test_1',
      courseCode: 'IT317',
      courseTitle: 'Project Management',
      dayOfWeek: 'Tuesday',
      startHour: 13,
      startMinute: 0,
      endHour: 15,
      endMinute: 5,
      room: 'GLE202',
      instructor: 'CIT-U Faculty',
    );

    expect(session.formattedTime, '1:00 PM - 3:05 PM');
    final roundTrip = ClassSession.fromMap('test_1', session.toMap());
    expect(roundTrip.courseCode, 'IT317');
    expect(roundTrip.startTotalMinutes, 780);
    expect(roundTrip.endTotalMinutes, 905);
  });

  testWidgets(
    'TodayScreen and WeeklyScreen render without overflow on 320px width',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const TimetableApp(
          initialClasses: kDummySchedule,
          enableNotifications: false,
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Schedule').last);
      await tester.pumpAndSettle();

      expect(find.text('Weekly Overview'), findsOneWidget);
    },
  );

  test('ClassSession.fromMap sanitizes malformed Firebase payloads', () {
    final parsed = ClassSession.fromMap('bad_1', {
      'courseCode': 101,
      'courseTitle': '   ',
      'dayOfWeek': '  Friday ',
      'startHour': '25',
      'startMinute': -10,
      'endHour': 13,
      'endMinute': 75,
      'room': '',
      'instructor': null,
      'isOverload': null,
      'statusNote': '   ',
    });

    expect(parsed.courseCode, '101');
    expect(parsed.courseTitle, 'Untitled Class');
    expect(parsed.dayOfWeek, 'Friday');
    expect(parsed.startHour, 23);
    expect(parsed.startMinute, 0);
    expect(parsed.endHour, 13);
    expect(parsed.endMinute, 59);
    expect(parsed.room, 'TBA');
    expect(parsed.instructor, 'TBA');
    expect(parsed.isOverload, isFalse);
    expect(parsed.statusNote, isNull);
    expect(parsed.hasStatusNote, isFalse);
  });

  testWidgets(
    'HomeShell parses Firebase JSON list payloads with null holes',
    (WidgetTester tester) async {
      final mockClient = MockClient((request) async {
        return http.Response(
          json.encode([
            null,
            {
              'courseCode': 'CSIT321',
              'courseTitle': 'Application Development',
              'dayOfWeek': 'Monday',
              'startHour': 10,
              'startMinute': 30,
              'endHour': 13,
              'endMinute': 30,
              'room': 'NGE204',
              'instructor': 'CIT-U Faculty',
            },
          ]),
          200,
        );
      });

      await tester.pumpWidget(
        TimetableApp(
          httpClient: mockClient,
          enableNotifications: false,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Daily Goal'), findsOneWidget);
    },
  );

  testWidgets(
    'HomeShell falls back to offline dummy schedule on network exception',
    (WidgetTester tester) async {
      final mockClient = MockClient((_) async {
        throw http.ClientException('No internet');
      });

      await tester.pumpWidget(
        TimetableApp(
          httpClient: mockClient,
          enableNotifications: false,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Daily Goal'), findsOneWidget);
      expect(find.byIcon(Icons.cloud_off_rounded), findsOneWidget);
    },
  );

  test('NotificationService computes 10-min pre-class reminder accurately', () {
    const monClass = ClassSession(
      id: 'mon_1',
      courseCode: 'CSIT321',
      courseTitle: 'Application Development',
      dayOfWeek: 'Monday',
      startHour: 10,
      startMinute: 30,
      endHour: 13,
      endMinute: 30,
      room: 'NGE204',
      instructor: 'CIT-U Faculty',
    );
    const midnightClass = ClassSession(
      id: 'mon_0',
      courseCode: 'MID001',
      courseTitle: 'Midnight Lab',
      dayOfWeek: 'Monday',
      startHour: 0,
      startMinute: 5,
      endHour: 1,
      endMinute: 0,
      room: 'Online',
      instructor: 'CIT-U Faculty',
    );
    const invalidDay = ClassSession(
      id: 'bad',
      courseCode: 'BAD',
      courseTitle: 'Invalid',
      dayOfWeek: 'Funday',
      startHour: 8,
      startMinute: 0,
      endHour: 9,
      endMinute: 0,
      room: 'TBA',
      instructor: 'TBA',
    );

    // Monday Nov 23, 2026 at 10:00 AM -> reminder at 10:20 AM same day
    final sameDay = NotificationService.computeNextReminderDateTime(
      monClass,
      now: DateTime(2026, 11, 23, 10, 0),
    );
    expect(sameDay, DateTime(2026, 11, 23, 10, 20));

    // Monday Nov 23, 2026 at 10:25 AM -> reminder window passed, rolls +7 days
    final nextWeek = NotificationService.computeNextReminderDateTime(
      monClass,
      now: DateTime(2026, 11, 23, 10, 25),
    );
    expect(nextWeek, DateTime(2026, 11, 30, 10, 20));

    // Sunday Nov 22, 2026 at 23:50 -> Monday 00:05 reminder is Sunday 23:55
    final beforeMidnight = NotificationService.computeNextReminderDateTime(
      midnightClass,
      now: DateTime(2026, 11, 22, 23, 50),
    );
    expect(beforeMidnight, DateTime(2026, 11, 22, 23, 55));

    expect(NotificationService.computeNextReminderDateTime(invalidDay), isNull);

    final nextUpcoming = NotificationService.getNextUpcomingReminder(
      kDummySchedule,
      now: DateTime(2026, 11, 23, 9, 0), // Monday 9:00 AM
    );
    expect(nextUpcoming?.session.courseCode, 'CSIT321');
    expect(nextUpcoming?.reminderTime, DateTime(2026, 11, 23, 10, 20));
  });

  testWidgets(
    'TodayScreen shows Free on Sunday, advisory banner, and Reminders sheet',
    (WidgetTester tester) async {
      // Sunday, Nov 22, 2026
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TodayScreen(
              allClasses: kDummySchedule,
              nowProvider: () => DateTime(2026, 11, 22, 10, 0),
              enableNotifications: false,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Free'), findsOneWidget);
      expect(find.text('No classes today'), findsWidgets);

      // Tap reminder bell to open Reminders & Sync sheet
      await tester.tap(find.byIcon(Icons.notifications_none_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Reminders & Sync'), findsOneWidget);
      expect(find.text('Next 10-Minute Alert'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // Monday with an advisory note
      const notedClasses = [
        ClassSession(
          id: 'mon_adv',
          courseCode: 'CSIT321',
          courseTitle: 'Application Development',
          dayOfWeek: 'Monday',
          startHour: 10,
          startMinute: 30,
          endHour: 13,
          endMinute: 30,
          room: 'Online',
          instructor: 'CIT-U Faculty',
          statusNote: 'Moved to Google Meet today',
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TodayScreen(
              allClasses: notedClasses,
              nowProvider: () => DateTime(2026, 11, 23, 9, 0),
              enableNotifications: false,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.text('CSIT321: Moved to Google Meet today'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'WeeklyScreen shows compact statusNote and ClassDetailsSheet fits 320px',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const classes = [
        ClassSession(
          id: 'mon_note',
          courseCode: 'CSIT321',
          courseTitle: 'Application Development',
          dayOfWeek: ' Monday ',
          startHour: 10,
          startMinute: 30,
          endHour: 13,
          endMinute: 30,
          room: 'NGE204',
          instructor: 'CIT-U Faculty',
          statusNote:
              'Class moved to GLE301 today due to room maintenance in NGE.',
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WeeklyScreen(
              allClasses: classes,
              nowProvider: () => DateTime(2026, 11, 23, 11, 0),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.text(
          'Class moved to GLE301 today due to room maintenance in NGE.',
        ),
        findsOneWidget,
      );

      // Tap card to open ClassDetailsSheet on 320x568 viewport
      await tester.tap(find.text('Application Development'));
      await tester.pumpAndSettle();

      expect(find.byType(ClassDetailsSheet), findsOneWidget);
      expect(find.text('Class Advisory'), findsOneWidget);
      expect(find.text('ONGOING'), findsOneWidget);
      expect(find.text('Copy Class Info'), findsOneWidget);
    },
  );

  test('SubjectColors differentiates BSIT 3 - G1 courses cleanly', () {
    final codes = {
      for (final s in kDummySchedule) s.courseCode,
    };
    final distinctColors = {
      for (final code in codes) SubjectColors.getTheme(code).primary,
    };
    // 7 courses mapped across all 6 palette colors
    expect(distinctColors.length, 6);
  });

  test('StudyLoadAiService parses MWF/TTh and calls Gemini API cleanly', () async {
    final parsed = StudyLoadAiService.parseAiScheduleJson('''
```json
[
  {
    "courseCode": "CS101",
    "courseTitle": "Intro to Computing",
    "days": ["MWF"],
    "startHour": 9,
    "startMinute": 0,
    "endHour": 10,
    "endMinute": 0,
    "room": "NGE101",
    "instructor": "Prof. Cruz"
  }
]
```
''');
    expect(parsed.length, 3);
    expect(parsed.map((e) => e.dayOfWeek).toList(), [
      'Monday',
      'Wednesday',
      'Friday',
    ]);

    final mockClient = MockClient((request) async {
      expect(request.url.host, 'generativelanguage.googleapis.com');
      return http.Response(
        json.encode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {
                    'text': json.encode([
                      {
                        'courseCode': 'IT317',
                        'courseTitle': 'Project Management',
                        'days': ['Tuesday', 'Thursday'],
                        'startHour': 13,
                        'startMinute': 0,
                        'endHour': 14,
                        'endMinute': 30,
                        'room': 'GLE202',
                        'instructor': 'TBA',
                      },
                    ]),
                  },
                ],
              },
            },
          ],
        }),
        200,
      );
    });

    final ai = StudyLoadAiService(httpClient: mockClient);
    final extracted = await ai.extractScheduleFromImage(
      imageBytes: Uint8List.fromList([1, 2, 3]),
      mimeType: 'image/jpeg',
      apiKey: 'test-key',
    );
    expect(extracted.length, 2);
    expect(extracted.first.courseCode, 'IT317');
    expect(extracted.first.dayOfWeek, 'Tuesday');
    expect(extracted.last.dayOfWeek, 'Thursday');
  });

  test('StudyLoadAiService retries with an available model after a 404', () async {
    final requestedModels = <String>[];
    final mockClient = MockClient((request) async {
      if (request.method == 'GET') {
        return http.Response(
          json.encode({
            'models': [
              {'name': 'models/gemini-2.5-flash', 'supportedGenerationMethods': ['generateContent']},
              {'name': 'models/text-embedding-004', 'supportedGenerationMethods': ['embedContent']},
              {'name': 'models/gemini-2.0-flash', 'supportedGenerationMethods': ['generateContent']},
            ],
          }),
          200,
        );
      }

      final model = request.url.pathSegments[2].split(':').first;
      requestedModels.add(model);

      if (model == 'gemini-2.5-flash') {
        return http.Response(
          json.encode({
            'error': {'message': 'models/gemini-2.5-flash is not found for API version v1beta'},
          }),
          404,
        );
      }

      return http.Response(
        json.encode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {
                    'text': json.encode([
                      {
                        'courseCode': 'IT318',
                        'courseTitle': 'Software Engineering',
                        'days': ['Monday'],
                        'startHour': 8,
                        'startMinute': 0,
                        'endHour': 9,
                        'endMinute': 0,
                        'room': 'GLE101',
                        'instructor': 'TBA',
                      },
                    ]),
                  },
                ],
              },
            },
          ],
        }),
        200,
      );
    });

    final ai = StudyLoadAiService(httpClient: mockClient);
    final extracted = await ai.extractScheduleFromImage(
      imageBytes: Uint8List.fromList([1, 2, 3]),
      mimeType: 'image/jpeg',
      apiKey: 'test-key',
    );

    expect(requestedModels, ['gemini-2.5-flash', 'gemini-2.0-flash']);
    expect(extracted.single.courseCode, 'IT318');
  });

  test('LocalScheduleService saves and loads personal schedule & API key', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = LocalScheduleService();

    expect(await storage.loadSchedule(), isNull);
    await storage.saveSchedule(kDummySchedule.take(2).toList());
    final loaded = await storage.loadSchedule();
    expect(loaded, isNotNull);
    expect(loaded!.length, 2);
    expect(loaded.first.courseCode, kDummySchedule.first.courseCode);

    await storage.saveApiKey('  my-secret-key  ');
    expect(await storage.loadApiKey(), 'my-secret-key');

    await storage.clearSchedule();
    expect(await storage.loadSchedule(), isNull);
  });

  testWidgets('TodayScreen opens AI Study Load Scanner sheet', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const TimetableApp(
        initialClasses: kDummySchedule,
        enableNotifications: false,
      ),
    );
    await tester.pump();

    await tester.tap(find.byIcon(Icons.auto_awesome_rounded));
    await tester.pumpAndSettle();

    expect(find.text('AI Study Load Scanner'), findsOneWidget);
    expect(find.text('Gallery'), findsOneWidget);
    expect(find.text('Camera'), findsOneWidget);
  });
}
