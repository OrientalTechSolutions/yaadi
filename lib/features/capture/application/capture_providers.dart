import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/capture_gateway.dart';
import '../data/paper_reader.dart';

/// The phone's scanner, picker and share sheet. `main.dart` puts the real
/// one in on Android; the web demo and tests keep [NoCapture] or a fake.
final captureGatewayProvider = Provider<CaptureGateway>(
  (ref) => const NoCapture(),
);

/// Whether Add offers scanning and PDFs, rather than going straight to the
/// editor.
final captureAvailableProvider = Provider<bool>(
  (ref) => ref.watch(captureGatewayProvider) is! NoCapture,
);

/// The reading server. `main.dart` puts the real one in when the build has
/// a server address (`YAADI_READER_URL`); otherwise papers are typed in.
final paperReaderProvider = Provider<PaperReader>(
  (ref) => const NoPaperReader(),
);

/// Whether a captured paper can be read into a card.
final readingAvailableProvider = Provider<bool>(
  (ref) => ref.watch(paperReaderProvider) is! NoPaperReader,
);
