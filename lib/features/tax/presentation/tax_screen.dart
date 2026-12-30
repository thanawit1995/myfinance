import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/money/money.dart';
import '../../../core/services/export_excel_service.dart';
import '../../../core/services/export_pdf_service.dart';
import '../../../core/services/financial_reports_service.dart';
import '../../../core/theme/vault_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/tax_saving_fund_classifier.dart';
import 'tax_rules_edit_dialog.dart';

class TaxScreen extends ConsumerStatefulWidget {
  const TaxScreen({super.key});

  @override
  ConsumerState<TaxScreen> createState() => _TaxScreenState();
}

class _TaxScreenState extends ConsumerState<TaxScreen> {
  int _selectedTaxYear = DateTime.now().year;
  bool _isLoading = false;
  TaxPreparationReport? _taxReport;

  @override
  void initState() {
    super.initState();
    _loadTaxData();
  }

  Future<void> _loadTaxData() async {
    setState(() => _isLoading = true);
    try {
      final reportsService = ref.read(financialReportsServiceProvider);
      final report = await reportsService.generateTaxPreparationReport(_selectedTaxYear);
      if (mounted) {
        setState(() {
          _taxReport = report;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('เกิดข้อผิดพลาดในการโหลดข้อมูลภาษี: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _exportPdf() async {
    if (_taxReport == null) return;
    try {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('กำลังสร้างไฟล์ PDF ฝังฟอนต์ภาษาไทย...')),
      );
      final file = await ExportPdfService.exportTaxReportToPdf(_taxReport!);
      if (mounted) {
        await ExportPdfService.shareFile(context, file, subject: 'MyFinance Tax Report $_selectedTaxYear');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ส่งออก PDF ล้มเหลว: $e')));
      }
    }
  }

  Future<void> _exportExcel() async {
    if (_taxReport == null) return;
    try {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('กำลังสร้างไฟล์ Excel หลาย Sheet พร้อมสูตรคำนวณ...')),
      );
      final file = await ExportExcelService.exportComprehensiveReport(taxReport: _taxReport!);
      if (mounted) {
        await ExportExcelService.shareFile(context, file, subject: 'MyFinance Tax Report $_selectedTaxYear');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ส่งออก Excel ล้มเหลว: $e')));
      }
    }
  }

  List<int> _availableTaxYears() {
    final currentYear = DateTime.now().year;
    const minYear = 2024;
    if (currentYear < minYear) return [currentYear];
    return List.generate(currentYear - minYear + 1, (i) => currentYear - i);
  }

  @override
  Widget build(BuildContext context) {
    final report = _taxReport;
    final isDark = VaultTheme.isDark(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final border = VaultTheme.border(context);
    final accent = VaultTheme.accent(context);
    final hairlineColor = border.withValues(alpha: isDark ? 0.45 : 0.65);

    return Scaffold(
      backgroundColor: VaultTheme.background(context),
      appBar: AppBar(
        backgroundColor: VaultTheme.background(context),
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          isThai ? 'วางแผนภาษี (ภ.ง.ด. 90/91)' : 'Tax Planning',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: primaryText,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.tune_rounded, color: accent),
            tooltip: isThai ? 'แก้ไขกฎภาษีและค่าลดหย่อน' : 'Tax Rules & Deductions',
            onPressed: () async {
              final rule = await ref.read(taxDaoProvider).getTaxRule(_selectedTaxYear);
              if (context.mounted) {
                TaxRulesEditDialog.show(
                  context,
                  taxYear: _selectedTaxYear,
                  existingRule: rule,
                  onSaved: _loadTaxData,
                );
              }
            },
          ),
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: secondaryText),
            tooltip: isThai ? 'รีเฟรช' : 'Refresh',
            onPressed: _loadTaxData,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 0.7, color: hairlineColor),
        ),
      ),
      body: SafeArea(
        top: false,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : report == null
                ? Center(
                    child: Text(
                      isThai ? 'ไม่พบข้อมูลสำหรับปีภาษีนี้' : 'No data found for this tax year',
                      style: TextStyle(color: secondaryText),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _loadTaxData,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 920),
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
                          children: [
                            // 1. Tax Year Pill Selector (shows both CE & BE)
                            Row(
                              children: [
                                Icon(Icons.calendar_month_outlined, size: 17, color: accent),
                                const SizedBox(width: 6),
                                Text(
                                  isThai ? 'ปีภาษี' : 'Tax Year',
                                  style: TextStyle(
                                    fontFamily: VaultTheme.fontFamily,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                    color: primaryText,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: _availableTaxYears().map((y) {
                                        final beYear = y + 543;
                                        final isSelected = y == _selectedTaxYear;
                                        return Padding(
                                          padding: const EdgeInsets.only(right: 6),
                                          child: InkWell(
                                            borderRadius: BorderRadius.circular(999),
                                            onTap: () {
                                              if (y != _selectedTaxYear) {
                                                setState(() => _selectedTaxYear = y);
                                                _loadTaxData();
                                              }
                                            },
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                              decoration: BoxDecoration(
                                                color: isSelected
                                                    ? accent.withValues(alpha: isDark ? 0.24 : 0.14)
                                                    : VaultTheme.surfaceSubtle(context).withValues(alpha: isDark ? 0.45 : 0.65),
                                                borderRadius: BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                isThai ? 'ค.ศ. $y (พ.ศ. $beYear)' : 'CE $y (B.E. $beYear)',
                                                style: TextStyle(
                                                  fontFamily: VaultTheme.fontFamily,
                                                  fontSize: 12.5,
                                                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                                  color: isSelected ? accent : secondaryText,
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            // 2. Hero Tax Refund / Due Summary Block
                            _buildHeroSummaryBlock(context, report, isThai: isThai, isDark: isDark),
                            const SizedBox(height: 10),

                            // 3. Compact Legal Disclaimer Strip
                            _buildDisclaimerBanner(context, isThai: isThai, isDark: isDark),
                            const SizedBox(height: 12),

                            // 4. Dividend Strategy Callout
                            _buildDividendStrategyStrip(context, report, isThai: isThai, isDark: isDark),
                            const SizedBox(height: 18),

                            // 5. Minimal Flat P.N.D. Summary Breakdown
                            Text(
                              isThai ? 'สรุปรายการภาษี ภ.ง.ด.' : 'Tax Filing Summary (P.N.D.)',
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: primaryText,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Divider(height: 1, thickness: 0.7, color: hairlineColor),
                            const SizedBox(height: 6),
                            _buildDataRow(
                              context,
                              isThai ? '1. เงินได้พึงประเมินรวม (Gross Income)' : '1. Total Assessable Gross Income',
                              report.totalGrossIncomeSatang,
                            ),
                            _buildDataRow(
                              context,
                              isThai ? '2. หัก ค่าใช้จ่ายตามกฎหมาย' : '2. Less Standard Expense Deduction',
                              -report.totalExpenseDeductionsSatang,
                              isDeduction: true,
                            ),
                            _buildDataRow(
                              context,
                              isThai ? '3. เงินได้หลังหักค่าใช้จ่าย' : '3. Income after Expense Deductions',
                              report.totalGrossIncomeSatang - report.totalExpenseDeductionsSatang,
                            ),
                            _buildDataRow(
                              context,
                              isThai ? '4. หัก ค่าลดหย่อนรวม' : '4. Less Total Personal & Other Allowances',
                              -report.totalAllowancesSatang,
                              isDeduction: true,
                            ),
                            Divider(height: 14, thickness: 0.6, color: hairlineColor),
                            _buildDataRow(
                              context,
                              isThai ? '5. เงินได้สุทธิ (Net Taxable Income)' : '5. Net Taxable Income',
                              report.netTaxableIncomeSatang,
                              isBold: true,
                            ),
                            _buildDataRow(
                              context,
                              isThai ? '6. ภาษีคำนวณตามขั้นบันได (Progressive Tax)' : '6. Progressive Bracket Tax',
                              report.computedTaxSatang,
                            ),
                            _buildDataRow(
                              context,
                              isThai ? '7. หัก ภาษีหัก ณ ที่จ่ายรวม (WHT)' : '7. Less Total Withholding Tax (WHT)',
                              -report.totalWithholdingTaxSatang,
                              isDeduction: true,
                            ),
                            _buildDataRow(
                              context,
                              isThai ? '8. หัก เครดิตภาษีเงินปันผล' : '8. Less Dividend Tax Credit',
                              -report.totalDividendTaxCreditSatang,
                              isDeduction: true,
                            ),
                            Divider(height: 16, thickness: 0.9, color: hairlineColor),
                            _buildDataRow(
                              context,
                              report.isRefund
                                  ? (isThai ? 'ยอดเงินคืนภาษี' : 'Net Tax Refund')
                                  : (isThai ? 'ยอดภาษีที่ต้องชำระเพิ่ม' : 'Net Tax Due'),
                              report.netTaxDueSatang.abs(),
                              isBold: true,
                              textColor: report.isRefund
                                  ? VaultTheme.positive(context)
                                  : VaultTheme.negative(context),
                            ),
                            const SizedBox(height: 16),

                            // 6. Minimal Flat Expandable Audit Sections
                            Divider(height: 1, thickness: 0.7, color: hairlineColor),
                            _buildCalculationStepsTile(context, report, isThai: isThai, isDark: isDark),
                            Divider(height: 1, thickness: 0.7, color: hairlineColor),
                            _buildIncomeAuditTile(context, report, isThai: isThai, isDark: isDark),
                            Divider(height: 1, thickness: 0.7, color: hairlineColor),
                            _buildDeductionsAuditTile(context, report, isThai: isThai, isDark: isDark),
                            Divider(height: 1, thickness: 0.7, color: hairlineColor),
                            _buildRemittancesAuditTile(context, report, isThai: isThai, isDark: isDark),
                            Divider(height: 1, thickness: 0.7, color: hairlineColor),
                            const SizedBox(height: 22),

                            // 7. Export Buttons Row
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size(0, 46),
                                      backgroundColor: VaultTheme.positive(context),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(horizontal: 12),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    ),
                                    icon: const Icon(Icons.table_chart_outlined, size: 19),
                                    label: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        isThai ? 'ส่งออก Excel (.xlsx)' : 'Export Excel',
                                        maxLines: 1,
                                        style: const TextStyle(fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                    onPressed: _exportExcel,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(0, 46),
                                      foregroundColor: VaultTheme.negative(context),
                                      side: BorderSide(color: VaultTheme.negative(context).withValues(alpha: 0.65)),
                                      padding: const EdgeInsets.symmetric(horizontal: 12),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    ),
                                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 19),
                                    label: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        isThai ? 'ส่งออก PDF (A4)' : 'Export PDF',
                                        maxLines: 1,
                                        style: const TextStyle(fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                    onPressed: _exportPdf,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
      ),
    );
  }

  Widget _buildHeroSummaryBlock(
    BuildContext context,
    TaxPreparationReport report, {
    required bool isThai,
    required bool isDark,
  }) {
    final statusColor = report.isRefund ? VaultTheme.positive(context) : VaultTheme.negative(context);
    final bgColor = report.isRefund
        ? (isDark ? const Color(0xFF13261D) : const Color(0xFFF0FDF4))
        : (isDark ? const Color(0xFF28171A) : const Color(0xFFFEF2F2));
    final borderColor = statusColor.withValues(alpha: isDark ? 0.35 : 0.25);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 0.9),
      ),
      child: Column(
        children: [
          Text(
            report.isRefund
                ? (isThai ? 'ยอดที่ขอคืนภาษีได้ (Tax Refund)' : 'Estimated Tax Refund')
                : (isThai ? 'ยอดที่ต้องชำระภาษีเพิ่มเติม (Tax Due)' : 'Estimated Tax Due'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: VaultTheme.fontFamily,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: statusColor,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              Money(report.netTaxDueSatang.abs()).format(symbol: '฿'),
              style: VaultTheme.tabular(
                fontSize: 30,
                fontWeight: FontWeight.w800,
                color: statusColor,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              _buildSummaryPill(
                context,
                isThai ? 'ภาษีขั้นบันได' : 'Progressive Tax',
                Money(report.computedTaxSatang).format(symbol: '฿'),
              ),
              _buildSummaryPill(
                context,
                isThai ? 'หัก ณ ที่จ่าย (WHT)' : 'Withheld (WHT)',
                Money(report.totalWithholdingTaxSatang).format(symbol: '฿'),
              ),
              if (report.totalDividendTaxCreditSatang > 0)
                _buildSummaryPill(
                  context,
                  isThai ? 'เครดิตปันผล' : 'Dividend Credit',
                  Money(report.totalDividendTaxCreditSatang).format(symbol: '฿'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDisclaimerBanner(
    BuildContext context, {
    required bool isThai,
    required bool isDark,
  }) {
    final warnColor = isDark ? Colors.amber.shade300 : Colors.amber.shade900;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: warnColor.withValues(alpha: isDark ? 0.13 : 0.09),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: warnColor.withValues(alpha: 0.35), width: 0.8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, size: 18, color: warnColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isThai
                  ? 'คำเตือน: โปรแกรมนี้เป็นเครื่องมือคำนวณและประมาณการเพื่อเตรียมเอกสารยื่นภาษีเท่านั้น ไม่ถือเป็นคำแนะนำทางภาษีหรือเอกสารรับรองของทางราชการ โปรดตรวจสอบรายละเอียดกับกรมสรรพากรก่อนยื่นแบบจริง'
                  : 'Disclaimer: This tool estimates tax figures for filing preparation only. Please verify all details with the Revenue Department before filing.',
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontSize: 12,
                color: VaultTheme.primaryText(context),
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDividendStrategyStrip(
    BuildContext context,
    TaxPreparationReport report, {
    required bool isThai,
    required bool isDark,
  }) {
    final infoColor = isDark ? Colors.lightBlue.shade300 : Colors.blue.shade800;
    final diffFormatted = Money(report.dividendOptimization.taxDifferenceSatang).format(symbol: '฿');
    final msg = report.dividendOptimization.isFinalTaxBetter
        ? (isThai
            ? 'คำแนะนำ: เลือก Final Tax 10% ประหยัดกว่าการนำมารวมคำนวณ เป็นเงิน $diffFormatted'
            : 'Recommendation: Final Tax 10% saves $diffFormatted vs combining into progressive income')
        : (isThai
            ? 'คำแนะนำ: รวมปันผลเพื่อขอเครดิตภาษี คุ้มกว่า Final Tax 10% ได้รับเงินคืนเพิ่ม $diffFormatted'
            : 'Recommendation: Combine dividends for tax credit, saving/refund $diffFormatted vs Final Tax 10%');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: infoColor.withValues(alpha: isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: infoColor.withValues(alpha: 0.3), width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.analytics_outlined, size: 18, color: infoColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isThai ? 'เปรียบเทียบกลยุทธ์เงินปันผลหุ้นไทย' : 'Thai Stock Dividend Strategy',
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: VaultTheme.primaryText(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            msg,
            style: TextStyle(
              fontFamily: VaultTheme.fontFamily,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: infoColor,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCalculationStepsTile(
    BuildContext context,
    TaxPreparationReport report, {
    required bool isThai,
    required bool isDark,
  }) {
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final highlightColor = isDark ? Colors.lightBlue.shade300 : Colors.blue.shade800;

    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        childrenPadding: const EdgeInsets.only(bottom: 12),
        leading: Icon(Icons.format_list_numbered_rounded, color: VaultTheme.accent(context)),
        title: Text(
          isThai ? 'ขั้นตอนการคำนวณทีละบรรทัด (Audit Trail)' : 'Step-by-Step Calculation (Audit Trail)',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: primaryText,
          ),
        ),
        subtitle: Text(
          isThai ? 'ตรวจสอบสูตร ตัวเลข และขั้นบันไดภาษีอย่างละเอียด' : 'Detailed formulas, numbers and tax brackets',
          style: TextStyle(fontSize: 12, color: secondaryText),
        ),
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: VaultTheme.surfaceSubtle(context).withValues(alpha: isDark ? 0.55 : 0.65),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: report.calculationSteps.map((s) {
                final isHeading = s.startsWith('===') || s.startsWith('7.');
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    s,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: s.startsWith('===') ? highlightColor : primaryText,
                      fontWeight: isHeading ? FontWeight.w700 : FontWeight.normal,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIncomeAuditTile(
    BuildContext context,
    TaxPreparationReport report, {
    required bool isThai,
    required bool isDark,
  }) {
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final whtColor = isDark ? Colors.orange.shade300 : Colors.orange.shade800;

    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        childrenPadding: const EdgeInsets.only(bottom: 12),
        leading: Icon(Icons.receipt_long_rounded, color: VaultTheme.accent(context)),
        title: Text(
          isThai ? 'ตรวจสอบรายการเงินได้ (ราย Transaction)' : 'Income Audit (Per Transaction)',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: primaryText,
          ),
        ),
        subtitle: Text(
          report.incomeTransactions.isEmpty
              ? (isThai ? 'ไม่มีรายการเงินได้ในปีนี้' : 'No income transactions this year')
              : (isThai
                  ? 'ทั้งหมด ${report.incomeTransactions.length} รายการ (มีวันที่และหัก ณ ที่จ่ายชัดเจน)'
                  : '${report.incomeTransactions.length} transactions (dated with WHT details)'),
          style: TextStyle(fontSize: 12, color: secondaryText),
        ),
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: VaultTheme.surfaceSubtle(context).withValues(alpha: isDark ? 0.55 : 0.65),
              borderRadius: BorderRadius.circular(12),
            ),
            child: report.incomeTransactions.isEmpty
                ? Text(
                    isThai ? 'ไม่พบรายการเงินได้ในปีภาษีนี้' : 'No income recorded for this tax year',
                    style: TextStyle(fontSize: 12.5, color: secondaryText),
                  )
                : Column(
                    children: report.incomeTransactions.map((tx) {
                      final dateStr = DateFormat('yyyy-MM-dd').format(tx.transactionDate);
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              dateStr,
                              style: VaultTheme.tabular(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: secondaryText,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _formatTaxCategory(tx.taxCategory),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: primaryText,
                                    ),
                                  ),
                                  if (tx.description.isNotEmpty)
                                    Text(
                                      tx.description,
                                      style: TextStyle(fontSize: 11.5, color: secondaryText),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '+${Money(tx.amountThbSatang).format(symbol: '฿')}',
                                  style: VaultTheme.tabular(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: VaultTheme.positive(context),
                                  ),
                                ),
                                if (tx.withholdingTaxSatang > 0)
                                  Text(
                                    '${isThai ? "หัก ณ ที่จ่าย" : "WHT"} ${Money(tx.withholdingTaxSatang).format(symbol: '฿')}',
                                    style: VaultTheme.tabular(fontSize: 11, color: whtColor),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeductionsAuditTile(
    BuildContext context,
    TaxPreparationReport report, {
    required bool isThai,
    required bool isDark,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final accent = VaultTheme.accent(context);
    final fundCount = report.taxSavingFundPurchases.length;
    final allowancesStr = Money(report.totalAllowancesSatang).format(symbol: '฿');

    Color badgeColorFor(String code) {
      switch (code) {
        case TaxSavingFundClassifier.codeRmf:
          return isDark ? Colors.indigo.shade300 : Colors.indigo.shade700;
        case TaxSavingFundClassifier.codeThaiEsg:
          return isDark ? Colors.teal.shade300 : Colors.teal.shade700;
        case TaxSavingFundClassifier.codeThaiEsgx:
          return isDark ? Colors.green.shade300 : Colors.green.shade800;
        case TaxSavingFundClassifier.codeSsf:
          return isDark ? Colors.amber.shade300 : Colors.amber.shade900;
        default:
          return accent;
      }
    }

    String labelForDeduction(String code, String fallbackName) {
      switch (code) {
        case 'gpf':
          return isThai ? 'เงินสะสม กบข.' : 'GPF Pension Fund';
        case 'provident_fund':
          return isThai ? 'กองทุนสำรองเลี้ยงชีพ (PVD)' : 'Provident Fund (PVD)';
        case 'life_insurance':
          return isThai ? 'เบี้ยประกันชีวิต/ออมทรัพย์' : 'Life & Savings Insurance';
        case 'health_insurance':
          return isThai ? 'เบี้ยประกันสุขภาพ' : 'Health Insurance';
        case 'social_security':
          return isThai ? 'ประกันสังคม' : 'Social Security';
        case 'home_loan':
          return isThai ? 'ดอกเบี้ยบ้าน' : 'Home Loan Interest';
        case 'rmf':
        case 'ssf':
        case 'thai_esg':
        case 'thai_esgx':
          return TaxSavingFundClassifier.labelForCode(code, isThai: isThai);
        default:
          return fallbackName;
      }
    }

    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        childrenPadding: const EdgeInsets.only(bottom: 12),
        leading: Icon(Icons.savings_outlined, color: VaultTheme.accent(context)),
        title: Text(
          l10n.taxDeductionsAuditTitle,
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: primaryText,
          ),
        ),
        subtitle: Text(
          l10n.taxDeductionsAuditSubtitle(allowancesStr, fundCount),
          style: TextStyle(fontSize: 12, color: secondaryText),
        ),
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: VaultTheme.surfaceSubtle(context).withValues(alpha: isDark ? 0.55 : 0.65),
              borderRadius: BorderRadius.circular(12),
            ),
            child: (report.deductions.isEmpty && report.taxSavingFundPurchases.isEmpty)
                ? Text(
                    l10n.taxDeductionsAuditEmpty,
                    style: TextStyle(fontSize: 12.5, color: secondaryText),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ...report.deductions.map((d) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3.5),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    labelForDeduction(d.code, d.name),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      fontSize: 12.5,
                                      color: primaryText,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  Money(d.amountSatang).format(symbol: '฿'),
                                  style: VaultTheme.tabular(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: primaryText,
                                  ),
                                ),
                              ],
                            ),
                          )),
                      if (report.taxSavingFundPurchases.isNotEmpty) ...[
                        Divider(height: 18, color: VaultTheme.border(context).withValues(alpha: 0.5)),
                        Text(
                          l10n.taxSavingFundsSectionTitle,
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: primaryText,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...report.taxSavingFundPurchases.map((f) {
                          final dateStr = DateFormat('yyyy-MM-dd').format(f.buyDate.toLocal());
                          final badgeColor = badgeColorFor(f.deductionCode);
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4.5),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Text(
                                  dateStr,
                                  style: VaultTheme.tabular(fontSize: 11.5, color: secondaryText),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        f.symbol,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: VaultTheme.fontFamily,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: primaryText,
                                        ),
                                      ),
                                      if (f.assetName.isNotEmpty && f.assetName != f.symbol)
                                        Text(
                                          f.assetName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: VaultTheme.fontFamily,
                                            fontSize: 11,
                                            color: secondaryText,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: badgeColor.withValues(alpha: isDark ? 0.22 : 0.12),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    TaxSavingFundClassifier.shortBadgeForCode(f.deductionCode),
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: badgeColor,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  Money(f.amountThbSatang).format(symbol: '฿'),
                                  style: VaultTheme.tabular(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: primaryText,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildRemittancesAuditTile(
    BuildContext context,
    TaxPreparationReport report, {
    required bool isThai,
    required bool isDark,
  }) {
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final totalRemitStr = Money(report.totalRemittanceSatang).format(symbol: '฿');
    final taxableStr = Money(report.totalRemittanceTaxableSatang).format(symbol: '฿');
    final principalStr = Money(report.totalRemittancePrincipalSatang).format(symbol: '฿');

    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        childrenPadding: const EdgeInsets.only(bottom: 12),
        leading: Icon(Icons.flight_land_rounded, color: VaultTheme.positive(context)),
        title: Text(
          isThai ? 'ตรวจสอบเงินโอนกลับเข้าไทย (FIFO / เงินต้น / กำไร)' : 'Foreign Remittance Audit (FIFO)',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: primaryText,
          ),
        ),
        subtitle: Text(
          report.remittances.isEmpty
              ? (isThai ? 'ไม่มีการโอนเงินกลับเข้าไทยในปีนี้' : 'No foreign remittances this year')
              : (isThai
                  ? 'นำเข้าสุทธิ $totalRemitStr (กำไร $taxableStr / เงินต้นยกเว้น $principalStr)'
                  : 'Net inward $totalRemitStr (Profit $taxableStr / Exempt $principalStr)'),
          style: TextStyle(fontSize: 12, color: secondaryText),
        ),
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: VaultTheme.surfaceSubtle(context).withValues(alpha: isDark ? 0.55 : 0.65),
              borderRadius: BorderRadius.circular(12),
            ),
            child: report.remittances.isEmpty
                ? Text(
                    isThai ? 'ไม่พบรายการโอนเงินกลับเข้าไทยในปีภาษีนี้' : 'No remittances recorded for this tax year',
                    style: TextStyle(fontSize: 12.5, color: secondaryText),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildRemittanceStat(
                        context,
                        isThai ? 'ยอดโอนเงินกลับเข้าไทยรวม:' : 'Total Inward Remittances:',
                        totalRemitStr,
                      ),
                      Divider(height: 12, color: VaultTheme.border(context).withValues(alpha: 0.5)),
                      _buildRemittanceStat(
                        context,
                        isThai ? 'ส่วนที่เป็นเงินต้นเดิม (ยกเว้นภาษี):' : 'Principal Portion (Exempt):',
                        principalStr,
                        valueColor: VaultTheme.positive(context),
                      ),
                      const SizedBox(height: 4),
                      _buildRemittanceStat(
                        context,
                        isThai ? 'ส่วนกำไร/ผลตอบแทน (ต้องนำมาคำนวณภาษี):' : 'Profit Portion (Taxable):',
                        taxableStr,
                        valueColor: isDark ? Colors.orange.shade300 : Colors.orange.shade800,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        isThai ? 'รายการโอนเงินกลับเข้าไทย:' : 'Remittance Records:',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: primaryText),
                      ),
                      const SizedBox(height: 6),
                      ...report.remittances.map((remit) {
                        final dateStr = DateFormat('yyyy-MM-dd').format(remit.remittanceDate);
                        final badgeColor = remit.isTaxable
                            ? (isDark ? Colors.orange.shade300 : Colors.orange.shade800)
                            : VaultTheme.positive(context);
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Text(dateStr, style: VaultTheme.tabular(fontSize: 11.5, color: secondaryText)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${remit.currency} (${remit.statusLabel})',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12, color: primaryText),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                Money(remit.amountThbSatang).format(symbol: '฿'),
                                style: VaultTheme.tabular(fontSize: 12, fontWeight: FontWeight.w700, color: primaryText),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: badgeColor.withValues(alpha: isDark ? 0.2 : 0.12),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  remit.isTaxable
                                      ? (isThai ? 'คิดภาษี' : 'Taxable')
                                      : (isThai ? 'ยกเว้น' : 'Exempt'),
                                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: badgeColor),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildRemittanceStat(
    BuildContext context,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(fontSize: 12, color: VaultTheme.primaryText(context)),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: VaultTheme.tabular(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: valueColor ?? VaultTheme.primaryText(context),
          ),
        ),
      ],
    );
  }

  String _formatTaxCategory(String? cat) {
    switch (cat) {
      case 'salary_40_1':
        return 'เงินเดือน/โบนัส (40(1))';
      case 'hire_40_2':
        return 'รับจ้าง/ฟรีแลนซ์ (40(2))';
      case 'dividend_40_4a':
        return 'เงินปันผล/ดอกเบี้ย (40(4))';
      case 'capital_gain_foreign':
        return 'กำไรหุ้นต่างประเทศนำเข้าไทย (40(4)(ก))';
      case 'commercial_40_8':
        return 'ธุรกิจ/พาณิชย์/อื่นๆ (40(8))';
      default:
        return cat ?? 'เงินได้ทั่วไป';
    }
  }

  Widget _buildSummaryPill(BuildContext context, String label, String value) {
    final isDark = VaultTheme.isDark(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: VaultTheme.surface(context).withValues(alpha: isDark ? 0.85 : 0.9),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: VaultTheme.border(context).withValues(alpha: 0.6), width: 0.7),
      ),
      child: Text(
        '$label: $value',
        style: VaultTheme.tabular(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: VaultTheme.primaryText(context),
        ),
      ),
    );
  }

  Widget _buildDataRow(
    BuildContext context,
    String label,
    int amountSatang, {
    bool isBold = false,
    bool isDeduction = false,
    Color? textColor,
  }) {
    final formatted = Money(amountSatang.abs()).format(symbol: '฿');
    final displayColor = textColor ?? VaultTheme.primaryText(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontSize: 13,
                fontWeight: isBold ? FontWeight.w700 : FontWeight.normal,
                color: displayColor,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            isDeduction ? '- $formatted' : formatted,
            style: VaultTheme.tabular(
              fontSize: 13,
              fontWeight: isBold ? FontWeight.w700 : FontWeight.w600,
              color: displayColor,
            ),
          ),
        ],
      ),
    );
  }
}
