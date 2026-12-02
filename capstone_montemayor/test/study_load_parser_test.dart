import 'dart:typed_data';

import 'package:capstone_montemayor/models/class_session.dart';
import 'package:capstone_montemayor/services/day_code_parser.dart';
import 'package:capstone_montemayor/services/ocr_study_load_reader.dart';
import 'package:capstone_montemayor/services/pdf_study_load_reader.dart';
import 'package:capstone_montemayor/services/positioned_text_line.dart';
import 'package:capstone_montemayor/services/study_load_ai_service.dart';
import 'package:capstone_montemayor/services/study_load_import_service.dart';
import 'package:capstone_montemayor/services/study_load_text_parser.dart';
import 'package:flutter_test/flutter_test.dart';

// Column origins of the synthetic CIT-U study-load table.
const double _subjectX = 40;
const double _sectionX = 140;
const double _titleX = 250;
const double _unitsX = 520;
const double _scheduleX = 580;
const double _roomX = 800;
const double _charWidth = 6.2;

PositionedTextLine _frag(
  String text,
  double left,
  double top, {
  int page = 0,
}) {
  return PositionedTextLine(
    text: text,
    left: left,
    top: top,
    right: left + text.length * _charWidth,
    bottom: top + 10,
    pageIndex: page,
  );
}

List<PositionedTextLine> _row(
  double top,
  List<(String, double)> cells, {
  int page = 0,
}) {
  return [
    for (final cell in cells) _frag(cell.$1, cell.$2, top, page: page),
  ];
}

List<PositionedTextLine> _headerRow() {
  return _row(100, const [
    ('SUBJECT', _subjectX),
    ('SECTION', _sectionX),
    ('DESCRIPTIVE TITLE', _titleX),
    ('UNITS', _unitsX),
    ('SCHEDULE', _scheduleX),
    ('ROOM', _roomX),
  ]);
}

/// A small but representative study load: 8 subjects, 14 sessions.
List<PositionedTextLine> _studyLoadFragments() {
  return [
    ..._headerRow(),
    ..._row(130, const [
      ('SDG031', _subjectX),
      ('BSIT 3 - G1', _sectionX),
      ('UNDERSTANDING THE SELF', _titleX),
      ('3', _unitsX),
      ('T 10:30 AM - 12:00 PM', _scheduleX),
      ('NGE101', _roomX),
    ]),
    ..._row(150, const [
      ('TH 07:30 AM - 10:30 AM', _scheduleX),
      ('NGE101', _roomX),
    ]),
    ..._row(170, const [
      ('IT228', _subjectX),
      ('BSIT 3 - G1', _sectionX),
      ('INFORMATION', _titleX),
      ('3', _unitsX),
      ('T 08:00 AM - 09:30 AM', _scheduleX),
      ('NGE202', _roomX),
      ('TUITION', 900),
    ]),
    ..._row(190, const [
      ('MANAGEMENT 2', _titleX),
      ('TH 08:00 AM - 09:30 AM', _scheduleX),
      ('NGE202', _roomX),
      ('3,000.00', 940),
    ]),
    ..._row(210, const [
      ('CSIT327', _subjectX),
      ('BSIT 3 - G1', _sectionX),
      ('INFORMATION MANAGEMENT 2', _titleX),
      ('3', _unitsX),
      ('TTh 09:00 AM - 10:30 AM', _scheduleX),
      ('NGE203', _roomX),
    ]),
    ..._row(230, const [
      ('CSIT321', _subjectX),
      ('BSIT 3 - G1', _sectionX),
      ('SOFTWARE ENGINEERING', _titleX),
      ('3', _unitsX),
      ('MW 10:00 AM - 11:30 AM', _scheduleX),
      ('NGE204', _roomX),
    ]),
    ..._row(250, const [
      ('IT365', _subjectX),
      ('BSIT 3 - G1', _sectionX),
      ('NETWORKING 2', _titleX),
      ('3', _unitsX),
      ('F 01:00 PM - 04:00 PM', _scheduleX),
      ('LAB301', _roomX),
    ]),
    ..._row(270, const [
      ('S 08:00 AM - 11:00 AM', _scheduleX),
      ('LAB301', _roomX),
    ]),
    ..._row(290, const [
      ('PE205', _subjectX),
      ('BSIT 3 - G1', _sectionX),
      ('PHYSICAL EDUCATION 2', _titleX),
      ('2', _unitsX),
      ('TH 01:00 PM - 02:30 PM', _scheduleX),
      ('GYM', _roomX),
    ]),
    ..._row(310, const [
      ('CSIT284', _subjectX),
      ('BSIT 3 - G1', _sectionX),
      ('CAPSTONE PROJECT 1', _titleX),
      ('3', _unitsX),
      ('T 01:00 PM - 02:30 PM', _scheduleX),
      ('NGE205', _roomX),
    ]),
    ..._row(330, const [
      ('IT317', _subjectX),
      ('BSIT 3 - G1', _sectionX),
      ('SYSTEMS INTEGRATION', _titleX),
      ('3', _unitsX),
      ('M 02:30 PM - 04:00 PM', _scheduleX),
      ('PE-COVEREDCO-', _roomX),
    ]),
    ..._row(350, const [('URT2', _roomX)]),
    ..._row(370, const [
      ('W 02:30 PM - 04:00 PM', _scheduleX),
      ('PE-COVEREDCO-', _roomX),
    ]),
    ..._row(390, const [('URT2', _roomX)]),
    ..._row(410, const [('TOTAL UNITS', _subjectX), ('21', _unitsX)]),
  ];
}

