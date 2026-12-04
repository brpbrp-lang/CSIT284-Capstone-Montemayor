// Native OCR is only available on platforms with dart:io. The browser build
// uses the stub, which reports a clear error instead of breaking the web build.
export 'ocr_study_load_reader_stub.dart'
    if (dart.library.io) 'ocr_study_load_reader_io.dart';
