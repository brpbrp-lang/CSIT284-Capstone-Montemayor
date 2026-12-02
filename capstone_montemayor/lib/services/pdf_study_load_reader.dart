import 'dart:typed_data';

import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'positioned_text_line.dart';

/// Text extracted from a PDF, with positions preserved.
class PdfTextExtraction {
  final List<PositionedTextLine> fragments;
  final int pageCount;
  final int characterCount;

  const PdfTextExtraction({
    required this.fragments,
    required this.pageCount,
    required this.characterCount,
  });

  /// True when the PDF has no usable text layer (a scanned document).
  bool get hasNoTextLayer => characterCount < 20;
}

/// Reads the text layer of a PDF entirely on-device.
///
/// Uses the embedded text of the document, so it works offline and is far more
/// accurate than OCR for portal-generated study loads.
class PdfStudyLoadReader {
  PdfTextExtraction extract(Uint8List bytes) {
    final document = PdfDocument(inputBytes: bytes);
    try {
      final pageCount = document.pages.count;
      final fragments = <PositionedTextLine>[];
      var characterCount = 0;

      final lines = PdfTextExtractor(document).extractTextLines();
      for (final line in lines) {
        final pageIndex = line.pageIndex;
        final pageHeight = pageIndex >= 0 && pageIndex < pageCount
            ? document.pages[pageIndex].size.height
            : 0.0;

        for (final word in line.wordCollection) {
          final text = word.text.trim();
          if (text.isEmpty) continue;
          characterCount += text.length;

          final bounds = word.bounds;
          // PDF coordinates are usually bottom-up. Normalising to top-down
          // makes OCR and PDF rows behave the same; the parser also detects
          // and flips inverted row order if a producer already uses top-down.
          fragments.add(
            PositionedTextLine(
              text: text,
              left: bounds.left,
              top: pageHeight - bounds.bottom,
              right: bounds.right,
              bottom: pageHeight - bounds.top,
              pageIndex: pageIndex,
            ),
          );
        }
      }

      return PdfTextExtraction(
        fragments: fragments,
        pageCount: pageCount,
        characterCount: characterCount,
      );
    } finally {
      document.dispose();
    }
  }
}
