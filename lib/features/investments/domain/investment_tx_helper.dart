import '../../../core/database/app_database.dart';

/// Single source of truth for detecting ledger transactions that are owned by
/// the investment module (buy/sell lots or dividends/interest).
class InvestmentTxHelper {
  InvestmentTxHelper._();

  static bool isInvestmentBuy(Transaction tx) =>
      tx.tag?.startsWith('investment_buy:') == true;

  static bool isInvestmentSell(Transaction tx) =>
      tx.tag?.startsWith('investment_sell:') == true;

  static bool isInvestmentIncome(Transaction tx) =>
      tx.tag?.startsWith('investment_income:') == true;

  /// Returns `true` for any transaction managed by the Investments portfolio
  /// so direct editing or duplicating from the general ledger stays locked.
  static bool isInvestmentLinked(Transaction tx) =>
      isInvestmentBuy(tx) || isInvestmentSell(tx) || isInvestmentIncome(tx);
}
