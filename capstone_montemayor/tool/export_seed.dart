// Exports the bundled BSIT 3 - G1 schedule as a Firebase Realtime Database
// seed file. Run from the package root:
//
//   dart run tool/export_seed.dart > ../database/schedule_seed.json
//
// The resulting JSON can be imported at the `schedule` node in the Firebase
// console (Realtime Database -> three-dot menu -> Import JSON).
import 'dart:convert';
import 'dart:io';

import 'package:capstone_montemayor/data/dummy_data.dart';

void main() {
  final Map<String, dynamic> seed = {
    for (final session in kDummySchedule) session.id: session.toMap(),
  };
  stdout.writeln(const JsonEncoder.withIndent('  ').convert(seed));
}
