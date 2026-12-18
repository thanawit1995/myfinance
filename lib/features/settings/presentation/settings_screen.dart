import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/security/auth_provider.dart';
import '../../../../core/sync/auth_service.dart' show currentUserProvider;
import '../../../../core/sync/sync_service.dart' show syncServiceProvider, SyncStatus, SyncState;
import '../../../../core/theme/vault_theme.dart';
import '../../../../core/widgets/pin_lock_dialog.dart';
import '../../../../core/widgets/pin_setup_dialog.dart';
import '../../../../l10n/app_localizations.dart';
import '../../categories/presentation/categories_screen.dart';
import '../../financial_health/presentation/financial_health_screen.dart';
import '../../financial_health/presentation/liabilities_insurance_screen.dart';
import '../../insurance/presentation/insurance_policies_screen.dart';
import '../../recurring/presentation/recurring_rules_screen.dart';
import '../../tax/presentation/tax_screen.dart';
import '../../remittance/presentation/foreign_remittance_screen.dart';
import '../../../core/theme/app_theme_style.dart';
import '../../reports/presentation/reports_screen.dart';
import '../../backup/presentation/backup_restore_screen.dart';
import 'trash_bin_screen.dart';
import 'widget_settings_screen.dart';
import 'notification_settings_screen.dart';
import '../../slip_scanner/presentation/slip_scanner_settings_screen.dart';
import '../../../core/widgets/app_dropdown.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  final Locale currentLocale;
  final ValueChanged<Locale> onLocaleChanged;
  final ThemeMode currentThemeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final AppThemeStyle currentThemeStyle;
  final ValueChanged<AppThemeStyle>? onThemeStyleChanged;

  const SettingsScreen({
    super.key,
    required this.currentLocale,
    required this.onLocaleChanged,
    required this.currentThemeMode,
    required this.onThemeModeChanged,
    this.currentThemeStyle = AppThemeStyle.vault,
    this.onThemeStyleChanged,
  });

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _isPinConfigured = false;
  bool _isPinLockEnabled = false;
  bool _isBiometricEnabled = false;
  bool _isBiometricSupported = false;
  int _sessionTimeoutMinutes = 15;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final auth = ref.read(authServiceProvider);
    final pinConfigured = await auth.isPinConfigured();
    final pinLockEnabled = await auth.isPinLockEnabled();
    final bioSupported = await auth.isBiometricsSupported();
    final bioEnabled = await auth.isBiometricsEnabled();
    final timeout = await auth.getSessionTimeoutMinutes();

    if (mounted) {
      setState(() {
        _isPinConfigured = pinConfigured;
        _isPinLockEnabled = pinLockEnabled;
        _isBiometricSupported = bioSupported;
        _isBiometricEnabled = bioEnabled;
        _sessionTimeoutMinutes = timeout;
      });
    }
  }

  Color _adaptiveColor(BuildContext context, Color lightColor, Color darkColor) {
    return VaultTheme.isDark(context) ? darkColor : lightColor;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isThai = widget.currentLocale.languageCode == 'th';
    final syncUser = ref.watch(currentUserProvider);
    final syncState = syncUser != null ? ref.watch(syncServiceProvider) : const SyncState();
    final isDark = VaultTheme.isDark(context);
    final isAndroidApp = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

    final lumiRose = _adaptiveColor(context, const Color(0xFFD9387A), const Color(0xFFFF7EB3));
    final warningColor = _adaptiveColor(context, const Color(0xFFC77700), const Color(0xFFFFB74D));
    final blueBadge = _adaptiveColor(context, const Color(0xFF1E6BB8), const Color(0xFF64B5F6));
    final purpleBadge = _adaptiveColor(context, const Color(0xFF7B3FA0), const Color(0xFFCE93D8));
    final indigoBadge = _adaptiveColor(context, const Color(0xFF3949AB), const Color(0xFF9FA8DA));
    final tealBadge = _adaptiveColor(context, const Color(0xFF00796B), const Color(0xFF4DB6AC));
    final coralBadge = _adaptiveColor(context, const Color(0xFFD84315), const Color(0xFFFF8A65));

    final syncBadgeColor = syncUser != null
        ? (syncState.status == SyncStatus.error
            ? VaultTheme.negative(context)
            : VaultTheme.positive(context))
        : VaultTheme.mutedText(context);

    return Scaffold(
      backgroundColor: VaultTheme.background(context),
      appBar: AppBar(
        backgroundColor: VaultTheme.surface(context),
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          isThai ? 'การตั้งค่า' : 'Setting',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: isThai ? 0.5 : 1.5,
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
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
              children: [
                // 1. Language & Appearance
                _buildSectionHeader(l10n?.languageAndAppearance ?? 'ภาษาและรูปลักษณ์'),
                _buildSectionCard([
                  _buildDropdownRow<Locale>(
                    icon: Icons.language_rounded,
                    iconColor: blueBadge,
                    title: l10n?.language ?? 'ภาษา',
                    value: widget.currentLocale,
                    items: [
                      DropdownMenuItem(value: const Locale('th'), child: Text(l10n?.thai ?? 'ไทย')),
                      DropdownMenuItem(value: const Locale('en'), child: Text(l10n?.english ?? 'English')),
                    ],
                    onChanged: (loc) {
                      if (loc != null) widget.onLocaleChanged(loc);
                    },
                  ),
                  _buildDivider(),
                  _buildSwitchRow(
                    icon: Icons.style_rounded,
                    iconColor: widget.currentThemeStyle == AppThemeStyle.lumi
                        ? lumiRose
                        : VaultTheme.accent(context),
                    title: l10n?.themeStyle ?? (isThai ? 'สไตล์ธีมแอป' : 'Theme Style'),
                    subtitle: widget.currentThemeStyle == AppThemeStyle.lumi
                        ? (isThai ? 'Lumi (Sunny Bloom & Mascot สดใส)' : 'Lumi (Sunny Bloom & Mascot)')
                        : (isThai ? 'VAULT (Quiet Luxury เรียบหรู สุขุม)' : 'VAULT (Quiet Luxury)'),
                    value: widget.currentThemeStyle == AppThemeStyle.lumi,
                    activeColor: lumiRose,
                    onChanged: (bool isLumi) {
                      if (widget.onThemeStyleChanged != null) {
                        widget.onThemeStyleChanged!(
                          isLumi ? AppThemeStyle.lumi : AppThemeStyle.vault,
                        );
                      }
                    },
                  ),
                  _buildDivider(),
                  _buildDropdownRow<ThemeMode>(
                    icon: Icons.palette_rounded,
                    iconColor: purpleBadge,
                    title: l10n?.themeMode ?? 'ธีมสีหน้าจอ',
                    value: widget.currentThemeMode,
                    items: [
                      DropdownMenuItem(value: ThemeMode.light, child: Text(l10n?.themeLight ?? 'สว่าง')),
                      DropdownMenuItem(value: ThemeMode.dark, child: Text(l10n?.themeDark ?? 'มืด')),
                      DropdownMenuItem(value: ThemeMode.system, child: Text(l10n?.themeSystem ?? 'ตามระบบ')),
                    ],
                    onChanged: (m) {
                      if (m != null) widget.onThemeModeChanged(m);
                    },
                  ),
                  if (isAndroidApp) ...[
                    _buildDivider(),
                    _buildTile(
                      tileKey: const Key('settings_widget_tile'),
                      icon: Icons.widgets_rounded,
                      iconColor: lumiRose,
                      title: l10n?.homeWidgetSettingsTitle ?? 'Widget หน้าจอหลัก (Android)',
                      subtitle: l10n?.homeWidgetSettingsSubtitle ??
                          'ปรับสีพื้นหลัง ความโปร่งใส และดูตัวอย่างทั้ง 3 ขนาด',
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => WidgetSettingsScreen(
                              themeStyle: widget.currentThemeStyle,
                              themeMode: widget.currentThemeMode,
                            ),
                          ),
                        );
                      },
                    ),
                    _buildDivider(),
                    _buildTile(
                      tileKey: const Key('settings_notifications_tile'),
                      icon: Icons.notifications_active_rounded,
                      iconColor: warningColor,
                      title: l10n?.notificationSettingsTitle ?? 'การแจ้งเตือน',
                      subtitle: l10n?.notificationSettingsSubtitle ??
                          'เตือนวันจ่ายบัตรเครดิต บิลประจำ ประกัน และจดรายจ่าย',
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const NotificationSettingsScreen(),
                          ),
                        );
                      },
                    ),
                  ],
                  _buildDivider(),
                  _buildTile(
                    tileKey: const Key('settings_slip_scanner_tile'),
                    icon: Icons.document_scanner_rounded,
                    iconColor: tealBadge,
                    title: l10n?.slipScannerSettingsTitle ?? 'สแกนสลิปด้วย AI (Gemini)',
                    subtitle: l10n?.slipScannerSettingsSubtitle ??
                        'ตั้งค่า Gemini API Key ฟรี เพื่ออ่านสลิปธนาคารไทยอัตโนมัติ',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const SlipScannerSettingsScreen(),
                        ),
                      );
                    },
                  ),
                ]),

                const SizedBox(height: 18),

                // 2. Security (PIN & Biometric)
                _buildSectionHeader(l10n?.security ?? 'ความปลอดภัยและรหัส PIN'),
                _buildSectionCard([
                  _buildSwitchRow(
                    icon: Icons.lock_outline_rounded,
                    iconColor: indigoBadge,
                    title: l10n?.pinLockToggle ?? 'ล็อกแอปด้วยรหัส PIN',
                    subtitle: _isPinLockEnabled
                        ? (l10n?.pinLockSubtitle ?? 'เปิดใช้งานการล็อกแอป')
                        : (l10n?.pinDisabled ?? 'ปิดใช้งาน'),
                    value: _isPinLockEnabled,
                    onChanged: (val) async {
                      final auth = ref.read(authServiceProvider);
                      if (val) {
                        if (!_isPinConfigured) {
                          await _showSetupPinDialog();
                        } else {
                          await auth.setPinLockEnabled(true);
                          setState(() => _isPinLockEnabled = true);
                        }
                      } else {
                        final messenger = ScaffoldMessenger.of(context);
                        final unlocked = await PinLockDialog.show(context);
                        if (!mounted) return;
                        if (unlocked) {
                          await auth.setPinLockEnabled(false);
                          if (!mounted) return;
                          setState(() => _isPinLockEnabled = false);
                          messenger.showSnackBar(
                            SnackBar(content: Text(l10n?.pinDisabled ?? 'ปิดใช้งานระบบล็อก PIN แล้ว')),
                          );
                        }
                      }
                    },
                  ),
                  if (_isPinLockEnabled) ...[
                    _buildDivider(),
                    _buildTile(
                      icon: Icons.pin_rounded,
                      iconColor: tealBadge,
                      title: l10n?.pinCode ?? 'รหัสผ่าน PIN 6 หลัก',
                      subtitle: _isPinConfigured
                          ? (l10n?.pinConfigured ?? 'ตั้งรหัส PIN เรียบร้อยแล้ว')
                          : (l10n?.pinNotConfigured ?? 'ยังไม่ได้ตั้งรหัส PIN'),
                      trailing: TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: VaultTheme.accent(context),
                        ),
                        onPressed: _showSetupPinDialog,
                        child: Text(
                          _isPinConfigured
                              ? (l10n?.changePin ?? 'เปลี่ยน')
                              : (l10n?.setupPin ?? 'ตั้งค่า'),
                        ),
                      ),
                    ),
                    _buildDivider(),
                    _buildSwitchRow(
                      icon: Icons.fingerprint_rounded,
                      iconColor: warningColor,
                      title: l10n?.biometrics ?? 'สแกนลายนิ้วมือ / ใบหน้า',
                      subtitle: _isBiometricSupported
                          ? (l10n?.biometricsSubtitle ?? 'ใช้ลายนิ้วมือปลดล็อกควบคู่กับ PIN')
                          : (l10n?.biometricsNotSupported ?? 'อุปกรณ์นี้ไม่รองรับเซนเซอร์สแกนลายนิ้วมือ'),
                      value: _isBiometricSupported && _isBiometricEnabled,
                      onChanged: _isBiometricSupported
                          ? (val) async {
                              final messenger = ScaffoldMessenger.of(context);
                              try {
                                await ref.read(authServiceProvider).setBiometricsEnabled(val);
                                if (mounted) setState(() => _isBiometricEnabled = val);
                              } catch (e) {
                                if (mounted) {
                                  messenger.showSnackBar(
                                    SnackBar(content: Text(e.toString().replaceAll('Exception: ', ''))),
                                  );
                                }
                              }
                            }
                          : null,
                    ),
                    _buildDivider(),
                    _buildDropdownRow<int>(
                      icon: Icons.timer_outlined,
                      iconColor: purpleBadge,
                      title: l10n?.sessionTimeout ?? 'ระยะเวลาจำสถานะปลดล็อก',
                      value: _sessionTimeoutMinutes,
                      items: [
                        DropdownMenuItem(value: 5, child: Text('5 ${isThai ? 'นาที' : 'min'}')),
                        DropdownMenuItem(value: 15, child: Text('15 ${isThai ? 'นาที' : 'min'}')),
                        DropdownMenuItem(value: 30, child: Text('30 ${isThai ? 'นาที' : 'min'}')),
                        DropdownMenuItem(value: 60, child: Text('60 ${isThai ? 'นาที' : 'min'}')),
                      ],
                      onChanged: (val) async {
                        if (val != null) {
                          await ref.read(authServiceProvider).setSessionTimeoutMinutes(val);
                          setState(() => _sessionTimeoutMinutes = val);
                        }
                      },
                    ),
                  ],
                ]),

                const SizedBox(height: 18),

                // 3. Financial Planning & Tools
                _buildSectionHeader(l10n?.financialPlanning ?? 'การวางแผนการเงินและระบบอัตโนมัติ'),
                _buildSectionCard([
                  _buildTile(
                    icon: Icons.health_and_safety_rounded,
                    iconColor: tealBadge,
                    title: l10n?.financialHealth ?? 'สุขภาพการเงินและพยากรณ์เงิน',
                    subtitle: l10n?.financialHealthDesc ?? 'ประเมิน 8 ตัวชี้วัด, Run-rate สิ้นเดือน และคำแนะนำ',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const FinancialHealthScreen()),
                      );
                    },
                  ),
                  _buildDivider(),
                  _buildTile(
                    icon: Icons.credit_card_off_rounded,
                    iconColor: coralBadge,
                    title: isThai ? 'ทะเบียนหนี้สิน' : 'Liabilities',
                    subtitle: isThai
                        ? 'จัดการภาระหนี้สิน ดอกเบี้ย และแผนการผ่อนชำระ'
                        : 'Manage debts, loans, and repayment plans',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const LiabilitiesInsuranceScreen()),
                      );
                    },
                  ),
                  _buildDivider(),
                  _buildTile(
                    icon: Icons.shield_outlined,
                    iconColor: tealBadge,
                    title: isThai ? 'กรมธรรม์ประกันภัย' : 'Insurance Policies',
                    subtitle: isThai
                        ? 'จัดการประกันชีวิต/ออมทรัพย์/สุขภาพ ติดตามงวดชำระ และเงินสะสม'
                        : 'Manage life, savings, and health policies and premium tracking',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const InsurancePoliciesScreen()),
                      );
                    },
                  ),
                  _buildDivider(),
                  _buildTile(
                    icon: Icons.repeat_rounded,
                    iconColor: blueBadge,
                    title: l10n?.recurringTransactions ?? 'รายการประจำอัตโนมัติ',
                    subtitle: l10n?.recurringRulesDesc ?? 'ตั้งกฎสร้างรายการประจำ และดูพยากรณ์เงิน 30 วัน',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const RecurringRulesScreen()),
                      );
                    },
                  ),
                  _buildDivider(),
                  _buildTile(
                    icon: Icons.category_rounded,
                    iconColor: purpleBadge,
                    title: l10n?.categoriesManage ?? 'จัดการหมวดหมู่',
                    subtitle: l10n?.categoriesManageDesc ?? 'สร้างหมวดหมู่ใหม่ กำหนดไอคอน และจัดหมวดหมู่',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const CategoriesScreen()),
                      );
                    },
                  ),
                ]),

                const SizedBox(height: 18),

                // 4. Tax & Financial Reports
                _buildSectionHeader(l10n?.taxAndRemittance ?? 'ภาษีและการเงินต่างประเทศ'),
                _buildSectionCard([
                  _buildTile(
                    icon: Icons.calculate_rounded,
                    iconColor: indigoBadge,
                    title: l10n?.taxPlanning ?? 'วางแผนภาษี (ภ.ง.ด. 90/91)',
                    subtitle: l10n?.taxPlanningDesc ?? 'คำนวณภาษีขั้นบันได, หักค่าใช้จ่าย, ลดหย่อน, เปรียบเทียบปันผล',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const TaxScreen()),
                      );
                    },
                  ),
                  _buildDivider(),
                  _buildTile(
                    icon: Icons.flight_takeoff_rounded,
                    iconColor: tealBadge,
                    title: l10n?.foreignRemittance ?? 'ติดตามเงินได้ต่างประเทศ',
                    subtitle: l10n?.foreignRemittanceDesc ?? 'เกณฑ์ 180 วัน, ป.161/2566, ป.162/2566 เงินต้น/กำไร',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const ForeignRemittanceScreen()),
                      );
                    },
                  ),
                  _buildDivider(),
                  _buildTile(
                    icon: Icons.assessment_rounded,
                    iconColor: blueBadge,
                    title: l10n?.financialReports ?? 'รายงานทางการเงิน',
                    subtitle: l10n?.financialReportsDesc ?? 'สรุปรายเดือน/ปี, งบกระแสเงินสด, งบดุล, ส่งออก Excel & PDF',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const ReportsScreen()),
                      );
                    },
                  ),
                ]),

                const SizedBox(height: 18),

                // 5. Backup & Restore (Local File Backup)
                _buildSectionHeader(isThai ? 'ข้อมูลและการสำรองข้อมูล' : 'Data & Backup'),
                _buildSectionCard([
                  _buildTile(
                    icon: Icons.cloud_sync_rounded,
                    iconColor: tealBadge,
                    title: isThai ? 'ซิงค์คลาวด์ สำรองและกู้คืนข้อมูล' : 'Cloud Sync, Backup & Restore',
                    subtitle: syncUser != null
                        ? (isThai
                            ? 'เชื่อมต่อ: ${syncUser.email ?? "Google Account"}'
                            : 'Connected: ${syncUser.email ?? "Google Account"}')
                        : (isThai
                            ? 'ยังไม่ได้เชื่อมต่อ Google (แตะเพื่อเริ่มซิงค์)'
                            : 'Not connected to Google (Tap to start sync)'),
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: syncBadgeColor.withValues(alpha: isDark ? 0.18 : 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: syncBadgeColor.withValues(alpha: 0.4),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6.5,
                            height: 6.5,
                            decoration: BoxDecoration(
                              color: syncBadgeColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            syncUser != null
                                ? (syncState.status == SyncStatus.syncing
                                    ? (isThai ? 'กำลังซิงค์' : 'Syncing')
                                    : syncState.status == SyncStatus.error
                                        ? (isThai ? 'ซิงค์ผิดพลาด' : 'Error')
                                        : (isThai ? 'ซิงค์อยู่' : 'In Sync'))
                                : (isThai ? 'ออฟไลน์' : 'Offline'),
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: syncBadgeColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const BackupRestoreScreen()),
                      );
                    },
                  ),
                  _buildDivider(),
                  _buildTile(
                    icon: Icons.delete_outline_rounded,
                    iconColor: warningColor,
                    title: l10n?.trashBin ?? (isThai ? 'ถังขยะกู้คืนข้อมูล' : 'Trash Bin'),
                    subtitle: l10n?.trashBinSubtitle ??
                        (isThai
                            ? 'ดูรายการหรือบัญชีที่ถูกลบ กู้คืน หรือลบถาวร (30 วัน)'
                            : 'View, restore, or permanently delete items (30 days)'),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const TrashBinScreen()),
                      );
                    },
                  ),
                ]),

                const SizedBox(height: 28),

                // App version info
                Center(
                  child: Text(
                    l10n?.appVersionFooter ?? 'OURS v2.0.0\nOur money, our journey.',
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 12,
                      height: 1.5,
                      color: VaultTheme.secondaryText(context),
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 6, bottom: 8, top: 4),
      child: Text(
        title,
        style: TextStyle(
          fontFamily: VaultTheme.fontFamily,
          fontWeight: FontWeight.w700,
          fontSize: 13,
          letterSpacing: 0.3,
          color: VaultTheme.secondaryText(context),
        ),
      ),
    );
  }

  Widget _buildSectionCard(List<Widget> children) {
    return Material(
      color: VaultTheme.surface(context),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: VaultTheme.border(context), width: 0.8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }

  Widget _buildIconBadge(IconData icon, Color color) {
    final isDark = VaultTheme.isDark(context);
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.18 : 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, size: 20, color: color),
    );
  }

  Widget _buildDivider() {
    return Divider(
      height: 1,
      thickness: 0.6,
      indent: 66,
      endIndent: 16,
      color: VaultTheme.border(context),
    );
  }

  Widget _buildDropdownRow<T>({
    required IconData icon,
    required Color iconColor,
    required String title,
    required T value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          _buildIconBadge(icon, iconColor),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: VaultTheme.primaryText(context),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(
              color: VaultTheme.background(context),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: VaultTheme.border(context), width: 0.6),
            ),
            child: AppDropdownButton<T>(
              value: value,
              isDense: true,
              dropdownColor: VaultTheme.surface(context),
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: VaultTheme.primaryText(context),
              ),
              items: items,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSwitchRow({
    required IconData icon,
    required Color iconColor,
    required String title,
    String? subtitle,
    required bool value,
    Color? activeColor,
    required ValueChanged<bool>? onChanged,
  }) {
    final switchColor = activeColor ?? VaultTheme.accent(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          _buildIconBadge(icon, iconColor),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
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
                      height: 1.3,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Switch(
            value: value,
            activeThumbColor: switchColor,
            activeTrackColor: switchColor.withValues(alpha: 0.45),
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  Widget _buildTile({
    Key? tileKey,
    required IconData icon,
    required Color iconColor,
    required String title,
    String? subtitle,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    return InkWell(
      key: tileKey,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _buildIconBadge(icon, iconColor),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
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
                        height: 1.3,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            trailing ??
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: VaultTheme.mutedText(context),
                ),
          ],
        ),
      ),
    );
  }

  Future<void> _showSetupPinDialog() async {
    final wasChanging = _isPinConfigured;
    final success = await PinSetupDialog.show(context, isChanging: wasChanging);
    if (success && mounted) {
      setState(() {
        _isPinConfigured = true;
        _isPinLockEnabled = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(wasChanging
              ? 'เปลี่ยนรหัส PIN สำเร็จเรียบร้อยแล้ว'
              : 'ตั้งรหัส PIN และเปิดล็อกแอปเรียบร้อยแล้ว'),
          backgroundColor: VaultTheme.positive(context),
        ),
      );
    }
  }
}
