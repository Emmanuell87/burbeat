import 'dart:io';

import 'package:flutter/foundation.dart' show listEquals;

/// Whether two files have the same contents.
Future<bool> sameFile(File a, File b) async =>
    await a.length() == await b.length() &&
    listEquals(await a.readAsBytes(), await b.readAsBytes());
