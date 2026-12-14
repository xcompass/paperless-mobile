import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_mobile/core/store/slices/global_settings.dart';
import 'package:paperless_mobile/features/settings/model/scanner_engine.dart';

void main() {
  const base = GlobalSettings(preferredLocaleSubtag: 'en');

  group('GlobalSettings.scannerEngine', () {
    test('defaults to cunning', () {
      expect(base.scannerEngine, ScannerEngine.cunning);
    });

    test('round-trips opencv through JSON', () {
      final settings = base.copyWith(scannerEngine: ScannerEngine.opencv);

      final restored = GlobalSettings.fromJson(settings.toJson());

      expect(restored.scannerEngine, ScannerEngine.opencv);
    });

    test(
      'loads cunning when the key is missing (settings from before this change)',
      () {
        final json = base.toJson()..remove('scanner_engine');

        expect(
          GlobalSettings.fromJson(json).scannerEngine,
          ScannerEngine.cunning,
        );
      },
    );

    test('loads cunning for an unknown engine name', () {
      final json = base.toJson()..['scanner_engine'] = 'bogus';

      expect(
        GlobalSettings.fromJson(json).scannerEngine,
        ScannerEngine.cunning,
      );
    });
  });
}
