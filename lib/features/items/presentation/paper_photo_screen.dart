import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../domain/item_paper.dart';

/// One kept photo, full screen, with pinch to zoom.
class PaperPhotoScreen extends StatelessWidget {
  const PaperPhotoScreen({required this.paper, super.key});

  final ItemPaper paper;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.capturePhotoLabel)),
      body: SafeArea(
        child: InteractiveViewer(
          maxScale: 5,
          child: Center(
            child: Image.memory(
              paper.bytes,
              semanticLabel: l10n.capturePhotoLabel,
              fit: BoxFit.contain,
              gaplessPlayback: true,
            ),
          ),
        ),
      ),
    );
  }
}
