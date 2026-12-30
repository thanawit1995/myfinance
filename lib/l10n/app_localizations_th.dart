// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Thai (`th`).
class AppLocalizationsTh extends AppLocalizations {
  AppLocalizationsTh([String locale = 'th']) : super(locale);

  @override
  String get appTitle => 'OURS';

  @override
  String get home => 'หน้าแรก';

  @override
  String get money => 'การเงิน';

  @override
  String get invest => 'การลงทุน';

  @override
  String get plan => 'แผนการเงิน';

  @override
  String get more => 'เพิ่มเติม';

  @override
  String get add => 'เพิ่ม';

  @override
  String get trade => 'ซื้อขายหุ้น';

  @override
  String get dashboard => 'ภาพรวม';

  @override
  String get transactions => 'รายการ';

  @override
  String get quickAdd => 'บันทึกด่วน';

  @override
  String get quickAddKeypad => 'บันทึกด่วน';

  @override
  String get portfolio => 'พอร์ตการลงทุน';

  @override
  String get accounts => 'บัญชี';

  @override
  String get budget => 'งบประมาณ';

  @override
  String get investments => 'การลงทุน';

  @override
  String get tax => 'ภาษี';

  @override
  String get financialHealth => 'สุขภาพการเงิน';

  @override
  String get reports => 'รายงาน';

  @override
  String get settings => 'ตั้งค่า';

  @override
  String get language => 'ภาษา';

  @override
  String get thai => 'ไทย';

  @override
  String get english => 'English';

  @override
  String get settingsTitle => 'ตั้งค่าระบบ';

  @override
  String get languageAndAppearance => 'ภาษาและรูปลักษณ์';

  @override
  String get themeMode => 'ธีมสีหน้าจอ';

  @override
  String get themeLight => 'สว่าง';

  @override
  String get themeDark => 'มืด';

  @override
  String get themeSystem => 'ตามระบบ';

  @override
  String get themeStyle => 'สไตล์ดีไซน์';

  @override
  String get themeStyleVault => 'VAULT (Quiet Luxury)';

  @override
  String get themeStyleLumi => 'Lumi (Sunny Bloom พาสเทล)';

  @override
  String get security => 'ความปลอดภัยและรหัส PIN';

  @override
  String get pinProtection => 'ระบบล็อก PIN';

  @override
  String get pinLockToggle => 'ล็อกแอปด้วยรหัส PIN';

  @override
  String get pinLockSubtitle =>
      'ต้องใส่รหัส PIN หรือสแกนลายนิ้วมือเพื่อเข้าใช้งาน';

  @override
  String get pinDisabled => 'ปิดใช้งาน (เข้าแอปได้ทันทีโดยไม่ต้องใส่รหัส)';

  @override
  String get pinCode => 'รหัสผ่าน PIN 6 หลัก';

  @override
  String get pinConfigured => 'ตั้งรหัส PIN เรียบร้อยแล้ว';

  @override
  String get pinNotConfigured => 'ยังไม่ได้ตั้งรหัส PIN';

  @override
  String get changePin => 'เปลี่ยน PIN';

  @override
  String get setupPin => 'ตั้งค่า PIN';

  @override
  String get sessionTimeout => 'ระยะเวลาจำสถานะปลดล็อก';

  @override
  String get biometrics => 'สแกนลายนิ้วมือ / ใบหน้า';

  @override
  String get biometricsSubtitle => 'ใช้ลายนิ้วมือปลดล็อกควบคู่กับ PIN';

  @override
  String get biometricsNotSupported =>
      'อุปกรณ์นี้ไม่รองรับเซนเซอร์สแกนลายนิ้วมือ';

  @override
  String get backup => 'การสำรองข้อมูล';

  @override
  String get personalCloudBackup => 'สำรองและกู้คืนข้อมูล';

  @override
  String get backupToJson => 'สำรองข้อมูล JSON';

  @override
  String get backupToJsonSubtitle =>
      'สร้างไฟล์สำรองข้อมูลส่วนบุคคล นำไปเซฟลง Google Drive หรือเครื่องได้ทันที';

  @override
  String get restoreFromJson => 'กู้คืนข้อมูลสำรอง';

  @override
  String get restoreFromJsonSubtitle =>
      'เลือกไฟล์สำรองข้อมูล (.json) เพื่อนำเข้าและกู้คืน';

  @override
  String get exportRawDb => 'ส่งออกไฟล์ฐานข้อมูล (.db)';

  @override
  String get exportRawDbSubtitle =>
      'สำรองไฟล์ SQLite เก็บไว้ในเครื่องหรือแชร์ออก';

  @override
  String get exportDatabase => 'ส่งออกสำเนาฐานข้อมูล (.db)';

  @override
  String get trashBin => 'ถังขยะกู้คืนข้อมูล';

  @override
  String get trashBinSubtitle =>
      'ดูรายการหรือบัญชีที่ถูกลบ กู้คืน หรือลบถาวร (30 วัน)';

  @override
  String get recurringTransactions => 'รายการประจำอัตโนมัติ';

  @override
  String get recurringRulesDesc =>
      'ตั้งกฎสร้างรายการประจำอัตโนมัติ และดูพยากรณ์เงิน 30 วัน';

  @override
  String get taxAndRemittance => 'ภาษีและการเงินต่างประเทศ';

  @override
  String get taxPlanning => 'วางแผนภาษี (ภ.ง.ด. 90/91)';

  @override
  String get taxPlanningDesc =>
      'คำนวณภาษีขั้นบันได, หักค่าใช้จ่าย, ลดหย่อน, เปรียบเทียบปันผล';

  @override
  String get foreignRemittance => 'ติดตามเงินได้ต่างประเทศนำเข้าไทย';

  @override
  String get foreignRemittanceDesc =>
      'เกณฑ์ 180 วัน, ป.161/2566, ป.162/2566 เงินต้น/กำไร';

  @override
  String get financialPlanning => 'การวางแผนการเงินและระบบอัตโนมัติ';

  @override
  String get financialHealthDesc =>
      'ประเมิน 8 ตัวชี้วัด, Run-rate สิ้นเดือน/สิ้นปี และคำแนะนำ';

  @override
  String get liabilitiesInsurance => 'ทะเบียนหนี้สินและประกันภัย';

  @override
  String get liabilitiesInsuranceDesc =>
      'จัดการภาระหนี้สิน ดอกเบี้ย และความคุ้มครองประกันภัย';

  @override
  String get categoriesManage => 'จัดการหมวดหมู่';

  @override
  String get categoriesManageDesc =>
      'สร้างหมวดหมู่ใหม่ กำหนดไอคอน และจัดหมวดหมู่';

  @override
  String get financialReports => 'รายงานทางการเงิน';

  @override
  String get financialReportsDesc =>
      'สรุปรายเดือน/ปี, งบกระแสเงินสด, งบดุล, พอร์ต, ส่งออก Excel & PDF';

  @override
  String get cloudSyncTitle => 'คลาวด์และนำเข้าข้อมูล';

  @override
  String get googleDriveSync => 'ซิงค์ข้อมูล Google Drive';

  @override
  String get googleDriveSyncSubtitle =>
      'สำรองและซิงค์ข้อมูลผ่าน Google Drive ส่วนตัวของคุณ ปลอดภัย 100%';

  @override
  String get expense => 'รายจ่าย';

  @override
  String get income => 'รายรับ';

  @override
  String get transfer => 'โอนเงิน';

  @override
  String get fromAccount => 'จากบัญชี';

  @override
  String get toAccount => 'ไปยังบัญชี';

  @override
  String get selectAccount => 'เลือกบัญชี';

  @override
  String get category => 'หมวดหมู่';

  @override
  String get amount => 'จำนวนเงิน';

  @override
  String get note => 'บันทึกช่วยจำ';

  @override
  String get save => 'บันทึก';

  @override
  String get duplicateLast => 'ทำซ้ำล่าสุด';

  @override
  String get usdAmountDestination => 'ยอดเงินปลายทาง (USD)';

  @override
  String get remainingBudget => 'เงินที่ใช้ได้เหลือเดือนนี้';

  @override
  String get netWorth => 'สินทรัพย์สุทธิ';

  @override
  String get monthlyIncome => 'รายรับเดือนนี้';

  @override
  String get netSavings => 'เงินออมสุทธิ';

  @override
  String get spendingByCategory => 'สัดส่วนรายจ่ายเดือนนี้';

  @override
  String get incomeExpenseTrends => 'แนวโน้มรายรับ-รายจ่าย (6 เดือน)';

  @override
  String get availableToSpend => 'เงินที่ใช้ได้ในเดือนนี้';

  @override
  String get budgetRemaining => 'ของงบประมาณเดือนนี้';

  @override
  String get viewAll => 'ดูทั้งหมด';

  @override
  String get recentActivity => 'บันทึกรายการล่าสุด';

  @override
  String get holdings => 'สินทรัพย์ที่ถือครอง';

  @override
  String get realizedPnl => 'กำไรที่รับรู้แล้ว';

  @override
  String get history => 'ประวัติการซื้อ-ขาย';

  @override
  String get projects => 'โครงการ';

  @override
  String get cashAndBank => 'เงินสดและธนาคาร';

