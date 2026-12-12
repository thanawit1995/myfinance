import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/money/money.dart';
import '../../../core/services/export_excel_service.dart';
import '../../../core/services/export_pdf_service.dart';
import '../../../core/services/financial_reports_service.dart';
import '../../../core/theme/vault_theme.dart';
import '../../financial_health/domain/models/health_metric_result.dart';
import '../../../core/widgets/app_dropdown.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  int _selectedReportIndex = 0;

  // Filter parameters
  int _selectedYear = DateTime.now().year;
  int _selectedMonth = DateTime.now().month;
  DateTime _startDate = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _endDate = DateTime.now();

  bool _isLoading = false;

  MonthlySummaryReport? _monthlyReport;
  AnnualSummaryReport? _annualReport;
  CashFlowStatementReport? _cashFlowReport;
  PersonalBalanceSheetReport? _balanceSheetReport;
  InvestmentPortfolioReport? _portfolioReport;
  TaxPreparationReport? _taxReport;
  FinancialHealthSummary? _healthReport;

  final _reportTitles = [
    '1. สรุปรายเดือน',
    '2. สรุปรายปี',
    '3. งบกระแสเงินสด',
    '4. งบดุลส่วนบุคคล',
    '5. พอร์ตการลงทุน',
    '6. ชุดเตรียมยื่นภาษี',
    '7. สุขภาพการเงิน',
  ];

  @override
  void initState() {
    super.initState();
    _loadSelectedReport();
  }

  Future<void> _loadSelectedReport() async {
    setState(() => _isLoading = true);
    final service = ref.read(financialReportsServiceProvider);

    try {
      switch (_selectedReportIndex) {
        case 0:
          _monthlyReport = await service.generateMonthlySummary(_selectedYear, _selectedMonth);
          break;
        case 1:
          _annualReport = await service.generateAnnualSummary(_selectedYear);
          break;
        case 2:
          _cashFlowReport = await service.generateCashFlowStatement(_startDate, _endDate);
          break;
        case 3:
          _balanceSheetReport = await service.generatePersonalBalanceSheet(_endDate);
          break;
        case 4:
          _portfolioReport = await service.generateInvestmentPortfolioReport();
          break;
        case 5:
          _taxReport = await service.generateTaxPreparationReport(_selectedYear);
          break;
        case 6:
          _healthReport = await service.generateFinancialHealthReport();
          break;
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('เกิดข้อผิดพลาดในการโหลดรายงาน: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _exportExcel() async {
    try {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('กำลังสร้างไฟล์ Excel รวมทุกรายงานพร้อมสูตรคำนวณ...')),
      );

      final service = ref.read(financialReportsServiceProvider);
      // Fetch all reports to package into Excel sheets
      final m = _monthlyReport ?? await service.generateMonthlySummary(_selectedYear, _selectedMonth);
      final a = _annualReport ?? await service.generateAnnualSummary(_selectedYear);
      final c = _cashFlowReport ?? await service.generateCashFlowStatement(_startDate, _endDate);
      final b = _balanceSheetReport ?? await service.generatePersonalBalanceSheet(_endDate);
      final p = _portfolioReport ?? await service.generateInvestmentPortfolioReport();
      final t = _taxReport ?? await service.generateTaxPreparationReport(_selectedYear);

      final file = await ExportExcelService.exportComprehensiveReport(
        monthly: m,
        annual: a,
        cashFlow: c,
        balanceSheet: b,
        portfolio: p,
        taxReport: t,
      );

      if (mounted) {
        await ExportExcelService.shareFile(context, file, subject: 'MyFinance Comprehensive Report');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ส่งออก Excel ล้มเหลว: $e')));
      }
    }
  }

  Future<void> _exportPdf() async {
    try {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('กำลังสร้างไฟล์ PDF ฝังฟอนต์ไทย...')),
      );

      if (_selectedReportIndex == 0 && _monthlyReport != null) {
        final bytes = await ExportPdfService.generateMonthlySummaryPdfBytes(_monthlyReport!);
        if (mounted) {
          await ExportPdfService.previewOrSharePdf(
            bytes: bytes,
            filename: 'MyFinance_Monthly_${_monthlyReport!.year}_${_monthlyReport!.month}.pdf',
            subject: 'Monthly Summary Report',
            context: context,
          );
        }
      } else if (_selectedReportIndex == 1) {
        final service = ref.read(financialReportsServiceProvider);
        final detailedReport = await service.generateAnnualDetailedReport(_selectedYear);
        final bytes = await ExportPdfService.generateAnnualSummaryLandscapePdfBytes(detailedReport);
        if (mounted) {
          await ExportPdfService.previewOrSharePdf(
            bytes: bytes,
            filename: 'MyFinance_Annual_${_selectedYear}_Landscape.pdf',
            subject: 'Annual Financial Summary $_selectedYear',
            context: context,
          );
        }
      } else if (_selectedReportIndex == 3 && _balanceSheetReport != null) {
        final bytes = await ExportPdfService.generateBalanceSheetPdfBytes(_balanceSheetReport!);
        if (mounted) {
          await ExportPdfService.previewOrSharePdf(
            bytes: bytes,
            filename: 'MyFinance_BalanceSheet_${_balanceSheetReport!.asOfDate.year}.pdf',
            subject: 'Balance Sheet Report',
            context: context,
          );
        }
      } else if (_selectedReportIndex == 5 && _taxReport != null) {
        final bytes = await ExportPdfService.generateTaxReportPdfBytes(_taxReport!);
        if (mounted) {
          await ExportPdfService.previewOrSharePdf(
            bytes: bytes,
            filename: 'MyFinance_Tax_${_taxReport!.taxYear}.pdf',
            subject: 'Tax Preparation Report',
            context: context,
          );
        }
      } else {
        // Default to tax or monthly PDF
        final service = ref.read(financialReportsServiceProvider);
        final report = await service.generateTaxPreparationReport(_selectedYear);
        final bytes = await ExportPdfService.generateTaxReportPdfBytes(report);
        if (mounted) {
          await ExportPdfService.previewOrSharePdf(
            bytes: bytes,
            filename: 'MyFinance_Report_$_selectedYear.pdf',
            subject: 'MyFinance Report',
            context: context,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ส่งออก PDF ล้มเหลว: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = VaultTheme.isDark(context);
    final bg = VaultTheme.background(context);
    final surface = VaultTheme.surface(context);
    final surfaceSubtle = VaultTheme.surfaceSubtle(context);
    final border = VaultTheme.border(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final accent = VaultTheme.accent(context);
    final hairlineColor = border.withValues(alpha: isDark ? 0.45 : 0.7);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: surface,
        foregroundColor: primaryText,
        title: Text(
          'ระบบรายงานการเงิน (7 Reports)',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 16.5,
            fontWeight: FontWeight.w700,
            color: primaryText,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.table_chart_outlined, color: VaultTheme.positive(context)),
            tooltip: 'ส่งออก Excel รวม (.xlsx)',
            onPressed: _exportExcel,
          ),
          IconButton(
            icon: Icon(Icons.picture_as_pdf_outlined, color: VaultTheme.negative(context)),
            tooltip: 'ส่งออก PDF',
            onPressed: _exportPdf,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadSelectedReport,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 0.6, color: hairlineColor),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              children: [
                // Report Selector Tabs (Compact Minimal Pills)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: surface,
                    border: Border(bottom: BorderSide(color: hairlineColor, width: 0.6)),
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: List.generate(_reportTitles.length, (index) {
                        final isSelected = _selectedReportIndex == index;
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () {
                              if (_selectedReportIndex != index) {
                                setState(() => _selectedReportIndex = index);
                                _loadSelectedReport();
                              }
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? accent.withValues(alpha: isDark ? 0.22 : 0.14)
                                    : surfaceSubtle.withValues(alpha: isDark ? 0.45 : 0.6),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: isSelected
                                      ? accent.withValues(alpha: isDark ? 0.7 : 0.6)
                                      : border.withValues(alpha: 0.5),
                                  width: isSelected ? 1.0 : 0.6,
                                ),
                              ),
                              child: Text(
                                _reportTitles[index],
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
                      }),
                    ),
                  ),
                ),

                // Date Filter Toolbar
                _buildFilterToolbar(),

                // Main Report Content
                Expanded(
                  child: _isLoading
                      ? Center(child: CircularProgressIndicator(color: accent))
                      : _buildReportContent(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFilterToolbar() {
    final bg = VaultTheme.surface(context);
    final borderColor = VaultTheme.border(context);
    final textColor = VaultTheme.primaryText(context);
    final muted = VaultTheme.mutedText(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        border: Border(bottom: BorderSide(color: borderColor, width: 0.75)),
      ),
      child: Row(
        children: [
          if (_selectedReportIndex == 0) ...[
            // Month & Year Filter
            Icon(Icons.calendar_today, size: 16, color: muted),
            const SizedBox(width: 8),
            AppDropdownButton<int>(
              value: _selectedMonth,
              dropdownColor: bg,
              style: TextStyle(color: textColor, fontFamily: VaultTheme.fontFamily, fontSize: 13, fontWeight: FontWeight.w600),
              underline: const SizedBox.shrink(),
              isDense: true,
              items: List.generate(
                12,
                (i) => DropdownMenuItem(value: i + 1, child: Text('เดือน ${i + 1}')),
              ),
              onChanged: (m) {
                if (m != null) {
                  setState(() => _selectedMonth = m);
                  _loadSelectedReport();
                }
              },
            ),
            const SizedBox(width: 8),
            AppDropdownButton<int>(
              value: _selectedYear,
              dropdownColor: bg,
              style: TextStyle(color: textColor, fontFamily: VaultTheme.fontFamily, fontSize: 13, fontWeight: FontWeight.w600),
              underline: const SizedBox.shrink(),
              isDense: true,
              items: const [
                DropdownMenuItem(value: 2024, child: Text('2024')),
                DropdownMenuItem(value: 2025, child: Text('2025')),
                DropdownMenuItem(value: 2026, child: Text('2026')),
              ],
              onChanged: (y) {
                if (y != null) {
                  setState(() => _selectedYear = y);
                  _loadSelectedReport();
                }
              },
            ),
          ] else if (_selectedReportIndex == 1 || _selectedReportIndex == 5) ...[
            // Year only filter (Tax report shows CE + BE)
            Icon(Icons.calendar_today, size: 16, color: muted),
            const SizedBox(width: 8),
            AppDropdownButton<int>(
              value: _selectedYear,
              dropdownColor: bg,
              style: TextStyle(color: textColor, fontFamily: VaultTheme.fontFamily, fontSize: 13, fontWeight: FontWeight.w600),
              underline: const SizedBox.shrink(),
              isDense: true,
              items: [2024, 2025, 2026].map((y) {
                final label = _selectedReportIndex == 5
                    ? 'ปี $y (พ.ศ. ${y + 543})'
                    : 'ปี $y';
                return DropdownMenuItem(value: y, child: Text(label));
              }).toList(),
              onChanged: (y) {
                if (y != null) {
                  setState(() => _selectedYear = y);
                  _loadSelectedReport();
                }
              },
            ),
          ] else if (_selectedReportIndex == 2) ...[
            // Arbitrary Date Range Filter
            Icon(Icons.date_range, size: 16, color: muted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${DateFormat('dd/MM/yy').format(_startDate)} - ${DateFormat('dd/MM/yy').format(_endDate)}',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: textColor),
              ),
            ),
            TextButton.icon(
              icon: Icon(Icons.edit_calendar, size: 16, color: VaultTheme.accent(context)),
              label: Text('เลือกช่วงเวลา', style: TextStyle(color: VaultTheme.accent(context))),
              onPressed: () async {
                final picked = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2030),
                  initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
                );
                if (picked != null) {
                  setState(() {
                    _startDate = picked.start;
                    _endDate = picked.end;
                  });
                  _loadSelectedReport();
                }
              },
            ),
          ] else ...[
            Icon(Icons.info_outline, size: 16, color: muted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'ข้อมูลสถานะปัจจุบัน ณ วันที่ ${DateFormat('dd/MM/yyyy').format(DateTime.now())}',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: VaultTheme.secondaryText(context)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReportContent() {
    switch (_selectedReportIndex) {
      case 0:
        return _buildMonthlyView();
      case 1:
        return _buildAnnualView();
      case 2:
        return _buildCashFlowView();
      case 3:
        return _buildBalanceSheetView();
      case 4:
        return _buildPortfolioView();
      case 5:
        return _buildTaxView();
      case 6:
        return _buildHealthView();
      default:
        return const SizedBox.shrink();
    }
  }

  String _fmtSatang(int satang) => Money(satang).format(symbol: '฿');

  Widget _buildFlatListSection(List<Widget> rows) {
    final hairline = VaultTheme.border(context)
        .withValues(alpha: VaultTheme.isDark(context) ? 0.45 : 0.7);
    if (rows.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: Text(
            'ไม่มีรายการ',
            style: TextStyle(
              fontFamily: VaultTheme.fontFamily,
              fontSize: 12.5,
              color: VaultTheme.mutedText(context),
            ),
          ),
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < rows.length; i++) ...[
          rows[i],
          if (i < rows.length - 1) Divider(height: 1, thickness: 0.6, color: hairline),
        ],
      ],
    );
  }

  Widget _buildFlatReportRow({
    Widget? leading,
    required String title,
    String? subtitle,
    required Widget trailing,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 10),
      child: Row(
        children: [
          if (leading != null) ...[
            leading,
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                    color: VaultTheme.primaryText(context),
                  ),
                ),
                if (subtitle != null && subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 12,
                      color: VaultTheme.secondaryText(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          trailing,
        ],
      ),
    );
  }

  Widget _buildMonthlyView() {
    final r = _monthlyReport;
    if (r == null) return const Center(child: Text('ไม่มีข้อมูล'));

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildMetricCards(
          'รายได้รวม: ${_fmtSatang(r.totalIncomeSatang)}',
          'รายจ่ายรวม: ${_fmtSatang(r.totalExpenseSatang)}',
          'เงินออมสุทธิ: ${_fmtSatang(r.netSavingsSatang)} (${r.savingsRatePercent.toStringAsFixed(1)}%)',
        ),
        const SizedBox(height: 18),
        Text(
          'เปรียบเทียบค่าใช้จ่ายกับงบประมาณรายหมวดหมู่',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontWeight: FontWeight.bold,
            fontSize: 14.5,
            color: VaultTheme.primaryText(context),
          ),
        ),
        const SizedBox(height: 6),
        _buildFlatListSection(
          r.categories.map((c) {
            return _buildFlatReportRow(
              title: c.categoryName,
              subtitle: 'งบประมาณ: ${_fmtSatang(c.budgetSatang)} (${c.percentOfBudget.toStringAsFixed(0)}%)',
              trailing: Text(
                _fmtSatang(c.actualSatang),
                style: VaultTheme.tabular(
                  fontWeight: FontWeight.bold,
                  fontSize: 13.5,
                  color: c.varianceSatang < 0 ? VaultTheme.negative(context) : VaultTheme.positive(context),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildAnnualView() {
    final r = _annualReport;
    if (r == null) return const Center(child: Text('ไม่มีข้อมูล'));

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildMetricCards(
          'รายได้ทั้งปี: ${_fmtSatang(r.totalIncomeSatang)}',
          'รายจ่ายทั้งปี: ${_fmtSatang(r.totalExpenseSatang)}',
          'เงินออมสุทธิ: ${_fmtSatang(r.netSavingsSatang)}',
        ),
        const SizedBox(height: 18),
        Text(
          'สรุป 12 เดือนเรียงกัน',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontWeight: FontWeight.bold,
            fontSize: 14.5,
            color: VaultTheme.primaryText(context),
          ),
        ),
        const SizedBox(height: 6),
        _buildFlatListSection(
          r.months.map((m) {
            return _buildFlatReportRow(
              leading: CircleAvatar(
                radius: 15,
                backgroundColor: VaultTheme.surfaceSubtle(context),
                child: Text(
                  '${m.month}',
                  style: TextStyle(
                    color: VaultTheme.primaryText(context),
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              title: 'เดือนที่ ${m.month}',
              subtitle: 'รายได้: ${_fmtSatang(m.incomeSatang)} | จ่าย: ${_fmtSatang(m.expenseSatang)}',
              trailing: Text(
                _fmtSatang(m.netSatang),
                style: VaultTheme.tabular(
                  fontWeight: FontWeight.bold,
                  fontSize: 13.5,
                  color: m.netSatang >= 0 ? VaultTheme.positive(context) : VaultTheme.negative(context),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildCashFlowView() {
    final r = _cashFlowReport;
    if (r == null) return const Center(child: Text('ไม่มีข้อมูล'));

    final hairline = VaultTheme.border(context)
        .withValues(alpha: VaultTheme.isDark(context) ? 0.45 : 0.7);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: VaultTheme.surfaceSubtle(context)
                .withValues(alpha: VaultTheme.isDark(context) ? 0.55 : 0.45),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: VaultTheme.border(context), width: 0.7),
          ),
          child: Column(
            children: [
              Text(
                'กระแสเงินสดสุทธิ (Net Cash Flow)',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: VaultTheme.secondaryText(context)),
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  _fmtSatang(r.netCashFlowSatang),
                  style: VaultTheme.tabular(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: r.netCashFlowSatang >= 0 ? VaultTheme.positive(context) : VaultTheme.negative(context),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _buildSectionCard('กิจกรรมดำเนินงาน (Operating Activities)', r.netOperatingSatang, r.operatingItems),
        Divider(height: 1, thickness: 0.6, color: hairline),
        _buildSectionCard('กิจกรรมลงทุน (Investing Activities)', r.netInvestingSatang, r.investingItems),
        Divider(height: 1, thickness: 0.6, color: hairline),
        _buildSectionCard('กิจกรรมจัดหาเงิน (Financing Activities)', r.netFinancingSatang, r.financingItems),
      ],
    );
  }

  Widget _buildBalanceSheetView() {
    final r = _balanceSheetReport;
    if (r == null) return const Center(child: Text('ไม่มีข้อมูล'));

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: VaultTheme.surfaceSubtle(context)
                .withValues(alpha: VaultTheme.isDark(context) ? 0.55 : 0.45),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: VaultTheme.border(context), width: 0.7),
          ),
          child: Column(
            children: [
              Text(
                'ความมั่งคั่งสุทธิ (Net Worth)',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: VaultTheme.secondaryText(context)),
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  _fmtSatang(r.netWorthSatang),
                  style: VaultTheme.tabular(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: VaultTheme.accent(context),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'สินทรัพย์รวม: ${_fmtSatang(r.totalAssetsSatang)} | หนี้สินรวม: ${_fmtSatang(r.totalLiabilitiesSatang)}',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: VaultTheme.secondaryText(context)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text('สินทรัพย์ (Assets)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: VaultTheme.positive(context))),
        const SizedBox(height: 6),
        _buildFlatListSection(
          r.assetItems
              .map((a) => _buildFlatReportRow(
                    title: a.name,
                    subtitle: a.category,
                    trailing: Text(
                      _fmtSatang(a.valueSatang),
                      style: VaultTheme.tabular(fontWeight: FontWeight.bold, color: VaultTheme.primaryText(context)),
                    ),
                  ))
              .toList(),
        ),
        const SizedBox(height: 18),
        Text('หนี้สิน (Liabilities)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: VaultTheme.negative(context))),
        const SizedBox(height: 6),
        _buildFlatListSection(
          r.liabilityItems
              .map((l) => _buildFlatReportRow(
                    title: l.name,
                    subtitle: l.category,
                    trailing: Text(
                      _fmtSatang(l.valueSatang),
                      style: VaultTheme.tabular(fontWeight: FontWeight.bold, color: VaultTheme.primaryText(context)),
                    ),
                  ))
              .toList(),
        ),
      ],
    );
  }

  Widget _buildPortfolioView() {
    final r = _portfolioReport;
    if (r == null) return const Center(child: Text('ไม่มีข้อมูล'));

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildMetricCards(
          'มูลค่าตลาดรวม: ${_fmtSatang(r.totalMarketValueSatang)}',
          'ต้นทุนรวม: ${_fmtSatang(r.totalCostSatang)}',
          'กำไร/ขาดทุนพอร์ต: ${_fmtSatang(r.unrealizedGainLossSatang)} (${r.unrealizedReturnPercent.toStringAsFixed(2)}%)',
        ),
        const SizedBox(height: 18),
        Text(
          'รายการสินทรัพย์ที่ถือครอง',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontWeight: FontWeight.bold,
            fontSize: 14.5,
            color: VaultTheme.primaryText(context),
          ),
        ),
        const SizedBox(height: 6),
        _buildFlatListSection(
          r.holdings.map((h) {
            return _buildFlatReportRow(
              title: '${h.symbol} — ${h.name}',
              subtitle: '${h.units} หน่วย (${h.assetType})',
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _fmtSatang(h.marketValueSatang),
                    style: VaultTheme.tabular(fontWeight: FontWeight.bold, color: VaultTheme.primaryText(context)),
                  ),
                  Text(
                    '${h.returnPercent >= 0 ? "+" : ""}${h.returnPercent.toStringAsFixed(1)}%',
                    style: VaultTheme.tabular(
                      fontSize: 12,
                      color: h.returnPercent >= 0 ? VaultTheme.positive(context) : VaultTheme.negative(context),
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildTaxView() {
    final r = _taxReport;
    if (r == null) return const Center(child: Text('ไม่มีข้อมูล'));

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: VaultTheme.surfaceSubtle(context)
                .withValues(alpha: VaultTheme.isDark(context) ? 0.55 : 0.45),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: r.isRefund
                  ? VaultTheme.positive(context).withValues(alpha: 0.5)
                  : VaultTheme.negative(context).withValues(alpha: 0.5),
              width: 1,
            ),
          ),
          child: Column(
            children: [
              Text(
                'ปีภาษี ${r.taxYear} (พ.ศ. ${r.taxYear + 543})',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: VaultTheme.secondaryText(context)),
              ),
              const SizedBox(height: 4),
              Text(
                r.isRefund ? 'ยอดภาษีที่ขอคืนได้' : 'ยอดภาษีที่ต้องชำระเพิ่ม',
                style: TextStyle(fontWeight: FontWeight.bold, color: VaultTheme.primaryText(context)),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  _fmtSatang(r.netTaxDueSatang.abs()),
                  style: VaultTheme.tabular(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: r.isRefund ? VaultTheme.positive(context) : VaultTheme.negative(context),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _buildFlatListSection([
          _buildFlatReportRow(
            title: 'เงินได้พึงประเมินรวม',
            trailing: Text(_fmtSatang(r.totalGrossIncomeSatang), style: VaultTheme.tabular(color: VaultTheme.primaryText(context))),
          ),
          _buildFlatReportRow(
            title: 'หักค่าใช้จ่ายตามกฎหมาย',
            trailing: Text('- ${_fmtSatang(r.totalExpenseDeductionsSatang)}', style: VaultTheme.tabular(color: VaultTheme.secondaryText(context))),
          ),
          _buildFlatReportRow(
            title: 'หักค่าลดหย่อนรวม',
            trailing: Text('- ${_fmtSatang(r.totalAllowancesSatang)}', style: VaultTheme.tabular(color: VaultTheme.secondaryText(context))),
          ),
          _buildFlatReportRow(
            title: 'เงินได้สุทธิ (Net Taxable)',
            trailing: Text(_fmtSatang(r.netTaxableIncomeSatang), style: VaultTheme.tabular(fontWeight: FontWeight.bold, color: VaultTheme.primaryText(context))),
          ),
          _buildFlatReportRow(
            title: 'ภาษีขั้นบันได',
            trailing: Text(_fmtSatang(r.computedTaxSatang), style: VaultTheme.tabular(color: VaultTheme.primaryText(context))),
          ),
          _buildFlatReportRow(
            title: 'หักภาษี ณ ที่จ่าย (WHT)',
            trailing: Text('- ${_fmtSatang(r.totalWithholdingTaxSatang)}', style: VaultTheme.tabular(color: VaultTheme.positive(context))),
          ),
        ]),
      ],
    );
  }

  Widget _buildHealthView() {
    final r = _healthReport;
    if (r == null) return const Center(child: Text('ไม่มีข้อมูล'));

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: VaultTheme.surfaceSubtle(context)
                .withValues(alpha: VaultTheme.isDark(context) ? 0.55 : 0.45),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: VaultTheme.border(context), width: 0.7),
          ),
          child: Column(
            children: [
              Text(
                'คะแนนสุขภาพการเงินรวม (0 - 100 คะแนน)',
                style: TextStyle(fontWeight: FontWeight.bold, color: VaultTheme.secondaryText(context)),
              ),
              const SizedBox(height: 6),
              Text(
                '${r.totalScore} / 100',
                style: VaultTheme.tabular(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: VaultTheme.accent(context),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'สถานะ: ${r.overallStatus == HealthStatus.pass ? "ดีเยี่ยม (Pass)" : (r.overallStatus == HealthStatus.warning ? "ควรระวัง (Warning)" : "ต้องปรับปรุง (Fail)")}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: r.overallStatus == HealthStatus.pass
                      ? VaultTheme.positive(context)
                      : (r.overallStatus == HealthStatus.warning
                          ? VaultTheme.accent(context)
                          : VaultTheme.negative(context)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _buildFlatListSection(
          r.metrics.map((m) {
            return _buildFlatReportRow(
              title: '${m.metricIndex}. ${m.title}',
              subtitle: '${m.subtitle}\nเป้าหมาย: ${m.targetThreshold}',
              trailing: Text(
                '${m.score} / ${m.maxScore} คะแนน',
                style: VaultTheme.tabular(
                  fontWeight: FontWeight.bold,
                  color: VaultTheme.accent(context),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildMetricCards(String c1, String c2, String c3) {
    return Container(
      decoration: BoxDecoration(
        color: VaultTheme.surfaceSubtle(context)
            .withValues(alpha: VaultTheme.isDark(context) ? 0.55 : 0.45),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: VaultTheme.border(context), width: 0.7),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(c1, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: VaultTheme.primaryText(context))),
          const SizedBox(height: 6),
          Text(c2, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: VaultTheme.secondaryText(context))),
          const SizedBox(height: 6),
          Text(c3, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: VaultTheme.accent(context))),
        ],
      ),
    );
  }

  Widget _buildSectionCard(String title, int netSatang, List<CashFlowItem> items) {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        childrenPadding: const EdgeInsets.only(bottom: 8),
        title: Text(
          title,
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontWeight: FontWeight.bold,
            fontSize: 13.5,
            color: VaultTheme.primaryText(context),
          ),
        ),
        subtitle: Text(
          'สุทธิ: ${_fmtSatang(netSatang)}',
          style: VaultTheme.tabular(
            fontWeight: FontWeight.w600,
            color: netSatang >= 0 ? VaultTheme.positive(context) : VaultTheme.negative(context),
          ),
        ),
        children: items.map((i) {
          return _buildFlatReportRow(
            title: i.label,
            trailing: Text(
              '${i.isInflow ? "+" : "-"}${_fmtSatang(i.amountSatang)}',
              style: VaultTheme.tabular(
                fontWeight: FontWeight.w600,
                color: i.isInflow ? VaultTheme.positive(context) : VaultTheme.negative(context),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
