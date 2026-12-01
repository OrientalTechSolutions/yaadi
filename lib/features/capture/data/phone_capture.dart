// The device gateway uses dart:io, which the web demo cannot import.
export 'phone_capture_stub.dart' if (dart.library.io) 'phone_capture_io.dart';
