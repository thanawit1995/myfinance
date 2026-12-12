import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/vault_theme.dart';
import '../domain/csv_import_models.dart';
import '../domain/csv_import_parser.dart';
import '../domain/dividend_excel_parser.dart';
import '../domain/money_big_plan_import_executor.dart';
import '../domain/money_big_plan_parser.dart';
import '../import_provider.dart';
import 'column_mapping_dialog.dart';
import 'dividend_excel_preview_dialog.dart';
import 'import_history_screen.dart';
import 'import_preview_dialog.dart';
import 'money_big_plan_preview_dialog.dart';


class ImportWizardScreen extends ConsumerStatefulWidget {
  const ImportWizardScreen({super.key});

  @override
  ConsumerState<ImportWizardScreen> createState() => _ImportWizardScreenState();
}

class _ImportWizardScreenState extends ConsumerState<ImportWizardScreen> {
  String _selectedTemplate = 'custom'; // 'money_big_plan', 'dividend_foreign_excel', 'custom'
  String? _pickedFileName;
  Uint8List? _excelBytes;
  List<List<dynamic>> _rawCsvRows = [];
  CsvColumnMapping? _currentMapping;
  bool _isProcessing = false;

  Future<void> _pickCsvFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv', 'txt', 'xlsx', 'xls'],
        withData: true,
      );

      if (result != null && result.files.isNotEmpty) {
        final file = result.files.first;
        final fileNameLower = file.name.toLowerCase();

        Uint8List? fileBytes = file.bytes;
        if (fileBytes == null && file.path != null) {
          try {
            fileBytes = await File(file.path!).readAsBytes();
          } catch (_) {}
        }

        // Check if Excel file (.xlsx / .xls)
        if (fileNameLower.endsWith('.xlsx') || fileNameLower.endsWith('.xls')) {
          final isDividendExcel = fileNameLower.contains('ปันผล') || fileNameLower.contains('dividend');
          setState(() {
            _selectedTemplate = isDividendExcel ? 'dividend_foreign_excel' : 'money_big_plan';
            _pickedFileName = file.name;
            _excelBytes = fileBytes;
            _rawCsvRows = [];
            _currentMapping = null;
          });
          return;
        }

        String content = '';
        if (file.bytes != null) {
          // Decode with UTF-8, fallback to Latin1
          try {
            content = utf8.decode(file.bytes!);
          } catch (_) {
            content = latin1.decode(file.bytes!);
          }
        }

        if (content.isNotEmpty) {
          final rows = CsvImportParser.parseRawCsv(content);
          if (rows.isNotEmpty) {
            final headers = rows.first.map((e) => e.toString()).toList();
            final mapping = CsvImportParser.detectMapping(headers, template: 'custom');

            setState(() {
              _selectedTemplate = 'custom';
              _pickedFileName = file.name;
              _rawCsvRows = rows;
              _currentMapping = mapping;
            });
          }
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('ไม่สามารถเปิดไฟล์ CSV ได้: $e'),
            backgroundColor: VaultTheme.negative(context),
          ),
        );
      }
    }
  }

  Future<void> _adjustMapping() async {
    if (_rawCsvRows.isEmpty || _currentMapping == null) return;
    final headers = _rawCsvRows.first.map((e) => e.toString()).toList();

    final newMapping = await ColumnMappingDialog.show(
      context,
      headers: headers,
      currentMapping: _currentMapping!,
    );

    if (newMapping != null && mounted) {
      setState(() {
        _currentMapping = newMapping;
      });
    }
  }

  Future<void> _proceedToPreview() async {
    // ─── Money BIG PLAN (Excel) path ─────────────────────────────────────────
    if (_selectedTemplate == 'money_big_plan') {
      await _proceedToMoneyBigPlanPreview();
      return;
    }

    // ─── Foreign Dividend (Excel) path ───────────────────────────────────────
    if (_selectedTemplate == 'dividend_foreign_excel') {
      await _proceedToDividendExcelPreview();
      return;
    }

    // ─── Standard custom CSV path ─────────────────────────────────────────────
    if (_rawCsvRows.isEmpty || _currentMapping == null) return;

    setState(() => _isProcessing = true);
    try {
      // 1. Parse rows with current mapping
      final parsed = CsvImportParser.parseRows(
        rawRows: _rawCsvRows,
        mapping: _currentMapping!,
        templateType: _selectedTemplate,
        hasHeader: true,
      );

      // 2. Check for duplicate transactions in SQLite
      final executor = ref.read(importExecutorProvider);
      final checkedRows = await executor.checkDuplicates(parsed);

      if (!mounted) return;
      setState(() => _isProcessing = false);

      // 3. Open Preview Dialog
      final result = await ImportPreviewDialog.show(
        context,
        fileName: _pickedFileName ?? 'import.csv',
        templateType: _selectedTemplate,
        rows: checkedRows,
      );

      if (result != null && mounted) {
        _showSuccessDialog(result);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('เกิดข้อผิดพลาดในการประมวลผล: $e'),
            backgroundColor: VaultTheme.negative(context),
          ),
        );
      }
    }
  }

  void _showImportSuccessSummaryDialog({
    required String title,
    required String importedLine,
    int skippedDuplicates = 0,
    String? skippedDuplicatesLabel,
    int skippedOther = 0,
    String? skippedOtherLabel,
    List<String> extraLines = const [],
    List<String> errors = const [],
    required String noteText,
    bool resetExcelBytes = false,
  }) {
    final isDark = VaultTheme.isDark(context);
    final warningColor = isDark ? const Color(0xFFFBBF24) : Colors.orange.shade800;
    final positive = VaultTheme.positive(context);
    final negative = VaultTheme.negative(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final primaryText = VaultTheme.primaryText(context);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.check_circle, color: positive),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  color: primaryText,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(importedLine, style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText)),
              if (skippedDuplicates > 0 && skippedDuplicatesLabel != null)
                Text(skippedDuplicatesLabel, style: TextStyle(fontFamily: VaultTheme.fontFamily, color: warningColor)),
              if (skippedOther > 0 && skippedOtherLabel != null)
                Text(skippedOtherLabel, style: TextStyle(fontFamily: VaultTheme.fontFamily, color: secondaryText)),
              for (final line in extraLines)
                Text(line, style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText)),
              if (errors.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('⚠️ มีข้อผิดพลาด:', style: TextStyle(fontFamily: VaultTheme.fontFamily, color: negative, fontWeight: FontWeight.w700)),
                ...errors.map((e) => Text('  • $e', style: TextStyle(fontFamily: VaultTheme.fontFamily, fontSize: 12, color: secondaryText))),
              ],
              const SizedBox(height: 12),
              Text(
                noteText,
                style: TextStyle(fontFamily: VaultTheme.fontFamily, fontSize: 12, color: secondaryText),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              setState(() {
                _pickedFileName = null;
                if (resetExcelBytes) {
                  _excelBytes = null;
                }
                _rawCsvRows = [];
                _currentMapping = null;
              });
            },
            child: const Text('เสร็จสิ้น'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: VaultTheme.accent(context),
              foregroundColor: isDark ? const Color(0xFF161311) : Colors.white,
            ),
            onPressed: () {
              Navigator.of(ctx).pop();
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ImportHistoryScreen()),
              );
            },
            child: const Text('ดูประวัติการนำเข้า'),
          ),
        ],
      ),
    );
  }

  /// Handles the Money BIG PLAN Excel import preview flow.
  Future<void> _proceedToMoneyBigPlanPreview() async {
    if (_excelBytes == null) return;

    setState(() => _isProcessing = true);
    try {
      final rows = MoneyBigPlanParser.parseBytes(_excelBytes!);

      if (!mounted) return;
      setState(() => _isProcessing = false);

      if (rows.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('ไม่พบข้อมูลรายรับ/รายจ่ายในไฟล์ Excel นี้'),
            backgroundColor: VaultTheme.negative(context),
          ),
        );
        return;
      }

      final result = await MoneyBigPlanPreviewDialog.show(
        context,
        fileName: _pickedFileName ?? 'Money_BIG_PLAN.xlsx',
        rows: rows,
      );

      if (result != null && mounted) {
        _showBigPlanSuccessDialog(result);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('เกิดข้อผิดพลาดในการอ่านไฟล์ Money BIG PLAN: $e'),
            backgroundColor: VaultTheme.negative(context),
          ),
        );
      }
    }
  }

  void _showBigPlanSuccessDialog(MoneyBigPlanImportResult result) {
    _showImportSuccessSummaryDialog(
      title: 'นำเข้า Money BIG PLAN สำเร็จ!',
      importedLine: '• นำเข้าสำเร็จ: ${result.imported} รายการ',
      skippedDuplicates: result.skippedDuplicates,
      skippedDuplicatesLabel: '• ข้ามรายการซ้ำ: ${result.skippedDuplicates}',
      errors: result.errors,
      resetExcelBytes: true,
      noteText: 'หมายเหตุ: ข้อมูลทั้งหมดถูกลงบัญชี SCB และเบี้ยประกันออมทรัพย์จะถูกบันทึกโอนเข้าสินทรัพย์ประกัน สามารถตรวจสอบหรือยกเลิกการนำเข้าได้ในหน้าประวัติ',
    );
  }

  /// Handles the foreign dividend Excel import preview flow.
  Future<void> _proceedToDividendExcelPreview() async {
    if (_excelBytes == null) return;

    setState(() => _isProcessing = true);
    try {
      final rows = DividendExcelParser.parseExcelBytes(_excelBytes!);

      if (!mounted) return;
      setState(() => _isProcessing = false);

      if (rows.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('ไม่พบข้อมูลเงินปันผลในไฟล์ Excel นี้'),
            backgroundColor: VaultTheme.negative(context),
          ),
        );
        return;
      }

      final result = await DividendExcelPreviewDialog.show(
        context,
        fileName: _pickedFileName ?? 'ปันผล.xlsx',
        rows: rows,
      );

      if (result != null && mounted) {
        _showDividendSuccessDialog(result);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('เกิดข้อผิดพลาดในการอ่านไฟล์เงินปันผล: $e'),
            backgroundColor: VaultTheme.negative(context),
          ),
        );
      }
    }
  }

  void _showDividendSuccessDialog(DividendExcelImportSummary result) {
    _showImportSuccessSummaryDialog(
      title: 'นำเข้าเงินปันผลสำเร็จ!',
      importedLine: '• นำเข้าสำเร็จ: ${result.imported} รายการ',
      skippedDuplicates: result.skippedDuplicates,
      skippedDuplicatesLabel: '• ข้ามรายการซ้ำ: ${result.skippedDuplicates}',
      errors: result.errors,
      resetExcelBytes: true,
      noteText: 'หมายเหตุ: รายการเงินปันผลถูกบันทึกเข้าบัญชี Dime! USD หมวดหมู่ดอกเบี้ยและเงินปันผล พร้อมประเภทภาษี 40(4) ต่างประเทศ และอัปเดตอัตราแลกเปลี่ยนอัตโนมัติ สามารถตรวจสอบหรือยกเลิกการนำเข้าได้ในหน้าประวัติ',
    );
  }

  void _showSuccessDialog(CsvImportBatchResult result) {
    final extraLines = <String>[
      if (result.createdCategories.isNotEmpty)
        '• สร้างหมวดหมู่ใหม่: ${result.createdCategories.join(", ")}',
      if (result.createdAccounts.isNotEmpty)
        '• สร้างบัญชีใหม่: ${result.createdAccounts.join(", ")}',
    ];
    _showImportSuccessSummaryDialog(
      title: 'นำเข้าข้อมูลสำเร็จ!',
      importedLine: '• นำเข้าสำเร็จ: ${result.importedCount} รายการ',
      skippedDuplicates: result.duplicateCount,
      skippedDuplicatesLabel: '• ข้ามรายการซ้ำ: ${result.duplicateCount} รายการ',
      skippedOther: result.skippedCount,
      skippedOtherLabel: '• ข้ามแถวสรุปยอด: ${result.skippedCount} แถว',
      extraLines: extraLines,
      noteText: 'หมายเหตุ: หากพบข้อผิดพลาด คุณสามารถกดปุ่ม "ยกเลิกการนำเข้า (Rollback)" ได้ทุกเมื่อในหน้าประวัติ',
    );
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
    final mutedText = VaultTheme.mutedText(context);
    final accent = VaultTheme.accent(context);
    final positive = VaultTheme.positive(context);
    final hairlineColor = border.withValues(alpha: isDark ? 0.45 : 0.7);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: surface,
        foregroundColor: primaryText,
        title: Text(
          'นำเข้าข้อมูล (CSV / Excel)',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 16.5,
            fontWeight: FontWeight.bold,
            color: primaryText,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: 'ประวัติการนำเข้า',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ImportHistoryScreen()),
              );
            },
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
            constraints: const BoxConstraints(maxWidth: 920),
            child: _isProcessing
                ? Center(child: CircularProgressIndicator(color: accent))
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      // Header description (Minimal Flat Block)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: surfaceSubtle.withValues(alpha: isDark ? 0.55 : 0.45),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: border.withValues(alpha: isDark ? 0.45 : 0.65), width: 0.7),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.auto_awesome, color: accent, size: 26),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Import Data Wizard (CSV / Excel)',
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                      color: primaryText,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'นำเข้าไฟล์ CSV ทั่วไป หรือไฟล์ Excel (Money BIG PLAN, เงินปันผล US) พร้อมตรวจจับรายการซ้ำและระบบย้อนกลับ 1 คลิกในหน้าประวัติ',
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      fontSize: 12.5,
                                      color: secondaryText,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Step 1: Select Template
                      Text(
                        'ขั้นตอนที่ 1: เลือกรูปแบบข้อมูล',
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: primaryText,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _buildTemplateOption(
                              id: 'money_big_plan',
                              title: 'Money BIG PLAN (Excel)',
                              subtitle: 'สรุปรายเดือน 2020-2023 (.xlsx)',
                              icon: Icons.table_chart_outlined,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildTemplateOption(
                              id: 'dividend_foreign_excel',
                              title: 'เงินปันผล US (ปันผล.xlsx)',
                              subtitle: 'Dime! USD, ภาษี 15%, FX',
                              icon: Icons.payments_outlined,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _buildTemplateOption(
                              id: 'custom',
                              title: 'CSV ทั่วไป',
                              subtitle: 'กำหนดคอลัมน์เอง',
                              icon: Icons.tune_outlined,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),

                      // Step 2: Upload File
                      Text(
                        'ขั้นตอนที่ 2: เลือกไฟล์ CSV หรือ Excel',
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: primaryText,
                        ),
                      ),
                      const SizedBox(height: 10),
                      InkWell(
                        onTap: _pickCsvFile,
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 136),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: _pickedFileName != null ? accent : border,
                              width: _pickedFileName != null ? 1.8 : 0.9,
                            ),
                            borderRadius: BorderRadius.circular(14),
                            color: _pickedFileName != null
                                ? accent.withValues(alpha: isDark ? 0.10 : 0.06)
                                : surfaceSubtle.withValues(alpha: isDark ? 0.45 : 0.55),
                          ),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _pickedFileName != null
                                      ? (_selectedTemplate == 'money_big_plan' || _selectedTemplate == 'dividend_foreign_excel' ? Icons.table_chart : Icons.check_circle)
                                      : Icons.upload_file_outlined,
                                  size: 42,
                                  color: _pickedFileName != null ? accent : mutedText,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  _pickedFileName ?? 'แตะเพื่อเลือกไฟล์ .csv หรือ .xlsx จากคอมพิวเตอร์ของคุณ',
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: VaultTheme.fontFamily,
                                    fontSize: 13.5,
                                    fontWeight: _pickedFileName != null ? FontWeight.bold : FontWeight.normal,
                                    color: _pickedFileName != null ? primaryText : secondaryText,
                                  ),
                                ),
                                if ((_selectedTemplate == 'money_big_plan' || _selectedTemplate == 'dividend_foreign_excel') && _excelBytes != null) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    _selectedTemplate == 'dividend_foreign_excel'
                                        ? 'พร้อมประมวลผลไฟล์ Excel เงินปันผลต่างประเทศ (${(_excelBytes!.length / 1024).toStringAsFixed(1)} KB)'
                                        : 'พร้อมประมวลผลไฟล์ Excel Money BIG PLAN (${(_excelBytes!.length / 1024).toStringAsFixed(1)} KB)',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontSize: 12, color: accent),
                                  ),
                                ] else if (_rawCsvRows.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    'ตรวจพบ ${_rawCsvRows.length} แถว (คอลัมน์: ${_rawCsvRows.first.length})',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontSize: 12, color: accent),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Step 3: Column Mapping Status & Preview Button
                      if (_pickedFileName != null && (_currentMapping != null || _selectedTemplate == 'money_big_plan' || _selectedTemplate == 'dividend_foreign_excel')) ...[
                        Text(
                          'ขั้นตอนที่ 3: ตรวจสอบและนำเข้า',
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: primaryText,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: surfaceSubtle.withValues(alpha: isDark ? 0.55 : 0.45),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: border.withValues(alpha: isDark ? 0.45 : 0.65), width: 0.7),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (_selectedTemplate == 'dividend_foreign_excel') ...[
                                Row(
                                  children: [
                                    Icon(Icons.check, color: positive, size: 20),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'รูปแบบเงินปันผลหุ้นต่างประเทศ (บันทึกเข้าบัญชี Dime! USD, หมวดหมู่ดอกเบี้ยและเงินปันผล, ภาษี 40(4) ต่างประเทศ, อัปเดต FX Rate)',
                                        style: TextStyle(fontFamily: VaultTheme.fontFamily, fontSize: 13, fontWeight: FontWeight.w500, color: primaryText),
                                      ),
                                    ),
                                  ],
                                ),
                              ] else if (_selectedTemplate == 'money_big_plan') ...[
                                Row(
                                  children: [
                                    Icon(Icons.check, color: positive, size: 20),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'รูปแบบ Money BIG PLAN (สรุปรายเดือน มิ.ย. 2020 – ส.ค. 2023, ข้ามการลงทุน, บันทึกเข้า SCB พร้อมประกันออมทรัพย์)',
                                        style: TextStyle(fontFamily: VaultTheme.fontFamily, fontSize: 13, fontWeight: FontWeight.w500, color: primaryText),
                                      ),
                                    ),
                                  ],
                                ),
                              ] else ...[
                                Row(
                                  children: [
                                    Icon(Icons.check, color: positive, size: 20),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'จับคู่คอลัมน์สำเร็จ (Date: #${_currentMapping!.dateCol}, Name: #${_currentMapping!.nameCol}, Cat: #${_currentMapping!.categoryCol}, Amount: #${_currentMapping!.amountCol})',
                                        style: TextStyle(fontFamily: VaultTheme.fontFamily, fontSize: 13, fontWeight: FontWeight.w500, color: primaryText),
                                      ),
                                    ),
                                    TextButton.icon(
                                      icon: const Icon(Icons.tune, size: 16),
                                      label: const Text('ปรับแต่งคอลัมน์'),
                                      onPressed: _adjustMapping,
                                    ),
                                  ],
                                ),
                              ],
                              Divider(height: 20, thickness: 0.6, color: hairlineColor),
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: accent,
                                    foregroundColor: isDark ? const Color(0xFF161311) : Colors.white,
                                    padding: const EdgeInsets.symmetric(vertical: 14),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                  icon: const Icon(Icons.preview_outlined),
                                  label: const Text('ตรวจสอบข้อมูลและยืนยันนำเข้า'),
                                  onPressed: _proceedToPreview,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildTemplateOption({
    required String id,
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    final isSelected = _selectedTemplate == id;
    final isDark = VaultTheme.isDark(context);
    final accent = VaultTheme.accent(context);
    final border = VaultTheme.border(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final mutedText = VaultTheme.mutedText(context);

    return InkWell(
      onTap: () {
        setState(() {
          _selectedTemplate = id;
          if (_rawCsvRows.isNotEmpty) {
            final headers = _rawCsvRows.first.map((e) => e.toString()).toList();
            _currentMapping = CsvImportParser.detectMapping(headers, template: id);
          }
        });
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? accent : border.withValues(alpha: isDark ? 0.55 : 0.75),
            width: isSelected ? 1.8 : 0.85,
          ),
          color: isSelected
              ? accent.withValues(alpha: isDark ? 0.14 : 0.08)
              : VaultTheme.surface(context),
        ),
        child: Column(
          children: [
            Icon(icon, color: isSelected ? accent : mutedText, size: 26),
            const SizedBox(height: 8),
            Text(
              title,
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: isSelected ? accent : primaryText,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontSize: 11,
                color: secondaryText,
              ),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