  @override
  String get creditCards => 'บัตรเครดิต';

  @override
  String get foreignCurrency => 'สกุลเงินต่างประเทศ';

  @override
  String get morningGreeting => 'สวัสดีตอนเช้า ☀️';

  @override
  String get afternoonGreeting => 'สวัสดีตอนบ่าย 🌤️';

  @override
  String get eveningGreeting => 'สวัสดีตอนเย็น 🌙';

  @override
  String get addExpense => '+ บันทึกรายจ่าย';

  @override
  String get addIncome => '+ บันทึกรายรับ';

  @override
  String get monthlyOverview => 'ภาพรวมประจำเดือน';

  @override
  String get availableBalance => 'ยอดเงินคงเหลือ';

  @override
  String get creditCardDebt => 'หนี้บัตรเครดิต';

  @override
  String get currentBillingCycle => 'รอบบิลปัจจุบัน';

  @override
  String get billedCycle => 'ยอดเรียกเก็บแล้ว';

  @override
  String get cancel => 'ยกเลิก';

  @override
  String get confirm => 'ยืนยัน';

  @override
  String get close => 'ปิด';

  @override
  String get delete => 'ลบ';

  @override
  String get edit => 'แก้ไข';

  @override
  String get success => 'สำเร็จ';

  @override
  String get error => 'เกิดข้อผิดพลาด';

  @override
  String get confirmRestoreTitle => 'ยืนยันการกู้คืนข้อมูล';

  @override
  String get confirmRestoreContent =>
      'การกู้คืนข้อมูลจะนำเข้ารายการและบัญชีจากไฟล์สำรองข้อมูล (.json) และอัปเดตลงในฐานข้อมูลเครื่องนี้ ต้องการดำเนินการต่อหรือไม่?';

  @override
  String restoreSuccess(int accounts, int transactions) {
    return 'กู้คืนข้อมูลสำเร็จ: $accounts บัญชี, $transactions รายการ';
  }

  @override
  String get exportSuccess =>
      'ดาวน์โหลด / ส่งออกไฟล์สำรองข้อมูลสำเร็จ สามารถบันทึกลง Google Drive ของคุณได้เลย';

  @override
  String get appVersionFooter => 'OURS v2.0.0\nOur money, our journey.';

  @override
  String get masterBudget => 'MASTER BUDGET';

  @override
  String get availableToSpendLumi => 'เงินที่ใช้ได้ในเดือนนี้';

  @override
  String get availableToSpendVault => 'เหลือให้ใช้ได้';

  @override
  String daysRemainingInCycle(int days) {
    return '$days วันที่เหลือในรอบเดือน';
  }

  @override
  String fromBudget(String amount) {
    return 'จากงบ $amount';
  }

  @override
  String ofTotalMonthlyBudget(int percent) {
    return 'เหลือ $percent% ของงบประมาณรวมทั้งเดือน';
  }

  @override
  String get usedSoFar => 'ใช้ไปแล้ว';

  @override
  String get fromTotalBudget => 'จากงบรวม';

  @override
  String get spendingProgress => 'ความคืบหน้าการใช้เงิน';

  @override
  String percentUsed(int percent) {
    return 'ใช้ไป $percent%';
  }

  @override
  String get noBudgetSet => 'ยังไม่ได้ตั้งงบประมาณเดือนนี้';

  @override
  String get setBudgetAction => 'ตั้งงบประมาณ';

  @override
  String get financialOverview => 'ภาพรวมสถานะการเงิน';

  @override
  String get viewMonthlyReport => 'ดูรายงานรายเดือน';

  @override
  String get netWorthDesc => 'ความมั่งคั่งสุทธิ (สินทรัพย์ - หนี้สิน)';

  @override
  String get monthIncome => 'รายรับ';

  @override
  String get monthExpense => 'รายจ่าย';

  @override
  String get cashFlow => 'กระแสเงินสด';

  @override
  String get creditCardSummary => 'บัตรเครดิต';

  @override
  String get creditCardNoDebt => 'ไม่มีหนี้ค้างชำระ ยอดเยี่ยมมาก! 🎉';

  @override
  String get creditCardPending => 'ยอดรอเรียกเก็บรอบบิลปัจจุบัน';

  @override
  String get noTransactionsThisMonth => 'ยังไม่มีรายการในเดือนนี้';

  @override
  String get noTransactionsDesc =>
      'เริ่มจดบันทึกรายรับหรือรายจ่ายรายการแรกเพื่อติดตามการเงินของคุณ';

  @override
  String get addFirstTransaction => 'เพิ่มรายการแรก';

  @override
  String get searchTransactions => 'ค้นหาธุรกรรม';

  @override
  String get settingsAndSecurity => 'การตั้งค่าและระบบความปลอดภัย';

  @override
  String savingsRateStatus(int percent) {
    return 'อัตราการออมเดือนนี้อยู่ที่ $percent%';
  }

  @override
  String creditCardDueWarning(String amount) {
    return 'บัตรเครดิตจะตัดรอบในอีกไม่กี่วัน ยอดรอตัด $amount';
  }

  @override
  String get budgetLowWarning =>
      'งบประมาณเดือนนี้เหลือต่ำกว่า 20% แล้ว โปรดระมัดระวังการใช้จ่าย';

  @override
  String dailySpendRecommendation(String amount) {
    return 'ใช้เงินได้เฉลี่ยวันละ $amount จนถึงสิ้นเดือน';
  }

  @override
  String get budgetAndProjects => 'งบประมาณและโครงการ';

  @override
  String get budgetTab => 'งบประมาณ';

  @override
  String get manageCategories => 'จัดการหมวดหมู่';

  @override
  String get expenseCategories => 'หมวดหมู่รายจ่าย';

  @override
  String get incomeCategories => 'หมวดหมู่รายรับ';

  @override
  String get addNewCategory => 'เพิ่มหมวดหมู่ใหม่';

  @override
  String get editCategory => 'แก้ไขหมวดหมู่';

  @override
  String get hideCategory => 'ซ่อนหมวดหมู่';

  @override
  String get restoreCategory => 'กู้คืน';

  @override
  String get defaultBadge => 'ค่าเริ่มต้น';

  @override
  String get monthlyBudgetTab => 'งบประมาณรายเดือน';

  @override
  String get specialProjectsTab => 'โครงการพิเศษ';

  @override
  String get summaryBudgetNonRollover => 'สรุปงบประมาณรวมเดือนนี้ 🌸';

  @override
  String get budgetByCategory => 'งบประมาณแยกตามหมวดหมู่';

  @override
  String get tapItemToEdit => 'แตะรายการเพื่อแก้ไข';

  @override
  String get budgetStatusNormal => 'ปกติ';

  @override
  String get budgetStatusExceeded => 'เกินงบแล้ว!';

  @override
  String get budgetStatusWarning => 'ใกล้เต็มงบ (≥ 80%)';

  @override
  String get deleteBudget => 'ลบงบประมาณ';

  @override
  String get confirmDeleteBudget => 'ยืนยันลบงบประมาณ';

  @override
  String get leftBudget => 'เหลือ';

  @override
  String get totalBudgetLabel => 'งบรวม';

  @override
  String get spentLabel => 'ใช้ไป';

  @override
  String get budgetLabel => 'งบ';

  @override
  String get tagline => 'Our money, our journey.';

  @override
  String get importInvestSuccessTitle => 'นำเข้าหุ้นสำเร็จ!';

  @override
  String importInvestSuccessLot(int count) {
    return 'นำเข้าสำเร็จ: $count lot';
  }

  @override
  String importInvestDuplicateSkipped(int count) {
    return 'ข้าม lot ซ้ำ: $count';
  }

  @override
  String get syncMarketPrices => 'ซิงก์ราคาล่าสุด';

  @override
  String get syncingMarketPrices => 'กำลังซิงก์ราคาตลาด...';

  @override
  String get fetchCurrentPricesAuto => 'ดึงราคาปัจจุบันอัตโนมัติ';

  @override
  String get priceSyncSummaryTitle => 'สรุปผลการซิงก์ราคาตลาด';

  @override
  String get priceSyncFxRateLabel => 'อัตราแลกเปลี่ยน USD/THB ล่าสุด';

  @override
  String priceSyncUpdatedCount(int count) {
    return 'อัปเดตสำเร็จ $count รายการ';
  }

  @override
  String priceSyncSkippedCount(int count) {
    return 'ข้าม $count รายการ';
  }

  @override
  String priceSyncFailedCount(int count) {
    return 'ดึงไม่สำเร็จ $count รายการ';
  }

  @override
  String get priceSyncStatusUpdated => 'อัปเดตแล้ว';

  @override
  String get priceSyncStatusSkipped => 'ข้าม';

  @override
  String get priceSyncStatusFailed => 'ไม่สำเร็จ';

  @override
  String get priceSyncReasonBondManual => 'พันธบัตร/หุ้นกู้ (คงราคาหน้าตั๋ว)';

  @override
  String get priceSyncReasonManualMode => 'ตั้งค่าเป็นกรอกมือ';

  @override
  String get priceSyncReasonWebProxyNeeded =>
      'บน Web App ต้องติดตั้งตัวกลาง Supabase Edge Function ก่อนจึงจะดึงราคาหุ้นได้';

