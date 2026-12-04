/// A single word or text fragment together with its position on a page.
///
/// Both the PDF text extractor and the on-device OCR engine produce text with
/// coordinates. Keeping those coordinates lets [StudyLoadTextParser] rebuild
/// the columns of a study-load table instead of relying on the order in which
/// text happened to be extracted.
class PositionedTextLine {
  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;
  final int pageIndex;

  const PositionedTextLine({
    required this.text,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    this.pageIndex = 0,
  });

  double get centerX => (left + right) / 2;
  double get centerY => (top + bottom) / 2;

  /// Absolute height, guarded against inverted/zero-height boxes.
  double get height => (bottom - top).abs();

  @override
  String toString() =>
      'PositionedTextLine("$text", p$pageIndex, x:$left, y:$top)';
}
