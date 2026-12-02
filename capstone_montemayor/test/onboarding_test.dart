import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:capstone_montemayor/data/dummy_data.dart';
import 'package:capstone_montemayor/main.dart';
import 'package:capstone_montemayor/models/student_type.dart';
import 'package:capstone_montemayor/screens/onboarding_screen.dart';
import 'package:capstone_montemayor/screens/today_screen.dart';
import 'package:capstone_montemayor/services/local_schedule_service.dart';
import 'package:capstone_montemayor/services/study_load_import_service.dart';

void main() {
  test('StudentType parses stored keys and ignores unknown values', () {
    expect(StudentType.tryParse('regular'), StudentType.regular);
    expect(StudentType.tryParse(' Irregular '), StudentType.irregular);
    expect(StudentType.tryParse('SHIFTEE'), StudentType.shiftee);
    expect(StudentType.tryParse(''), isNull);
    expect(StudentType.tryParse(null), isNull);
    expect(StudentType.tryParse('alumni'), isNull);

    expect(StudentType.regular.needsManualAdds, isFalse);
    expect(StudentType.irregular.needsManualAdds, isTrue);
    expect(StudentType.shiftee.needsManualAdds, isTrue);
  });

  test(
    'LocalScheduleService persists the student type and setup flag',
    () async {
      SharedPreferences.setMockInitialValues({});
      final storage = LocalScheduleService();

      expect(await storage.loadStudentType(), isNull);
      expect(await storage.isSetupComplete(), isFalse);

      await storage.saveStudentType(StudentType.shiftee);
      await storage.markSetupComplete();

      expect(await storage.loadStudentType(), StudentType.shiftee);
      expect(await storage.isSetupComplete(), isTrue);

      await storage.clearSetup();

      expect(await storage.loadStudentType(), isNull);
      expect(await storage.isSetupComplete(), isFalse);
    },
  );

  testWidgets(
    'first launch shows setup, and "Set up later" lands on the empty state',
    (tester) async {
      SharedPreferences.setMockInitialValues({});

      await tester.pumpWidget(const TimetableApp(enableNotifications: false));
      await tester.pumpAndSettle();

      expect(find.text('Set up your timetable'), findsOneWidget);
      expect(find.text('Regular'), findsWidgets);
      expect(find.text('Irregular'), findsWidgets);
      expect(find.text('Shiftee'), findsWidgets);

      await tester.tap(find.text('Set up later'));
      await tester.pumpAndSettle();

      expect(find.text('Set up your timetable'), findsNothing);
      expect(find.text('No study load yet'), findsOneWidget);
      expect(find.text('Add study load'), findsOneWidget);

      await tester.drag(find.byType(ListView).first, const Offset(0, -420));
      await tester.pumpAndSettle();
      expect(find.text('Preview sample schedule'), findsOneWidget);
    },
  );

  testWidgets('choosing a type advances to the study load step', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const TimetableApp(enableNotifications: false));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Irregular'));
    await tester.pump();

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('Add your study load'), findsOneWidget);
    expect(find.text('AI Study Load Scanner'), findsOneWidget);
    expect(find.text('Import a PDF'), findsOneWidget);
  });

  testWidgets('an already saved schedule skips setup', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await LocalScheduleService().saveSchedule(kDummySchedule.take(2).toList());

    await tester.pumpWidget(const TimetableApp(enableNotifications: false));
    await tester.pumpAndSettle();

    expect(find.text('Set up your timetable'), findsNothing);
    expect(find.text('No study load yet'), findsNothing);
  });

  testWidgets('empty state can reopen setup and preview the sample schedule', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const TimetableApp(enableNotifications: false));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Set up later'));
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView).first, const Offset(0, -420));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Preview sample schedule'));
    await tester.pumpAndSettle();

    expect(find.text('No study load yet'), findsNothing);

    // Restart the app: the sample schedule is view-only and must not persist.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const TimetableApp(enableNotifications: false));
    await tester.pumpAndSettle();

    expect(find.text('No study load yet'), findsOneWidget);
    expect(find.text('Set up your timetable'), findsNothing);
  });

  testWidgets('student type strip fits a 320px wide screen', (tester) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TodayScreen(
            allClasses: kDummySchedule,
            studentType: StudentType.irregular,
            onAddClass: () {},
            onOpenSetup: () {},
            enableNotifications: false,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.textContaining('Irregular'), findsWidgets);
  });

  testWidgets('redo setup returns the picked type and existing classes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    OnboardingResult? finished;

    await tester.pumpWidget(
      MaterialApp(
        home: OnboardingScreen(
          storageService: LocalScheduleService(),
          importService: StudyLoadImportService(),
          initialType: StudentType.regular,
          initialClasses: kDummySchedule.take(2).toList(),
          isRedo: true,
          onFinished: (value) => finished = value,
          onSkipped: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Shiftee'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // The embedded sheet opens in preview mode with the existing classes.
    expect(find.textContaining('CSIT321'), findsWidgets);

    await tester.scrollUntilVisible(
      find.text('Update classes'),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Update classes'));
    await tester.pumpAndSettle();

    expect(find.textContaining('2 class sessions'), findsOneWidget);

    await tester.tap(find.text('Open my schedule'));
    await tester.pumpAndSettle();

    expect(finished, isNotNull);
    expect(finished!.type, StudentType.shiftee);
    expect(finished!.classes, hasLength(2));
    expect(finished!.classes.first.courseCode, kDummySchedule.first.courseCode);
  });
}