  @override
  String get priceSyncReasonFetchError =>
      'ไม่สามารถเชื่อมต่อแหล่งข้อมูลได้ชั่วคราว';

  @override
  String get priceSyncReasonGpfManual =>
      'กบข. (GPF) ไม่มีระบบดึงราคาอัตโนมัติ (กรอกมือได้)';

  @override
  String get priceSyncReasonFundNotFound =>
      'ไม่พบชื่อย่อกองทุนนี้ในฐานข้อมูล (ลองระบุชื่อย่อใหม่ในช่องรหัสอ้างอิงเสริม)';

  @override
  String get priceSyncReasonWebProxyUpdateNeeded =>
      'กรุณาอัปเดตโค้ด Supabase Edge Function (market-price-proxy) เป็นเวอร์ชันล่าสุดเพื่อดึงกองทุนรวมไทยบน Web App';

  @override
  String get priceSyncSectionTitle => 'การซิงก์ราคาอัตโนมัติ (Price Sync)';

  @override
  String get priceSyncModeLabel => 'แหล่งดึงราคา';

  @override
  String get priceSyncSymbolLabel => 'รหัสอ้างอิงเสริม (ไม่บังคับ)';

  @override
  String get priceSyncSymbolHint =>
      'เช่น NVDA, PTT.BK, K-SET50, KF-QUALITYSSF, BTCUSDT';

  @override
  String get priceSyncModeAuto => 'อัตโนมัติ (แนะนำ)';

  @override
  String get priceSyncModeYahoo => 'Yahoo Finance (หุ้น/ETF)';

  @override
  String get priceSyncModeThaiMutualFund => 'กองทุนรวมไทย (NAV)';

  @override
  String get priceSyncModeGoldSpotUsd => 'ทองคำโลก 99.99% (USD/oz)';

  @override
  String get priceSyncModeGoldTh965 => 'ทองคำแท่งไทย 96.5% (บาทละ)';

  @override
  String get priceSyncModeBinance => 'Binance (คริปโต USDT)';

  @override
  String get priceSyncModeManual => 'ไม่ซิงก์ (กรอกมือเท่านั้น)';

  @override
  String get priceSyncFxFetchFailed =>
      'ไม่สามารถดึงอัตราแลกเปลี่ยนได้ ใช้ค่าเดิม';

  @override
  String get priceSyncNoAssets => 'ยังไม่มีสินทรัพย์ให้ซิงก์ราคา';

  @override
  String priceSyncAppliedToForm(int count) {
    return 'เติมราคาตลาดลงฟอร์มแล้ว $count รายการ (ตรวจทานก่อนกดบันทึก)';
  }

  @override
  String get priceSyncClose => 'ปิด';

  @override
  String get priceSyncCancel => 'ยกเลิก';

  @override
  String priceSyncSaveAll(int count) {
    return 'บันทึกราคา ($count รายการ)';
  }

  @override
  String get priceSyncSaveFxOnly => 'บันทึกอัตราแลกเปลี่ยน';

  @override
  String get priceSyncSaving => 'กำลังบันทึก...';

  @override
  String priceSyncSavedSuccess(int count) {
    return 'บันทึกราคาตลาดล่าสุดเรียบร้อยแล้ว ($count รายการ)';
  }

  @override
  String get priceSyncPreviewHint =>
      'ตรวจสอบราคาก่อนกดบันทึก (ยังไม่กระทบข้อมูลจนกว่าจะกดบันทึก)';

  @override
  String get portfolioValueShort => 'มูลค่าพอร์ตรวม';

  @override
  String get portfolioCostShort => 'ต้นทุน';

  @override
  String get portfolioPricePnlShort => 'กำไรราคา';

  @override
  String get portfolioFxPnlShort => 'กำไรค่าเงิน';

  @override
  String get portfolioAllocationShort => 'สัดส่วนสินทรัพย์';

  @override
  String get portfolioGroupAllocationShort => 'สัดส่วนตามพอร์ต';

  @override
  String get recordDividendInterest => 'บันทึกเงินปันผล / ดอกเบี้ย';

  @override
  String get summaryTitle => 'สรุปภาพรวม';

  @override
  String get summaryHeaderVault => 'FINANCIAL SUMMARY';

  @override
  String get summaryFinancialOverview => 'สรุปภาพรวมการเงิน';

  @override
  String get summaryRefresh => 'รีเฟรช';

  @override
  String get summaryToggleComparison => 'ตารางเปรียบเทียบช่วงเวลา';

  @override
  String get summaryGranularityDay => 'รายวัน';

  @override
  String get summaryGranularityWeek => 'สัปดาห์';

  @override
  String get summaryGranularityMonth => 'เดือน';

  @override
  String get summaryGranularityQuarter => 'ไตรมาส';

  @override
  String get summaryGranularityYear => 'ปี';

  @override
  String get summaryGranularityAll => 'ทั้งหมด';

  @override
  String get summaryGranularityCustom => 'กำหนดเอง';

  @override
  String get summaryJumpCurrent => 'ช่วงนี้';

  @override
  String get summaryWorkPeriod => 'ตามรอบงาน';

  @override
  String get summaryCashBasis => 'เงินเข้าจริง';

  @override
  String get summaryAllTime => 'ข้อมูลทั้งหมด (All Time)';

  @override
  String summaryYearPrefix(int year) {
    return 'ปี $year';
  }

  @override
  String summarySavingsRate(String percent) {
    return 'ออมได้ $percent%';
  }

  @override
  String summaryDeficitRate(String percent) {
    return 'เกินรายรับ $percent%';
  }

  @override
  String get summarySavingsShort => 'ออมได้';

  @override
  String get summaryDeficitShort => 'เกินรับ';

  @override
  String get summaryIncome => 'รายรับ';

  @override
  String get summaryExpense => 'รายจ่าย';

  @override
  String get summaryInvestment => 'เงินลงทุน';

  @override
  String get summaryNetSavings => 'เงินออมสุทธิ';

  @override
  String get summaryRemainingCash => 'คงเหลือหลังลงทุน';

  @override
  String summaryAccruedBadge(String amount) {
    return '+ค้างรับ $amount';
  }

  @override
  String get summaryVsPrevious => 'เทียบช่วงก่อน';

  @override
  String get summaryCompareTitle => 'เปรียบเทียบช่วงเวลา';

  @override
  String get summaryCompareTapHint => 'แตะเพื่อเปิดตารางเทียบ';

  @override
  String get summaryCompareJumpHint => 'แตะแถวใดก็ได้เพื่อดูรายละเอียดช่วงนั้น';

  @override
  String get summaryPreset3M => '3 เดือน';

  @override
  String get summaryPreset6M => '6 เดือน';

  @override
  String get summaryPreset12M => '12 เดือน';

  @override
  String get summaryPresetYoY => 'เทียบปีก่อน';

  @override
  String summaryPresetDays(int count) {
    return '$count วัน';
  }

  @override
  String summaryPresetWeeks(int count) {
    return '$count สัปดาห์';
  }

  @override
  String summaryPresetQuarters(int count) {
    return '$count ไตรมาส';
  }

  @override
  String summaryPresetYears(int count) {
    return '$count ปี';
  }

  @override
  String get summaryPresetCustomCompare => 'เทียบช่วงก่อน & ปีก่อน';

  @override
  String get summaryFormatCompact => 'ย่อ';

  @override
  String get summaryFormatFull => 'เต็ม';

  @override
  String get summaryColPeriod => 'ช่วงเวลา';

  @override
  String get summaryColSavingsRate => 'ออม%';

  @override
  String get summaryRowAverage => 'เฉลี่ย';

  @override
  String get summaryRowTotal => 'รวม';

  @override
  String get summaryInvestmentSection => 'กิจกรรมและผลผลิตการลงทุน';

  @override
  String get summaryInvestmentEmpty => 'กิจกรรมลงทุน: ไม่มีรายการในช่วงนี้';

  @override
  String get summaryDividendsInterest => 'ปันผล & ดอกเบี้ย';

  @override
  String get summaryDividendShort => 'ปันผล';

  @override
  String get summaryInterestShort => 'ดอกเบี้ย';

  @override
  String get summaryRealizedGain => 'กำไรขายที่รับรู้';

  @override
  String get summaryRealizedTaxNote => 'ไม่รวมภาษีทั่วไป';

  @override
  String get summaryCapitalBuy => 'ซื้อเพิ่ม';

  @override
  String get summaryCapitalSell => 'ขายคืน';

  @override
  String get summaryCapitalNet => 'เงินสดสุทธิ';

  @override
  String get summarySpendingTrend => 'แนวโน้มรายจ่ายสะสมในเดือน';

  @override
  String get summaryExpenseByCategory => 'รายจ่ายแยกตามหมวดหมู่';

  @override
  String get summaryIncomeByCategory => 'รายรับแยกตามหมวดหมู่';

  @override
  String get summaryNoTransactions => 'ไม่มีรายการในหมวดหมู่นี้';

  @override
  String get summaryUncategorized => 'ไม่ระบุหมวดหมู่';

  @override
  String get summaryCompareEmpty => 'ยังไม่มีข้อมูลสำหรับเปรียบเทียบ';

