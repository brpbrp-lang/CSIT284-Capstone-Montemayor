import 'dart:typed_data';

import 'positioned_text_line.dart';

/// Web fallback for [OcrStudyLoadReader].
///
/// Native OCR is not available in the browser, so the import service reports a
/// clear error and the user can still import a text-based PDF or add classes
/// manually.
class OcrStudyLoadReader {
  Future<List<PositionedTextLine>> extractFromImage(
    Uint8List bytes, {
    int pageIndex = 0,
  }) {
    return Future<List<PositionedTextLine>>.error(
      UnsupportedError(
        'On-device text recognition is not available in the browser.',
      ),
    );
  }

  Future<List<PositionedTextLine>> extractFromPdf(Uint8List bytes) {
    return Future<List<PositionedTextLine>>.error(
      UnsupportedError(
        'On-device text recognition is not available in the browser.',
      ),
    );
  }
}
