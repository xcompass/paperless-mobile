// Fork-only: progress overlay for scans with `cunning_document_scanner`.
import 'package:flutter/material.dart';
import 'package:paperless_mobile/generated/l10n/app_localizations.dart';

/// Covers the whole app with [CunningScanProgress] while [work] runs, so the
/// scan button can't be tapped again, and removes it when [work] ends, also
/// when it throws.
Future<void> runWithScanProgress(
  BuildContext context,
  Future<void> Function() work,
) async {
  final overlay = OverlayEntry(builder: (_) => const CunningScanProgress());
  Overlay.of(context, rootOverlay: true).insert(overlay);
  try {
    await work();
  } finally {
    overlay.remove();
    overlay.dispose();
  }
}

/// A dimmed barrier that swallows taps, with a spinner and a message.
class CunningScanProgress extends StatelessWidget {
  const CunningScanProgress({super.key});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const ModalBarrier(dismissible: false, color: Colors.black54),
        Center(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 16),
                  Text(S.of(context)!.processingScanDots),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
