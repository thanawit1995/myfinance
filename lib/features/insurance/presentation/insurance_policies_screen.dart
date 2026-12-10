import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/daos/insurance_dao.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../transactions/presentation/quick_add_screen.dart';
import 'insurance_policy_form_dialog.dart';

class InsurancePoliciesScreen extends ConsumerStatefulWidget {
  const InsurancePoliciesScreen({super.key});

  @override
  ConsumerState<InsurancePoliciesScreen> createState() =>
      _InsurancePoliciesScreenState();
}

class _InsurancePoliciesScreenState extends ConsumerState<InsurancePoliciesScreen> {
  final List<String> _monthNamesTh = [
    'ม.ค.', 'ก.พ.', 'มี.ค.', 'เม.ย.', 'พ.ค.', 'มิ.ย.',
    'ก.ค.', 'ส.ค.', 'ก.ย.', 'ต.ค.', 'พ.ย.', 'ธ.ค.',
  ];

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      await ref.read(insuranceDaoProvider).getOrCreateDefaultSavingsPolicy();
      if (mounted) setState(() {});
    });
  }

  void _openAddPolicy() async {
    final changed = await InsurancePolicyFormDialog.show(context);
    if (changed == true && mounted) {
      setState(() {});
    }
  }

  void _openEditPolicy(InsurancePolicy policy) async {
    final changed =
        await InsurancePolicyFormDialog.show(context, existingPolicy: policy);
    if (changed == true && mounted) {
      setState(() {});
    }
  }

  void _openPayPremium(InsurancePolicy policy) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => QuickAddScreen(
          initialType: 'expense',
          initialCategoryId: 'cat-exp-0000-4000-8000-000000000015',
          initialPolicyId: policy.id,
          initialAmountSatang: policy.annualPremiumSatang,
          initialNote: 'ชำระเบี้ย ${policy.policyName}',
          isModal: true,
          onTransactionSaved: () {
            if (mounted) setState(() {});
          },
        ),
      ),
    );
  }

  Color _adaptiveColor(BuildContext context, Color light, Color dark) {
    return VaultTheme.isDark(context) ? dark : light;
  }

  String _getInsuranceTypeLabel(String type) {
    switch (type) {
      case 'savings':
      case 'endowment':
        return 'ประกันออมทรัพย์';
      case 'life':
        return 'ประกันชีวิต';
      case 'health':
        return 'ประกันสุขภาพ';
      case 'critical_illness':
        return 'ประกันโรคร้ายแรง';
      case 'accident':
        return 'ประกันอุบัติเหตุ';
      default:
        return 'ประกันภัย';
    }
  }

  Color _getInsuranceTypeColor(String type, BuildContext context) {
    switch (type) {
      case 'savings':
      case 'endowment':
        return VaultTheme.positive(context);
      case 'life':
        return _adaptiveColor(context, const Color(0xFF1E6BB8), const Color(0xFF64B5F6));
      case 'health':
        return _adaptiveColor(context, const Color(0xFF00796B), const Color(0xFF4DB6AC));
      case 'critical_illness':
        return _adaptiveColor(context, const Color(0xFF7B3FA0), const Color(0xFFCE93D8));
      case 'accident':
        return _adaptiveColor(context, const Color(0xFFD84315), const Color(0xFFFF8A65));
      default:
        return VaultTheme.accent(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dao = ref.watch(insuranceDaoProvider);
    final accent = VaultTheme.accent(context);
    final isDark = VaultTheme.isDark(context);
    final blueColor =
        _adaptiveColor(context, const Color(0xFF1E6BB8), const Color(0xFF64B5F6));
    final purpleColor =
        _adaptiveColor(context, const Color(0xFF7B3FA0), const Color(0xFFCE93D8));
    final warningColor =
        _adaptiveColor(context, const Color(0xFFC77700), const Color(0xFFFFB74D));

    return Scaffold(
      backgroundColor: VaultTheme.background(context),
      appBar: AppBar(
        backgroundColor: VaultTheme.surface(context),
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          'กรมธรรม์ประกันภัย',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: VaultTheme.primaryText(context),
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.add_circle_outline, color: accent),
            tooltip: 'เพิ่มกรมธรรม์',
            onPressed: _openAddPolicy,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(
            height: 1,
            thickness: 0.75,
            color: VaultTheme.border(context),
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: FutureBuilder<List<PolicyProgress>>(
          future: dao.getAllPolicyProgresses(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            final progresses = snapshot.data ?? [];

            int totalSumInsuredSatang = 0;
            int totalAnnualPremiumSatang = 0;
            int totalSavingsAccumulatedSatang = 0;

            for (final p in progresses) {
              totalSumInsuredSatang += p.policy.sumInsuredSatang;
              totalAnnualPremiumSatang += p.policy.annualPremiumSatang;
              if (p.policy.insuranceType == 'savings' ||
                  p.policy.insuranceType == 'endowment') {
                totalSavingsAccumulatedSatang += p.totalPaidSatang;
              }
            }

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
                  children: [
                    // 1. Minimal Flat Overview Container
                    Container(
                      decoration: BoxDecoration(
                        color: VaultTheme.surface(context),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: VaultTheme.border(context),
                          width: 0.85,
                        ),
                      ),
                      padding: const EdgeInsets.all(16),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final isNarrow = constraints.maxWidth < 460;
                          if (isNarrow) {
                            return Column(
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: _buildOverviewStat(
                                        context,
                                        title: 'เบี้ยต่อปีรวม',
                                        valueText: Money(totalAnnualPremiumSatang)
                                            .format(symbol: '฿'),
                                        icon: Icons.payments_outlined,
                                        color: blueColor,
                                      ),
                                    ),
                                    Container(
                                      width: 0.8,
                                      height: 44,
                                      margin: const EdgeInsets.symmetric(horizontal: 10),
                                      color: VaultTheme.border(context),
                                    ),
                                    Expanded(
                                      child: _buildOverviewStat(
                                        context,
                                        title: 'เงินสะสมในประกัน',
                                        valueText:
                                            Money(totalSavingsAccumulatedSatang)
                                                .format(symbol: '฿'),
                                        icon: Icons.savings_outlined,
                                        color: VaultTheme.positive(context),
                                      ),
                                    ),
                                  ],
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  child: Divider(
                                    height: 1,
                                    thickness: 0.7,
                                    color: VaultTheme.border(context),
                                  ),
                                ),
                                _buildOverviewStat(
                                  context,
                                  title: 'ทุนประกันรวมทั้งหมด',
                                  valueText: Money(totalSumInsuredSatang)
                                      .format(symbol: '฿'),
                                  icon: Icons.security_outlined,
                                  color: purpleColor,
                                  isHorizontal: true,
                                ),
                              ],
                            );
                          }
                          return Row(
                            children: [
                              Expanded(
                                child: _buildOverviewStat(
                                  context,
                                  title: 'เบี้ยต่อปีรวม',
                                  valueText: Money(totalAnnualPremiumSatang)
                                      .format(symbol: '฿'),
                                  icon: Icons.payments_outlined,
                                  color: blueColor,
                                ),
                              ),
                              Container(
                                width: 0.8,
                                height: 48,
                                margin: const EdgeInsets.symmetric(horizontal: 14),
                                color: VaultTheme.border(context),
                              ),
                              Expanded(
                                child: _buildOverviewStat(
                                  context,
                                  title: 'เงินสะสมในประกัน',
                                  valueText: Money(totalSavingsAccumulatedSatang)
                                      .format(symbol: '฿'),
                                  icon: Icons.savings_outlined,
                                  color: VaultTheme.positive(context),
                                ),
                              ),
                              Container(
                                width: 0.8,
                                height: 48,
                                margin: const EdgeInsets.symmetric(horizontal: 14),
                                color: VaultTheme.border(context),
                              ),
                              Expanded(
                                child: _buildOverviewStat(
                                  context,
                                  title: 'ทุนประกันรวม',
                                  valueText: Money(totalSumInsuredSatang)
                                      .format(symbol: '฿'),
                                  icon: Icons.security_outlined,
                                  color: purpleColor,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 18),

                    // 2. Policy List Header
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              'รายการกรมธรรม์ทั้งหมด (${progresses.length})',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: VaultTheme.secondaryText(context),
                              ),
                            ),
                          ),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              foregroundColor: accent,
                              visualDensity: VisualDensity.compact,
                            ),
                            icon: const Icon(Icons.add, size: 17),
                            label: const Text(
                              'เพิ่มกรมธรรม์',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            onPressed: _openAddPolicy,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),

                    if (progresses.isEmpty)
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
                          vertical: 40,
                          horizontal: 20,
                        ),
                        child: Column(
                          children: [
                            Icon(
                              Icons.shield_outlined,
                              size: 48,
                              color: VaultTheme.mutedText(context),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'ยังไม่มีข้อมูลกรมธรรม์ประกันภัย',
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                                color: VaultTheme.primaryText(context),
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'เพิ่มกรมธรรม์ของคุณเพื่อติดตามค่างวด ความคุ้มครอง และแจ้งเตือนวันครบกำหนด',
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 13,
                                color: VaultTheme.secondaryText(context),
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: accent,
                                foregroundColor: Theme.of(context).colorScheme.onPrimary,
                              ),
                              icon: const Icon(Icons.add),
                              label: const Text('เพิ่มกรมธรรม์ใหม่'),
                              onPressed: _openAddPolicy,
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
                            for (int i = 0; i < progresses.length; i++) ...[
                              _buildPolicyRow(
                                context,
                                progresses[i],
                                isDark: isDark,
                                warningColor: warningColor,
                              ),
                              if (i < progresses.length - 1)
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
        ),
      ),
    );
  }

  Widget _buildOverviewStat(
    BuildContext context, {
    required String title,
    required String valueText,
    required IconData icon,
    required Color color,
    bool isHorizontal = false,
  }) {
    final isDark = VaultTheme.isDark(context);

    if (isHorizontal) {
      return Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.2 : 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 19, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 12.5,
                    color: VaultTheme.secondaryText(context),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    alignment: Alignment.centerRight,
                    fit: BoxFit.scaleDown,
                    child: Text(
                      valueText,
                      style: VaultTheme.tabular(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: VaultTheme.primaryText(context),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  fontSize: 12,
                  color: VaultTheme.secondaryText(context),
                  fontWeight: FontWeight.w500,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        FittedBox(
          alignment: Alignment.centerLeft,
          fit: BoxFit.scaleDown,
          child: Text(
            valueText,
            style: VaultTheme.tabular(
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              color: VaultTheme.primaryText(context),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPolicyRow(
    BuildContext context,
    PolicyProgress prog, {
    required bool isDark,
    required Color warningColor,
  }) {
    final policy = prog.policy;
    final typeColor = _getInsuranceTypeColor(policy.insuranceType, context);
    final typeLabel = _getInsuranceTypeLabel(policy.insuranceType);
    final annualPremium = Money(policy.annualPremiumSatang).format(symbol: '฿');
    final totalPaid = Money(prog.totalPaidSatang).format(symbol: '฿');
    final remaining = Money(prog.remainingSatang).format(symbol: '฿');
    final positive = VaultTheme.positive(context);
    final negative = VaultTheme.negative(context);
    final accent = VaultTheme.accent(context);

    final progressRatio = policy.totalPeriods > 0
        ? (prog.paidPeriods / policy.totalPeriods).clamp(0.0, 1.0)
        : 1.0;

    String dueText = '-';
    if (policy.paymentDueMonth != null && policy.paymentDueDay != null) {
      dueText =
          'ทุกวันที่ ${policy.paymentDueDay} ${_monthNamesTh[policy.paymentDueMonth! - 1]}';
    }

    return InkWell(
      onTap: () => _openEditPolicy(policy),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: typeColor.withValues(alpha: isDark ? 0.2 : 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    policy.insuranceType == 'savings' ||
                            policy.insuranceType == 'endowment'
                        ? Icons.savings_outlined
                        : Icons.shield_outlined,
                    color: typeColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        policy.policyName,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: VaultTheme.primaryText(context),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: typeColor.withValues(alpha: isDark ? 0.18 : 0.10),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: typeColor.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Text(
                              typeLabel,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: typeColor,
                              ),
                            ),
                          ),
                          if (prog.isPaidForCurrentYear)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: positive.withValues(alpha: isDark ? 0.20 : 0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.check_circle, size: 12, color: positive),
                                  const SizedBox(width: 4),
                                  Text(
                                    'ชำระแล้วปีนี้',
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: positive,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else if (prog.daysUntilDue != null &&
                              prog.daysUntilDue! <= 30 &&
                              prog.daysUntilDue! >= 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: warningColor.withValues(
                                  alpha: isDark ? 0.20 : 0.12,
                                ),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'ครบกำหนดในอีก ${prog.daysUntilDue} วัน',
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: warningColor,
                                ),
                              ),
                            )
                          else if (prog.daysUntilDue != null &&
                              prog.daysUntilDue! < 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: negative.withValues(
                                  alpha: isDark ? 0.20 : 0.12,
                                ),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'เลยกำหนด ${prog.daysUntilDue!.abs()} วัน',
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: negative,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.edit_outlined,
                  size: 18,
                  color: VaultTheme.mutedText(context),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Progress Section
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: VaultTheme.surfaceSubtle(context).withValues(
                  alpha: isDark ? 0.55 : 0.65,
                ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: VaultTheme.border(context),
                  width: 0.75,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          'ความคืบหน้าการชำระเบี้ย',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontSize: 12,
                            color: VaultTheme.secondaryText(context),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'ชำระแล้ว ${prog.paidPeriods} / ${policy.totalPeriods} งวด',
                        style: VaultTheme.tabular(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: progressRatio,
                      minHeight: 7,
                      backgroundColor: VaultTheme.border(context),
                      valueColor: AlwaysStoppedAnimation<Color>(accent),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          'ชำระแล้ว: $totalPaid',
                          overflow: TextOverflow.ellipsis,
                          style: VaultTheme.tabular(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: positive,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'คงเหลือ: $remaining',
                          overflow: TextOverflow.ellipsis,
                          style: VaultTheme.tabular(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: VaultTheme.secondaryText(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Detail Row: Annual Premium, Sum Insured & Due Date
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'เบี้ยประกันต่อปี',
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 11.5,
                          color: VaultTheme.secondaryText(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        alignment: Alignment.centerLeft,
                        fit: BoxFit.scaleDown,
                        child: Text(
                          annualPremium,
                          style: VaultTheme.tabular(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: VaultTheme.primaryText(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (policy.sumInsuredSatang > 0) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ทุนประกัน',
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontSize: 11.5,
                            color: VaultTheme.secondaryText(context),
                          ),
                        ),
                        const SizedBox(height: 2),
                        FittedBox(
                          alignment: Alignment.centerLeft,
                          fit: BoxFit.scaleDown,
                          child: Text(
                            Money(policy.sumInsuredSatang).format(symbol: '฿'),
                            style: VaultTheme.tabular(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: VaultTheme.primaryText(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'กำหนดชำระ',
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 11.5,
                          color: VaultTheme.secondaryText(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        alignment: Alignment.centerRight,
                        fit: BoxFit.scaleDown,
                        child: Text(
                          dueText,
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: VaultTheme.primaryText(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Action button row
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.payment_outlined, size: 16),
                  label: const Text(
                    'ชำระเบี้ยประกัน',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  onPressed: () => _openPayPremium(policy),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
