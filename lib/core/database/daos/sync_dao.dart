import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/conflict_logs_table.dart';
import '../tables/transactions_table.dart';
import '../tables/accounts_table.dart';
import '../tables/categories_table.dart';

part 'sync_dao.g.dart';

@DriftAccessor(tables: [ConflictLogs, Transactions, Accounts, Categories])
class SyncDao extends DatabaseAccessor<AppDatabase> with _$SyncDaoMixin {
  SyncDao(super.db);

  Future<void> recordConflict(ConflictLogsCompanion conflict) =>
      into(conflictLogs).insert(conflict);

  Future<List<ConflictLog>> getAllConflicts() {
    return (select(conflictLogs)..orderBy([(t) => OrderingTerm.desc(t.createdAt)])).get();
  }

  Future<int> clearAllConflicts() => delete(conflictLogs).go();

  Future<int> countPendingSync(DateTime? lastSyncTime) async {
    final txCountExp = transactions.id.count();
    final accCountExp = accounts.id.count();
    final catCountExp = categories.id.count();

    final txQuery = selectOnly(transactions)..addColumns([txCountExp]);
    final accQuery = selectOnly(accounts)..addColumns([accCountExp]);
    final catQuery = selectOnly(categories)..addColumns([catCountExp]);

    if (lastSyncTime != null) {
      txQuery.where(transactions.updatedAt.isBiggerThanValue(lastSyncTime));
      accQuery.where(accounts.updatedAt.isBiggerThanValue(lastSyncTime));
      catQuery.where(categories.updatedAt.isBiggerThanValue(lastSyncTime));
    }

    final txCount = await txQuery.map((row) => row.read(txCountExp) ?? 0).getSingle();
    final accCount = await accQuery.map((row) => row.read(accCountExp) ?? 0).getSingle();
    final catCount = await catQuery.map((row) => row.read(catCountExp) ?? 0).getSingle();

    return txCount + accCount + catCount;
  }
}
