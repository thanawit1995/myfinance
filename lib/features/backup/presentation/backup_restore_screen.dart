import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/database_provider.dart';
import '../../../core/services/backup_restore_service.dart';
import '../../../core/services/web_db_helper/web_db_helper.dart';
import '../../../core/sync/auth_service.dart';
import '../../../core/sync/sync_service.dart';
import '../../../core/theme/vault_theme.dart';
import '../../../l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class BackupRestoreScreen extends ConsumerStatefulWidget {
  const BackupRestoreScreen({super.key});

  @override
  ConsumerState<BackupRestoreScreen> createState() => _BackupRestoreScreenState();
}

class _BackupRestoreScreenState extends ConsumerState<BackupRestoreScreen> {
  bool _isLoading = false;
  int _currentAccountsCount = 0;
  int _currentTxCount = 0;
  int _currentDbSize = 0;
  List<SafetyBackupItem> _safetyBackups = [];
  String? _designatedFolder;
  List<RollingBackupItem> _rollingBackups = [];
  bool _quickStartupSyncEnabled = true;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    try {
      final db = ref.read(databaseProvider);
      final service = ref.read(backupRestoreServiceProvider);
      final quickSyncOn = await SyncService.isQuickStartupSyncEnabled();

      final accounts = await db.accountsDao.getActiveAccounts();
      final txRow = await db.customSelect('SELECT count(*) as cnt FROM transactions WHERE deleted_at IS NULL').getSingleOrNull();
      final txCount = txRow?.data['cnt'] as int? ?? 0;

      final localDb = await service.getLocalDatabaseFile();
      int dbSize = 0;
      if (localDb != null && await localDb.exists()) {
        dbSize = await localDb.length();
      }

      final safetyBackups = await service.getSafetyBackups();
      final designatedFolder = await service.getDesignatedBackupDirectory();
      final rollingBackups = await service.getRollingBackupsInDesignatedDirectory();

      if (mounted) {
        setState(() {
          _currentAccountsCount = accounts.length;
          _currentTxCount = txCount;
          _currentDbSize = dbSize;
          _safetyBackups = safetyBackups;
          _designatedFolder = designatedFolder;
          _rollingBackups = rollingBackups;
          _quickStartupSyncEnabled = quickSyncOn;
        });
      }
    } catch (_) {}
  }

  Future<void> _handleSelectDesignatedFolder() async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    if (kIsWeb) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isThai
                ? 'บน Webapp เบราว์เซอร์ไม่อนุญาตให้เข้าถึงโฟลเดอร์ในเครื่อง กรุณาใช้ปุ่ม "ดาวน์โหลดไฟล์สำรอง" ด้านล่าง'
                : 'Folder selection is not supported in web browsers. Please use "Download Backup" below.',
          ),
          backgroundColor: VaultTheme.isDark(context) ? const Color(0xFFE65100) : const Color(0xFFEF6C00),
        ),
      );
      return;
    }

    try {
      final selectedDir = await FilePicker.platform.getDirectoryPath(
        dialogTitle: isThai ? 'เลือกโฟลเดอร์สำหรับสำรองข้อมูล' : 'Select Backup Folder',
      );

      if (selectedDir == null || selectedDir.trim().isEmpty) return;

      setState(() => _isLoading = true);
      final service = ref.read(backupRestoreServiceProvider);
      final targetPath = await service.setDesignatedBackupDirectory(selectedDir);
      await _loadStats();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isThai
                ? 'ตั้งค่าโฟลเดอร์สำรองข้อมูลเรียบร้อยแล้ว: $targetPath'
                : 'Backup folder configured: $targetPath',
          ),
          backgroundColor: VaultTheme.positive(context),
        ),
      );
    } on UnimplementedError {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isThai
                  ? 'อุปกรณ์นี้ไม่รองรับการเข้าถึงโฟลเดอร์โดยตรง กรุณาใช้ปุ่มเลือกไฟล์สำรองด้านล่างแทน'
                  : 'Folder selection is not supported on this platform. Please pick files directly.',
            ),
            backgroundColor: VaultTheme.isDark(context) ? const Color(0xFFE65100) : const Color(0xFFEF6C00),
          ),
        );
      }
    } on BackupFolderAccessException catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        await _showFolderAccessFallbackDialog(e, isThai);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${isThai ? "เกิดข้อผิดพลาด: " : "Error: "}$e'),
            backgroundColor: VaultTheme.negative(context),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showFolderAccessFallbackDialog(BackupFolderAccessException err, bool isThai) async {
    final useDefault = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: VaultTheme.surface(ctx),
        title: Text(
          isThai ? 'ไม่สามารถบันทึกในโฟลเดอร์นี้ได้' : 'Cannot Write to Selected Folder',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontWeight: FontWeight.w700,
            color: VaultTheme.primaryText(ctx),
          ),
        ),
        content: Text(
          isThai
              ? '${err.message}\n\nบนมือถือ Android ระบบไม่อนุญาตให้แอปเขียนไฟล์ลงโฟลเดอร์ Google Drive โดยตรง (แต่บน PC Windows สามารถเลือกโฟลเดอร์ Google Drive ได้)\n\nคุณต้องการใช้โฟลเดอร์สำรองในเครื่องอัตโนมัติแทนไหม? (สามารถกดปุ่มแชร์เพื่อส่งไฟล์เข้า Google Drive ได้ตลอดเวลา)'
              : '${err.message}\n\nAndroid does not allow writing directly into virtual Google Drive folders.\n\nWould you like to use the automatic in-device backup folder instead? You can share any backup file to Google Drive anytime.',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 13.5,
            color: VaultTheme.secondaryText(ctx),
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(isThai ? 'ปิด' : 'Close'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: VaultTheme.accent(ctx),
              foregroundColor: ThemeData.estimateBrightnessForColor(VaultTheme.accent(ctx)) == Brightness.dark
                  ? Colors.white
                  : Colors.black87,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isThai ? 'ใช้โฟลเดอร์สำรองในเครื่องอัตโนมัติ' : 'Use Auto App Folder'),
          ),
        ],
      ),
    );
    if (useDefault == true && mounted) {
      await _handleUseDefaultAutoBackupFolder();
    }
  }

  Future<void> _handleUseDefaultAutoBackupFolder() async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    setState(() => _isLoading = true);
    try {
      final service = ref.read(backupRestoreServiceProvider);
      final targetPath = await service.setDefaultAutoBackupDirectory();
      await _loadStats();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isThai
                ? 'ตั้งค่าโฟลเดอร์สำรองในเครื่องอัตโนมัติเรียบร้อยแล้ว: $targetPath'
                : 'Auto-backup folder configured: $targetPath',
          ),
          backgroundColor: VaultTheme.positive(context),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${isThai ? "เกิดข้อผิดพลาด: " : "Error: "}$e'),
            backgroundColor: VaultTheme.negative(context),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleShareRollingBackup(RollingBackupItem item) async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    try {
      await ref.read(backupRestoreServiceProvider).shareBackupFile(item.path, isThai: isThai);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${isThai ? "แชร์ไม่สำเร็จ: " : "Share failed: "}$e'),
            backgroundColor: VaultTheme.negative(context),
          ),
        );
      }
    }
  }

  Future<void> _handleRepairInvestmentLots() async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    setState(() => _isLoading = true);
    try {
      final db = ref.read(databaseProvider);
      final repaired = await db.investmentsDao.repairOrphanedBuyLotsFromTransactions();
      if (repaired > 0) {
        ref.read(transactionsVersionProvider.notifier).state++;
      }
      await _loadStats();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            repaired > 0
                ? (isThai
                    ? 'กู้คืนรายการซื้อหุ้น (Lot) สำเร็จ $repaired รายการ'
                    : 'Recovered $repaired investment buy lot(s)')
                : (isThai
                    ? 'ข้อมูลรายการซื้อหุ้นครบถ้วนปกติ ไม่พบรายการตกหล่น'
                    : 'All investment buy lots are intact'),
          ),
          backgroundColor: VaultTheme.positive(context),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${isThai ? "ตรวจสอบไม่สำเร็จ: " : "Repair failed: "}$e'),
            backgroundColor: VaultTheme.negative(context),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleManualSyncNow() async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    setState(() => _isLoading = true);
    try {
      final service = ref.read(backupRestoreServiceProvider);
      final path = await service.saveRollingBackup();
      await _loadStats();

      if (!mounted) return;
      if (path != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isThai ? 'บันทึกเวอร์ชั่นสำรองใหม่เรียบร้อยแล้ว' : 'Backup version saved successfully'),
            backgroundColor: VaultTheme.positive(context),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${isThai ? "สำรองไม่สำเร็จ: " : "Backup failed: "}$e'),
            backgroundColor: VaultTheme.negative(context),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<String?> _promptBackupPassword(BuildContext context, bool isThai) async {
    final controller = TextEditingController();
    bool obscure = true;
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Row(
            children: [
              Icon(Icons.lock, color: VaultTheme.accent(context)),
              const SizedBox(width: 8),
              Text(isThai ? 'ไฟล์สำรองถูกเข้ารหัส' : 'Encrypted Backup'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isThai
                    ? 'ไฟล์สำรองนี้ได้รับการตั้งรหัสผ่านไว้ กรุณากรอกรหัสผ่านเพื่อถอดรหัสและกู้คืน (หากดาวน์โหลดมาจากเครื่องเดิมโดยไม่ได้ตั้งรหัสผ่าน ให้เปิดแอปในเครื่องเดิมเพื่อนำเข้า):'
                    : 'This backup is encrypted. Please enter the password to decrypt:',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                obscureText: obscure,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: isThai ? 'รหัสผ่าน' : 'Password',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.key),
                  suffixIcon: IconButton(
                    icon: Icon(obscure ? Icons.visibility : Icons.visibility_off),
                    onPressed: () => setDlgState(() => obscure = !obscure),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, null),
              child: Text(isThai ? 'ยกเลิก' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: Text(isThai ? 'ยืนยัน' : 'Confirm'),
            ),
          ],
        ),
      ),
    );
  }

  Future<String?> _promptExportPassword(BuildContext context, bool isThai) async {
    final controller = TextEditingController();
    bool obscure = true;
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Row(
            children: [
              Icon(Icons.shield, color: VaultTheme.positive(context)),
              const SizedBox(width: 8),
              Text(isThai ? 'ความปลอดภัยไฟล์สำรอง' : 'Backup Security'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isThai
                    ? 'เว้นว่างไว้เพื่อส่งออกเป็น "ไฟล์มาตรฐาน" (แนะนำ: นำไปเปิดหรือกู้คืนบนมือถือและคอมเครื่องอื่นได้ทันทีโดยไม่ต้องใส่รหัสผ่าน) หรือกรอกรหัสผ่านหากต้องการล็อกไฟล์ด้วย AES-256'
                    : 'Leave blank for standard SQLite backup (Recommended: works seamlessly across PC and Mobile), or set a custom password to encrypt with AES-256.',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                obscureText: obscure,
                decoration: InputDecoration(
                  labelText: isThai ? 'รหัสผ่านเพิ่มเติม (เว้นว่าง = ไฟล์มาตรฐาน)' : 'Password (Leave blank = Standard SQLite)',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    icon: Icon(obscure ? Icons.visibility : Icons.visibility_off),
                    onPressed: () => setDlgState(() => obscure = !obscure),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, null),
              child: Text(isThai ? 'ยกเลิก' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim().isEmpty ? '' : controller.text.trim()),
              child: Text(isThai ? 'ส่งออก' : 'Export'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleRestoreRollingVersion(RollingBackupItem item) async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final service = ref.read(backupRestoreServiceProvider);

    setState(() => _isLoading = true);
    try {
      var inspection = await service.inspectBackupFile(
        item.path,
        name: item.fileName,
      );

      String? backupPassword;
      while (inspection.requiresPassword) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        final pwd = await _promptBackupPassword(context, isThai);
        if (pwd == null || pwd.isEmpty) return;
        setState(() => _isLoading = true);
        backupPassword = pwd;
        inspection = await service.inspectBackupFile(
          item.path,
          name: item.fileName,
          password: pwd,
        );
      }

      if (!mounted) return;
      setState(() => _isLoading = false);

      if (!inspection.isValid) {
        await showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Row(
              children: [
                Icon(Icons.error_outline, color: VaultTheme.negative(context)),
                const SizedBox(width: 8),
                Text(isThai ? 'ไฟล์ไม่ถูกต้อง' : 'Invalid File'),
              ],
            ),
            content: Text(
              inspection.errorMessage ??
                  (isThai
                      ? 'ไฟล์สำรองนี้ไม่สมบูรณ์หรือไม่ใช่ฐานข้อมูล MyFinance ที่ถูกต้อง'
                      : 'This backup file is invalid or not a valid MyFinance database.'),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(isThai ? 'ตกลง' : 'OK'),
              ),
            ],
          ),
        );
        return;
      }

      final confirmed = await _showPreviewAndConfirmDialog(inspection, isThai);
      if (confirmed != true) return;

      setState(() => _isLoading = true);
      final ok = await service.restoreDatabase(
        filePath: item.path,
        password: backupPassword,
        isThai: isThai,
      );

      if (!mounted) return;
      setState(() => _isLoading = false);

      if (ok) {
        await SyncService.markForcePushNext();
        await _loadStats();
        if (!mounted) return;

        final isLoggedIn = ref.read(authServiceProvider).isLoggedIn;
        if (isLoggedIn) {
          await showDialog(
            context: context,
            barrierDismissible: false,
            builder: (ctx) => AlertDialog(
              title: Row(
                children: [
                  Icon(Icons.check_circle, color: VaultTheme.positive(context)),
                  const SizedBox(width: 8),
                  Text(isThai ? 'กู้คืนข้อมูลสำเร็จ' : 'Restore Complete'),
                ],
              ),
              content: Text(
                isThai
                    ? 'กู้คืนข้อมูลจากเวอร์ชั่นที่เลือกเรียบร้อยแล้ว\n\n'
                      '💡 แนะนำ: เนื่องจากคุณเข้าสู่ระบบ Google ไว้อยู่ คุณต้องการส่งข้อมูลชุดนี้ขึ้นไปเขียนทับบน Google Cloud ทันทีเลยหรือไม่? (เพื่อล้างข้อมูลเก่าบนคลาวด์ทิ้ง และให้อุปกรณ์อื่นซิงค์ได้ตรงกัน 100%)'
                    : 'Data restored successfully from selected version.\n\nWould you like to overwrite Google Cloud with this clean data now?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(isThai ? 'กู้คืนเฉพาะในเครื่องนี้' : 'Local Only'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: VaultTheme.negative(context),
                    foregroundColor: Theme.of(context).colorScheme.onError,
                  ),
                  onPressed: () async {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(isThai ? 'กำลังส่งข้อมูลขึ้นไปเขียนทับบนคลาวด์...' : 'Force pushing to cloud...'),
                      ),
                    );
                    await ref.read(syncServiceProvider.notifier).forcePushLocalToCloud();
                  },
                  child: Text(isThai ? 'เขียนทับคลาวด์ทันที (Force Push)' : 'Force Push to Cloud'),
                ),
              ],
            ),
          );
        } else {
          await showDialog(
            context: context,
            barrierDismissible: false,
            builder: (ctx) => AlertDialog(
              title: Row(
                children: [
                  Icon(Icons.check_circle, color: VaultTheme.positive(context)),
                  const SizedBox(width: 8),
                  Text(isThai ? 'กู้คืนข้อมูลสำเร็จ' : 'Restore Complete'),
                ],
              ),
              content: Text(
                isThai
                    ? 'กู้คืนข้อมูลจากเวอร์ชั่นที่เลือกเรียบร้อยแล้ว แนะนำให้ปิดและเปิดแอปใหม่อีกครั้งเพื่อให้ทุกหน้าแสดงผลสมบูรณ์\n\n'
                      '📌 ระบบได้ตั้งค่าให้เครื่องนี้เป็น Master เรียบร้อย หากคุณเข้าสู่ระบบ Google ในภายหลัง ระบบจะส่งข้อมูลชุดนี้ขึ้นไปเขียนทับบนคลาวด์ให้อัตโนมัติ โดยไม่ดึงข้อมูลเก่ากลับมาทับ'
                    : 'Data restored successfully from selected version. This device is now marked as master for future sync.',
              ),
              actions: [
                FilledButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(isThai ? 'ตกลง' : 'OK'),
                ),
              ],
            ),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isThai ? 'เกิดข้อผิดพลาดในการกู้คืน' : 'Failed to restore database'),
            backgroundColor: VaultTheme.negative(context),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${isThai ? "เกิดข้อผิดพลาด: " : "Error: "}$e'),
            backgroundColor: VaultTheme.negative(context),
          ),
        );
      }
    }
  }

  Future<void> _handleExport() async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final customPwd = await _promptExportPassword(context, isThai);
    if (customPwd == null) return; // user cancelled

    setState(() => _isLoading = true);
    try {
      final service = ref.read(backupRestoreServiceProvider);
      final exportedPath = await service.exportAndShareBackup(
        isThai: isThai,
        customPassword: customPwd.isEmpty ? null : customPwd,
      );

      if (!mounted) return;
      if (exportedPath != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isThai ? 'ส่งออกไฟล์สำรองสำเร็จเรียบร้อย (เข้ารหัสปลอดภัย)' : 'Backup exported successfully (AES-256 encrypted)'),
            backgroundColor: VaultTheme.positive(context),
          ),
        );
        _loadStats();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${isThai ? "ส่งออกไม่สำเร็จ: " : "Export failed: "}$e'),
            backgroundColor: VaultTheme.negative(context),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleDirectDownload() async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final customPwd = await _promptExportPassword(context, isThai);
    if (customPwd == null) return;

    setState(() => _isLoading = true);
    try {
      final service = ref.read(backupRestoreServiceProvider);
      final exportedPath = await service.downloadBackupDirectly(
        isThai: isThai,
        customPassword: customPwd.isEmpty ? null : customPwd,
      );

      if (!mounted) return;
      if (exportedPath != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isThai ? 'ดาวน์โหลดไฟล์สำรองเรียบร้อย (เข้ารหัสปลอดภัย)' : 'Backup downloaded successfully (AES-256 encrypted)'),
            backgroundColor: VaultTheme.positive(context),
          ),
        );
        _loadStats();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${isThai ? "ดาวน์โหลดไม่สำเร็จ: " : "Download failed: "}$e'),
            backgroundColor: VaultTheme.negative(context),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handlePickAndRestore() async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final service = ref.read(backupRestoreServiceProvider);
    try {
      FilePickerResult? result;
      if (kIsWeb) {
        result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['db', 'sqlite', 'txt'],
          withData: true,
        );
      } else {
        // On Android, FileType.custom with .db causes Android SAF to grey out .db files
        // because Android does not have a registered system MIME type for .db.
        // FileType.any allows selecting any file, and inspectBackupFile validates the SQLite / encrypted header.
        result = await FilePicker.platform.pickFiles(
          type: FileType.any,
          withData: true,
        );
      }

      if (result == null || result.files.isEmpty) return;

      final pickedFile = result.files.first;
      setState(() => _isLoading = true);

      // Safe access: on web, pickedFile.path throws UnimplementedError
      final safePath = kIsWeb ? '' : (pickedFile.path ?? '');

      // 1. Inspect file first to preview summary to user
      var inspection = await service.inspectBackupFile(
        safePath,
        bytes: pickedFile.bytes,
        name: pickedFile.name,
      );

      String? backupPassword;
      while (inspection.requiresPassword) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        final pwd = await _promptBackupPassword(context, isThai);
        if (pwd == null || pwd.isEmpty) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  isThai
                      ? 'ยกเลิกการกู้คืน: ไฟล์สำรองนี้ถูกล็อกรหัสผ่านไว้ กรุณาระบุรหัสผ่านเพื่อเปิดดู หรือเปิดนำเข้าในเครื่องเดิมที่ส่งออกไฟล์'
                      : 'Restore cancelled: This backup is password-protected.',
                ),
                backgroundColor: VaultTheme.negative(context),
              ),
            );
          }
          return;
        }
        setState(() => _isLoading = true);
        backupPassword = pwd;
        inspection = await service.inspectBackupFile(
          safePath,
          bytes: pickedFile.bytes,
          name: pickedFile.name,
          password: pwd,
        );
      }

      if (!mounted) return;
      setState(() => _isLoading = false);

      if (!inspection.isValid) {
        await showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Row(
              children: [
                Icon(Icons.error_outline, color: VaultTheme.negative(context)),
                const SizedBox(width: 8),
                Text(isThai ? 'ไฟล์ไม่ถูกต้อง' : 'Invalid File'),
              ],
            ),
            content: Text(
              inspection.errorMessage ?? (isThai
                  ? 'ไฟล์ที่เลือกไม่ใช่ฐานข้อมูล MyFinance ที่ถูกต้อง'
                  : 'Selected file is not a valid MyFinance database.'),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(isThai ? 'ตกลง' : 'OK'),
              ),
            ],
          ),
        );
        return;
      }

      // 2. Show Preview and Confirmation Dialog
      final confirmed = await _showPreviewAndConfirmDialog(inspection, isThai);
      if (confirmed != true) return;

      // 3. Perform Restore
      setState(() => _isLoading = true);
      final ok = await service.restoreDatabase(
        filePath: kIsWeb ? null : pickedFile.path,
        bytes: pickedFile.bytes,
        password: backupPassword,
        isThai: isThai,
      );

      if (!mounted) return;
      setState(() => _isLoading = false);

      if (ok) {
        await SyncService.markForcePushNext();
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('last_sync_timestamp', DateTime.now().toIso8601String());
        if (kIsWeb) {
          if (mounted) {
            setState(() {
              _currentAccountsCount = inspection.totalAccounts;
              _currentTxCount = inspection.totalTransactions;
              _currentDbSize = inspection.sizeBytes;
            });
          }
        } else {
          await _loadStats();
        }
        if (!mounted) return;

        final isLoggedIn = ref.read(authServiceProvider).isLoggedIn;
        if (isLoggedIn) {
          await showDialog(
            context: context,
            barrierDismissible: false,
            builder: (ctx) => AlertDialog(
              title: Row(
                children: [
                  Icon(Icons.check_circle, color: VaultTheme.positive(context)),
                  const SizedBox(width: 8),
                  Text(isThai ? 'กู้คืนข้อมูลสำเร็จ' : 'Restore Complete'),
                ],
              ),
              content: Text(
                isThai
                    ? 'นำเข้าข้อมูลจากไฟล์สำรองเรียบร้อยแล้ว (${inspection.totalTransactions} รายการ)\n\n'
                      '💡 แนะนำ: เนื่องจากคุณเข้าสู่ระบบ Google ไว้อยู่ คุณต้องการส่งข้อมูลชุดนี้ขึ้นไปเขียนทับบน Google Cloud ทันทีเลยหรือไม่? (เพื่อล้างข้อมูลเก่าบนคลาวด์ทิ้ง และให้อุปกรณ์อื่นซิงค์ได้ตรงกัน 100%)'
                    : 'Data restored successfully (${inspection.totalTransactions} items).\n\nWould you like to overwrite Google Cloud with this clean data now?',
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    if (kIsWeb) {
                      reloadWebPage();
                    }
                  },
                  child: Text(isThai ? 'กู้คืนเฉพาะในเครื่องนี้' : 'Local Only'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: VaultTheme.negative(context),
                    foregroundColor: Theme.of(context).colorScheme.onError,
                  ),
                  onPressed: () async {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(isThai ? 'กำลังส่งข้อมูลขึ้นไปเขียนทับบนคลาวด์...' : 'Force pushing to cloud...'),
                      ),
                    );
                    await ref.read(syncServiceProvider.notifier).forcePushLocalToCloud();
                    if (kIsWeb) {
                      reloadWebPage();
                    }
                  },
                  child: Text(isThai ? 'เขียนทับคลาวด์ทันที (Force Push)' : 'Force Push to Cloud'),
                ),
              ],
            ),
          );
        } else {
          await showDialog(
            context: context,
            barrierDismissible: false,
            builder: (ctx) => AlertDialog(
              title: Row(
                children: [
                  Icon(Icons.check_circle, color: VaultTheme.positive(context)),
                  const SizedBox(width: 8),
                  Text(isThai ? 'กู้คืนข้อมูลสำเร็จ' : 'Restore Complete'),
                ],
              ),
              content: Text(
                isThai
                    ? 'นำเข้าข้อมูลจากไฟล์สำรองเรียบร้อยแล้ว (${inspection.totalTransactions} รายการ)\n\n'
                      '📌 ระบบได้ตั้งค่าให้เครื่องนี้เป็น Master เรียบร้อย หากคุณเข้าสู่ระบบ Google ในภายหลัง ระบบจะส่งข้อมูลชุดนี้ขึ้นไปเขียนทับบนคลาวด์ให้อัตโนมัติ โดยไม่ดึงข้อมูลเก่ากลับมาทับ'
                    : 'Data restored successfully (${inspection.totalTransactions} items). This device is now marked as master for future sync.',
              ),
              actions: [
                FilledButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    if (kIsWeb) {
                      reloadWebPage();
                    }
                  },
                  child: Text(isThai ? 'ตกลง (รีโหลดหน้าเว็บ)' : 'OK (Reload)'),
                ),
              ],
            ),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isThai ? 'เกิดข้อผิดพลาดในการกู้คืน' : 'Failed to restore database'),
            backgroundColor: VaultTheme.negative(context),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${isThai ? "เกิดข้อผิดพลาด: " : "Error: "}$e'),
            backgroundColor: VaultTheme.negative(context),
          ),
        );
      }
    }
  }

  Future<bool?> _showPreviewAndConfirmDialog(BackupInspectionResult info, bool isThai) {
    final dateFormat = DateFormat('dd MMM yyyy, HH:mm', isThai ? 'th' : 'en_US');
    final sizeKb = (info.sizeBytes / 1024).toStringAsFixed(1);

    DateTime? fileBackupDate;
    final fileMatch = RegExp(r'(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})').firstMatch(info.fileName);
    if (fileMatch != null) {
      try {
        final year = int.parse(fileMatch.group(1)!);
        final month = int.parse(fileMatch.group(2)!);
        final day = int.parse(fileMatch.group(3)!);
        final hour = int.parse(fileMatch.group(4)!);
        final minute = int.parse(fileMatch.group(5)!);
        fileBackupDate = DateTime(year, month, day, hour, minute);
      } catch (_) {}
    }

    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.preview_rounded, color: VaultTheme.positive(context)),
            const SizedBox(width: 8),
            Text(isThai ? 'พรีวิวข้อมูลในไฟล์สำรอง' : 'Backup File Preview'),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isThai
                    ? 'ตรวจพบข้อมูลในไฟล์สำรองที่คุณเลือก ดังนี้:'
                    : 'Found following data inside the selected backup:',
                style: TextStyle(fontSize: 13, color: VaultTheme.secondaryText(context)),
              ),
              const SizedBox(height: 12),

              // Preview Box
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: VaultTheme.surface(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: VaultTheme.positive(context).withValues(alpha: 0.3)),
                ),
                child: Column(
                  children: [
                    _buildPreviewRow(
                      Icons.insert_drive_file_outlined,
                      isThai ? 'ชื่อไฟล์' : 'File Name',
                      info.fileName,
                      subtitle: '$sizeKb KB',
                    ),
                    if (fileBackupDate != null) ...[
                      const Divider(height: 16),
                      _buildPreviewRow(
                        Icons.access_time_rounded,
                        isThai ? 'เวลาที่สร้างไฟล์สำรอง' : 'Backup Created At',
                        dateFormat.format(fileBackupDate),
                      ),
                    ],
                    const Divider(height: 16),
                    _buildPreviewRow(
                      Icons.account_balance_outlined,
                      isThai ? 'บัญชี' : 'Accounts',
                      '${info.totalAccounts} ${isThai ? "บัญชี" : "accounts"}',
                      subtitle: info.sampleAccountNames.isNotEmpty
                          ? info.sampleAccountNames.join(', ')
                          : null,
                    ),
                    const Divider(height: 16),
                    _buildPreviewRow(
                      Icons.receipt_long_outlined,
                      isThai ? 'รายการธุรกรรม' : 'Transactions',
                      '${info.totalTransactions} ${isThai ? "รายการ (รับ/จ่าย/โอน/ลงทุน)" : "items"}',
                    ),
                    if (info.totalCategories > 0) ...[
                      const Divider(height: 16),
                      _buildPreviewRow(
                        Icons.category_outlined,
                        isThai ? 'หมวดหมู่ & การจัดเรียง' : 'Categories & Order',
                        '${info.totalCategories} ${isThai ? "หมวดหมู่" : "categories"}',
                      ),
                    ],
                    if (info.totalBudgets > 0) ...[
                      const Divider(height: 16),
                      _buildPreviewRow(
                        Icons.track_changes_outlined,
                        isThai ? 'งบประมาณที่ตั้งไว้' : 'Budgets',
                        '${info.totalBudgets} ${isThai ? "รายการ" : "budgets"}',
                      ),
                    ],
                    if (info.totalAssets > 0) ...[
                      const Divider(height: 16),
                      _buildPreviewRow(
                        Icons.trending_up_rounded,
                        isThai ? 'สินทรัพย์การลงทุน' : 'Investments',
                        '${info.totalAssets} ${isThai ? "รายการ" : "assets"}',
                      ),
                    ],
                    if (info.totalInsurance > 0) ...[
                      const Divider(height: 16),
                      _buildPreviewRow(
                        Icons.health_and_safety_outlined,
                        isThai ? 'กรมธรรม์ประกัน' : 'Insurance',
                        '${info.totalInsurance} ${isThai ? "กรมธรรม์" : "policies"}',
                      ),
                    ],
                    if (info.totalLiabilities > 0) ...[
                      const Divider(height: 16),
                      _buildPreviewRow(
                        Icons.credit_card_off_outlined,
                        isThai ? 'หนี้สิน' : 'Liabilities',
                        '${info.totalLiabilities} ${isThai ? "รายการ" : "items"}',
                      ),
                    ],
                    if (info.totalRecurringRules > 0) ...[
                      const Divider(height: 16),
                      _buildPreviewRow(
                        Icons.repeat_rounded,
                        isThai ? 'รายการทำซ้ำ (Recurring)' : 'Recurring Rules',
                        '${info.totalRecurringRules} ${isThai ? "รายการ" : "rules"}',
                      ),
                    ],
                    if (info.totalProjects > 0) ...[
                      const Divider(height: 16),
                      _buildPreviewRow(
                        Icons.folder_special_outlined,
                        isThai ? 'โครงการพิเศษ' : 'Projects',
                        '${info.totalProjects} ${isThai ? "โครงการ" : "projects"}',
                      ),
                    ],
                    const Divider(height: 16),
                    _buildPreviewRow(
                      Icons.event_available_outlined,
                      isThai ? 'รายการธุรกรรมล่าสุดในไฟล์' : 'Latest Transaction in File',
                      info.latestTransactionDate != null
                          ? dateFormat.format(info.latestTransactionDate!.toLocal())
                          : (isThai ? 'ไม่พบวันที่' : 'None'),
                      subtitle: isThai
                          ? 'ข้อมูลธุรกรรมล่าสุดที่บันทึกไว้ในฐานข้อมูล'
                          : 'Most recent transaction entry recorded in file',
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: VaultTheme.accent(context).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(Icons.shield_outlined, color: VaultTheme.accent(context), size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isThai
                            ? '🛡️ ระบบจะสร้างไฟล์สำรองฉุกเฉินให้อัตโนมัติก่อนเขียนทับเสมอ'
                            : '🛡️ A safety backup will be created automatically before overwriting.',
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(isThai ? 'ยกเลิก' : 'Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
            backgroundColor: VaultTheme.positive(context),
            foregroundColor: Colors.white,
          ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isThai ? 'ยืนยันกู้คืนข้อมูล' : 'Confirm Restore'),
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewRow(IconData icon, String label, String value, {String? subtitle}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: VaultTheme.positive(context)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(label, style: TextStyle(fontSize: 12, color: VaultTheme.secondaryText(context))),
                  Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                ],
              ),
              if (subtitle != null && subtitle.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 11, color: VaultTheme.mutedText(context)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _handleRollback(SafetyBackupItem item) async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final dateFormat = DateFormat('dd MMM yyyy, HH:mm', isThai ? 'th' : 'en_US');

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isThai ? 'กู้คืนไฟล์สำรองฉุกเฉิน?' : 'Restore Safety Backup?'),
        content: Text(
          isThai
              ? 'คุณต้องการย้อนกลับไปใช้ข้อมูล ณ วันที่:\n${dateFormat.format(item.createdAt)} หรือไม่?'
              : 'Roll back database to:\n${dateFormat.format(item.createdAt)}?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(isThai ? 'ยกเลิก' : 'Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(
            backgroundColor: VaultTheme.accent(context),
            foregroundColor: Colors.white,
          ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isThai ? 'ยืนยันกู้คืน' : 'Confirm'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _isLoading = true);
    final service = ref.read(backupRestoreServiceProvider);
    final ok = await service.rollbackSafetyBackup(item.path);

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (ok) {
      await _loadStats();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isThai ? 'ย้อนกลับข้อมูลสำเร็จ' : 'Restored successfully'),
          backgroundColor: VaultTheme.positive(context),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(transactionsVersionProvider, (prev, next) {
      if (prev != next && mounted) _loadStats();
    });
    ref.listen(currentUserProvider, (prev, next) {
      if (prev?.id != next?.id && mounted) {
        _loadStats();
        if (prev == null && next != null) {
          final isThaiNow = Localizations.localeOf(context).languageCode == 'th';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: VaultTheme.positive(context),
              content: Text(
                isThaiNow
                    ? 'เข้าสู่ระบบด้วย Google สำเร็จ (${next.email ?? "Google Account"})'
                    : 'Signed in with Google successfully (${next.email ?? "Google Account"})',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
              ),
            ),
          );
        }
      }
    });

    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final user = ref.watch(currentUserProvider);
    final syncState = ref.watch(syncServiceProvider);

    return Scaffold(
      backgroundColor: VaultTheme.background(context),
      appBar: AppBar(
        backgroundColor: VaultTheme.surface(context),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          isThai ? 'ซิงค์และสำรองข้อมูล' : 'Sync & Backup',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: VaultTheme.primaryText(context),
          ),
        ),
      ),
      body: SafeArea(
        child: _isLoading
            ? Center(child: CircularProgressIndicator(color: VaultTheme.accent(context)))
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                    children: [
                      // 1. Auto Cloud Sync Hero Card (includes DB stats)
                      _buildCloudSyncHeroCard(context, isThai, user, syncState),
                      const SizedBox(height: 16),

                      // 2. Offline File Backup & Auto-Backup Folder Card
                      _buildOfflineBackupCard(context, isThai),
                      const SizedBox(height: 16),

                      // 3. Advanced & Emergency Tools (Collapsed by default)
                      _buildAdvancedToolsCard(context, isThai, user != null, syncState),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _sectionCard(BuildContext context, {required Widget child}) {
    final isDark = VaultTheme.isDark(context);
    return Container(
      decoration: BoxDecoration(
        color: VaultTheme.surface(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: VaultTheme.border(context).withValues(alpha: isDark ? 0.65 : 0.85),
          width: 1,
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      padding: const EdgeInsets.all(18),
      child: child,
    );
  }

  Widget _buildCloudSyncHeroCard(
    BuildContext context,
    bool isThai,
    dynamic user,
    SyncState syncState,
  ) {
    final isLoggedIn = user != null;
    final isDark = VaultTheme.isDark(context);
    final accent = VaultTheme.accent(context);
    final primaryBtnFg = ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
        ? Colors.white
        : Colors.black87;
    final sizeKb = (_currentDbSize / 1024).toStringAsFixed(1);
    final dateFormat = DateFormat('dd MMM yyyy, HH:mm', isThai ? 'th' : 'en_US');

    final Color statusColor;
    final String statusLabel;
    final String badgeLabel;
    final IconData statusIcon;

    if (!isLoggedIn) {
      statusColor = VaultTheme.mutedText(context);
      statusLabel = isThai ? 'ยังไม่เชื่อมต่อบัญชีคลาวด์' : 'Not connected';
      badgeLabel = isThai ? 'ออฟไลน์' : 'OFFLINE';
      statusIcon = Icons.cloud_off_rounded;
    } else {
      switch (syncState.status) {
        case SyncStatus.syncing:
          statusColor = VaultTheme.accent(context);
          statusLabel = isThai ? 'กำลังซิงค์ข้อมูลกับคลาวด์...' : 'Syncing with cloud...';
          badgeLabel = isThai ? 'กำลังซิงค์' : 'SYNCING';
          statusIcon = Icons.sync_rounded;
          break;
        case SyncStatus.offline:
          statusColor = isDark ? const Color(0xFFFFB74D) : const Color(0xFFE65100);
          statusLabel = isThai ? 'ไม่มีอินเทอร์เน็ต (ซิงค์เมื่อต่อเน็ต)' : 'Offline (waiting for network)';
          badgeLabel = isThai ? 'ออฟไลน์' : 'OFFLINE';
          statusIcon = Icons.wifi_off_rounded;
          break;
        case SyncStatus.error:
          statusColor = VaultTheme.negative(context);
          statusLabel = isThai ? 'ซิงค์ล่าสุดพบข้อผิดพลาด' : 'Last sync encountered an error';
          badgeLabel = isThai ? 'มีข้อผิดพลาด' : 'ERROR';
          statusIcon = Icons.error_outline_rounded;
          break;
        case SyncStatus.idle:
          statusColor = VaultTheme.positive(context);
          statusLabel = isThai ? 'ซิงค์อัตโนมัติทำงานปกติ' : 'Auto-Sync active';
          badgeLabel = isThai ? 'พร้อมใช้งาน' : 'ACTIVE';
          statusIcon = Icons.cloud_done_rounded;
          break;
      }
    }

    return _sectionCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: isDark ? 0.18 : 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: syncState.status == SyncStatus.syncing
                    ? Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.2, color: statusColor),
                        ),
                      )
                    : Icon(statusIcon, size: 22, color: statusColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            isThai ? 'ซิงค์คลาวด์อัตโนมัติ' : 'Auto Cloud Sync',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                              color: VaultTheme.primaryText(context),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: isDark ? 0.22 : 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            badgeLabel,
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: statusColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      isLoggedIn
                          ? (user.email ?? statusLabel)
                          : (isThai
                              ? 'เชื่อมต่อเพื่อซิงค์ข้อมูลอัตโนมัติระหว่าง PC และมือถือ'
                              : 'Connect to sync automatically across PC & Mobile'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 12.5,
                        color: VaultTheme.secondaryText(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // Metadata Box
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: VaultTheme.background(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: VaultTheme.border(context).withValues(alpha: 0.6)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isThai ? 'สถานะ' : 'Status',
                      style: TextStyle(fontSize: 12, color: VaultTheme.secondaryText(context)),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        statusLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: statusColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isThai ? 'ซิงค์ล่าสุด' : 'Last Synced',
                      style: TextStyle(fontSize: 12, color: VaultTheme.secondaryText(context)),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        syncState.lastSyncAt != null
                            ? dateFormat.format(syncState.lastSyncAt!)
                            : (isThai ? 'ยังไม่เคยซิงค์' : 'Never'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: VaultTheme.primaryText(context),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isThai ? 'ขอบเขตข้อมูล' : 'Coverage',
                      style: TextStyle(fontSize: 12, color: VaultTheme.secondaryText(context)),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        isThai
                            ? 'ครบ 21 ตาราง (ข้อมูลการเงินทั้งหมด)'
                            : 'All 21 tables (complete financial data)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: VaultTheme.primaryText(context),
                        ),
                      ),
                    ),
                  ],
                ),
                if (syncState.errorMessage != null) ...[
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.warning_amber_rounded, size: 15, color: VaultTheme.negative(context)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          syncState.errorMessage!,
                          style: TextStyle(fontSize: 11.5, color: VaultTheme.negative(context)),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Integrated 3-column local stats strip
          Row(
            children: [
              Expanded(
                child: _buildStatCell(
                  context,
                  label: isThai ? 'บัญชี' : 'Accounts',
                  value: '$_currentAccountsCount ${isThai ? 'บัญชี' : 'accs'}',
                ),
              ),
              Container(height: 28, width: 1, color: VaultTheme.border(context)),
              Expanded(
                child: _buildStatCell(
                  context,
                  label: isThai ? 'รายการธุรกรรม' : 'Transactions',
                  value: '$_currentTxCount ${isThai ? 'รายการ' : 'items'}',
                ),
              ),
              Container(height: 28, width: 1, color: VaultTheme.border(context)),
              Expanded(
                child: _buildStatCell(
                  context,
                  label: isThai ? (kIsWeb ? 'แหล่งเก็บ' : 'ขนาดไฟล์') : (kIsWeb ? 'Storage' : 'Size'),
                  value: kIsWeb ? (isThai ? 'เบราว์เซอร์' : 'Browser') : '$sizeKb KB',
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          if (isLoggedIn) ...[
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: primaryBtnFg,
                  minimumSize: const Size(0, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _isLoading || syncState.status == SyncStatus.syncing
                    ? null
                    : () async {
                        await ref.read(syncServiceProvider.notifier).quickStartupSync(silent: false);
                        if (mounted) await _loadStats();
                      },
                icon: const Icon(Icons.sync_rounded, size: 20),
                label: Text(
                  isThai ? 'ซิงค์ตอนนี้' : 'Sync Now',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: VaultTheme.background(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: VaultTheme.border(context).withValues(alpha: 0.6)),
              ),
              child: Row(
                children: [
                  Icon(Icons.flash_on_rounded, size: 19, color: accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isThai ? 'ซิงค์อัตโนมัติเมื่อเปิดแอป' : 'Auto-Sync on App Launch',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: VaultTheme.primaryText(context),
                          ),
                        ),
                        Text(
                          isThai
                              ? 'ซิงค์ข้อมูลล่าสุดอัตโนมัติทุกครั้งที่เปิดหรือต่อเน็ต'
                              : 'Automatically syncs delta updates on open or reconnect',
                          style: TextStyle(fontSize: 11, color: VaultTheme.secondaryText(context)),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: _quickStartupSyncEnabled,
                    activeThumbColor: accent,
                    onChanged: (val) async {
                      setState(() => _quickStartupSyncEnabled = val);
                      await SyncService.setQuickStartupSyncEnabled(val);
                    },
                  ),
                ],
              ),
            ),
          ] else ...[
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: isDark ? Colors.white : VaultTheme.primaryText(context),
                  foregroundColor: isDark ? Colors.black87 : Colors.white,
                  minimumSize: const Size(0, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: Image.asset(
                  'assets/images/google_logo.png',
                  width: 18,
                  height: 18,
                  errorBuilder: (_, _, _) => const Icon(Icons.login_rounded, size: 18),
                ),
                label: Text(
                  isThai ? 'เข้าสู่ระบบด้วย Google เพื่อเริ่มซิงค์' : 'Sign In with Google to Sync',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
                onPressed: () async {
                  try {
                    await ref.read(authServiceProvider).signInWithGoogle();
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error: $e'), backgroundColor: VaultTheme.negative(context)),
                      );
                    }
                  }
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatCell(BuildContext context, {required String label, required String value}) {
    return Column(
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 11.5, color: VaultTheme.secondaryText(context)),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: VaultTheme.tabular(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: VaultTheme.primaryText(context),
          ),
        ),
      ],
    );
  }

  Widget _buildOfflineBackupCard(BuildContext context, bool isThai) {
    final accent = VaultTheme.accent(context);
    final isDark = VaultTheme.isDark(context);

    final exportButton = OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: accent,
        side: BorderSide(color: accent.withValues(alpha: 0.7)),
        minimumSize: const Size(0, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      icon: const Icon(Icons.file_download_outlined, size: 19),
      label: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          isThai ? 'ส่งออกไฟล์สำรอง (.db)' : 'Export Backup (.db)',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
      ),
      onPressed: _isLoading ? null : (kIsWeb ? _handleDirectDownload : _handleExport),
    );

    final restoreButton = OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: VaultTheme.primaryText(context),
        side: BorderSide(color: VaultTheme.border(context)),
        minimumSize: const Size(0, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      icon: const Icon(Icons.restore_page_outlined, size: 19),
      label: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          isThai ? 'นำเข้าไฟล์สำรอง' : 'Import Backup',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
      ),
      onPressed: _isLoading ? null : _handlePickAndRestore,
    );

    return _sectionCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.16 : 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.inventory_2_outlined, size: 20, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isThai ? 'สำรองและกู้คืนไฟล์ออฟไลน์' : 'Offline File Backup',
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: VaultTheme.primaryText(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isThai
                          ? 'เก็บไฟล์ฐานข้อมูล .db ไว้สำรองเอง หรือนำเข้าเพื่อย้อนข้อมูล'
                          : 'Export a .db file for safekeeping or restore from an existing file',
                      style: TextStyle(fontSize: 12, color: VaultTheme.secondaryText(context)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 440) {
                return Row(
                  children: [
                    Expanded(child: exportButton),
                    const SizedBox(width: 10),
                    Expanded(child: restoreButton),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  exportButton,
                  const SizedBox(height: 10),
                  restoreButton,
                ],
              );
            },
          ),

          if (!kIsWeb) ...[
            Divider(height: 26, color: VaultTheme.border(context)),
            Row(
              children: [
                Icon(Icons.folder_copy_outlined, size: 18, color: VaultTheme.secondaryText(context)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isThai ? 'โฟลเดอร์สำรองอัตโนมัติ (3 เวอร์ชันล่าสุด)' : 'Auto-Backup Folder (3 rolling versions)',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: VaultTheme.primaryText(context),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_designatedFolder == null) ...[
              Text(
                !kIsWeb && defaultTargetPlatform == TargetPlatform.android
                    ? (isThai
                        ? 'ตั้งโฟลเดอร์สำรองในเครื่องอัตโนมัติ (3 เวอร์ชันล่าสุด) แล้วแชร์ส่งเข้า Google Drive ได้ทันที'
                        : 'Set up automatic local backup folder (3 rolling versions) and share to Google Drive anytime')
                    : (isThai
                        ? 'เลือกโฟลเดอร์ (เช่น Google Drive / OneDrive) เพื่อให้ระบบสำรองไฟล์ .db ให้อัตโนมัติทุกครั้งที่มีการเปลี่ยนแปลง'
                        : 'Choose a folder (e.g. Google Drive / OneDrive) to auto-save rolling .db snapshots'),
                style: TextStyle(fontSize: 12, color: VaultTheme.secondaryText(context)),
              ),
              const SizedBox(height: 10),
              if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) ...[
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
                          ? Colors.white
                          : Colors.black87,
                      minimumSize: const Size(0, 44),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.folder_special_outlined, size: 18),
                    label: Text(
                      isThai ? 'ตั้งโฟลเดอร์สำรองในเครื่องอัตโนมัติ (แนะนำ)' : 'Use Auto In-Device Folder (Recommended)',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    onPressed: _isLoading ? null : _handleUseDefaultAutoBackupFolder,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: VaultTheme.primaryText(context),
                    side: BorderSide(color: VaultTheme.border(context)),
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                  label: Text(
                    isThai ? 'เลือกโฟลเดอร์สำหรับสำรองข้อมูล' : 'Select Backup Folder',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  onPressed: _isLoading ? null : _handleSelectDesignatedFolder,
                ),
              ),
            ] else ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: VaultTheme.background(context),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: VaultTheme.border(context)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.folder_open_rounded, size: 17, color: accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _designatedFolder!,
                        style: TextStyle(
                          fontSize: 12,
                          fontFamily: 'monospace',
                          color: VaultTheme.primaryText(context),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: VaultTheme.secondaryText(context)),
                    icon: const Icon(Icons.edit_location_alt_outlined, size: 17),
                    label: Text(isThai ? 'เปลี่ยนโฟลเดอร์' : 'Change', style: const TextStyle(fontSize: 12.5)),
                    onPressed: _isLoading ? null : _handleSelectDesignatedFolder,
                  ),
                  const Spacer(),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: accent,
                      side: BorderSide(color: accent.withValues(alpha: 0.65)),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.save_outlined, size: 17),
                    label: Text(
                      isThai ? 'สำรองตอนนี้' : 'Backup Now',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                    onPressed: _isLoading ? null : _handleManualSyncNow,
                  ),
                ],
              ),
              if (_rollingBackups.isNotEmpty) ...[
                const SizedBox(height: 8),
                ..._rollingBackups.map((item) {
                  final isLatest = item.versionOrder == 1;
                  final sizeKb = (item.sizeBytes / 1024).toStringAsFixed(1);
                  final dateFormat = DateFormat('dd MMM yyyy, HH:mm', isThai ? 'th' : 'en_US');

                  return Container(
                    margin: const EdgeInsets.only(top: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: VaultTheme.background(context),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isLatest ? accent.withValues(alpha: 0.6) : VaultTheme.border(context),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isLatest ? Icons.star_rounded : Icons.history_rounded,
                          size: 18,
                          color: isLatest ? accent : VaultTheme.secondaryText(context),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${isThai ? "เวอร์ชัน" : "Version"} ${item.versionOrder}${isLatest ? (isThai ? " (ล่าสุด)" : " (Latest)") : ""}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: VaultTheme.primaryText(context),
                                ),
                              ),
                              Text(
                                '${dateFormat.format(item.createdAt)} • $sizeKb KB',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11, color: VaultTheme.secondaryText(context)),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: isThai ? 'แชร์ / ส่งเข้า Google Drive' : 'Share / Save to Google Drive',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(Icons.share_outlined, size: 18, color: VaultTheme.secondaryText(context)),
                          onPressed: _isLoading ? null : () => _handleShareRollingBackup(item),
                        ),
                        TextButton(
                          onPressed: _isLoading ? null : () => _handleRestoreRollingVersion(item),
                          child: Text(
                            isThai ? 'กู้คืน' : 'Restore',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: accent),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildAdvancedToolsCard(
    BuildContext context,
    bool isThai,
    bool isLoggedIn,
    SyncState syncState,
  ) {
    final isDark = VaultTheme.isDark(context);
    final busy = _isLoading || syncState.status == SyncStatus.syncing;

    return Material(
      color: VaultTheme.surface(context),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: VaultTheme.border(context).withValues(alpha: isDark ? 0.65 : 0.85)),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: false,
          tilePadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          leading: Icon(Icons.tune_rounded, color: VaultTheme.secondaryText(context)),
          title: Text(
            isThai ? 'เครื่องมือขั้นสูงและฉุกเฉิน' : 'Advanced & Emergency Tools',
            style: TextStyle(
              fontFamily: VaultTheme.fontFamily,
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: VaultTheme.primaryText(context),
            ),
          ),
          subtitle: Text(
            isThai
                ? 'รีซิงค์ทั้งหมด, ล้างรายการซ้ำ, Force Push / Pull, กู้คืนฉุกเฉิน'
                : 'Full re-sync, clean duplicates, Force Push / Pull, safety backups',
            style: TextStyle(fontSize: 11.5, color: VaultTheme.secondaryText(context)),
          ),
          children: [
            ListTile(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              leading: Icon(Icons.medical_services_outlined, color: VaultTheme.accent(context)),
              title: Text(
                isThai ? 'ตรวจสอบและกู้คืนรายการซื้อหุ้น (Repair Lots)' : 'Check & Repair Investment Buy Lots',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: VaultTheme.primaryText(context)),
              ),
              subtitle: Text(
                isThai
                    ? 'กู้คืนรายการซื้อหุ้น (เช่น BDMS) ที่หายไปจากหน้ารายการ/ประวัติให้อัตโนมัติ'
                    : 'Recover missing stock buy lots from active transactions and audit history',
                style: TextStyle(fontSize: 11.5, color: VaultTheme.secondaryText(context)),
              ),
              trailing: Icon(Icons.chevron_right_rounded, color: VaultTheme.mutedText(context)),
              onTap: busy ? null : _handleRepairInvestmentLots,
            ),
            if (isLoggedIn) ...[
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                leading: Icon(Icons.sync_lock_rounded, color: VaultTheme.accent(context)),
                title: Text(
                  isThai ? 'ซิงค์ใหม่ทั้งหมดสองทาง (Full Re-sync)' : 'Full 2-Way Re-sync',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: VaultTheme.primaryText(context)),
                ),
                subtitle: Text(
                  isThai ? 'ตรวจเทียบข้อมูลทั้งหมดตั้งแต่ต้นแบบไม่ลบข้อมูล' : 'Compare all records cleanly without deleting data',
                  style: TextStyle(fontSize: 11.5, color: VaultTheme.secondaryText(context)),
                ),
                trailing: Icon(Icons.chevron_right_rounded, color: VaultTheme.mutedText(context)),
                onTap: busy ? null : _handleFullResync,
              ),
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                leading: Icon(Icons.cleaning_services_outlined, color: VaultTheme.positive(context)),
                title: Text(
                  isThai ? 'ล้างรายการประจำซ้ำซ้อน (Clean Duplicates)' : 'Clean Duplicate Recurring Items',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: VaultTheme.primaryText(context)),
                ),
                subtitle: Text(
                  isThai ? 'ลบเฉพาะรายการประจำที่ระบบสร้างซ้ำ (ไม่กระทบรายการที่จดเอง)' : 'Removes duplicate auto-posted recurring entries safely',
                  style: TextStyle(fontSize: 11.5, color: VaultTheme.secondaryText(context)),
                ),
                trailing: Icon(Icons.chevron_right_rounded, color: VaultTheme.mutedText(context)),
                onTap: busy ? null : _handleCleanDuplicates,
              ),
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                leading: Icon(Icons.upload_rounded, color: isDark ? const Color(0xFFFFB74D) : const Color(0xFFD84315)),
                title: Text(
                  isThai ? 'ส่งเครื่องนี้ไปทับคลาวด์ (Force Push)' : 'Force Push Local to Cloud',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: VaultTheme.primaryText(context)),
                ),
                subtitle: Text(
                  isThai ? 'ใช้ข้อมูลเครื่องนี้แทนที่คลาวด์ 100% (สำหรับหลังรีสโตร์ไฟล์)' : 'Overwrite cloud completely with this device',
                  style: TextStyle(fontSize: 11.5, color: VaultTheme.secondaryText(context)),
                ),
                trailing: Icon(Icons.chevron_right_rounded, color: VaultTheme.mutedText(context)),
                onTap: busy ? null : _handleForcePushFromScreen,
              ),
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                leading: Icon(Icons.cloud_download_rounded, color: VaultTheme.accent(context)),
                title: Text(
                  isThai ? 'ดึงจากคลาวด์มาทับเครื่องนี้ (Force Pull)' : 'Force Pull Cloud to Local',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: VaultTheme.primaryText(context)),
                ),
                subtitle: Text(
                  isThai ? 'ล้างข้อมูลเก่าในเครื่อง (สำรองฉุกเฉินก่อน) แล้วดึงจากคลาวด์ 100%' : 'Backs up locally then replaces local DB with cloud data',
                  style: TextStyle(fontSize: 11.5, color: VaultTheme.secondaryText(context)),
                ),
                trailing: Icon(Icons.chevron_right_rounded, color: VaultTheme.mutedText(context)),
                onTap: busy ? null : _handleForcePullFromScreen,
              ),
            ],
            if (_safetyBackups.isNotEmpty) ...[
              Divider(height: 16, color: VaultTheme.border(context)),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    isThai
                        ? 'จุดสำรองฉุกเฉินในเครื่อง (${_safetyBackups.length})'
                        : 'Local Safety Backups (${_safetyBackups.length})',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: VaultTheme.secondaryText(context),
                    ),
                  ),
                ),
              ),
              ..._safetyBackups.map((b) {
                final sizeKb = (b.sizeBytes / 1024).toStringAsFixed(1);
                final dateFormat = DateFormat('dd MMM yyyy, HH:mm', isThai ? 'th' : 'en_US');
                return ListTile(
                  dense: true,
                  leading: Icon(Icons.shield_outlined, size: 19, color: VaultTheme.accent(context)),
                  title: Text(
                    dateFormat.format(b.createdAt),
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: VaultTheme.primaryText(context)),
                  ),
                  subtitle: Text(
                    '${b.fileName} ($sizeKb KB)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: VaultTheme.secondaryText(context)),
                  ),
                  trailing: TextButton(
                    onPressed: _isLoading ? null : () => _handleRollback(b),
                    child: Text(isThai ? 'กู้คืน' : 'Rollback', style: TextStyle(fontSize: 12, color: VaultTheme.accent(context))),
                  ),
                );
              }),
            ],
            ListTile(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              leading: Icon(Icons.medical_services_outlined, color: VaultTheme.accent(context)),
              title: Text(
                isThai ? 'ตรวจสอบและกู้คืนรายการซื้อหุ้น (Repair Lots)' : 'Check & Repair Investment Buy Lots',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: VaultTheme.primaryText(context)),
              ),
              subtitle: Text(
                isThai
                    ? 'กู้คืนรายการซื้อหุ้น (เช่น BDMS) ที่หายไปจากหน้ารายการ/ประวัติให้อัตโนมัติ'
                    : 'Recover missing stock buy lots from active transactions and audit history',
                style: TextStyle(fontSize: 11.5, color: VaultTheme.secondaryText(context)),
              ),
              trailing: Icon(Icons.chevron_right_rounded, color: VaultTheme.mutedText(context)),
              onTap: busy ? null : _handleRepairInvestmentLots,
            ),
            if (isLoggedIn) ...[
              Divider(height: 16, color: VaultTheme.border(context)),
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                leading: Icon(Icons.logout_rounded, color: VaultTheme.negative(context)),
                title: Text(
                  isThai ? 'ออกจากระบบคลาวด์' : 'Sign Out from Cloud',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: VaultTheme.negative(context)),
                ),
                onTap: () => _confirmSignOut(context, isThai),
              ),
            ],
          ],
        ),
      ),
    );
  }


  Future<void> _handleForcePushFromScreen() async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: VaultTheme.negative(context)),
            const SizedBox(width: 8),
            Text(isThai ? 'ยืนยันเขียนทับคลาวด์ (Force Push)' : 'Confirm Force Push'),
          ],
        ),
        content: Text(
          isThai
              ? 'ระบบจะนำข้อมูลทั้งหมดในเครื่องนี้ ($_currentTxCount รายการ) ขึ้นไปแทนที่บน Google Cloud 100% และลบข้อมูลธุรกรรมเก่าที่มีอยู่บนคลาวด์ทิ้งทั้งหมด\n\n'
                'เหมาะสำหรับ:\n'
                '• คุณเพิ่งกู้คืนไฟล์สำรอง (Backup) มาใหม่\n'
                '• ข้อมูลบนคลาวด์มีรายการเก่าที่ผิดพลาดหรือซ้ำซ้อน\n\n'
                'คุณแน่ใจหรือไม่ว่าต้องการดำเนินการ?'
              : 'This will replace all transactions on the cloud with your current local database ($_currentTxCount items).\n\nAre you sure you want to proceed?',
          style: const TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(isThai ? 'ยกเลิก' : 'Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                    backgroundColor: VaultTheme.negative(context),
                    foregroundColor: Theme.of(context).colorScheme.onError,
                  ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isThai ? 'ยืนยันเขียนทับคลาวด์' : 'Confirm Overwrite'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      setState(() => _isLoading = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isThai ? 'กำลังส่งข้อมูลขึ้นไปเขียนทับบนคลาวด์...' : 'Force pushing data to cloud...'),
          duration: const Duration(seconds: 2),
        ),
      );

      final ok = await ref.read(syncServiceProvider.notifier).forcePushLocalToCloud();
      if (!mounted) return;
      setState(() => _isLoading = false);

      if (ok) {
        await _loadStats();
        if (!mounted) return;
        final missing = ref.read(syncServiceProvider).missingCloudTables;
        final l10n = AppLocalizations.of(context)!;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: Duration(seconds: missing.isNotEmpty ? 6 : 4),
            content: Text(
              missing.isNotEmpty
                  ? l10n.syncForcePushPartialTablesNotice(missing.length)
                  : (isThai
                      ? 'เขียนทับข้อมูลบนคลาวด์สำเร็จเรียบร้อย! คลาวด์เป็นข้อมูลล่าสุดแล้ว'
                      : 'Cloud successfully overwritten with local data!'),
              style: const TextStyle(color: Colors.white),
            ),
            backgroundColor: missing.isNotEmpty
                ? (VaultTheme.isDark(context) ? const Color(0xFFE65100) : const Color(0xFFEF6C00))
                : VaultTheme.positive(context),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isThai ? 'เกิดข้อผิดพลาดในการเขียนทับคลาวด์' : 'Failed to overwrite cloud data'),
            backgroundColor: VaultTheme.negative(context),
          ),
        );
      }
    }
  }

  Future<void> _handleFullResync() async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    setState(() => _isLoading = true);
    try {
      await ref.read(syncServiceProvider.notifier).syncAll(forceFullSync: true);
      if (!mounted) return;
      await _loadStats();
      if (!mounted) return;
      final err = ref.read(syncServiceProvider).errorMessage;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            err != null
                ? '${isThai ? "ซิงค์ไม่สำเร็จ: " : "Sync failed: "}$err'
                : (isThai ? 'ซิงค์ข้อมูลใหม่ทั้งหมด 2 ทางสำเร็จแล้ว' : 'Full 2-way re-sync complete'),
          ),
          backgroundColor: err != null ? VaultTheme.negative(context) : VaultTheme.positive(context),
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleCleanDuplicates() async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    setState(() => _isLoading = true);
    try {
      final removed = await ref.read(syncServiceProvider.notifier).cleanDuplicates();
      if (!mounted) return;
      await _loadStats();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            removed > 0
                ? (isThai ? 'ล้างรายการประจำซ้ำซ้อนออกแล้ว $removed รายการ' : 'Cleaned $removed duplicate recurring entries')
                : (isThai ? 'ไม่พบรายการประจำที่ซ้ำซ้อน' : 'No duplicate recurring entries found'),
          ),
          backgroundColor: VaultTheme.positive(context),
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleForcePullFromScreen() async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: VaultTheme.surface(ctx),
        title: Row(
          children: [
            Icon(Icons.cloud_download_rounded, color: VaultTheme.accent(context)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                isThai ? 'ยืนยันดึงข้อมูลจากคลาวด์ทับเครื่องนี้' : 'Confirm Force Pull from Cloud',
                style: TextStyle(color: VaultTheme.primaryText(ctx), fontSize: 17),
              ),
            ),
          ],
        ),
        content: Text(
          isThai
              ? 'ระบบจะล้างข้อมูลเก่าในเครื่องนี้ แล้วดึงข้อมูลทั้งหมด 22 ส่วนจากคลาวด์ (ตารางจริง + รูปตกแต่ง Lumi) มาแทนที่ 100%\n\n'
                '• ระบบจะสร้างจุดสำรองฉุกเฉิน (Safety Backup) ในเครื่องนี้ให้อัตโนมัติก่อนเริ่มเขียนทับ\n\n'
                'คุณต้องการดำเนินการหรือไม่?'
              : 'This will back up local data first, then replace all local tables & media with Cloud data 100%.\n\nDo you want to proceed?',
          style: TextStyle(fontSize: 13, color: VaultTheme.secondaryText(ctx)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(isThai ? 'ยกเลิก' : 'Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: VaultTheme.accent(context), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isThai ? 'ยืนยันดึงทับเครื่องนี้' : 'Confirm Force Pull'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      setState(() => _isLoading = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isThai ? 'กำลังสำรองฉุกเฉินและดึงข้อมูลทั้งหมดจากคลาวด์...' : 'Backing up and pulling data from cloud...'),
          duration: const Duration(seconds: 3),
        ),
      );

      final ok = await ref.read(syncServiceProvider.notifier).forcePullCloudToLocal(createSafetyBackup: true);
      if (!mounted) return;
      setState(() => _isLoading = false);

      if (ok) {
        ref.read(transactionsVersionProvider.notifier).state++;
        await _loadStats();
        if (!mounted) return;
        final missing = ref.read(syncServiceProvider).missingCloudTables;
        final l10n = AppLocalizations.of(context)!;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: Duration(seconds: missing.isNotEmpty ? 6 : 4),
            content: Text(
              missing.isNotEmpty
                  ? l10n.syncForcePullSnapshotFallbackNotice(missing.length)
                  : (isThai
                      ? 'ดึงข้อมูลจากคลาวด์มาทับสำเร็จ! ข้อมูลและรูปภาพตรงกับคลาวด์ 100%'
                      : 'Force Pull complete! All tables and media matched 100%'),
              style: const TextStyle(color: Colors.white),
            ),
            backgroundColor: VaultTheme.positive(context),
          ),
        );
      } else {
        if (!mounted) return;
        final err = ref.read(syncServiceProvider).errorMessage;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(err ?? (isThai ? 'เกิดข้อผิดพลาดในการดึงข้อมูลจากคลาวด์' : 'Failed to force pull from cloud')),
            backgroundColor: VaultTheme.negative(context),
          ),
        );
      }
    }
  }

  Future<void> _confirmSignOut(BuildContext context, bool isThai) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.logout_rounded, color: VaultTheme.negative(context)),
            const SizedBox(width: 8),
            Text(isThai ? 'ยืนยันออกจากระบบ' : 'Confirm Sign Out'),
          ],
        ),
        content: Text(
          isThai
              ? 'คุณต้องการออกจากระบบคลาวด์ใช่หรือไม่? (ข้อมูลในเครื่องจะไม่หาย แต่จะไม่ซิงค์กับอุปกรณ์อื่นจนกว่าจะเข้าสู่ระบบใหม่)'
              : 'Are you sure you want to sign out? (Local data will remain, but won\'t sync until you sign in again.)',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(isThai ? 'ยกเลิก' : 'Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
            backgroundColor: VaultTheme.negative(context),
            foregroundColor: Colors.white,
          ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isThai ? 'ออกจากระบบ' : 'Sign Out'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ref.read(authServiceProvider).signOut();
    }
  }
}
