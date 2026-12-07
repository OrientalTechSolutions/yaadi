import 'paper_reader.dart';

/// The web demo reads nothing.
PaperReader httpPaperReader(Uri server, {String? appKey}) =>
    const NoPaperReader();
