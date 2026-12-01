import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/capture_providers.dart';
import '../domain/captured_paper.dart';
import 'capture_flow.dart';

/// Opens papers shared to Yaadi from WhatsApp, the gallery or Files: one
/// that started the app, and any that arrive while it runs.
class ShareIntake extends ConsumerStatefulWidget {
  const ShareIntake({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<ShareIntake> createState() => _ShareIntakeState();
}

class _ShareIntakeState extends ConsumerState<ShareIntake> {
  StreamSubscription<CaptureOutcome>? _shares;

  @override
  void initState() {
    super.initState();
    final gateway = ref.read(captureGatewayProvider);
    _shares = gateway.shares.listen(_show);
    unawaited(
      gateway.takeInitialShare().then((outcome) {
        if (outcome != null) _show(outcome);
      }),
    );
  }

  void _show(CaptureOutcome outcome) {
    if (!mounted) return;
    unawaited(showCaptureOutcome(context, outcome));
  }

  @override
  void dispose() {
    unawaited(_shares?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