/// Converts top-down coordinates into the bottom-up coordinates many PDF
/// producers report, to exercise the parser's orientation detection.
List<PositionedTextLine> _toBottomUp(
  List<PositionedTextLine> fragments,
  double pageHeight,
) {
  return [
    for (final fragment in fragments)
      PositionedTextLine(
        text: fragment.text,
        left: fragment.left,
        top: pageHeight - fragment.bottom,
        right: fragment.right,
        bottom: pageHeight - fragment.top,
        pageIndex: fragment.pageIndex,
      ),
  ];
}

int _count(List<ClassSession> sessions, String code) =>
    sessions.where((session) => session.courseCode == code).length;

ClassSession _session(
  String code, {
  String day = 'Monday',
  int startHour = 8,
  int startMinute = 0,
  int endHour = 9,
  int endMinute = 0,
}) {
  return ClassSession(
    id: '${code}_$day',
    courseCode: code,
    courseTitle: '$code title',
    dayOfWeek: day,
    startHour: startHour,
    startMinute: startMinute,
    endHour: endHour,
    endMinute: endMinute,
    room: 'NGE101',
    instructor: 'TBA',
  );
}

class _FakePdfReader extends PdfStudyLoadReader {
  _FakePdfReader(this.extraction);

  final PdfTextExtraction extraction;

  @override
  PdfTextExtraction extract(Uint8List bytes) => extraction;
}

class _FakeOcrReader extends OcrStudyLoadReader {
  _FakeOcrReader(this.fragments);

  final List<PositionedTextLine> fragments;
  int imageCalls = 0;
  int pdfCalls = 0;

  @override
  Future<List<PositionedTextLine>> extractFromImage(
    Uint8List bytes, {
    int pageIndex = 0,
  }) async {
    imageCalls++;
    return fragments;
  }

  @override
  Future<List<PositionedTextLine>> extractFromPdf(Uint8List bytes) async {
    pdfCalls++;
    return fragments;
  }
}

class _FakeAi extends StudyLoadAiService {
  _FakeAi({this.result, this.error});

  final List<ClassSession>? result;
  final StudyLoadAiException? error;
  int calls = 0;

  @override
  Future<List<ClassSession>> extractScheduleFromImage({
    required Uint8List imageBytes,
    required String mimeType,
    required String apiKey,
  }) async {
    calls++;
    if (error != null) throw error!;
    return result ?? const <ClassSession>[];
  }
}

