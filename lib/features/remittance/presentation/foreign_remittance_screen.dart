import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/money/money.dart';
import '../../../core/theme/vault_theme.dart';
import '../../../core/widgets/adaptive_form_modal.dart';
import '../domain/remittance_assessment_engine.dart';
import '../../../core/widgets/app_dropdown.dart';

class ForeignRemittanceScreen extends ConsumerStatefulWidget {
  const ForeignRemittanceScreen({super.key});

  @override
  ConsumerState<ForeignRemittanceScreen> createState() =>
      _ForeignRemittanceScreenState();
}

class _ForeignRemittanceScreenState
    extends ConsumerState<ForeignRemittanceScreen> {
  int _selectedRemittedYear = DateTime.now().year;

  @override
  void initState() {
    super.initState();
    Future.microtask(
        () => ref.read(remittancesDaoProvider).syncAllTransferTransactions());
  }

  List<int> _availableRemittedYears({bool includePast = false}) {
    final currentYear = DateTime.now().year;
    final maxYear = currentYear;
    final minYear = includePast ? 2020 : 2024;
    return List.generate(maxYear - minYear + 1, (i) => maxYear - i);
  }

  @override
  Widget build(BuildContext context) {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final remittancesDao = ref.watch(remittancesDaoProvider);
    final taxDao = ref.watch(taxDaoProvider);
    final accountsDao = ref.watch(accountsDaoProvider);
    final accent = VaultTheme.accent(context);
    final theme = Theme.of(context);
    final beYear = _selectedRemittedYear + 543;

    return Scaffold(
      backgroundColor: VaultTheme.background(context),
      appBar: AppBar(
        backgroundColor: VaultTheme.surface(context),
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          isThai ? 'ติดตามเงินได้ต่างประเทศ' : 'Foreign Remittance',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: VaultTheme.primaryText(context),
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(
            height: 1,
            thickness: 0.75,
            color: VaultTheme.border(context),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: accent,
        foregroundColor: theme.colorScheme.onPrimary,
        icon: const Icon(Icons.add),
        label: Text(isThai ? 'บันทึกนำเงินเข้าไทย' : 'Add Remittance'),
        onPressed: () => _showAddRemittanceDialog(),
      ),
      body: SafeArea(
        top: false,
        child: StreamBuilder<TaxResidencyRecord?>(
          stream: taxDao.watchTaxResidency(_selectedRemittedYear),
          builder: (context, residencySnap) {
            final residencyDays = residencySnap.data?.daysInThailand ?? 365;

            return StreamBuilder<List<ForeignRemittance>>(
              stream:
                  remittancesDao.watchRemittancesForYear(_selectedRemittedYear),
              builder: (context, remSnap) {
                final remittances = remSnap.data ?? [];

                return FutureBuilder<List<Account>>(
                  future: accountsDao.getAllAccounts(),
                  builder: (context, accSnap) {
                    final accounts = accSnap.data ?? [];
                    final accMap = {for (final a in accounts) a.id: a};

                    return Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 920),
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 92),
                          children: [
                            // Year & Days In Thailand Selector
                            Container(
                              decoration: BoxDecoration(
                                color: VaultTheme.surface(context),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: VaultTheme.border(context),
                                  width: 0.8,
                                ),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              margin: const EdgeInsets.only(bottom: 12),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.event_note_rounded,
                                    size: 20,
                                    color: accent,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: AppDropdownButton<int>(
                                      value: _selectedRemittedYear,
                                      isExpanded: true,
                                      dropdownColor:
                                          VaultTheme.surface(context),
                                      style: TextStyle(
                                        color:
                                            VaultTheme.primaryText(context),
                                        fontFamily: VaultTheme.fontFamily,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13.5,
                                      ),
                                      items: _availableRemittedYears()
                                          .map((y) {
                                        final itemBeYear = y + 543;
                                        return DropdownMenuItem(
                                          value: y,
                                          child: Text(
                                            isThai
                                                ? 'ปีที่นำเข้า $y (พ.ศ. $itemBeYear)'
                                                : 'Year $y (BE $itemBeYear)',
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        );
                                      }).toList(),
                                      onChanged: (y) {
                                        if (y != null) {
                                          setState(() =>
                                              _selectedRemittedYear = y);
                                        }
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: accent,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      side: BorderSide(
                                        color: VaultTheme.border(context),
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                    icon: const Icon(Icons.calendar_month,
                                        size: 16),
                                    label: Text(
                                      isThai ? 'จำนวนวัน' : 'Days',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    onPressed: () => _showDaysInThailandDialog(
                                      initialDays: residencyDays,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // Residency Info Banner
                            Container(
                              decoration: BoxDecoration(
                                color: VaultTheme.surface(context),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: VaultTheme.border(context),
                                  width: 0.8,
                                ),
                              ),
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  Container(
                                    width: 38,
                                    height: 38,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: VaultTheme.surfaceSubtle(context),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(
                                      residencyDays >= 180
                                          ? Icons.home_outlined
                                          : Icons.flight_takeoff_outlined,
                                      color: accent,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          isThai
                                              ? 'สถานะถิ่นที่อยู่ในไทย ปี $_selectedRemittedYear (พ.ศ. $beYear): $residencyDays วัน'
                                              : 'Tax Residency $_selectedRemittedYear (BE $beYear): $residencyDays days',
                                          style: TextStyle(
                                            fontFamily: VaultTheme.fontFamily,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13.5,
                                            color:
                                                VaultTheme.primaryText(context),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          isThai
                                              ? (residencyDays >= 180
                                                  ? 'อยู่ในไทย >= 180 วัน เข้าเกณฑ์ Tax Resident ตาม ป.161/2566'
                                                  : 'อยู่ในไทย < 180 วัน ได้รับยกเว้นตาม ป.รัษฎากร ม.41 วรรคสาม')
                                              : (residencyDays >= 180
                                                  ? 'Stayed in Thailand >= 180 days (Tax Resident under P.161/2566)'
                                                  : 'Stayed in Thailand < 180 days (Non-resident, Tax Exempt)'),
                                          style: TextStyle(
                                            fontFamily: VaultTheme.fontFamily,
                                            fontSize: 11.5,
                                            color: VaultTheme.secondaryText(
                                                context),
                                            height: 1.3,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  TextButton(
                                    style: TextButton.styleFrom(
                                      foregroundColor: accent,
                                    ),
                                    onPressed: () => _showDaysInThailandDialog(
                                      initialDays: residencyDays,
                                    ),
                                    child:
                                        Text(isThai ? 'แก้ไขวัน' : 'Edit Days'),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),

                            // Remittance list header
                            Padding(
                              padding:
                                  const EdgeInsets.only(left: 4, bottom: 8),
                              child: Text(
                                isThai
                                    ? 'รายการนำเงินเข้าไทย (${remittances.length} รายการ)'
                                    : 'Remittance Records (${remittances.length})',
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                  color: VaultTheme.secondaryText(context),
                                ),
                              ),
                            ),

                            if (remittances.isEmpty)
                              Container(
                                decoration: BoxDecoration(
                                  color: VaultTheme.surface(context),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: VaultTheme.border(context),
                                    width: 0.8,
                                  ),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 24,
                                  vertical: 40,
                                ),
                                alignment: Alignment.center,
                                child: Column(
                                  children: [
                                    Icon(
                                      Icons.payments_outlined,
                                      size: 48,
                                      color: VaultTheme.mutedText(context),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      isThai
                                          ? 'ไม่มีรายการนำเงินเข้าไทยในปี $_selectedRemittedYear (พ.ศ. $beYear)'
                                          : 'No remittances recorded in $_selectedRemittedYear (BE $beYear)',
                                      style: TextStyle(
                                        fontFamily: VaultTheme.fontFamily,
                                        color: VaultTheme.secondaryText(context),
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              )
                            else
                              Container(
                                decoration: BoxDecoration(
                                  color: VaultTheme.surface(context),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: VaultTheme.border(context),
                                    width: 0.8,
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Column(
                                  children: [
                                    for (int i = 0;
                                        i < remittances.length;
                                        i++) ...[
                                      _buildRemittanceRow(
                                        context,
                                        remittances[i],
                                        residencyDays: residencyDays,
                                        accMap: accMap,
                                        isThai: isThai,
                                      ),
                                      if (i < remittances.length - 1)
                                        Divider(
                                          height: 1,
                                          thickness: 0.7,
                                          indent: 16,
                                          endIndent: 16,
                                          color: VaultTheme.border(context),
                                        ),
                                    ],
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildRemittanceRow(
    BuildContext context,
    ForeignRemittance r, {
    required int residencyDays,
    required Map<String, Account> accMap,
    required bool isThai,
  }) {
    final assess = RemittanceAssessmentEngine.assessRemittance(
      isPrincipal: r.isPrincipal,
      taxYearEarned: r.taxYearEarned,
      taxYearRemitted: r.taxYearRemitted ?? _selectedRemittedYear,
      daysInThailandYearRemitted: residencyDays,
    );

    final srcAcc = accMap[r.sourceAccountId]?.name ??
        (isThai ? 'บัญชีต่างประเทศ' : 'Offshore Account');
    final dstAcc = accMap[r.destinationAccountId]?.name ??
        (isThai ? 'บัญชีไทย' : 'Domestic Account');

    final thbFormatted = Money(r.amountThbSatang).format(symbol: '฿');
    final origFormatted = Money(r.amountOriginalSatang).format(
      includeSymbol: false,
    );
    final earnedYearText = r.taxYearEarned != null
        ? '${r.taxYearEarned} (พ.ศ. ${r.taxYearEarned! + 543})'
        : '-';

    return InkWell(
      onTap: () => _showEditRemittanceDialog(r),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    DateFormat('dd/MM/yyyy').format(r.remittanceDate),
                    style: VaultTheme.tabular(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      color: VaultTheme.primaryText(context),
                    ),
                  ),
                ),
                _buildStatusBadge(assess, isThai),
                const SizedBox(width: 6),
                Icon(
                  Icons.edit_outlined,
                  size: 16,
                  color: VaultTheme.mutedText(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '$srcAcc ➔ $dstAcc',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: VaultTheme.secondaryText(context),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  thbFormatted,
                  style: VaultTheme.tabular(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: VaultTheme.primaryText(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              '${isThai ? "เงินต่างประเทศ" : "Foreign Amount"}: $origFormatted ${r.currencyCode} (${isThai ? "เรต" : "Rate"}: ${r.fxRate})',
              style: VaultTheme.tabular(
                fontSize: 12,
                color: VaultTheme.mutedText(context),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: VaultTheme.surfaceSubtle(context),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: VaultTheme.border(context),
                  width: 0.75,
                ),
              ),
              child: Text(
                '${isThai ? "เกิดปีภาษี" : "Tax Year Earned"}: $earnedYearText | ${isThai ? "ประเภท" : "Type"}: ${r.incomeSourceType} | ${r.isPrincipal ? (isThai ? "เงินต้นเดิม" : "Principal") : (isThai ? "กำไร/ผลตอบแทน" : "Income/Gain")}\n${isThai ? "เหตุผล" : "Reason"}: ${assess.getLocalizedReason(isThai)}',
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  fontSize: 11.5,
                  color: VaultTheme.primaryText(context),
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showEditRemittanceDialog(ForeignRemittance r) async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    bool isPrincipal = r.isPrincipal;
    int taxYearEarned = r.taxYearEarned ?? (_selectedRemittedYear - 1);
    String incomeType = r.incomeSourceType;
    final noteCtrl = TextEditingController(text: r.note ?? '');

    final thbFormatted = Money(r.amountThbSatang).format(symbol: '฿');
    final origFormatted = Money(r.amountOriginalSatang).format(
      includeSymbol: false,
    );

    try {
      await showAdaptiveFormModal<void>(
        context: context,
        builder: (ctx, isBottomSheet) => StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AdaptiveFormModalShell(
              isBottomSheet: isBottomSheet,
              title: isThai
                  ? 'แก้ไขข้อมูลภาษีนำเงินเข้าไทย'
                  : 'Edit Remittance Tax Details',
            subtitle: '$thbFormatted ($origFormatted ${r.currencyCode})',
            leadingIcon: Icons.flight_land_rounded,
            body: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  activeTrackColor: VaultTheme.accent(ctx).withValues(alpha: 0.45),
                  activeThumbColor: VaultTheme.accent(ctx),
                  title: Text(
                    isThai
                        ? 'เป็นเงินต้นเดิมที่เคยส่งออกไป (ยกเว้นภาษี)'
                        : 'Original Capital / Principal (Tax Exempt)',
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: VaultTheme.primaryText(ctx),
                    ),
                  ),
                  subtitle: Text(
                    isThai
                        ? 'ไม่ใช่ผลตอบแทนหรือกำไร จึงไม่เข้าเกณฑ์เสียภาษีตามกฎหมาย'
                        : 'Not profit or earnings; exempt from tax under revenue code',
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 12,
                      color: VaultTheme.secondaryText(ctx),
                    ),
                  ),
                  value: isPrincipal,
                  onChanged: (v) => setDialogState(() => isPrincipal = v),
                ),
                const SizedBox(height: 12),
                AppDropdownFormField<int>(
                  initialValue: taxYearEarned,
                  isExpanded: true,
                  dropdownColor: VaultTheme.surface(ctx),
                  decoration: AdaptiveFormModalShell.inputDecoration(
                    ctx,
                    labelText: isThai
                        ? 'ปีที่เกิดเงินได้ (Tax Year Earned)'
                        : 'Tax Year Earned',
                  ),
                  items: _availableRemittedYears(includePast: true)
                      .map((yr) => DropdownMenuItem(
                            value: yr,
                            child: Text(
                              isThai
                                  ? 'ปี $yr (พ.ศ. ${yr + 543})'
                                  : 'Year $yr (BE ${yr + 543})',
                            ),
                          ))
                      .toList(),
                  onChanged: (v) =>
                      setDialogState(() => taxYearEarned = v ?? taxYearEarned),
                ),
                if (taxYearEarned < 2024) ...[
                  const SizedBox(height: 6),
                  Text(
                    isThai
                        ? '✓ ได้รับยกเว้นภาษีตามคำสั่ง ป.162/2566 (เกิดก่อน 1 ม.ค. 2024)'
                        : '✓ Tax exempt under Order Paw 162/2566 (earned before Jan 1, 2024)',
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 12,
                      color: VaultTheme.positive(ctx),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                AppDropdownFormField<String>(
                  initialValue: incomeType,
                  isExpanded: true,
                  dropdownColor: VaultTheme.surface(ctx),
                  decoration: AdaptiveFormModalShell.inputDecoration(
                    ctx,
                    labelText:
                        isThai ? 'ประเภทของเงินได้' : 'Income Source Type',
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'capital_gain',
                      child: Text(isThai
                          ? 'กำไรจากการลงทุน (Capital Gain)'
                          : 'Capital Gain'),
                    ),
                    DropdownMenuItem(
                      value: 'dividend',
                      child: Text(isThai
                          ? 'เงินปันผล/ดอกเบี้ย (Dividend/Interest)'
                          : 'Dividend / Interest'),
                    ),
                    DropdownMenuItem(
                      value: 'salary',
                      child: Text(isThai
                          ? 'เงินเดือน/ค่าจ้าง (Salary/Offshore Income)'
                          : 'Salary / Offshore Income'),
                    ),
                    DropdownMenuItem(
                      value: 'savings_principal',
                      child: Text(isThai
                          ? 'เงินออมสะสม/เงินต้น'
                          : 'Savings / Principal'),
                    ),
                    DropdownMenuItem(
                      value: 'other',
                      child: Text(isThai ? 'อื่นๆ (Other)' : 'Other'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => incomeType = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  decoration: AdaptiveFormModalShell.inputDecoration(
                    ctx,
                    labelText: isThai ? 'หมายเหตุ' : 'Note',
                  ),
                ),
              ],
            ),
            footer: AdaptiveFormFooter(
              cancelLabel: isThai ? 'ยกเลิก' : 'Cancel',
              submitLabel: isThai ? 'บันทึก' : 'Save',
              leadingAction: TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: VaultTheme.negative(ctx),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                icon: const Icon(Icons.delete_outline, size: 18),
                label: Text(
                  isThai ? 'ลบ' : 'Delete',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                onPressed: () async {
                  await ref.read(remittancesDaoProvider).deleteRemittance(r.id);
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
              ),
              onCancel: () => Navigator.of(ctx).pop(),
              onSubmit: () async {
                await ref.read(remittancesDaoProvider).updateRemittance(
                      ForeignRemittancesCompanion(
                        id: drift.Value(r.id),
                        isPrincipal: drift.Value(isPrincipal),
                        taxYearEarned: drift.Value(taxYearEarned),
                        incomeSourceType: drift.Value(incomeType),
                        note: drift.Value(
                          noteCtrl.text.trim().isEmpty
                              ? null
                              : noteCtrl.text.trim(),
                        ),
                        updatedAt: drift.Value(DateTime.now()),
                      ),
                    );
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
            ),
          );
        },
      ),
      );
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) => noteCtrl.dispose());
    }
  }

  Widget _buildStatusBadge(RemittanceAssessmentResult assess, bool isThai) {
    final isTax = assess.isTaxable;
    final color =
        isTax ? VaultTheme.negative(context) : VaultTheme.positive(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: VaultTheme.isDark(context) ? 0.2 : 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 0.75),
      ),
      child: Text(
        assess.getLocalizedStatus(isThai),
        style: TextStyle(
          fontFamily: VaultTheme.fontFamily,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  Future<void> _showDaysInThailandDialog({int initialDays = 365}) async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final ctrl = TextEditingController(text: initialDays.toString());
    final beYear = _selectedRemittedYear + 543;
    String? errorMsg;

    int? result;
    try {
      result = await showAdaptiveFormModal<int>(
        context: context,
        builder: (ctx, isBottomSheet) => StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AdaptiveFormModalShell(
              isBottomSheet: isBottomSheet,
              title: isThai
                  ? 'จำนวนวันที่อยู่ในไทย'
                  : 'Days in Thailand',
            subtitle: isThai
                ? 'ปี $_selectedRemittedYear (พ.ศ. $beYear)'
                : 'Year $_selectedRemittedYear (BE $beYear)',
            leadingIcon: Icons.calendar_month_outlined,
            maxDialogWidth: 440,
            body: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (errorMsg != null) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      errorMsg!,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: VaultTheme.negative(ctx),
                      ),
                    ),
                  ),
                ],
                TextField(
                  controller: ctrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(3),
                  ],
                  style: VaultTheme.tabular(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: VaultTheme.primaryText(ctx),
                  ),
                  decoration: AdaptiveFormModalShell.inputDecoration(
                    ctx,
                    labelText: isThai
                        ? 'จำนวนวัน (0 - 366 วัน)'
                        : 'Days (0 - 366)',
                    helperText: isThai
                        ? 'หากอยู่รวมตั้งแต่ 180 วันขึ้นไป จะถือเป็นผู้มีถิ่นที่อยู่ในไทย'
                        : 'Staying >= 180 days qualifies as Thai Tax Resident',
                    suffixText: isThai ? 'วัน' : 'days',
                  ),
                ),
              ],
            ),
            footer: AdaptiveFormFooter(
              cancelLabel: isThai ? 'ยกเลิก' : 'Cancel',
              submitLabel: isThai ? 'บันทึก' : 'Save',
              onCancel: () => Navigator.of(ctx).pop(),
              onSubmit: () {
                final val = int.tryParse(ctrl.text.trim());
                if (val == null || val < 0 || val > 366) {
                  setDialogState(() {
                    errorMsg = isThai
                        ? 'กรุณาระบุจำนวนวันระหว่าง 0 - 366'
                        : 'Please enter days between 0 and 366';
                  });
                  return;
                }
                Navigator.of(ctx).pop(val);
              },
            ),
          );
        },
      ),
      );
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) => ctrl.dispose());
    }

    if (result != null) {
      await ref
          .read(taxDaoProvider)
          .setTaxResidency(_selectedRemittedYear, result);
    }
  }

  Future<void> _showAddRemittanceDialog() async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final accounts = await ref.read(accountsDaoProvider).getActiveAccounts();
    if (!mounted) return;
    final foreignAccs =
        accounts.where((a) => !a.isDomestic || a.currencyCode != 'THB').toList();
    final domesticAccs =
        accounts.where((a) => a.isDomestic && a.currencyCode == 'THB').toList();

    if (foreignAccs.isEmpty || domesticAccs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isThai
                ? 'ต้องมีบัญชีต่างประเทศ (Offshore) และบัญชีไทย (Domestic) ก่อนบันทึก'
                : 'You need both an Offshore account and a Domestic THB account to record a remittance',
          ),
        ),
      );
      return;
    }

    String srcAccId = foreignAccs.first.id;
    String dstAccId = domesticAccs.first.id;
    final amountCtrl = TextEditingController();
    final fxRateCtrl = TextEditingController(text: '35.000000');
    final yearEarnedCtrl =
        TextEditingController(text: (_selectedRemittedYear - 1).toString());
    String incomeType = 'dividend';
    bool isPrincipal = false;
    final DateTime remDate = DateTime.now();
    String? errorMsg;

    try {
      await showAdaptiveFormModal<void>(
      context: context,
      builder: (ctx, isBottomSheet) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AdaptiveFormModalShell(
            isBottomSheet: isBottomSheet,
            title: isThai
                ? 'บันทึกการนำเงินเข้าไทย'
                : 'Record Foreign Remittance',
            subtitle: isThai
                ? 'บันทึกโอนเงินต่างประเทศพร้อมเรต ณ วันทำรายการ'
                : 'Record offshore remittance with locked FX rate',
            leadingIcon: Icons.flight_takeoff_rounded,
            body: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (errorMsg != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: VaultTheme.negative(ctx).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: VaultTheme.negative(ctx).withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      errorMsg!,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 12.5,
                        color: VaultTheme.negative(ctx),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                AppDropdownFormField<String>(
                  initialValue: srcAccId,
                  isExpanded: true,
                  dropdownColor: VaultTheme.surface(ctx),
                  decoration: AdaptiveFormModalShell.inputDecoration(
                    ctx,
                    labelText: isThai
                        ? 'บัญชีต้นทาง (ต่างประเทศ)'
                        : 'Source Account (Offshore)',
                  ),
                  items: foreignAccs
                      .map((a) => DropdownMenuItem(
                            value: a.id,
                            child: Text(
                              '${a.name} (${a.currencyCode})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => srcAccId = v);
                  },
                ),
                const SizedBox(height: 12),
                AppDropdownFormField<String>(
                  initialValue: dstAccId,
                  isExpanded: true,
                  dropdownColor: VaultTheme.surface(ctx),
                  decoration: AdaptiveFormModalShell.inputDecoration(
                    ctx,
                    labelText: isThai
                        ? 'บัญชีปลายทาง (ในประเทศ)'
                        : 'Destination Account (Domestic)',
                  ),
                  items: domesticAccs
                      .map((a) => DropdownMenuItem(
                            value: a.id,
                            child: Text(
                              a.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => dstAccId = v);
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: amountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'^\d*\.?\d*'),
                          ),
                        ],
                        style: VaultTheme.tabular(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: VaultTheme.primaryText(ctx),
                        ),
                        decoration: AdaptiveFormModalShell.inputDecoration(
                          ctx,
                          labelText: isThai
                              ? 'จำนวนเงินต่างประเทศ'
                              : 'Foreign Amount',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: fxRateCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'^\d*\.?\d*'),
                          ),
                        ],
                        style: VaultTheme.tabular(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: VaultTheme.primaryText(ctx),
                        ),
                        decoration: AdaptiveFormModalShell.inputDecoration(
                          ctx,
                          labelText: isThai
                              ? 'อัตราแลกเปลี่ยน (FX)'
                              : 'Exchange Rate (FX)',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: yearEarnedCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  style: VaultTheme.tabular(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: VaultTheme.primaryText(ctx),
                  ),
                  decoration: AdaptiveFormModalShell.inputDecoration(
                    ctx,
                    labelText: isThai
                        ? 'ปีภาษีที่เกิดเงินได้ (ค.ศ.)'
                        : 'Tax Year Earned (CE)',
                    helperText: isThai
                        ? 'เช่น หากเป็นกำไรปี 2023 (พ.ศ. 2566) ที่นำเข้าปีนี้ ให้ระบุ 2023'
                        : 'e.g. For 2023 gains remitted later, enter 2023',
                  ),
                ),
                const SizedBox(height: 12),
                AppDropdownFormField<String>(
                  initialValue: incomeType,
                  isExpanded: true,
                  dropdownColor: VaultTheme.surface(ctx),
                  decoration: AdaptiveFormModalShell.inputDecoration(
                    ctx,
                    labelText:
                        isThai ? 'ประเภทเงินได้ต้นทาง' : 'Income Source Type',
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'dividend',
                      child: Text(isThai
                          ? 'เงินปันผล (Dividend)'
                          : 'Dividend'),
                    ),
                    DropdownMenuItem(
                      value: 'capital_gain',
                      child: Text(isThai
                          ? 'กำไรจากการขายสินทรัพย์ (Capital Gain)'
                          : 'Capital Gain'),
                    ),
                    DropdownMenuItem(
                      value: 'salary_freelance',
                      child: Text(isThai
                          ? 'เงินเดือน / รับจ้างต่างประเทศ'
                          : 'Salary / Offshore Income'),
                    ),
                    DropdownMenuItem(
                      value: 'interest',
                      child: Text(isThai
                          ? 'ดอกเบี้ยเงินฝากต่างประเทศ'
                          : 'Interest'),
                    ),
                    DropdownMenuItem(
                      value: 'principal_return',
                      child: Text(isThai
                          ? 'เงินต้นเดิมที่ส่งไปลงทุน'
                          : 'Principal Return'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setDialogState(() {
                        incomeType = v;
                        if (incomeType == 'principal_return') {
                          isPrincipal = true;
                        }
                      });
                    }
                  },
                ),
                const SizedBox(height: 6),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  activeTrackColor: VaultTheme.accent(ctx).withValues(alpha: 0.45),
                  activeThumbColor: VaultTheme.accent(ctx),
                  title: Text(
                    isThai
                        ? 'เป็นเงินต้นเดิม (ไม่ใช่กำไร)'
                        : 'Original Principal (Not Gains)',
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: VaultTheme.primaryText(ctx),
                    ),
                  ),
                  subtitle: Text(
                    isThai
                        ? 'เงินต้นเดิมที่เคยส่งออกไป ไม่ต้องเสียภาษี'
                        : 'Original capital previously sent abroad is tax-exempt',
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 12,
                      color: VaultTheme.secondaryText(ctx),
                    ),
                  ),
                  value: isPrincipal,
                  onChanged: (v) => setDialogState(() => isPrincipal = v),
                ),
              ],
            ),
            footer: AdaptiveFormFooter(
              cancelLabel: isThai ? 'ยกเลิก' : 'Cancel',
              submitLabel: isThai ? 'บันทึก' : 'Save',
              onCancel: () => Navigator.of(ctx).pop(),
              onSubmit: () async {
                final amtDecimal =
                    Decimal.tryParse(amountCtrl.text.replaceAll(',', '').trim());
                final fxDecimal =
                    Decimal.tryParse(fxRateCtrl.text.replaceAll(',', '').trim());

                if (amtDecimal == null || amtDecimal <= Decimal.zero) {
                  setDialogState(() {
                    errorMsg = isThai
                        ? 'กรุณาระบุจำนวนเงินต่างประเทศที่มากกว่า 0'
                        : 'Please enter a valid foreign amount > 0';
                  });
                  return;
                }
                if (fxDecimal == null || fxDecimal <= Decimal.zero) {
                  setDialogState(() {
                    errorMsg = isThai
                        ? 'กรุณาระบุอัตราแลกเปลี่ยนที่มากกว่า 0'
                        : 'Please enter a valid FX rate > 0';
                  });
                  return;
                }

                final fxRateStr = fxDecimal.toStringAsFixed(6);
                final amtOrigSatang = Money.fromDecimal(amtDecimal).inSatang;
                final amtThbSatang =
                    ((amtDecimal * fxDecimal * Decimal.fromInt(100)).round())
                        .toBigInt()
                        .toInt();
                final yrEarned = int.tryParse(yearEarnedCtrl.text.trim());

                final srcAcc = foreignAccs.firstWhere((a) => a.id == srcAccId);
                final now = DateTime.now();
                final txId = const Uuid().v4();

                final transferTx = TransactionsCompanion.insert(
                  id: txId,
                  transactionType: 'transfer',
                  sourceAccountId: drift.Value(srcAccId),
                  destinationAccountId: drift.Value(dstAccId),
                  amountOriginalSatang: amtOrigSatang,
                  currencyCode: srcAcc.currencyCode,
                  fxRate: drift.Value(fxRateStr),
                  amountThbSatang: amtThbSatang,
                  feeThbSatang: const drift.Value(0),
                  tag: const drift.Value('remittance'),
                  transactionDate: remDate,
                  note: drift.Value(
                    'นำเงินกลับเข้าไทย (${isPrincipal ? "เงินต้น" : "กำไร/ผลตอบแทน"})',
                  ),
                  createdAt: now,
                  updatedAt: now,
                );
                await ref
                    .read(transactionsDaoProvider)
                    .insertTransaction(transferTx);

                await ref.read(remittancesDaoProvider).createRemittance(
                      ForeignRemittancesCompanion.insert(
                        id: const Uuid().v4(),
                        remittanceTransactionId: txId,
                        sourceAccountId: srcAccId,
                        destinationAccountId: drift.Value(dstAccId),
                        amountOriginalSatang: amtOrigSatang,
                        currencyCode: srcAcc.currencyCode,
                        fxRate: fxRateStr,
                        amountThbSatang: amtThbSatang,
                        taxYearEarned: drift.Value(yrEarned),
                        taxYearRemitted: drift.Value(_selectedRemittedYear),
                        incomeSourceType: drift.Value(incomeType),
                        isPrincipal: drift.Value(isPrincipal),
                        remittanceDate: remDate,
                        createdAt: now,
                        updatedAt: now,
                      ),
                    );

                if (ctx.mounted) Navigator.of(ctx).pop();
              },
            ),
          );
        },
      ),
      );
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        amountCtrl.dispose();
        fxRateCtrl.dispose();
        yearEarnedCtrl.dispose();
      });
    }
  }
}