  @override
  String summaryQuickExpenseDelta(String delta) {
    return 'จ่าย $delta%';
  }

  @override
  String summaryQuickSavingsDelta(String delta) {
    return 'ออม $delta%';
  }

  @override
  String get recurringTitle => 'รายการอัตโนมัติ (Recurring)';

  @override
  String get recurringProcessTooltip => 'ตรวจสอบและทำรายการที่ถึงกำหนด';

  @override
  String get recurringTabSaved => 'กฎที่บันทึกไว้';

  @override
  String get recurringTabForecast => 'พยากรณ์ 30 วัน';

  @override
  String get recurringNewRule => 'สร้างกฎใหม่';

  @override
  String recurringProcessedCount(int count) {
    return 'ประมวลผลสำเร็จ: ทำรายการอัตโนมัติแล้ว $count รายการ';
  }

  @override
  String get recurringNoneDue => 'ไม่มีรายการที่ถึงกำหนดรอบในขณะนี้';

  @override
  String recurringPostedSingle(String title) {
    return 'บันทึกรายการ \"$title\" เรียบร้อยแล้ว';
  }

  @override
  String get recurringMonthlyIn => 'รับประจำ/เดือน';

  @override
  String get recurringMonthlyOut => 'จ่ายประจำ/เดือน';

  @override
  String get recurringFilterAll => 'ทั้งหมด';

  @override
  String get recurringFilterExpense => 'รายจ่าย';

  @override
  String get recurringFilterIncome => 'รายรับ';

  @override
  String get recurringFilterTransfer => 'โอนเงิน';

  @override
  String get recurringEmptyTitle => 'ยังไม่มีกฎรายการอัตโนมัติ';

  @override
  String get recurringEmptyDesc =>
      'สร้างกฎเพื่อช่วยบันทึกรายรับรายจ่ายประจำอัตโนมัติ เช่น เงินเดือน ค่าเช่า หรือค่าน้ำไฟ';

  @override
  String get recurringEmptyCategory => 'ไม่พบรายการในหมวดนี้';

  @override
  String get recurringBadgeAuto => 'Auto';

  @override
  String get recurringBadgeManual => 'รอยืนยัน';

  @override
  String get recurringBadgePaused => 'ปิดอยู่';

  @override
  String get recurringPostNow => 'ทำรายการ';

  @override
  String get recurringNextShort => 'รอบถัดไป';

  @override
  String get recurringOptions => 'ตัวเลือก';

  @override
  String get recurringEdit => 'แก้ไข';

  @override
  String get recurringDelete => 'ลบ';

  @override
  String get recurringDeleteTitle => 'ยืนยันลบกฎ';

  @override
  String recurringDeleteConfirm(String title) {
    return 'คุณต้องการลบ \"$title\" หรือไม่?';
  }

  @override
  String get recurringFreqDaily => 'รายวัน';

  @override
  String get recurringFreqWeekly => 'สัปดาห์';

  @override
  String get recurringFreqMonthly => 'รายเดือน';

  @override
  String get recurringFreqYearly => 'รายปี';

  @override
  String recurringEveryNDays(int n) {
    return 'ทุก $n วัน';
  }

  @override
  String recurringEveryNWeeks(int n) {
    return 'ทุก $n สัปดาห์';
  }

  @override
  String recurringEveryNMonths(int n) {
    return 'ทุก $n เดือน';
  }

  @override
  String recurringEveryNYears(int n) {
    return 'ทุก $n ปี';
  }

  @override
  String recurringDayOfMonthShort(int day) {
    return 'วันที่ $day';
  }

  @override
  String recurringEveryDayOfMonth(int day) {
    return 'ทุกวันที่ $day';
  }

  @override
  String get recurringForecastCashFlow => 'กระแสเงินสด 30 วัน';

  @override
  String recurringForecastItemsCount(int count) {
    return '$count รายการ';
  }

  @override
  String get recurringExpectedIn => 'คาดว่าจะรับ';

  @override
  String get recurringExpectedOut => 'คาดว่าจะจ่าย';

  @override
  String get recurringExpectedNet => 'สุทธิ';

  @override
  String get recurringForecastEmpty =>
      'ไม่มีรายการที่คาดว่าจะเกิดขึ้นใน 30 วันข้างหน้า';

  @override
  String get recurringDueToday => 'วันนี้';

  @override
  String get recurringDueTomorrow => 'พรุ่งนี้';

  @override
  String recurringDueInDays(int days) {
    return 'อีก $days วัน';
  }

  @override
  String get recurringFormCreateTitle => 'สร้างรายการอัตโนมัติ';

  @override
  String get recurringFormEditTitle => 'แก้ไขรายการอัตโนมัติ';

  @override
  String get recurringSectionBasic => 'ข้อมูลรายการ';

  @override
  String get recurringSectionAccount => 'บัญชีและหมวดหมู่';

  @override
  String get recurringSectionSchedule => 'รอบเวลาและการทำงาน';

  @override
  String get recurringSectionExtra => 'ตั้งค่าเพิ่มเติม';

  @override
  String get recurringFieldTitle => 'ชื่อรายการ *';

  @override
  String get recurringFieldTitleHint => 'เช่น ค่าเช่าห้อง, เงินเดือน, Coway';

  @override
  String get recurringFieldTitleRequired => 'กรุณาระบุชื่อรายการ';

  @override
  String get recurringFieldAmount => 'จำนวนเงิน (บาท) *';

  @override
  String get recurringFieldAmountRequired => 'กรุณาระบุจำนวนเงิน';

  @override
  String get recurringFieldAmountInvalid => 'จำนวนเงินไม่ถูกต้อง';

  @override
  String get recurringFieldFromAccount => 'จากบัญชี';

  @override
  String get recurringFieldToAccount => 'เข้าบัญชี';

  @override
  String get recurringFieldDestAccount => 'ไปยังบัญชี';

  @override
  String get recurringFieldSelectAccount => 'กรุณาเลือกบัญชี';

  @override
  String get recurringFieldCategory => 'หมวดหมู่';

  @override
  String get recurringFieldNoCategory => '-- ไม่ระบุหมวดหมู่ --';

  @override
  String get recurringFieldInterval => 'ทุกๆ (รอบ)';

  @override
  String get recurringFieldIntervalInvalid => 'ต้อง ≥ 1';

  @override
  String get recurringFieldDayOfMonth => 'วันที่ของเดือน (1–31)';

  @override
  String get recurringFieldDayInvalid => 'ระบุ 1–31';

  @override
  String get recurringFieldNextRun => 'รอบถัดไป';

  @override
  String get recurringFieldEndDate => 'วันสิ้นสุด';

  @override
  String get recurringFieldNoEndDate => 'ไม่มีวันสิ้นสุด';

  @override
  String get recurringFieldClearEndDate => 'ล้างวันสิ้นสุด';

  @override
  String get recurringAutoPostTitle => 'บันทึกอัตโนมัติ (Auto-Post)';

  @override
  String get recurringAutoPostOnDesc => 'ลงบัญชีให้อัตโนมัติเมื่อถึงกำหนดรอบ';

  @override
  String get recurringAutoPostOffDesc =>
      'แจ้งเตือนให้คุณกดยืนยันเองก่อนลงบัญชี';

  @override
  String get recurringIncomeSettingsTitle => 'ตั้งค่ารายรับค้างรับ & ภาษี';

  @override
  String get recurringAccruedTitle => 'บันทึกเป็นรายรับค้างรับ (Accrued)';

  @override
  String get recurringAccruedDesc =>
      'ตั้งเป็นค้างรับไว้ก่อน ยังไม่เพิ่มยอดบัญชีจนกว่าจะกดรับเงิน';

  @override
  String get recurringWorkPeriodLabel => 'รอบเดือนทำงาน (Work Period)';

  @override
  String get recurringWorkPeriodPrev =>
      'เดือนก่อนหน้า (N-1) เช่น เงินเดือน/P4P';

  @override
  String get recurringWorkPeriodSame => 'เดือนเดียวกัน (N)';

  @override
  String get recurringTaxCategoryLabel => 'ประเภทเงินได้พึงประเมิน (ภาษี)';

  @override
  String get recurringTaxNone => '-- ไม่ระบุภาษี / เงินได้ทั่วไป --';

  @override
  String get recurringTax40_1 => '40(1) เงินเดือน / โบนัส / ค่าจ้างประจำ';

  @override
  String get recurringTax40_2 => '40(2) ค่าจ้างทั่วไป / เบี้ยเลี้ยง / ฟรีแลนซ์';

  @override
  String get recurringTax40_4 => '40(4) ดอกเบี้ย / เงินปันผล';

  @override
  String get recurringTaxExempt => 'เงินได้ที่ได้รับยกเว้นภาษี';

  @override
  String get recurringFieldNote => 'บันทึกช่วยจำ (ไม่บังคับ)';

  @override
  String get recurringBtnSave => 'บันทึกการแก้ไข';

  @override
  String get recurringBtnCreate => 'สร้างรายการ';

  @override
  String get recurringPreviewAuto => 'บันทึกอัตโนมัติ';

  @override
  String get recurringPreviewManual => 'แจ้งเตือนรอยืนยัน';

