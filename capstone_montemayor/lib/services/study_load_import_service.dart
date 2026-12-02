import 'dart:typed_data';

import '../models/class_session.dart';
import 'ocr_study_load_reader.dart';
import 'pdf_study_load_reader.dart';
import 'positioned_text_line.dart';
import 'study_load_ai_service.dart';
import 'study_load_text_parser.dart';

/// Thrown when a study load cannot be imported.
class StudyLoadImportException implements Exception {
  final String message;
  const StudyLoadImportException(this.message);

  @override
  String toString() => message;
}

class StudyLoadImportResult {
  final List<ClassSession> sessions;

  /// Label shown in the UI, e.g. "PDF text", "On-device OCR", "Gemini AI".
  final String engine;

  /// Non-fatal note, e.g. when Gemini failed and OCR took over.
  final String? warning;

  const StudyLoadImportResult({
    required this.sessions,
    required this.engine,
    this.warning,
  });
}

/// Imports a study load from an image or PDF without requiring an API key.
///
/// PDFs use their embedded text layer first (accurate and offline). Scanned
/// PDFs and photos fall back to on-device OCR. Gemini is used for photos only
/// when the user has saved a key and online mode is enabled.
class StudyLoadImportService {
  final StudyLoadAiService aiService;
  final PdfStudyLoadReader pdfReader;
  final OcrStudyLoadReader ocrReader;

  StudyLoadImportService({
    StudyLoadAiService? aiService,
    PdfStudyLoadReader? pdfReader,
    OcrStudyLoadReader? ocrReader,
  })  : aiService = aiService ?? StudyLoadAiService(),
        pdfReader = pdfReader ?? PdfStudyLoadReader(),
        ocrReader = ocrReader ?? OcrStudyLoadReader();

  Future<StudyLoadImportResult> importImage({
    required Uint8List bytes,
    required String mimeType,
    required String apiKey,
    bool preferAi = false,
  }) async {
    final warnings = <String>[];

    if (preferAi && apiKey.trim().isNotEmpty) {
      try {
        final sessions = await aiService.extractScheduleFromImage(
          imageBytes: bytes,
          mimeType: mimeType,
          apiKey: apiKey,
        );
        if (sessions.isNotEmpty) {
          return StudyLoadImportResult(
            sessions: sessions,
            engine: 'Gemini AI',
            warning: warnings.isEmpty ? null : warnings.join(' '),
          );
        }
        warnings.add(
          'Gemini AI did not find any classes — used on-device OCR instead.',
        );
      } on StudyLoadAiException catch (error) {
        warnings.add(
          'Gemini AI could not read it (${error.message}) — used on-device OCR instead.',
        );
      }
    }

    late final List<PositionedTextLine> fragments;
    try {
      fragments = await ocrReader.extractFromImage(bytes);
    } catch (error) {
      throw StudyLoadImportException(
        'On-device text recognition is unavailable on this device. '
        'Import a PDF or add classes manually instead.\n$error',
      );
    }

    final parsed = StudyLoadTextParser.parse(fragments);
    if (parsed.sessions.isEmpty) {
      throw StudyLoadImportException(
        warnings.isEmpty
            ? 'No class rows were recognised. Try a straight-on, well-lit photo '
                'of the study load table, or import the PDF instead.'
            : '${warnings.join(' ')} No class rows were recognised in the image.',
      );
    }

    return StudyLoadImportResult(
      sessions: parsed.sessions,
      engine: 'On-device OCR',
      warning: warnings.isEmpty ? null : warnings.join(' '),
    );
  }

  Future<StudyLoadImportResult> importPdf(Uint8List bytes) async {
    if (bytes.isEmpty) {
      throw const StudyLoadImportException('That PDF is empty.');
    }

    final warnings = <String>[];

    // 1. Prefer the embedded text layer: no OCR, no network, best accuracy.
    try {
      final extracted = pdfReader.extract(bytes);
      if (!extracted.hasNoTextLayer) {
        final parsed = StudyLoadTextParser.parse(extracted.fragments);
        if (parsed.sessions.isNotEmpty) {
          return StudyLoadImportResult(
            sessions: parsed.sessions,
            engine: 'PDF text',
          );
        }
        warnings.add(
          'The PDF text could not be arranged into classes, so it was scanned '
          'as an image instead.',
        );
      } else {
        warnings.add('This PDF has no text layer, so it was scanned as an image.');
      }
    } catch (error) {
      warnings.add('Could not read the PDF text layer ($error).');
    }

    // 2. Scanned PDF: render each page and OCR it on-device.
    late final List<PositionedTextLine> fragments;
    try {
      fragments = await ocrReader.extractFromPdf(bytes);
    } catch (error) {
      throw StudyLoadImportException(
        'On-device PDF scanning is unavailable on this device. '
        'Try a text-based PDF or add classes manually instead.\n$error',
      );
    }

    final parsed = StudyLoadTextParser.parse(fragments);
    if (parsed.sessions.isEmpty) {
      throw StudyLoadImportException(
        'No class rows were recognised in that PDF. '
        '${warnings.isEmpty ? '' : warnings.join(' ')}',
      );
    }

    return StudyLoadImportResult(
      sessions: parsed.sessions,
      engine: 'On-device OCR (scanned PDF)',
      warning: warnings.isEmpty ? null : warnings.join(' '),
    );
  }
}
