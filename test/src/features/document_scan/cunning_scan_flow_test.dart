import 'dart:async';
import 'dart:ui';

import 'package:cunning_document_scanner/cunning_document_scanner.dart'
    show CunningDocumentScannerException;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_mobile/features/document_scan/cubit/document_scanner_cubit.dart';
import 'package:paperless_mobile/features/document_scan/model/document_scan.dart';
import 'package:paperless_mobile/features/document_scan/services/cunning_scan_import.dart';
import 'package:paperless_mobile/features/scanner/models/scan_result.dart';

class FakeDocumentScannerCubit extends Fake implements DocumentScannerCubit {
  final draft = DocumentScan(
    id: 'new-draft',
    directoryPath: '/drafts/new-draft',
    createdAt: DateTime(2026, 12, 14),
  );
  bool? createdWithPersist;
  int createCount = 0;
  DocumentScan? persisted;
  final List<String> discarded = [];

  @override
  Future<DocumentScan> createDocumentScan({bool persist = true}) async {
    createdWithPersist = persist;
    createCount++;
    return draft;
  }

  @override
  Future<void> persistDocumentScan(DocumentScan documentScan) async {
    persisted = documentScan;
  }

  @override
  Future<void> discardDocumentScanDraft(String documentScanId) async {
    discarded.add(documentScanId);
  }
}

ScanResult page(String name) =>
    buildImportedPage(fileName: name, imageSize: const Size(10, 10));

void main() {
  late FakeDocumentScannerCubit cubit;
  late List<Object> errors;

  void recordError(Object error, StackTrace stackTrace) => errors.add(error);

  setUp(() {
    cubit = FakeDocumentScannerCubit();
    errors = [];
  });

  group('runNewCunningScan', () {
    test('persists an unsaved draft with the imported pages', () async {
      await runNewCunningScan(
        cubit: cubit,
        onError: recordError,
        importScan: (_) async => [page('a.jpg'), page('b.jpg')],
      );

      expect(cubit.createdWithPersist, isFalse);
      expect(cubit.persisted?.id, 'new-draft');
      expect(cubit.persisted?.pages.map((p) => p.editedFileName), [
        'a.jpg',
        'b.jpg',
      ]);
      expect(cubit.discarded, isEmpty);
    });

    test('discards the draft when cancelled', () async {
      await runNewCunningScan(
        cubit: cubit,
        onError: recordError,
        importScan: (_) async => null,
      );

      expect(cubit.persisted, isNull);
      expect(cubit.discarded, ['new-draft']);
      expect(errors, isEmpty);
    });

    test('discards the draft when no pages come back', () async {
      await runNewCunningScan(
        cubit: cubit,
        onError: recordError,
        importScan: (_) async => [],
      );

      expect(cubit.persisted, isNull);
      expect(cubit.discarded, ['new-draft']);
    });

    test('discards the draft and reports scanner errors', () async {
      const error = CunningDocumentScannerException(
        'Permission not granted',
        code: 'permission_denied',
      );

      await runNewCunningScan(
        cubit: cubit,
        onError: recordError,
        importScan: (_) async => throw error,
      );

      expect(cubit.persisted, isNull);
      expect(cubit.discarded, ['new-draft']);
      expect(errors, [error]);
    });

    test('is busy while scanning and idle once the scan is saved', () async {
      final busy = ValueNotifier(false);
      final scanned = Completer<List<ScanResult>?>();

      final run = runNewCunningScan(
        cubit: cubit,
        onError: recordError,
        importScan: (_) => scanned.future,
        inProgress: busy,
      );
      expect(busy.value, isTrue);

      scanned.complete([page('a.jpg')]);
      await run;
      expect(busy.value, isFalse);
    });

    test('ignores a second scan while one is running', () async {
      final busy = ValueNotifier(false);
      final scanned = Completer<List<ScanResult>?>();
      final first = runNewCunningScan(
        cubit: cubit,
        onError: recordError,
        importScan: (_) => scanned.future,
        inProgress: busy,
      );

      await runNewCunningScan(
        cubit: cubit,
        onError: recordError,
        importScan: (_) async => [page('b.jpg')],
        inProgress: busy,
      );
      expect(cubit.createCount, 1);

      scanned.complete([page('a.jpg')]);
      await first;
      expect(cubit.persisted?.pages.single.editedFileName, 'a.jpg');
    });

    test('is idle again after an unexpected error', () async {
      final busy = ValueNotifier(false);

      await expectLater(
        runNewCunningScan(
          cubit: cubit,
          onError: recordError,
          importScan: (_) async => throw StateError('broken image'),
          inProgress: busy,
        ),
        throwsStateError,
      );
      expect(busy.value, isFalse);
    });
  });
}