  @override
  String syncForcePushPartialTablesNotice(int count) {
    return 'เขียนทับคลาวด์และสำรองครบ 25 ตารางลง Master Snapshot สำเร็จ (ยังเหลือ $count ตารางบน Supabase ที่ต้องรัน SQL Migration เพื่อให้ Auto-Sync ทำงานอัตโนมัติ)';
  }

  @override
  String syncForcePullSnapshotFallbackNotice(int count) {
    return 'ดึงข้อมูลทับเครื่องนี้สำเร็จ! กู้คืนตารางที่ยังไม่มีบนคลาวด์ $count ตาราง (รวมสินทรัพย์ที่ถือครอง) จาก Master Snapshot ให้ครบแล้ว';
  }

  @override
  String get portfolioAssignToPortfolio => 'จัดเข้าพอร์ตการลงทุน';

  @override
  String get portfolioSelectPortfolioTitle => 'เลือกพอร์ตการลงทุน';

  @override
  String get portfolioUnassignedOption => 'ทั่วไป (ไม่มีพอร์ต)';

  @override
  String portfolioAssignedSuccess(String symbol) {
    return 'อัปเดตพอร์ตของ $symbol เรียบร้อยแล้ว';
  }

  @override
  String get portfolioEditAssetInfo => 'แก้ไขข้อมูลสินทรัพย์';

  @override
  String get portfolioCreateNew => 'สร้างพอร์ตลงทุนใหม่';

  @override
  String get portfolioRowMoreTooltip => 'ตัวเลือกสินทรัพย์';

  @override
  String get txFilterAll => 'ทั้งหมด';

  @override
  String get txFilterIncome => 'รายรับ';

  @override
  String get txFilterExpense => 'รายจ่าย';

  @override
  String get txFilterTransfer => 'โอนเงิน';

  @override
  String get txSearchHint => 'ค้นหาบันทึกย่อ หรือ tag...';

  @override
  String get txNoMatchFound => 'ไม่พบรายการที่ตรงกับเงื่อนไข';

  @override
  String get txReceiveAction => 'รับเงิน';

  @override
  String get txToday => 'วันนี้';

  @override
  String get txYesterday => 'เมื่อวานนี้';

  @override
  String get accountsCashFlowTitle => 'กระแสเงินสดรวม';

  @override
  String get accountsAddAccount => 'เพิ่มบัญชี';

  @override
  String get accountsEditAccount => 'แก้ไขบัญชี';

  @override
  String get accountsPortfolioSummaryLabel => 'พอร์ตลงทุน';

  @override
  String get accountsCreditCardDebtLabel => 'ยอดบัตรเครดิต';

  @override
  String get accountsDomesticBankSection => 'บัญชีเงินบาทในประเทศ';

  @override
  String get accountsFcdSection => 'บัญชีเงินตราต่างประเทศ (FCD)';

  @override
  String get accountsOffshoreSection => 'บัญชีต่างประเทศ (Offshore)';

  @override
  String get accountsPortfolioSection => 'พอร์ตการลงทุน';

  @override
  String get accountsCreditCardsSection => 'บัตรเครดิต';

  @override
  String get accountsPortfolioSubtitle => 'หุ้น, กองทุน, คริปโต, ทองคำ';

  @override
  String get accountsDefaultBadge => 'บัญชีหลัก';

  @override
  String get accountsInactiveBadge => 'ปิดใช้งาน';

  @override
  String get accountsOutstandingLabel => 'ยอดคงค้าง';

  @override
  String get accountsZeroBalanceLabel => 'ไม่มียอดค้าง';

  @override
  String accountsCardCycleInfo(int closingDay, int dueDay) {
    return 'ตัดรอบ $closingDay · ครบชำระ $dueDay';
  }

  @override
  String get budgetTapRowHint => 'แตะหมวดเพื่อดูรายการ';

  @override
  String get budgetEmptyCategories => 'ยังไม่ได้ตั้งงบประมาณสำหรับหมวดหมู่ใดๆ';

  @override
  String get budgetSetCategoryAction => 'ตั้งงบประมาณหมวดหมู่';

  @override
  String get budgetOverByLabel => 'เกินงบ';

  @override
  String get budgetEmptyProjects => 'ยังไม่มีโครงการพิเศษที่กำลังดำเนินการ';

  @override
  String get budgetNewProjectAction => 'สร้างโครงการใหม่';

  @override
  String budgetProjectDaysLeft(int days) {
    return 'เหลือ $days วัน';
  }

  @override
  String get budgetEditLimitTooltip => 'แก้ไขงบ';

  @override
  String get invRealizedAllYears => 'ทุกปี';

  @override
  String get invRealizedCumulativeTitle => 'กำไร/ขาดทุนรับรู้สะสม';

  @override
  String get invRealizedTotalSales => 'ยอดขายรวม';

  @override
  String get invRealizedCostSold => 'ต้นทุนที่ขาย';

  @override
  String get invRealizedBoughtThisYear => 'ซื้อเพิ่ม';

  @override
  String get invRealizedPricePnl => 'กำไรราคา';

  @override
  String get invRealizedFxPnl => 'กำไร FX';

  @override
  String get invRealizedFee => 'ค่าธรรมเนียม';

  @override
  String get invRealizedViewFifoLots => 'ดู Lot FIFO';

  @override
  String get invRealizedEmpty =>
      'ยังไม่มีประวัติกำไร/ขาดทุนที่รับรู้แล้ว (ยังไม่มีการขายสินทรัพย์)';

  @override
  String get invTradeGroupByTime => 'ตามเวลา';

  @override
  String get invTradeGroupByAsset => 'ตามสินทรัพย์';

  @override
  String get invTradeFilterAll => 'ทั้งหมด';

  @override
  String get invTradeFilterBuy => 'ซื้อ';

  @override
  String get invTradeFilterSell => 'ขาย';

  @override
  String get invTradeSearchHint => 'ค้นหาชื่อหุ้น หรือบัญชี...';

  @override
  String get invTradeNoMatch => 'ไม่พบรายการซื้อ-ขายที่ตรงกับเงื่อนไข';

  @override
  String get invTradeRecordAction => 'บันทึก ซื้อ / ขาย';

  @override
  String get invTradeDeleteAction => 'ลบรายการนี้';

  @override
  String invTradeCountLabel(int count) {
    return '$count รายการ';
  }

  @override
  String budgetExcludedSummary(String amount) {
    return 'ไม่รวมรายการคงที่/โครงการ $amount';
  }

  @override
  String get budgetManageExcludedButton => 'หมวดที่ละเว้น';

  @override
  String get budgetManageExcludedTitle => 'ตั้งค่าหมวดหมู่ที่ละเว้น (Fix Cost)';

  @override
  String get budgetManageExcludedSubtitle =>
      'เลือกรายจ่ายคงที่ เช่น ค่าน้ำ ค่าไฟ ค่าภาษี ประกัน ที่ไม่ต้องการให้นับรวมในงบประมาณรายเดือน';

  @override
  String budgetExcludedCountBadge(int count) {
    return 'ละเว้น $count หมวด';
  }

  @override
  String get budgetUnbudgetedSectionTitle => 'หมวดอื่นๆ ที่ยังไม่ตั้งงบ';

  @override
  String get budgetUnbudgetedSectionHint => 'นับรวมในงบเดือนนี้';

  @override
  String get budgetQuickSetAction => 'ตั้งงบ';

  @override
  String get budgetExcludedSectionTitle =>
      'รายการที่ละเว้นในเดือนนี้ (Fix Cost / โครงการ)';

  @override
  String get budgetExcludedBadge => 'ยกเว้นจากงบ';

  @override
  String get budgetSpecialProjectItemsLabel => 'รายการโครงการพิเศษ';

  @override
  String get budgetUncategorizedLabel => 'ไม่ระบุหมวดหมู่';

  @override
  String get budgetSaveExclusionSuccess =>
      'บันทึกหมวดหมู่ที่ละเว้นเรียบร้อยแล้ว';

  @override
  String get categoryExcludeFromBudgetLabel =>
      'ละเว้นจากงบประมาณรายเดือน (Fix Cost)';

  @override
  String get categoryExcludeFromBudgetSubtitle =>
      'รายจ่ายในหมวดนี้จะไม่ถูกนำไปหักงบประมาณรายเดือน (เช่น ค่าน้ำ ค่าไฟ ค่าภาษี ประกัน)';

  @override
  String get specialProjectModeTitle => 'โหมดโครงการพิเศษ';

  @override
  String get specialProjectModeActiveLabel => 'กำลังอยู่ในโหมดโครงการพิเศษ';

  @override
  String get specialProjectModeDescription =>
      'เมื่อเปิด หน้าบันทึกด่วนจะผูกโครงการให้อัตโนมัติและเปลี่ยนสีให้เห็นชัดเจนจนกว่าคุณจะกดปิด';

  @override
  String get specialProjectModeOffAction => 'ปิดโหมด';

  @override
  String get specialProjectModeOnAction => 'เปิดโหมด';

  @override
  String get specialProjectModeSwitchProject => 'สลับโครงการ';

  @override
  String specialProjectModeSaveButton(String name) {
    return 'บันทึกลงโครงการ: $name';
  }

  @override
  String get specialProjectModeActiveBadge => 'ใช้งานโหมดนี้อยู่';

