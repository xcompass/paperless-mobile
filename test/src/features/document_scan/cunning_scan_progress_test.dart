import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_mobile/features/document_scan/view/widgets/cunning_scan_progress.dart';
import 'package:paperless_mobile/generated/l10n/app_localizations.dart';

void main() {
  late BuildContext pageContext;
  late int pageTaps;

  Future<void> pumpPage(WidgetTester tester) async {
    pageTaps = 0;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
        home: Builder(
          builder: (context) {
            pageContext = context;
            return Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => pageTaps++,
                  child: const Text('Scan'),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Finder progressMessage() => find.text('Processing scan...');

  group('runWithScanProgress', () {
    testWidgets('shows a progress overlay until the work finishes', (
      tester,
    ) async {
      await pumpPage(tester);
      final work = Completer<void>();

      final run = runWithScanProgress(pageContext, () => work.future);
      await tester.pump();
      expect(progressMessage(), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      work.complete();
      await run;
      await tester.pump();
      expect(progressMessage(), findsNothing);
    });

    testWidgets('blocks taps on the page while the work runs', (tester) async {
      await pumpPage(tester);
      final work = Completer<void>();

      final run = runWithScanProgress(pageContext, () => work.future);
      await tester.pump();
      await tester.tap(find.byType(ElevatedButton), warnIfMissed: false);
      expect(pageTaps, 0);

      work.complete();
      await run;
      await tester.pump();
      await tester.tap(find.byType(ElevatedButton));
      expect(pageTaps, 1);
    });

    testWidgets('removes the overlay when the work fails', (tester) async {
      await pumpPage(tester);

      await expectLater(
        runWithScanProgress(
          pageContext,
          () async => throw StateError('broken image'),
        ),
        throwsStateError,
      );
      await tester.pump();
      expect(progressMessage(), findsNothing);
    });
  });
}
