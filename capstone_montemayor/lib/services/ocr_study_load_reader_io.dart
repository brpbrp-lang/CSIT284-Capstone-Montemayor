import 'dart:typed_data';

import 'package:flutter_ocr_native/flutter_ocr_native.dart';

import 'positioned_text_line.dart';

/// On-device OCR for photos, screenshots and scanned PDFs.
///
/// Uses ML Kit on Android, Apple Vision on iOS/macOS, Windows.Media.Ocr on
/// Windows and Tesseract on Linux. No network and no API key are involved.
class OcrStudyLoadReader {
  Future<List<PositionedTextLine>> extractFromImage(
    Uint8List bytes, {
    int pageIndex = 0,
  }) async {
    final reader = OcrReader();
    try {
      final result = await reader.readFromBytes(bytes);
      return _toFragments(result, pageIndex);
    } finally {
      try {
        await reader.dispose();
      } catch (_) {
        // Some platforms do not implement dispose; nothing to clean up.
      }
    }
  }

  /// Renders every page of a scanned PDF and OCRs it.
  Future<List<PositionedTextLine>> extractFromPdf(Uint8List bytes) async {
    final fragments = <PositionedTextLine>[];
    final pageCount = await OcrDocumentSaver.getPdfPageCount(bytes);
    if (pageCount <= 0) return fragments;

    final reader = OcrReader();
    try {
      for (var page = 0; page < pageCount; page++) {
        final image = await OcrDocumentSaver.renderPdfPage(
          bytes,
          page: page,
          scale: 2.5,
        );
        if (image == null || image.isEmpty) continue;
        final result = await reader.readFromBytes(image);
        fragments.addAll(_toFragments(result, page));
      }
    } finally {
      try {
        await reader.dispose();
      } catch (_) {
        // Ignore platforms without dispose support.
      }
    }
    return fragments;
  }

  List<PositionedTextLine> _toFragments(OcrResult result, int pageIndex) {
    final fragments = <PositionedTextLine>[];
    for (final block in result.blocks) {
      for (final line in block.lines) {
        if (line.elements.isNotEmpty) {
          for (final element in line.elements) {
            final text = element.text.trim();
            if (text.isEmpty) continue;
            final box = element.boundingBox;
            fragments.add(
              PositionedTextLine(
                text: text,
                left: box.left,
                top: box.top,
                right: box.right,
                bottom: box.bottom,
                pageIndex: pageIndex,
              ),
            );
          }
          continue;
        }

        final text = line.text.trim();
        if (text.isEmpty) continue;
        final box = line.boundingBox;
        fragments.add(
          PositionedTextLine(
            text: text,
            left: box.left,
            top: box.top,
            right: box.right,
            bottom: box.bottom,
            pageIndex: pageIndex,
          ),
        );
      }
    }
    return fragments;
  }
}
