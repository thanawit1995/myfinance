import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/services/sqlite_reader/sqlite_backup_data.dart';
import 'package:myfinance/core/services/time_machine_diff_calculator.dart';

void main() {
  group('TimeMachineDiffCalculator', () {
    SqliteBackupData makeBackup({
      List<Map<String, dynamic>> transactions = const [],
      List<Map<String, dynamic>> accounts = const [],
      List<Map<String, dynamic>> assets = const [],
      List<Map<String, dynamic>> investmentLots = const [],
      List<Map<String, dynamic>> budgets = const [],
    }) {
      return SqliteBackupData(
        accountsCount: accounts.length,
        transactionsCount: transactions.length,
        transactions: transactions,
        accounts: accounts,
        assets: assets,
        investmentLots: investmentLots,
        budgets: budgets,
      );
    }

    test('reports no changes when current and target snapshots match identically', () {
      final txs = [
        {
          'id': 'tx-1',
          'transaction_type': 'expense',
          'amount_thb_satang': 15000,
          'amount_original_satang': 15000,
          'transaction_date': '2026-12-10T10:00:00.000',
          'note': 'กาแฟ',
          'category_id': 'cat-1',
          'source_account_id': 'acc-1',
          'deleted_at': null,
        },
      ];
      final current = makeBackup(transactions: txs);
      final target = makeBackup(transactions: txs);

      final report = TimeMachineDiffCalculator.compare(
        current: current,
        target: target,
      );

      expect(report.hasAnyChange, isFalse);
      expect(report.transactions.totalChanges, 0);
      expect(report.sampleChanges, isEmpty);
    });

    test('detects transactions that will restore, remove, and revert with integer satang precision', () {
      final current = makeBackup(
        transactions: [
          // tx-modified: current is 200.00 THB, past was 150.00 THB
          {
            'id': 'tx-mod',
            'transaction_type': 'expense',
            'amount_thb_satang': 20000,
            'amount_original_satang': 20000,
            'transaction_date': '2026-12-11T09:00:00.000',
            'note': 'ค่าข้าวกลางวัน',
            'category_id': 'cat-food',
            'source_account_id': 'acc-1',
            'deleted_at': null,
          },
          // tx-new: added after checkpoint -> will be removed when rolling back
          {
            'id': 'tx-new',
            'transaction_type': 'expense',
            'amount_thb_satang': 50000,
            'amount_original_satang': 50000,
            'transaction_date': '2026-12-12T11:00:00.000',
            'note': 'เติมน้ำมัน',
            'category_id': 'cat-car',
            'source_account_id': 'acc-1',
            'deleted_at': null,
          },
        ],
      );

      final target = makeBackup(
        transactions: [
          // tx-restored: exists in past, deleted/missing now -> will be restored
          {
            'id': 'tx-restored',
            'transaction_type': 'income',
            'amount_thb_satang': 1500000,
            'amount_original_satang': 1500000,
            'transaction_date': '2026-12-09T08:00:00.000',
            'note': 'เงินปันผล',
            'category_id': 'cat-div',
            'destination_account_id': 'acc-1',
            'deleted_at': null,
          },
          // tx-mod in past: 150.00 THB
          {
            'id': 'tx-mod',
            'transaction_type': 'expense',
            'amount_thb_satang': 15000,
            'amount_original_satang': 15000,
            'transaction_date': '2026-12-11T09:00:00.000',
            'note': 'ค่าข้าวกลางวัน',
            'category_id': 'cat-food',
            'source_account_id': 'acc-1',
            'deleted_at': null,
          },
        ],
      );

      final report = TimeMachineDiffCalculator.compare(
        current: current,
        target: target,
      );

      expect(report.hasAnyChange, isTrue);
      expect(report.transactions.willRestoreCount, 1);
      expect(report.transactions.willRemoveCount, 1);
      expect(report.transactions.willModifyCount, 1);

      expect(report.sampleChanges.length, 3);
      // Sorted newest first: 2026-12-12 (removed), 2026-12-11 (modified), 2026-12-09 (added)
      expect(report.sampleChanges[0].kind, TimeMachineChangeKind.removed);
      expect(report.sampleChanges[0].title, 'เติมน้ำมัน');
      expect(report.sampleChanges[1].kind, TimeMachineChangeKind.modified);
      expect(report.sampleChanges[1].currentAmountSatang, 20000);
      expect(report.sampleChanges[1].targetAmountSatang, 15000);
      expect(report.sampleChanges[2].kind, TimeMachineChangeKind.added);
      expect(report.sampleChanges[2].targetAmountSatang, 1500000);
    });

    test('detects missing BDMS investment lot and caps sampleChanges at 10', () {
      final bdmsAsset = {
        'id': 'asset-bdms',
        'symbol': 'BDMS',
        'name': 'Bangkok Dusit Medical Services',
        'asset_type': 'thai_stock',
        'deleted_at': null,
      };
      final targetLots = [
        {
          'id': 'lot-bdms-1',
          'asset_id': 'asset-bdms',
          'buy_transaction_id': 'tx-bdms',
          'buy_date': '2026-11-20T10:00:00.000',
          'quantity': '100.00000000',
          'remaining_quantity': '100.00000000',
          'total_cost_thb_satang': 285000,
          'remaining_cost_thb_satang': 285000,
          'status': 'open',
          'deleted_at': null,
        },
      ];

      final manyTargetTxs = List.generate(
        15,
        (i) => {
          'id': 'tx-$i',
          'transaction_type': 'expense',
          'amount_thb_satang': (i + 1) * 1000,
          'amount_original_satang': (i + 1) * 1000,
          'transaction_date': '2026-12-${(i + 1).toString().padLeft(2, '0')}T10:00:00.000',
          'note': 'รายการที่ $i',
          'deleted_at': null,
        },
      );

      final report = TimeMachineDiffCalculator.compare(
        current: makeBackup(assets: [bdmsAsset], investmentLots: const []),
        target: makeBackup(
          assets: [bdmsAsset],
          investmentLots: targetLots,
          transactions: manyTargetTxs,
        ),
      );

      expect(report.investmentLots.willRestoreCount, 1);
      expect(report.transactions.willRestoreCount, 15);
      expect(report.sampleChanges.length, TimeMachineDiffCalculator.maxSampleChanges);
    });
  });
}
