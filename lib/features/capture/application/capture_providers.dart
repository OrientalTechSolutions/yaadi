import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/capture_gateway.dart';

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