  @override
  String get specialProjectModeNoActiveProjects =>
      'กรุณาสร้างโครงการพิเศษก่อนเปิดใช้งานโหมดนี้';

  @override
  String get homeWidgetSettingsTitle => 'Widget หน้าจอหลัก (Android)';

  @override
  String get homeWidgetSettingsSubtitle =>
      'ปรับสีพื้นหลัง ความโปร่งใส และดูตัวอย่างทั้ง 3 ขนาด';

  @override
  String get homeWidgetPreviewLabel => 'ตัวอย่าง Widget บนหน้าจอหลัก';

  @override
  String get homeWidgetSize4x2 => '4×2 เต็มตา';

  @override
  String get homeWidgetSize2x2 => '2×2 กะทัดรัด';

  @override
  String get homeWidgetSize4x1 => '4×1 แถวเดียว';

  @override
  String get homeWidgetBgModeTitle => 'รูปแบบพื้นหลัง';

  @override
  String get homeWidgetBgTheme => 'ตามธีมแอป';

  @override
  String get homeWidgetBgTransparent => 'โปร่งใสล้วน';

  @override
  String get homeWidgetBgGlass => 'กระจกใส';

  @override
  String get homeWidgetBgCustom => 'เลือกสีเอง';

  @override
  String get homeWidgetCustomColorTitle => 'สีพื้นหลัง';

  @override
  String get homeWidgetCustomColorOther => 'สีอื่น';

  @override
  String get homeWidgetOpacityTitle => 'ความทึบพื้นหลัง';

  @override
  String get homeWidgetTextToneTitle => 'สีตัวอักษร';

  @override
  String get homeWidgetToneAuto => 'อัตโนมัติ';

  @override
  String get homeWidgetToneDark => 'เข้ม';

  @override
  String get homeWidgetToneLight => 'ขาว';

  @override
  String get homeWidgetTapHint =>
      'แตะตรงไหนบน Widget ก็เด้งเข้าหน้าบันทึกไวอัตโนมัติ';

  @override
  String get homeWidgetApplyButton => 'อัปเดต Widget ทันที';

  @override
  String get homeWidgetResetDefault => 'รีเซ็ตค่าเริ่มต้น';

  @override
  String get homeWidgetUpdatedMessage =>
      'อัปเดต Widget หน้าจอหลักเรียบร้อยแล้ว';

  @override
  String get homeWidgetAndroidOnlyNote =>
      'การแสดงผล Widget ใช้ได้บนมือถือ Android (OPPO Find X9) แต่คุณสามารถลองปรับและบันทึกค่าไว้ล่วงหน้าได้';

  @override
  String get homeWidgetColorHexHint => 'รหัสสี เช่น #FFEBF3';

  @override
  String get recurringNotificationDeleteTxTitle => 'ลบรายการนี้?';

  @override
  String recurringNotificationDeleteTxConfirm(String title) {
    return 'คุณต้องการลบรายการ \"$title\" ออกจากบัญชีใช่หรือไม่? (การลบจะถูกบันทึกลง Audit Log)';
  }

  @override
  String recurringNotificationRuleDeleted(String title) {
    return 'ลบรายการประจำ \"$title\" เรียบร้อยแล้ว';
  }

  @override
  String recurringNotificationTxDeleted(String title) {
    return 'ลบรายการ \"$title\" เรียบร้อยแล้ว';
  }

  @override
  String get recurringNotificationEditTransaction => 'แก้ไขรายการ';

  @override
  String get recurringNotificationDeleteTransaction => 'ลบรายการ';

  @override
  String get calculatorToggleTooltip => 'เครื่องคิดเลข';

  @override
  String get calculatorDivideByTwoTooltip => 'หารครึ่ง (÷2)';

  @override
  String get calculatorBackspaceTooltip => 'ลบทีละตัว';

  @override
  String get calculatorApplyTooltip => 'คำนวณผลลัพธ์ (=)';

  @override
  String get calculatorDivByZeroError => 'หารด้วย 0 ไม่ได้';

  @override
  String get calculatorInvalidExpression => 'สูตรคำนวณไม่ถูกต้อง';

  @override
  String get calculatorPreviewPrefix => 'ผลลัพธ์';

  @override
  String get spendingCalendarTitle => 'ปฏิทินรายจ่าย';

  @override
  String get spendingCalendarTooltip => 'ปฏิทินรายจ่ายรายวัน';

  @override
  String get spendingCalendarTotalExpense => 'รายจ่ายรวม';

  @override
  String get spendingCalendarTotalIncome => 'รายรับรวม';

  @override
  String get spendingCalendarDailyAvg => 'เฉลี่ย/วัน';

  @override
  String get spendingCalendarNoSpendDays => 'วันไม่ใช้เงิน';

  @override
  String spendingCalendarDaysUnit(int count) {
    return '$count วัน';
  }

  @override
  String get spendingCalendarExcludeFixCost => 'ตัด Fix Cost';

  @override
  String spendingCalendarExcludedNote(String amount) {
    return 'ซ่อน Fix Cost/โครงการ $amount';
  }

  @override
  String get spendingCalendarAddOnDay => 'จดรายการวันนี้';

  @override
  String get spendingCalendarNoTransactions => 'ไม่มีรายการในวันนี้';

  @override
  String get spendingCalendarNoSpendBadge => 'วันไม่ใช้เงิน ✨';

  @override
  String get spendingCalendarHeatLegendLow => 'น้อย';

  @override
  String get spendingCalendarHeatLegendHigh => 'หนัก';

  @override
  String get spendingCalendarTodayChip => 'วันนี้';

  @override
  String spendingCalendarDayItemsCount(int count) {
    return '$count รายการ';
  }

  @override
  String spendingCalendarHighestDay(int day, String amount) {
    return 'วันจ่ายหนักสุด: วันที่ $day ($amount)';
  }

  @override
  String get netWorthTrendTitle => 'กราฟความมั่งคั่งสุทธิ';

  @override
  String get netWorthTrendSubtitle =>
      'ติดตามการเติบโตของสินทรัพย์สุทธิย้อนหลัง';

  @override
  String get netWorthTrendRange6M => '6 เดือน';

  @override
  String get netWorthTrendRange1Y => '1 ปี';

  @override
  String get netWorthTrendRange2Y => '2 ปี';

  @override
  String get netWorthTrendRangeAll => 'ทั้งหมด';

  @override
  String get netWorthTrendSeriesNet => 'ความมั่งคั่งสุทธิ';

  @override
  String get netWorthTrendSeriesAssets => 'สินทรัพย์รวม';

  @override
  String get netWorthTrendSeriesLiabilities => 'หนี้สินรวม';

  @override
  String get netWorthTrendIncludeInsurance => 'รวมประกันออมทรัพย์';

  @override
  String get netWorthTrendMomChange => 'เทียบเดือนก่อน';

  @override
  String get netWorthTrendYtdChange => 'เทียบต้นปี (YTD)';

  @override
  String get netWorthTrendAllTimeHigh => 'สูงสุดในช่วงนี้';

  @override
  String get netWorthTrendAvgMonthly => 'เฉลี่ย/เดือน';

  @override
  String get netWorthTrendBreakdownCash => 'เงินสด/บัญชี';

  @override
  String get netWorthTrendBreakdownInvest => 'พอร์ตลงทุน';

  @override
  String get netWorthTrendBreakdownInsurance => 'ประกันออมทรัพย์';

  @override
  String get netWorthTrendBreakdownDebt => 'หนี้สินรวม';

  @override
  String get netWorthTrendMonthlyTable => 'สรุปรายเดือน';

  @override
  String get netWorthTrendLandscapeTooltip => 'สลับแนวนอนเต็มจอ';

  @override
  String get netWorthTrendEmpty => 'ยังไม่มีข้อมูลเพียงพอสำหรับสร้างกราฟ';

  @override
  String get notificationSettingsTitle => 'การแจ้งเตือน';

  @override
  String get notificationSettingsSubtitle =>
      'เตือนวันจ่ายบัตรเครดิต บิลประจำ ประกัน และจดรายจ่าย';

  @override
  String get notificationMasterToggle => 'เปิดใช้งานการแจ้งเตือน';

  @override
  String get notificationMasterToggleDesc =>
      'ส่งแจ้งเตือนจริงบนมือถือ Android แม้ไม่ได้เปิดแอป';

  @override
  String get notificationAndroidOnlyNote =>
      'การแจ้งเตือนแบบเด้งบนหน้าจอทำงานบนแอป Android (OPPO Find X9) แต่คุณสามารถตั้งค่าและดูตารางแจ้งเตือนล่วงหน้าได้ที่นี่';

  @override
  String get notificationCreditCardTitle => 'วันครบกำหนดจ่ายบัตรเครดิต';

  @override
  String get notificationRecurringTitle => 'รายการประจำและบิล';

  @override
  String get notificationInsuranceTitle => 'วันครบกำหนดชำระเบี้ยประกัน';

  @override
  String get notificationDailyTitle => 'เตือนจดรายจ่ายประจำวัน';

  @override
  String get notificationDailyDesc => 'เตือนให้สรุปจดรายรับ-รายจ่ายประจำวัน';

