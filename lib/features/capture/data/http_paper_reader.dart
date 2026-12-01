// The HTTP reader uses dart:io, which the web demo cannot import.
export 'http_paper_reader_stub.dart'
    if (dart.library.io) 'http_paper_reader_io.dart';
