import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/sync/sync_service.dart';

void main() {
  group('SyncService silent sync & UI notify rules', () {
    test('shouldNotifyUiAfterSync returns false when no local changes were applied', () {
      expect(
        SyncService.shouldNotifyUiAfterSync(
          pulledRows: 0,
          repairedRows: 0,
          dedupedRows: 0,
          postedRecurring: 0,
        ),
        isFalse,
      );
    });

    test('shouldNotifyUiAfterSync returns true when remote rows or local fixes occurred', () {
      expect(
        SyncService.shouldNotifyUiAfterSync(
          pulledRows: 2,
          repairedRows: 0,
          dedupedRows: 0,
          postedRecurring: 0,
        ),
        isTrue,
      );
      expect(
        SyncService.shouldNotifyUiAfterSync(
          pulledRows: 0,
          repairedRows: 1,
          dedupedRows: 0,
          postedRecurring: 0,
        ),
        isTrue,
      );
      expect(
        SyncService.shouldNotifyUiAfterSync(
          pulledRows: 0,
          repairedRows: 0,
          dedupedRows: 3,
          postedRecurring: 0,
        ),
        isTrue,
      );
      expect(
        SyncService.shouldNotifyUiAfterSync(
          pulledRows: 0,
          repairedRows: 0,
          dedupedRows: 0,
          postedRecurring: 1,
        ),
        isTrue,
      );
    });

    test('SyncState keeps status idle when isBackgroundSyncing is true', () {
      const initial = SyncState(status: SyncStatus.idle);
      final silent = initial.copyWith(isBackgroundSyncing: true);

      expect(silent.status, SyncStatus.idle);
      expect(silent.isBackgroundSyncing, isTrue);

      final done = silent.copyWith(isBackgroundSyncing: false, totalSynced: 42);
      expect(done.status, SyncStatus.idle);
      expect(done.isBackgroundSyncing, isFalse);
      expect(done.totalSynced, 42);
    });
  });
}