  @override
  String notificationDaysBefore(int days) {
    return 'เตือนล่วงหน้า $days วัน';
  }

  @override
  String get notificationSameDayOnly => 'วันครบกำหนดเท่านั้น';

  @override
  String get notificationReminderTime => 'เวลาแจ้งเตือน';

  @override
  String get notificationBillTimeTitle => 'เวลาเตือนบิลและกำหนดชำระ';

  @override
  String get notificationSendTestButton => 'ส่งแจ้งเตือนทดสอบ';

  @override
  String get notificationTestSent =>
      'ส่งแจ้งเตือนทดสอบแล้ว (ตรวจสอบแถบแจ้งเตือนด้านบน)';

  @override
  String get notificationTestAndroidOnly =>
      'ปุ่มทดสอบแจ้งเตือนใช้ได้บนแอป Android เท่านั้น';

  @override
  String notificationResynced(int count) {
    return 'อัปเดตตารางแจ้งเตือนเรียบร้อยแล้ว ($count รายการ)';
  }

  @override
  String notificationUpcomingHeader(int count) {
    return 'ตารางแจ้งเตือนล่วงหน้า ($count)';
  }

  @override
  String get notificationUpcomingEmpty =>
      'ยังไม่มีรายการแจ้งเตือนล่วงหน้าในช่วงนี้';

  @override
  String get notificationDailyRepeatLabel => 'เตือนซ้ำทุกวัน';

  @override
  String get slipScannerSettingsTitle => 'สแกนสลิปด้วย AI (Gemini)';

  @override
  String get slipScannerSettingsSubtitle =>
      'ตั้งค่า Gemini API Key ฟรี เพื่ออ่านสลิปธนาคารไทยอัตโนมัติ';

  @override
  String get slipScannerButtonLabel => 'สแกนสลิป';

  @override
  String get slipScannerApiKeyLabel => 'Gemini API Key';

  @override
  String get slipScannerApiKeyHint =>
      'วาง API Key จาก Google AI Studio (aistudio.google.com)';

  @override
  String get slipScannerApiKeyGuide =>
      'รับ API Key ฟรีได้ที่ aistudio.google.com → Get API key → Create API key จากนั้นนำมาวางที่นี่ (เก็บแบบเข้ารหัสในเครื่องของคุณเท่านั้น)';

  @override
  String get slipScannerModelLabel => 'โมเดล AI ที่ใช้';

  @override
  String get slipScannerSaveKey => 'บันทึก API Key';

  @override
  String get slipScannerClearKey => 'ลบคีย์';

  @override
  String get slipScannerTestConnection => 'ทดสอบการเชื่อมต่อ';

  @override
  String get slipScannerKeySaved => 'บันทึก Gemini API Key เรียบร้อยแล้ว';

  @override
  String get slipScannerKeyCleared => 'ลบ Gemini API Key ออกจากเครื่องแล้ว';

  @override
  String get slipScannerTestSuccess =>
      'เชื่อมต่อ Gemini AI สำเร็จ พร้อมสแกนสลิปแล้ว!';

  @override
  String get slipScannerReviewTitle => 'ผลการอ่านสลิป';

  @override
  String get slipScannerScanning => 'กำลังอ่านสลิปด้วย Gemini AI...';

  @override
  String get slipScannerMissingKeyTitle => 'ยังไม่ได้ตั้งค่า Gemini API Key';

  @override
  String get slipScannerMissingKeyDesc =>
      'ตั้งค่า API Key ฟรี 1 ครั้ง เพื่ออ่านสลิปธนาคารไทยอัตโนมัติครบทุกช่อง';

  @override
  String get slipScannerOpenSettings => 'ไปตั้งค่า API Key';

  @override
  String get slipScannerApplyButton => 'เติมลงหน้าจดรายการ';

  @override
  String get slipScannerPickAnother => 'เลือกรูปอื่น';

  @override
  String get slipScannerDuplicateWarning =>
      'พบรายการที่คล้ายกันในระบบแล้ว (สลิปนี้อาจเคยบันทึกไปแล้ว)';

  @override
  String get slipScannerFieldAmount => 'จำนวนเงิน';

  @override
  String get slipScannerFieldFee => 'ค่าธรรมเนียม';

  @override
  String get slipScannerFieldDate => 'วันและเวลา';

  @override
  String get slipScannerFieldBank => 'ธนาคารต้นทาง';

  @override
  String get slipScannerFieldAccount => 'บัญชีที่จับคู่ได้';

  @override
  String get slipScannerFieldRecipient => 'ผู้รับ / ร้านค้า';

  @override
  String get slipScannerFieldCategory => 'หมวดหมู่ที่แนะนำ';

  @override
  String get slipScannerFieldRef => 'รหัสอ้างอิง';

  @override
  String get slipScannerErrorInvalidKey =>
      'API Key ไม่ถูกต้อง กรุณาตรวจสอบในหน้าตั้งค่า';

  @override
  String get slipScannerErrorQuota =>
      'โควต้า API ชั่วคราวเต็ม กรุณารอสักครู่แล้วลองใหม่';

  @override
  String get slipScannerErrorNotSlip =>
      'รูปภาพนี้ไม่ใช่สลิปโอนเงินหรือไม่สามารถอ่านยอดเงินได้';

  @override
  String get slipScannerErrorNetwork =>
      'ไม่สามารถเชื่อมต่ออินเทอร์เน็ตได้ กรุณาตรวจสอบสัญญาณแล้วลองใหม่';

  @override
  String get slipScannerShareTip =>
      'เคล็ดลับบน Android: โอนเงินเสร็จในแอปธนาคารแล้วกด \'แชร์\' → เลือก \'OURS\' เพื่อสแกนทันที';

  @override
  String get slipScannerKeyConfigured => 'ตั้งค่า API Key แล้ว';

  @override
  String get slipScannerKeyNotConfigured => 'ยังไม่ได้ตั้งค่า API Key';

  @override
  String get slipScannerRetry => 'ลองใหม่';

  @override
  String get slipScannerAuthRequiredTitle => 'กรุณาเข้าสู่ระบบก่อนสแกนสลิป';

  @override
  String get slipScannerAuthRequiredDesc =>
      'เพื่อความปลอดภัยของระบบ AI กรุณาเข้าสู่ระบบบัญชีของคุณก่อนใช้งานสแกนสลิป';

  @override
  String get slipScannerSignInButton => 'เข้าสู่ระบบ';

  @override
  String get slipScannerErrorServerUnavailable =>
      'บริการสแกนสลิปบนเซิร์ฟเวอร์ยังไม่พร้อมใช้งาน กรุณาตรวจสอบการตั้งค่า Supabase';

  @override
  String get slipScannerErrorImageTooLarge =>
      'ไฟล์รูปภาพมีขนาดใหญ่เกิน 10 MB กรุณาเลือกรูปที่เล็กลง';

  @override
  String get slipScannerErrorAiFailed =>
      'ไม่สามารถอ่านสลิปได้ชั่วคราว กรุณาลองใหม่อีกครั้ง';

  @override
  String get notificationTestShort => 'ทดสอบ';

  @override
  String notificationShowAllUpcoming(int count) {
    return 'ดูทั้งหมด ($count)';
  }

  @override
  String get notificationShowLessUpcoming => 'ย่อรายการ';

  @override
  String get whtQuickCalcLabel => 'คำนวณอัตโนมัติ';

  @override
  String get whtEnterAmountFirst => 'กรุณากรอกจำนวนเงินก่อนกดคำนวณภาษี';

  @override
  String get whtFieldLabel => 'ภาษีหัก ณ ที่จ่าย (บาท)';

  @override
  String get whtShortLabel => 'หัก ณ ที่จ่าย';

  @override
  String get whtRateNone => 'ไม่หัก';

  @override
  String get whtGrossAmountLabel => 'จำนวนเงินก่อนหักภาษี (บาท)';

  @override
  String get whtNetCreditedLabel => 'ยอดสุทธิเข้าบัญชีจริง';

  @override
  String get whtBatchRateLabel => 'ภาษีหัก ณ ที่จ่ายทั้งรอบ';

  @override
  String get whtBatchGrossTotal => 'ยอดรวมก่อนหัก';

  @override
  String get whtBatchTotal => 'รวมภาษีหัก ณ ที่จ่าย';

  @override
  String get invTabDividends => 'ปันผล/ดอกเบี้ย';

  @override
  String get invDividendHeroTitle => 'ปันผล/ดอกเบี้ยสุทธิรวม';

  @override
  String invDividendHeroYearTitle(int year) {
    return 'ปันผล/ดอกเบี้ย ปี ค.ศ. $year';
  }

  @override
  String get invDividendGrossLabel => 'ก่อนหักภาษี';

  @override
  String get invDividendWhtLabel => 'หัก ณ ที่จ่าย';

  @override
  String get invDividendCountLabel => 'จำนวนรายการ';

  @override
  String invDividendItemsCount(int count) {
    return '$count รายการ';
  }

  @override
  String get invDividendEmpty => 'ยังไม่มีประวัติเงินปันผลหรือดอกเบี้ย';

  @override
  String get invDividendNoMatch => 'ไม่พบรายการปันผลที่ตรงกับคำค้นหา';