void main() {
  group('DayCodeParser', () {
    test('expands compact and separated day codes', () {
      expect(DayCodeParser.parse('MWF'), ['Monday', 'Wednesday', 'Friday']);
      expect(DayCodeParser.parse('TTh'), ['Tuesday', 'Thursday']);
      expect(DayCodeParser.parse('TH'), ['Thursday']);
      expect(DayCodeParser.parse('Su'), ['Sunday']);
      expect(DayCodeParser.parse('M, W, F'), ['Monday', 'Wednesday', 'Friday']);
      expect(DayCodeParser.parseAll(['TTh', 'Saturday']), [
        'Tuesday',
        'Thursday',
        'Saturday',
      ]);
    });
  });

  group('StudyLoadTextParser', () {
    test('rebuilds the study-load table into 14 sessions', () {
      final result = StudyLoadTextParser.parse(
        _studyLoadFragments(),
        now: DateTime(2026, 12, 2),
      );

      expect(result.usedTableLayout, isTrue);
      expect(result.warning, isNull);
      expect(result.sessions, hasLength(14));

      expect(_count(result.sessions, 'SDG031'), 2);
      expect(_count(result.sessions, 'IT228'), 2);
      expect(_count(result.sessions, 'CSIT327'), 2);
      expect(_count(result.sessions, 'CSIT321'), 2);
      expect(_count(result.sessions, 'IT365'), 2);
      expect(_count(result.sessions, 'PE205'), 1);
      expect(_count(result.sessions, 'CSIT284'), 1);
      expect(_count(result.sessions, 'IT317'), 2);
    });

    test('merges wrapped titles and rooms and keeps columns apart', () {
      final result = StudyLoadTextParser.parse(_studyLoadFragments());

      final it228 = result.sessions
          .firstWhere((session) => session.courseCode == 'IT228');
      expect(it228.courseTitle, 'INFORMATION MANAGEMENT 2');
      expect(it228.room, 'NGE202');

      final it317 = result.sessions
          .where((session) => session.courseCode == 'IT317')
          .toList();
      expect(it317, hasLength(2));
      for (final session in it317) {
        expect(session.room, 'PE-COVEREDCO-URT2');
      }
      expect(
        it317.map((session) => session.dayOfWeek).toSet(),
        {'Monday', 'Wednesday'},
      );
    });

    test('reads days, times and rooms from each schedule cell', () {
      final result = StudyLoadTextParser.parse(_studyLoadFragments());

      final csit327 = result.sessions
          .where((session) => session.courseCode == 'CSIT327')
          .toList();
      expect(
        csit327.map((session) => session.dayOfWeek).toSet(),
        {'Tuesday', 'Thursday'},
      );
      for (final session in csit327) {
        expect(session.startTotalMinutes, 9 * 60);
        expect(session.endTotalMinutes, 10 * 60 + 30);
        expect(session.room, 'NGE203');
      }

      final it365 = result.sessions
          .where((session) => session.courseCode == 'IT365')
          .toList();
      final friday = it365.firstWhere((s) => s.dayOfWeek == 'Friday');
      expect(friday.startTotalMinutes, 13 * 60);
      expect(friday.endTotalMinutes, 16 * 60);
      final saturday = it365.firstWhere((s) => s.dayOfWeek == 'Saturday');
      expect(saturday.startTotalMinutes, 8 * 60);
      expect(saturday.endTotalMinutes, 11 * 60);

      final pe = result.sessions.firstWhere((s) => s.courseCode == 'PE205');
      expect(pe.dayOfWeek, 'Thursday');
      expect(pe.room, 'GYM');
      expect(pe.startTotalMinutes, 13 * 60);
      expect(pe.endTotalMinutes, 14 * 60 + 30);
    });

    test('does not treat tuition or fee columns as rooms', () {
      final result = StudyLoadTextParser.parse(_studyLoadFragments());
      final it228 = result.sessions
          .where((session) => session.courseCode == 'IT228')
          .toList();
      for (final session in it228) {
        expect(session.room, 'NGE202');
      }
      for (final session in result.sessions) {
        expect(session.room.toUpperCase(), isNot(contains('TUITION')));
        expect(session.room, isNot(contains('3,000')));
      }
    });

    test('detects a table whose PDF coordinates are bottom-up', () {
      final result = StudyLoadTextParser.parse(
        _toBottomUp(_studyLoadFragments(), 1000),
      );

      expect(result.usedTableLayout, isTrue);
      expect(result.sessions, hasLength(14));
      final sdg = result.sessions
          .where((session) => session.courseCode == 'SDG031')
          .toList();
      expect(sdg, hasLength(2));
      expect(sdg.map((session) => session.dayOfWeek).toSet(), {
        'Tuesday',
        'Thursday',
      });
    });

    test('falls back to plain text when no table header exists', () {
      final fragments = [
        ..._row(80, const [
          ('CSIT327 INFORMATION MANAGEMENT 2 3', _subjectX),
          ('T 10:30 AM - 12:00 PM', _scheduleX),
          ('NGE101', _roomX),
        ]),
        ..._row(100, const [
          ('TH 10:30 AM - 12:00 PM', _scheduleX),
          ('NGE101', _roomX),
        ]),
        ..._row(120, const [
          ('PE205 PHYSICAL EDUCATION 2 2', _subjectX),
          ('F 01:00 PM - 02:30 PM', _scheduleX),
          ('GYM', _roomX),
        ]),
      ];

      final result = StudyLoadTextParser.parse(fragments);
      expect(result.usedTableLayout, isFalse);
      expect(result.sessions, hasLength(3));
      expect(_count(result.sessions, 'CSIT327'), 2);
      expect(_count(result.sessions, 'PE205'), 1);
      expect(
        result.sessions
            .firstWhere((session) => session.courseCode == 'PE205')
            .room,
        'GYM',
      );
    });

    test('falls back to plain text when OCR loses the columns', () {
      final fragments = [
        ..._headerRow(),
        ..._row(130, const [
          (
            'CSIT327 INFORMATION MANAGEMENT 2 3 T 10:30 AM - 12:00 PM NGE101',
            _subjectX,
          ),
        ]),
        ..._row(150, const [
          (
            'TH 10:30 AM - 12:00 PM NGE101',
            _subjectX,
          ),
        ]),
      ];

      final result = StudyLoadTextParser.parse(fragments);
      expect(result.usedTableLayout, isFalse);
      expect(result.sessions, hasLength(2));
      expect(_count(result.sessions, 'CSIT327'), 2);
    });

    test('expands multiple day codes in one schedule cell', () {
      final fragments = [
        ..._headerRow(),
        ..._row(130, const [
          ('ES038', _subjectX),
          ('BSIT 3 - G1', _sectionX),
          ('TECHNOPRENEURSHIP', _titleX),
          ('3', _unitsX),
          ('T / F 09:00 AM - 10:30 AM', _scheduleX),
          ('ONLINE', _roomX),
        ]),
      ];

      final result = StudyLoadTextParser.parse(fragments);
      expect(result.sessions, hasLength(2));
      expect(
        result.sessions.map((session) => session.dayOfWeek).toSet(),
        {'Tuesday', 'Friday'},
      );
      for (final session in result.sessions) {
        expect(session.startTotalMinutes, 9 * 60);
        expect(session.endTotalMinutes, 10 * 60 + 30);
        expect(session.room, 'ONLINE');
      }
    });

    test('keeps fee and summary labels out of the room cell', () {
      final fragments = [
        ..._headerRow(),
        ..._row(130, const [
          ('CSIT221', _subjectX),
          ('BSIT 3 - G1', _sectionX),
          ('DATA STRUCTURES', _titleX),
          ('3', _unitsX),
          ('S 10:30 AM - 01:30 PM', _scheduleX),
          ('NGE102', _roomX),
          ('PRE-FINAL', 900),
          ('EXAM', 960),
        ]),
      ];

      final result = StudyLoadTextParser.parse(fragments);
      expect(result.sessions.single.room, 'NGE102');
    });

    test('does not treat an ENGR course as the registrar footer', () {
      final fragments = [
        ..._headerRow(),
        ..._row(130, const [
          ('ENGR101', _subjectX),
          ('BSIT 3 - G1', _sectionX),
          ('ENGINEERING ORIENTATION', _titleX),
          ('1', _unitsX),
          ('M 08:00 AM - 09:00 AM', _scheduleX),
          ('NGE101', _roomX),
        ]),
      ];

      final result = StudyLoadTextParser.parse(fragments);
      expect(result.sessions, hasLength(1));
      expect(result.sessions.single.courseCode, 'ENGR101');
    });

    test('returns a warning when nothing is recognised', () {
      final result = StudyLoadTextParser.parse(const []);
      expect(result.sessions, isEmpty);
      expect(result.warning, isNotNull);
    });
  });

  group('StudyLoadImportService', () {
    test('imports a text-based PDF without OCR or network', () async {
      final ocr = _FakeOcrReader(const []);
      final service = StudyLoadImportService(
        pdfReader: _FakePdfReader(
          PdfTextExtraction(
            fragments: _studyLoadFragments(),
            pageCount: 1,
            characterCount: 900,
          ),
        ),
        ocrReader: ocr,
      );

      final result = await service.importPdf(Uint8List.fromList([1, 2, 3]));

      expect(result.engine, 'PDF text');
      expect(result.sessions, hasLength(14));
      expect(result.warning, isNull);
      expect(ocr.pdfCalls, 0);
    });

    test('falls back to on-device OCR for a scanned PDF', () async {
      final ocr = _FakeOcrReader(_studyLoadFragments());
      final service = StudyLoadImportService(
        pdfReader: _FakePdfReader(
          const PdfTextExtraction(
            fragments: [],
            pageCount: 1,
            characterCount: 0,
          ),
        ),
        ocrReader: ocr,
      );

      final result = await service.importPdf(Uint8List.fromList([1, 2, 3]));

      expect(result.engine, 'On-device OCR (scanned PDF)');
      expect(result.sessions, hasLength(14));
      expect(result.warning, contains('no text layer'));
      expect(ocr.pdfCalls, 1);
    });

    test('uses on-device OCR for a photo when AI is disabled', () async {
      final ai = _FakeAi(result: [_session('AI101')]);
      final ocr = _FakeOcrReader(_studyLoadFragments());
      final service = StudyLoadImportService(
        aiService: ai,
        ocrReader: ocr,
      );

      final result = await service.importImage(
        bytes: Uint8List.fromList([1, 2, 3]),
        mimeType: 'image/jpeg',
        apiKey: 'saved-key',
        preferAi: false,
      );

      expect(result.engine, 'On-device OCR');
      expect(result.sessions, hasLength(14));
      expect(ai.calls, 0);
      expect(ocr.imageCalls, 1);
    });

    test('uses Gemini for a photo when a key exists and AI is enabled',
        () async {
      final ai = _FakeAi(result: [_session('AI101')]);
      final ocr = _FakeOcrReader(_studyLoadFragments());
      final service = StudyLoadImportService(
        aiService: ai,
        ocrReader: ocr,
      );

      final result = await service.importImage(
        bytes: Uint8List.fromList([1, 2, 3]),
        mimeType: 'image/jpeg',
        apiKey: 'saved-key',
        preferAi: true,
      );

      expect(result.engine, 'Gemini AI');
      expect(result.sessions.single.courseCode, 'AI101');
      expect(ai.calls, 1);
      expect(ocr.imageCalls, 0);
    });

    test('falls back to OCR when Gemini fails', () async {
      final ai = _FakeAi(error: const StudyLoadAiException('quota exceeded'));
      final ocr = _FakeOcrReader(_studyLoadFragments());
      final service = StudyLoadImportService(
        aiService: ai,
        ocrReader: ocr,
      );

      final result = await service.importImage(
        bytes: Uint8List.fromList([1, 2, 3]),
        mimeType: 'image/jpeg',
        apiKey: 'saved-key',
        preferAi: true,
      );

      expect(result.engine, 'On-device OCR');
      expect(result.sessions, hasLength(14));
      expect(result.warning, contains('quota exceeded'));
      expect(result.warning, contains('on-device OCR'));
      expect(ai.calls, 1);
      expect(ocr.imageCalls, 1);
    });

    test('falls back to OCR when Gemini returns no classes', () async {
      final ai = _FakeAi(result: const []);
      final ocr = _FakeOcrReader(_studyLoadFragments());
      final service = StudyLoadImportService(
        aiService: ai,
        ocrReader: ocr,
      );

      final result = await service.importImage(
        bytes: Uint8List.fromList([1, 2, 3]),
        mimeType: 'image/jpeg',
        apiKey: 'saved-key',
        preferAi: true,
      );

      expect(result.engine, 'On-device OCR');
      expect(result.sessions, hasLength(14));
      expect(result.warning, contains('did not find any classes'));
      expect(ai.calls, 1);
      expect(ocr.imageCalls, 1);
    });

    test('throws a helpful error when no classes are recognised', () async {
      final service = StudyLoadImportService(
        ocrReader: _FakeOcrReader(const []),
      );

      expect(
        () => service.importImage(
          bytes: Uint8List.fromList([1, 2, 3]),
          mimeType: 'image/jpeg',
          apiKey: '',
        ),
        throwsA(isA<StudyLoadImportException>()),
      );
    });
  });
}