  @override
  String get invDividendSearchHint => 'ค้นหาชื่อหุ้น บัญชี หรือบันทึก...';

  @override
  String get invDividendRecordAction => 'บันทึกปันผล / ดอกเบี้ย';

  @override
  String get invDividendEditTitle => 'แก้ไขเงินปันผล / ดอกเบี้ย';

  @override
  String get invDividendSaveChanges => 'บันทึกการแก้ไข';

  @override
  String get invDividendDateLabel => 'วันที่รับปันผล / ดอกเบี้ย';

  @override
  String get invDividendTypeDividend => 'ปันผล';

  @override
  String get invDividendTypeInterest => 'ดอกเบี้ย';

  @override
  String get invDividendTypeCoupon => 'คูปอง';

  @override
  String get invDividendTypeOther => 'อื่นๆ';

  @override
  String get invDividendForeignBadge => 'ต่างประเทศ';

  @override
  String get invDividendThaiBadge => 'ในประเทศ';

  @override
  String get invDividendViewForAsset => 'ดูประวัติปันผลของสินทรัพย์นี้';

  @override
  String get invDividendEditAction => 'แก้ไขรายการปันผล';

  @override
  String get invDividendDeleteAction => 'ลบรายการปันผล';

  @override
  String get invDividendDeleteTitle => 'ยืนยันลบรายการปันผล';

  @override
  String invDividendDeleteBody(String symbol) {
    return 'ต้องการลบรายการปันผล/ดอกเบี้ยของ $symbol ใช่หรือไม่? รายการในบัญชีเงินสดจะถูกลบไปด้วย';
  }

  @override
  String get invDividendDeleted => 'ลบรายการปันผลเรียบร้อยแล้ว';

  @override
  String get invDividendTotalReceived => 'ปันผลสะสม';

  @override
  String get invManageInInvestments => 'จัดการในหน้าการลงทุน';

  @override
  String get invManageDividendHint =>
      'แก้ไขข้อมูลและภาษีได้ที่แท็บปันผล/ดอกเบี้ย';

  @override
  String get invManageTradeHint => 'ดูและจัดการได้ที่หน้าพอร์ตการลงทุน';

  @override
  String get invLinkedBuyTitle => 'ซื้อสินทรัพย์ลงทุน';

  @override
  String get invLinkedSellTitle => 'ขายสินทรัพย์ลงทุน';

  @override
  String get invLinkedIncomeTitle => 'เงินปันผล / ดอกเบี้ย';

  @override
  String get invLinkedTradeInfo =>
      'รายการนี้เชื่อมโยงกับพอร์ตการลงทุน เพื่อรักษาความถูกต้องของข้อมูล FIFO และกำไร/ขาดทุน กรุณาจัดการผ่านเมนูการลงทุน';

  @override
  String get invLinkedIncomeInfo =>
      'รายการนี้เชื่อมโยงกับประวัติปันผลในพอร์ตการลงทุน เพื่อรักษาความถูกต้องของภาษีและยอดสรุป กรุณาแก้ไขหรือลบผ่านแท็บ \"ปันผล/ดอกเบี้ย\" ในเมนูการลงทุน';

  @override
  String get invOpenInvestments => 'ไปที่เมนูลงทุน';

  @override
  String get invTaxStatusLabel => 'ประเภทภาษีเงินได้';

  @override
  String get invExportMenuTitle => 'ส่งออกพอร์ตเพื่อจัดพอร์ต / Rebalance';

  @override
  String get invExportSheetSubtitle =>
      'ส่งออกสินทรัพย์ทั้งหมดพร้อมสูตรคำนวณ Rebalance หรือคัดลอกให้ AI วิเคราะห์';

  @override
  String get invExportScopeLabel => 'ขอบเขตข้อมูล';

  @override
  String get invExportScopeAll => 'ทั้งพอร์ตรวม';

  @override
  String invExportScopeCurrent(String name) {
    return 'เฉพาะพอร์ต · $name';
  }

  @override
  String get invExportIncludeCashTitle =>
      'รวมเงินสด / FCD / เงินรอลงทุนต่างประเทศ';

  @override
  String get invExportIncludeCashDesc =>
      'เพิ่มแถว Cash (THB, FCD, Offshore) เพื่อดูสัดส่วนเงินสดเทียบพอร์ตลงทุน (ไม่ใส่เลขบัญชี)';

  @override
  String invExportPreviewAssets(int count) {
    return '$count สินทรัพย์';
  }

  @override
  String invExportPreviewCashBuckets(int count) {
    return '$count กลุ่มเงินสด';
  }

  @override
  String get invExportPreviewTotal => 'มูลค่ารวมที่จะส่งออก';

  @override
  String get invExportExcelAction =>
      'ส่งออกไฟล์ Excel พร้อมสูตร Rebalance (.xlsx)';

  @override
  String get invExportCopyAiAction => 'คัดลอกสรุปส่งให้ AI (Markdown)';

  @override
  String get invExportShareAiAction => 'แชร์ข้อความสรุป';

  @override
  String get invExportExcelSuccess => 'ส่งออกไฟล์ Excel เรียบร้อยแล้ว';

  @override
  String get invExportCopiedAi => 'คัดลอกสรุปพอร์ตพร้อมส่งให้ AI แล้ว';

  @override
  String invExportStalePriceNote(int count) {
    return 'มี $count สินทรัพย์ที่ราคายังไม่อัปเดตเกิน 7 วัน';
  }

  @override
  String get invExportEmptyNote => 'ยังไม่มีสินทรัพย์หรือยอดเงินสดให้ส่งออก';

  @override
  String get editTxSetRecurringTitle => 'ตั้งเป็นรายการประจำ (Recurring)';

  @override
  String get editTxSetRecurringSubtitle =>
      'สร้างกฎบันทึกซ้ำอัตโนมัติจากรายการนี้';

  @override
  String get editTxRecurringLinkedTitle => 'ผูกกับรายการประจำแล้ว';

  @override
  String get editTxRecurringEditRule => 'แก้ไขกฎ';

  @override
  String get editTxRecurringFrequency => 'ความถี่ (Frequency)';

  @override
  String get editTxRecurringFreqDaily => 'ทุกวัน (Daily)';

  @override
  String get editTxRecurringFreqWeekly => 'ทุกสัปดาห์ (Weekly)';

  @override
  String get editTxRecurringFreqMonthly => 'ทุกเดือน (Monthly)';

  @override
  String get editTxRecurringFreqYearly => 'ทุกปี (Yearly)';

  @override
  String get editTxRecurringDayOfMonth => 'ทุกวันที่ของเดือน';

  @override
  String editTxRecurringDayOfMonthItem(int day) {
    return 'วันที่ $day ของทุกเดือน';
  }

  @override
  String get editTxRecurringDayOfWeek => 'ทุกวันในสัปดาห์';

  @override
  String get editTxRecurringAutoPostTitle =>
      'บันทึกรายการอัตโนมัติ (Auto-post)';

  @override
  String get editTxRecurringAutoPostSubtitle =>
      'บันทึกเข้าบัญชีทันทีเมื่อถึงกำหนด';

  @override
  String editTxRecurringNextRunPreview(String date) {
    return 'รอบถัดไป: $date';
  }

  @override
  String get editTxRecurringSelectAccount =>
      'กรุณาเลือกบัญชีก่อนตั้งเป็นรายการประจำ';

  @override
  String get assetTaxDeductionLabel => 'สิทธิ์ลดหย่อนภาษี (กองทุนรวม)';

  @override
  String get assetTaxDeductionAuto => 'อัตโนมัติ (ตรวจจากชื่อกองทุน)';

  @override
  String get assetTaxDeductionNone => 'ไม่ใช่กองทุนลดหย่อนภาษี';

  @override
  String get assetTaxDeductionRmf => 'RMF (กองทุนรวมเพื่อการเลี้ยงชีพ)';

  @override
  String get assetTaxDeductionThaiEsg =>
      'ThaiESG (กองทุนรวมไทยเพื่อความยั่งยืน)';

  @override
  String get assetTaxDeductionThaiEsgx =>
      'ThaiESGX (ไทยเพื่อความยั่งยืนแบบพิเศษ)';

  @override
  String get assetTaxDeductionSsf => 'SSF (กองทุนรวมเพื่อการออม)';

  @override
  String assetTaxDeductionDetected(String label) {
    return 'ตรวจพบอัตโนมัติ: $label';
  }

  @override
  String get assetTaxDeductionDetectedNone =>
      'ตรวจพบอัตโนมัติ: กองทุนทั่วไป (ไม่ลดหย่อน)';

  @override
  String get taxDeductionsAuditTitle => 'ตรวจสอบค่าลดหย่อนและกองทุนลดหย่อนภาษี';

  @override
  String taxDeductionsAuditSubtitle(String amount, int count) {
    return 'รวมสิทธิ์ลดหย่อน $amount • กองทุนลดหย่อนภาษี $count รายการซื้อ';
  }

  @override
  String get taxDeductionsAuditEmpty =>
      'ยังไม่มีรายการลดหย่อนเพิ่มเติมในปีภาษีนี้';

  @override
  String get taxSavingFundsSectionTitle =>
      'รายการซื้อกองทุนลดหย่อนภาษีที่นำมาคำนวณ';
}
