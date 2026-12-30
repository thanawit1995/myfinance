import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_th.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('th'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In th, this message translates to:
  /// **'OURS'**
  String get appTitle;

  /// No description provided for @home.
  ///
  /// In th, this message translates to:
  /// **'หน้าแรก'**
  String get home;

  /// No description provided for @money.
  ///
  /// In th, this message translates to:
  /// **'การเงิน'**
  String get money;

  /// No description provided for @invest.
  ///
  /// In th, this message translates to:
  /// **'การลงทุน'**
  String get invest;

  /// No description provided for @plan.
  ///
  /// In th, this message translates to:
  /// **'แผนการเงิน'**
  String get plan;

  /// No description provided for @more.
  ///
  /// In th, this message translates to:
  /// **'เพิ่มเติม'**
  String get more;

  /// No description provided for @add.
  ///
  /// In th, this message translates to:
  /// **'เพิ่ม'**
  String get add;

  /// No description provided for @trade.
  ///
  /// In th, this message translates to:
  /// **'ซื้อขายหุ้น'**
  String get trade;

  /// No description provided for @dashboard.
  ///
  /// In th, this message translates to:
  /// **'ภาพรวม'**
  String get dashboard;

  /// No description provided for @transactions.
  ///
  /// In th, this message translates to:
  /// **'รายการ'**
  String get transactions;

  /// No description provided for @quickAdd.
  ///
  /// In th, this message translates to:
  /// **'บันทึกด่วน'**
  String get quickAdd;

  /// No description provided for @quickAddKeypad.
  ///
  /// In th, this message translates to:
  /// **'บันทึกด่วน'**
  String get quickAddKeypad;

  /// No description provided for @portfolio.
  ///
  /// In th, this message translates to:
  /// **'พอร์ตการลงทุน'**
  String get portfolio;

  /// No description provided for @accounts.
  ///
  /// In th, this message translates to:
  /// **'บัญชี'**
  String get accounts;

  /// No description provided for @budget.
  ///
  /// In th, this message translates to:
  /// **'งบประมาณ'**
  String get budget;

  /// No description provided for @investments.
  ///
  /// In th, this message translates to:
  /// **'การลงทุน'**
  String get investments;

  /// No description provided for @tax.
  ///
  /// In th, this message translates to:
  /// **'ภาษี'**
  String get tax;

  /// No description provided for @financialHealth.
  ///
  /// In th, this message translates to:
  /// **'สุขภาพการเงิน'**
  String get financialHealth;

  /// No description provided for @reports.
  ///
  /// In th, this message translates to:
  /// **'รายงาน'**
  String get reports;

  /// No description provided for @settings.
  ///
  /// In th, this message translates to:
  /// **'ตั้งค่า'**
  String get settings;

  /// No description provided for @language.
  ///
  /// In th, this message translates to:
  /// **'ภาษา'**
  String get language;

  /// No description provided for @thai.
  ///
  /// In th, this message translates to:
  /// **'ไทย'**
  String get thai;

  /// No description provided for @english.
  ///
  /// In th, this message translates to:
  /// **'English'**
  String get english;

  /// No description provided for @settingsTitle.
  ///
  /// In th, this message translates to:
  /// **'ตั้งค่าระบบ'**
  String get settingsTitle;

  /// No description provided for @languageAndAppearance.
  ///
  /// In th, this message translates to:
  /// **'ภาษาและรูปลักษณ์'**
  String get languageAndAppearance;

  /// No description provided for @themeMode.
  ///
  /// In th, this message translates to:
  /// **'ธีมสีหน้าจอ'**
  String get themeMode;

  /// No description provided for @themeLight.
  ///
  /// In th, this message translates to:
  /// **'สว่าง'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In th, this message translates to:
  /// **'มืด'**
  String get themeDark;

  /// No description provided for @themeSystem.
  ///
  /// In th, this message translates to:
  /// **'ตามระบบ'**
  String get themeSystem;

  /// No description provided for @themeStyle.
  ///
  /// In th, this message translates to:
  /// **'สไตล์ดีไซน์'**
  String get themeStyle;

  /// No description provided for @themeStyleVault.
  ///
  /// In th, this message translates to:
  /// **'VAULT (Quiet Luxury)'**
  String get themeStyleVault;

  /// No description provided for @themeStyleLumi.
  ///
  /// In th, this message translates to:
  /// **'Lumi (Sunny Bloom พาสเทล)'**
  String get themeStyleLumi;

  /// No description provided for @security.
  ///
  /// In th, this message translates to:
  /// **'ความปลอดภัยและรหัส PIN'**
  String get security;

  /// No description provided for @pinProtection.
  ///
  /// In th, this message translates to:
  /// **'ระบบล็อก PIN'**
  String get pinProtection;

  /// No description provided for @pinLockToggle.
  ///
  /// In th, this message translates to:
  /// **'ล็อกแอปด้วยรหัส PIN'**
  String get pinLockToggle;

  /// No description provided for @pinLockSubtitle.
  ///
  /// In th, this message translates to:
  /// **'ต้องใส่รหัส PIN หรือสแกนลายนิ้วมือเพื่อเข้าใช้งาน'**
  String get pinLockSubtitle;

  /// No description provided for @pinDisabled.
  ///
  /// In th, this message translates to:
  /// **'ปิดใช้งาน (เข้าแอปได้ทันทีโดยไม่ต้องใส่รหัส)'**
  String get pinDisabled;

  /// No description provided for @pinCode.
  ///
  /// In th, this message translates to:
  /// **'รหัสผ่าน PIN 6 หลัก'**
  String get pinCode;

  /// No description provided for @pinConfigured.
  ///
  /// In th, this message translates to:
  /// **'ตั้งรหัส PIN เรียบร้อยแล้ว'**
  String get pinConfigured;

  /// No description provided for @pinNotConfigured.
  ///
  /// In th, this message translates to:
  /// **'ยังไม่ได้ตั้งรหัส PIN'**
  String get pinNotConfigured;

  /// No description provided for @changePin.
  ///
  /// In th, this message translates to:
  /// **'เปลี่ยน PIN'**
  String get changePin;

  /// No description provided for @setupPin.
  ///
  /// In th, this message translates to:
  /// **'ตั้งค่า PIN'**
  String get setupPin;

  /// No description provided for @sessionTimeout.
  ///
  /// In th, this message translates to:
  /// **'ระยะเวลาจำสถานะปลดล็อก'**
  String get sessionTimeout;

  /// No description provided for @biometrics.
  ///
  /// In th, this message translates to:
  /// **'สแกนลายนิ้วมือ / ใบหน้า'**
  String get biometrics;

  /// No description provided for @biometricsSubtitle.
  ///
  /// In th, this message translates to:
  /// **'ใช้ลายนิ้วมือปลดล็อกควบคู่กับ PIN'**
  String get biometricsSubtitle;

  /// No description provided for @biometricsNotSupported.
  ///
  /// In th, this message translates to:
  /// **'อุปกรณ์นี้ไม่รองรับเซนเซอร์สแกนลายนิ้วมือ'**
  String get biometricsNotSupported;

  /// No description provided for @backup.
  ///
  /// In th, this message translates to:
  /// **'การสำรองข้อมูล'**
  String get backup;

  /// No description provided for @personalCloudBackup.
  ///
  /// In th, this message translates to:
  /// **'สำรองและกู้คืนข้อมูล'**
  String get personalCloudBackup;

  /// No description provided for @backupToJson.
  ///
  /// In th, this message translates to:
  /// **'สำรองข้อมูล JSON'**
  String get backupToJson;

  /// No description provided for @backupToJsonSubtitle.
  ///
  /// In th, this message translates to:
  /// **'สร้างไฟล์สำรองข้อมูลส่วนบุคคล นำไปเซฟลง Google Drive หรือเครื่องได้ทันที'**
  String get backupToJsonSubtitle;

  /// No description provided for @restoreFromJson.
  ///
  /// In th, this message translates to:
  /// **'กู้คืนข้อมูลสำรอง'**
  String get restoreFromJson;

  /// No description provided for @restoreFromJsonSubtitle.
  ///
  /// In th, this message translates to:
  /// **'เลือกไฟล์สำรองข้อมูล (.json) เพื่อนำเข้าและกู้คืน'**
  String get restoreFromJsonSubtitle;

  /// No description provided for @exportRawDb.
  ///
  /// In th, this message translates to:
  /// **'ส่งออกไฟล์ฐานข้อมูล (.db)'**
  String get exportRawDb;

  /// No description provided for @exportRawDbSubtitle.
  ///
  /// In th, this message translates to:
  /// **'สำรองไฟล์ SQLite เก็บไว้ในเครื่องหรือแชร์ออก'**
  String get exportRawDbSubtitle;

  /// No description provided for @exportDatabase.
  ///
  /// In th, this message translates to:
  /// **'ส่งออกสำเนาฐานข้อมูล (.db)'**
  String get exportDatabase;

  /// No description provided for @trashBin.
  ///
  /// In th, this message translates to:
  /// **'ถังขยะกู้คืนข้อมูล'**
  String get trashBin;

  /// No description provided for @trashBinSubtitle.
  ///
  /// In th, this message translates to:
  /// **'ดูรายการหรือบัญชีที่ถูกลบ กู้คืน หรือลบถาวร (30 วัน)'**
  String get trashBinSubtitle;

  /// No description provided for @recurringTransactions.
  ///
  /// In th, this message translates to:
  /// **'รายการประจำอัตโนมัติ'**
  String get recurringTransactions;

  /// No description provided for @recurringRulesDesc.
  ///
  /// In th, this message translates to:
  /// **'ตั้งกฎสร้างรายการประจำอัตโนมัติ และดูพยากรณ์เงิน 30 วัน'**
  String get recurringRulesDesc;

  /// No description provided for @taxAndRemittance.
  ///
  /// In th, this message translates to:
  /// **'ภาษีและการเงินต่างประเทศ'**
  String get taxAndRemittance;

  /// No description provided for @taxPlanning.
  ///
  /// In th, this message translates to:
  /// **'วางแผนภาษี (ภ.ง.ด. 90/91)'**
  String get taxPlanning;

  /// No description provided for @taxPlanningDesc.
  ///
  /// In th, this message translates to:
  /// **'คำนวณภาษีขั้นบันได, หักค่าใช้จ่าย, ลดหย่อน, เปรียบเทียบปันผล'**
  String get taxPlanningDesc;

  /// No description provided for @foreignRemittance.
  ///
  /// In th, this message translates to:
  /// **'ติดตามเงินได้ต่างประเทศนำเข้าไทย'**
  String get foreignRemittance;

  /// No description provided for @foreignRemittanceDesc.
  ///
  /// In th, this message translates to:
  /// **'เกณฑ์ 180 วัน, ป.161/2566, ป.162/2566 เงินต้น/กำไร'**
  String get foreignRemittanceDesc;

  /// No description provided for @financialPlanning.
  ///
  /// In th, this message translates to:
  /// **'การวางแผนการเงินและระบบอัตโนมัติ'**
  String get financialPlanning;

  /// No description provided for @financialHealthDesc.
  ///
  /// In th, this message translates to:
  /// **'ประเมิน 8 ตัวชี้วัด, Run-rate สิ้นเดือน/สิ้นปี และคำแนะนำ'**
  String get financialHealthDesc;

  /// No description provided for @liabilitiesInsurance.
  ///
  /// In th, this message translates to:
  /// **'ทะเบียนหนี้สินและประกันภัย'**
  String get liabilitiesInsurance;

  /// No description provided for @liabilitiesInsuranceDesc.
  ///
  /// In th, this message translates to:
  /// **'จัดการภาระหนี้สิน ดอกเบี้ย และความคุ้มครองประกันภัย'**
  String get liabilitiesInsuranceDesc;

  /// No description provided for @categoriesManage.
  ///
  /// In th, this message translates to:
  /// **'จัดการหมวดหมู่'**
  String get categoriesManage;

  /// No description provided for @categoriesManageDesc.
  ///
  /// In th, this message translates to:
  /// **'สร้างหมวดหมู่ใหม่ กำหนดไอคอน และจัดหมวดหมู่'**
  String get categoriesManageDesc;

  /// No description provided for @financialReports.
  ///
  /// In th, this message translates to:
  /// **'รายงานทางการเงิน'**
  String get financialReports;

  /// No description provided for @financialReportsDesc.
  ///
  /// In th, this message translates to:
  /// **'สรุปรายเดือน/ปี, งบกระแสเงินสด, งบดุล, พอร์ต, ส่งออก Excel & PDF'**
  String get financialReportsDesc;

  /// No description provided for @cloudSyncTitle.
  ///
  /// In th, this message translates to:
  /// **'คลาวด์และนำเข้าข้อมูล'**
  String get cloudSyncTitle;

  /// No description provided for @googleDriveSync.
  ///
  /// In th, this message translates to:
  /// **'ซิงค์ข้อมูล Google Drive'**
  String get googleDriveSync;

  /// No description provided for @googleDriveSyncSubtitle.
  ///
  /// In th, this message translates to:
  /// **'สำรองและซิงค์ข้อมูลผ่าน Google Drive ส่วนตัวของคุณ ปลอดภัย 100%'**
  String get googleDriveSyncSubtitle;

  /// No description provided for @expense.
  ///
  /// In th, this message translates to:
  /// **'รายจ่าย'**
  String get expense;

  /// No description provided for @income.
  ///
  /// In th, this message translates to:
  /// **'รายรับ'**
  String get income;

  /// No description provided for @transfer.
  ///
  /// In th, this message translates to:
  /// **'โอนเงิน'**
  String get transfer;

  /// No description provided for @fromAccount.
  ///
  /// In th, this message translates to:
  /// **'จากบัญชี'**
  String get fromAccount;

  /// No description provided for @toAccount.
  ///
  /// In th, this message translates to:
  /// **'ไปยังบัญชี'**
  String get toAccount;

  /// No description provided for @selectAccount.
  ///
  /// In th, this message translates to:
  /// **'เลือกบัญชี'**
  String get selectAccount;

  /// No description provided for @category.
  ///
  /// In th, this message translates to:
  /// **'หมวดหมู่'**
  String get category;

  /// No description provided for @amount.
  ///
  /// In th, this message translates to:
  /// **'จำนวนเงิน'**
  String get amount;

  /// No description provided for @note.
  ///
  /// In th, this message translates to:
  /// **'บันทึกช่วยจำ'**
  String get note;

  /// No description provided for @save.
  ///
  /// In th, this message translates to:
  /// **'บันทึก'**
  String get save;

  /// No description provided for @duplicateLast.
  ///
  /// In th, this message translates to:
  /// **'ทำซ้ำล่าสุด'**
  String get duplicateLast;

  /// No description provided for @usdAmountDestination.
  ///
  /// In th, this message translates to:
  /// **'ยอดเงินปลายทาง (USD)'**
  String get usdAmountDestination;

  /// No description provided for @remainingBudget.
  ///
  /// In th, this message translates to:
  /// **'เงินที่ใช้ได้เหลือเดือนนี้'**
  String get remainingBudget;

  /// No description provided for @netWorth.
  ///
  /// In th, this message translates to:
  /// **'สินทรัพย์สุทธิ'**
  String get netWorth;

  /// No description provided for @monthlyIncome.
  ///
  /// In th, this message translates to:
  /// **'รายรับเดือนนี้'**
  String get monthlyIncome;

  /// No description provided for @netSavings.
  ///
  /// In th, this message translates to:
  /// **'เงินออมสุทธิ'**
  String get netSavings;

  /// No description provided for @spendingByCategory.
  ///
  /// In th, this message translates to:
  /// **'สัดส่วนรายจ่ายเดือนนี้'**
  String get spendingByCategory;

  /// No description provided for @incomeExpenseTrends.
  ///
  /// In th, this message translates to:
  /// **'แนวโน้มรายรับ-รายจ่าย (6 เดือน)'**
  String get incomeExpenseTrends;

  /// No description provided for @availableToSpend.
  ///
  /// In th, this message translates to:
  /// **'เงินที่ใช้ได้ในเดือนนี้'**
  String get availableToSpend;

  /// No description provided for @budgetRemaining.
  ///
  /// In th, this message translates to:
  /// **'ของงบประมาณเดือนนี้'**
  String get budgetRemaining;

  /// No description provided for @viewAll.
  ///
  /// In th, this message translates to:
  /// **'ดูทั้งหมด'**
  String get viewAll;

  /// No description provided for @recentActivity.
  ///
  /// In th, this message translates to:
  /// **'บันทึกรายการล่าสุด'**
  String get recentActivity;

  /// No description provided for @holdings.
  ///
  /// In th, this message translates to:
  /// **'สินทรัพย์ที่ถือครอง'**
  String get holdings;

  /// No description provided for @realizedPnl.
  ///
  /// In th, this message translates to:
  /// **'กำไรที่รับรู้แล้ว'**
  String get realizedPnl;

  /// No description provided for @history.
  ///
  /// In th, this message translates to:
  /// **'ประวัติการซื้อ-ขาย'**
  String get history;

  /// No description provided for @projects.
  ///
  /// In th, this message translates to:
  /// **'โครงการ'**
  String get projects;

  /// No description provided for @cashAndBank.
  ///
  /// In th, this message translates to:
  /// **'เงินสดและธนาคาร'**
  String get cashAndBank;

  /// No description provided for @creditCards.
  ///
  /// In th, this message translates to:
  /// **'บัตรเครดิต'**
  String get creditCards;

  /// No description provided for @foreignCurrency.
  ///
  /// In th, this message translates to:
  /// **'สกุลเงินต่างประเทศ'**
  String get foreignCurrency;

  /// No description provided for @morningGreeting.
  ///
  /// In th, this message translates to:
  /// **'สวัสดีตอนเช้า ☀️'**
  String get morningGreeting;

  /// No description provided for @afternoonGreeting.
  ///
  /// In th, this message translates to:
  /// **'สวัสดีตอนบ่าย 🌤️'**
  String get afternoonGreeting;

  /// No description provided for @eveningGreeting.
  ///
  /// In th, this message translates to:
  /// **'สวัสดีตอนเย็น 🌙'**
  String get eveningGreeting;

  /// No description provided for @addExpense.
  ///
  /// In th, this message translates to:
  /// **'+ บันทึกรายจ่าย'**
  String get addExpense;

  /// No description provided for @addIncome.
  ///
  /// In th, this message translates to:
  /// **'+ บันทึกรายรับ'**
  String get addIncome;

  /// No description provided for @monthlyOverview.
  ///
  /// In th, this message translates to:
  /// **'ภาพรวมประจำเดือน'**
  String get monthlyOverview;

  /// No description provided for @availableBalance.
  ///
  /// In th, this message translates to:
  /// **'ยอดเงินคงเหลือ'**
  String get availableBalance;

  /// No description provided for @creditCardDebt.
  ///
  /// In th, this message translates to:
  /// **'หนี้บัตรเครดิต'**
  String get creditCardDebt;

  /// No description provided for @currentBillingCycle.
  ///
  /// In th, this message translates to:
  /// **'รอบบิลปัจจุบัน'**
  String get currentBillingCycle;

  /// No description provided for @billedCycle.
  ///
  /// In th, this message translates to:
  /// **'ยอดเรียกเก็บแล้ว'**
  String get billedCycle;

  /// No description provided for @cancel.
  ///
  /// In th, this message translates to:
  /// **'ยกเลิก'**
  String get cancel;

  /// No description provided for @confirm.
  ///
  /// In th, this message translates to:
  /// **'ยืนยัน'**
  String get confirm;

  /// No description provided for @close.
  ///
  /// In th, this message translates to:
  /// **'ปิด'**
  String get close;

  /// No description provided for @delete.
  ///
  /// In th, this message translates to:
  /// **'ลบ'**
  String get delete;

  /// No description provided for @edit.
  ///
  /// In th, this message translates to:
  /// **'แก้ไข'**
  String get edit;

  /// No description provided for @success.
  ///
  /// In th, this message translates to:
  /// **'สำเร็จ'**
  String get success;

  /// No description provided for @error.
  ///
  /// In th, this message translates to:
  /// **'เกิดข้อผิดพลาด'**
  String get error;

  /// No description provided for @confirmRestoreTitle.
  ///
  /// In th, this message translates to:
  /// **'ยืนยันการกู้คืนข้อมูล'**
  String get confirmRestoreTitle;

  /// No description provided for @confirmRestoreContent.
  ///
  /// In th, this message translates to:
  /// **'การกู้คืนข้อมูลจะนำเข้ารายการและบัญชีจากไฟล์สำรองข้อมูล (.json) และอัปเดตลงในฐานข้อมูลเครื่องนี้ ต้องการดำเนินการต่อหรือไม่?'**
  String get confirmRestoreContent;

  /// No description provided for @restoreSuccess.
  ///
  /// In th, this message translates to:
  /// **'กู้คืนข้อมูลสำเร็จ: {accounts} บัญชี, {transactions} รายการ'**
  String restoreSuccess(int accounts, int transactions);

  /// No description provided for @exportSuccess.
  ///
  /// In th, this message translates to:
  /// **'ดาวน์โหลด / ส่งออกไฟล์สำรองข้อมูลสำเร็จ สามารถบันทึกลง Google Drive ของคุณได้เลย'**
  String get exportSuccess;

  /// No description provided for @appVersionFooter.
  ///
  /// In th, this message translates to:
  /// **'OURS v2.0.0\nOur money, our journey.'**
  String get appVersionFooter;

  /// No description provided for @masterBudget.
  ///
  /// In th, this message translates to:
  /// **'MASTER BUDGET'**
  String get masterBudget;

  /// No description provided for @availableToSpendLumi.
  ///
  /// In th, this message translates to:
  /// **'เงินที่ใช้ได้ในเดือนนี้'**
  String get availableToSpendLumi;

  /// No description provided for @availableToSpendVault.
  ///
  /// In th, this message translates to:
  /// **'เหลือให้ใช้ได้'**
  String get availableToSpendVault;

  /// No description provided for @daysRemainingInCycle.
  ///
  /// In th, this message translates to:
  /// **'{days} วันที่เหลือในรอบเดือน'**
  String daysRemainingInCycle(int days);

  /// No description provided for @fromBudget.
  ///
  /// In th, this message translates to:
  /// **'จากงบ {amount}'**
  String fromBudget(String amount);

  /// No description provided for @ofTotalMonthlyBudget.
  ///
  /// In th, this message translates to:
  /// **'เหลือ {percent}% ของงบประมาณรวมทั้งเดือน'**
  String ofTotalMonthlyBudget(int percent);

  /// No description provided for @usedSoFar.
  ///
  /// In th, this message translates to:
  /// **'ใช้ไปแล้ว'**
  String get usedSoFar;

  /// No description provided for @fromTotalBudget.
  ///
  /// In th, this message translates to:
  /// **'จากงบรวม'**
  String get fromTotalBudget;

  /// No description provided for @spendingProgress.
  ///
  /// In th, this message translates to:
  /// **'ความคืบหน้าการใช้เงิน'**
  String get spendingProgress;

  /// No description provided for @percentUsed.
  ///
  /// In th, this message translates to:
  /// **'ใช้ไป {percent}%'**
  String percentUsed(int percent);

  /// No description provided for @noBudgetSet.
  ///
  /// In th, this message translates to:
  /// **'ยังไม่ได้ตั้งงบประมาณเดือนนี้'**
  String get noBudgetSet;

  /// No description provided for @setBudgetAction.
  ///
  /// In th, this message translates to:
  /// **'ตั้งงบประมาณ'**
  String get setBudgetAction;

  /// No description provided for @financialOverview.
  ///
  /// In th, this message translates to:
  /// **'ภาพรวมสถานะการเงิน'**
  String get financialOverview;

  /// No description provided for @viewMonthlyReport.
  ///
  /// In th, this message translates to:
  /// **'ดูรายงานรายเดือน'**
  String get viewMonthlyReport;

  /// No description provided for @netWorthDesc.
  ///
  /// In th, this message translates to:
  /// **'ความมั่งคั่งสุทธิ (สินทรัพย์ - หนี้สิน)'**
  String get netWorthDesc;

  /// No description provided for @monthIncome.
  ///
  /// In th, this message translates to:
  /// **'รายรับ'**
  String get monthIncome;

  /// No description provided for @monthExpense.
  ///
  /// In th, this message translates to:
  /// **'รายจ่าย'**
  String get monthExpense;

  /// No description provided for @cashFlow.
  ///
  /// In th, this message translates to:
  /// **'กระแสเงินสด'**
  String get cashFlow;

  /// No description provided for @creditCardSummary.
  ///
  /// In th, this message translates to:
  /// **'บัตรเครดิต'**
  String get creditCardSummary;

  /// No description provided for @creditCardNoDebt.
  ///
  /// In th, this message translates to:
  /// **'ไม่มีหนี้ค้างชำระ ยอดเยี่ยมมาก! 🎉'**
  String get creditCardNoDebt;

  /// No description provided for @creditCardPending.
  ///
  /// In th, this message translates to:
  /// **'ยอดรอเรียกเก็บรอบบิลปัจจุบัน'**
  String get creditCardPending;

  /// No description provided for @noTransactionsThisMonth.
  ///
  /// In th, this message translates to:
  /// **'ยังไม่มีรายการในเดือนนี้'**
  String get noTransactionsThisMonth;

  /// No description provided for @noTransactionsDesc.
  ///
  /// In th, this message translates to:
  /// **'เริ่มจดบันทึกรายรับหรือรายจ่ายรายการแรกเพื่อติดตามการเงินของคุณ'**
  String get noTransactionsDesc;

  /// No description provided for @addFirstTransaction.
  ///
  /// In th, this message translates to:
  /// **'เพิ่มรายการแรก'**
  String get addFirstTransaction;

  /// No description provided for @searchTransactions.
  ///
  /// In th, this message translates to:
  /// **'ค้นหาธุรกรรม'**
  String get searchTransactions;

  /// No description provided for @settingsAndSecurity.
  ///
  /// In th, this message translates to:
  /// **'การตั้งค่าและระบบความปลอดภัย'**
  String get settingsAndSecurity;

  /// No description provided for @savingsRateStatus.
  ///
  /// In th, this message translates to:
  /// **'อัตราการออมเดือนนี้อยู่ที่ {percent}%'**
  String savingsRateStatus(int percent);

  /// No description provided for @creditCardDueWarning.
  ///
  /// In th, this message translates to:
  /// **'บัตรเครดิตจะตัดรอบในอีกไม่กี่วัน ยอดรอตัด {amount}'**
  String creditCardDueWarning(String amount);

  /// No description provided for @budgetLowWarning.
  ///
  /// In th, this message translates to:
  /// **'งบประมาณเดือนนี้เหลือต่ำกว่า 20% แล้ว โปรดระมัดระวังการใช้จ่าย'**
  String get budgetLowWarning;

  /// No description provided for @dailySpendRecommendation.
  ///
  /// In th, this message translates to:
  /// **'ใช้เงินได้เฉลี่ยวันละ {amount} จนถึงสิ้นเดือน'**
  String dailySpendRecommendation(String amount);

  /// No description provided for @budgetAndProjects.
  ///
  /// In th, this message translates to:
  /// **'งบประมาณและโครงการ'**
  String get budgetAndProjects;

  /// No description provided for @budgetTab.
  ///
  /// In th, this message translates to:
  /// **'งบประมาณ'**
  String get budgetTab;

  /// No description provided for @manageCategories.
  ///
  /// In th, this message translates to:
  /// **'จัดการหมวดหมู่'**
  String get manageCategories;

  /// No description provided for @expenseCategories.
  ///
  /// In th, this message translates to:
  /// **'หมวดหมู่รายจ่าย'**
  String get expenseCategories;

  /// No description provided for @incomeCategories.
  ///
  /// In th, this message translates to:
  /// **'หมวดหมู่รายรับ'**
  String get incomeCategories;

  /// No description provided for @addNewCategory.
  ///
  /// In th, this message translates to:
  /// **'เพิ่มหมวดหมู่ใหม่'**
  String get addNewCategory;

  /// No description provided for @editCategory.
  ///
  /// In th, this message translates to:
  /// **'แก้ไขหมวดหมู่'**
  String get editCategory;

  /// No description provided for @hideCategory.
  ///
  /// In th, this message translates to:
  /// **'ซ่อนหมวดหมู่'**
  String get hideCategory;

  /// No description provided for @restoreCategory.
  ///
  /// In th, this message translates to:
  /// **'กู้คืน'**
  String get restoreCategory;

  /// No description provided for @defaultBadge.
  ///
  /// In th, this message translates to:
  /// **'ค่าเริ่มต้น'**
  String get defaultBadge;

  /// No description provided for @monthlyBudgetTab.
  ///
  /// In th, this message translates to:
  /// **'งบประมาณรายเดือน'**
  String get monthlyBudgetTab;

  /// No description provided for @specialProjectsTab.
  ///
  /// In th, this message translates to:
  /// **'โครงการพิเศษ'**
  String get specialProjectsTab;

  /// No description provided for @summaryBudgetNonRollover.
  ///
  /// In th, this message translates to:
  /// **'สรุปงบประมาณรวมเดือนนี้ 🌸'**
  String get summaryBudgetNonRollover;

  /// No description provided for @budgetByCategory.
  ///
  /// In th, this message translates to:
  /// **'งบประมาณแยกตามหมวดหมู่'**
  String get budgetByCategory;

  /// No description provided for @tapItemToEdit.
  ///
  /// In th, this message translates to:
  /// **'แตะรายการเพื่อแก้ไข'**
  String get tapItemToEdit;

  /// No description provided for @budgetStatusNormal.
  ///
  /// In th, this message translates to:
  /// **'ปกติ'**
  String get budgetStatusNormal;

  /// No description provided for @budgetStatusExceeded.
  ///
  /// In th, this message translates to:
  /// **'เกินงบแล้ว!'**
  String get budgetStatusExceeded;

  /// No description provided for @budgetStatusWarning.
  ///
  /// In th, this message translates to:
  /// **'ใกล้เต็มงบ (≥ 80%)'**
  String get budgetStatusWarning;

  /// No description provided for @deleteBudget.
  ///
  /// In th, this message translates to:
  /// **'ลบงบประมาณ'**
  String get deleteBudget;

  /// No description provided for @confirmDeleteBudget.
  ///
  /// In th, this message translates to:
  /// **'ยืนยันลบงบประมาณ'**
  String get confirmDeleteBudget;

  /// No description provided for @leftBudget.
  ///
  /// In th, this message translates to:
  /// **'เหลือ'**
  String get leftBudget;

  /// No description provided for @totalBudgetLabel.
  ///
  /// In th, this message translates to:
  /// **'งบรวม'**
  String get totalBudgetLabel;

  /// No description provided for @spentLabel.
  ///
  /// In th, this message translates to:
  /// **'ใช้ไป'**
  String get spentLabel;

  /// No description provided for @budgetLabel.
  ///
  /// In th, this message translates to:
  /// **'งบ'**
  String get budgetLabel;

  /// No description provided for @tagline.
  ///
  /// In th, this message translates to:
  /// **'Our money, our journey.'**
  String get tagline;

  /// No description provided for @importInvestSuccessTitle.
  ///
  /// In th, this message translates to:
  /// **'นำเข้าหุ้นสำเร็จ!'**
  String get importInvestSuccessTitle;

  /// No description provided for @importInvestSuccessLot.
  ///
  /// In th, this message translates to:
  /// **'นำเข้าสำเร็จ: {count} lot'**
  String importInvestSuccessLot(int count);

  /// No description provided for @importInvestDuplicateSkipped.
  ///
  /// In th, this message translates to:
  /// **'ข้าม lot ซ้ำ: {count}'**
  String importInvestDuplicateSkipped(int count);

  /// No description provided for @syncMarketPrices.
  ///
  /// In th, this message translates to:
  /// **'ซิงก์ราคาล่าสุด'**
  String get syncMarketPrices;

  /// No description provided for @syncingMarketPrices.
  ///
  /// In th, this message translates to:
  /// **'กำลังซิงก์ราคาตลาด...'**
  String get syncingMarketPrices;

  /// No description provided for @fetchCurrentPricesAuto.
  ///
  /// In th, this message translates to:
  /// **'ดึงราคาปัจจุบันอัตโนมัติ'**
  String get fetchCurrentPricesAuto;

  /// No description provided for @priceSyncSummaryTitle.
  ///
  /// In th, this message translates to:
  /// **'สรุปผลการซิงก์ราคาตลาด'**
  String get priceSyncSummaryTitle;

  /// No description provided for @priceSyncFxRateLabel.
  ///
  /// In th, this message translates to:
  /// **'อัตราแลกเปลี่ยน USD/THB ล่าสุด'**
  String get priceSyncFxRateLabel;

  /// No description provided for @priceSyncUpdatedCount.
  ///
  /// In th, this message translates to:
  /// **'อัปเดตสำเร็จ {count} รายการ'**
  String priceSyncUpdatedCount(int count);

  /// No description provided for @priceSyncSkippedCount.
  ///
  /// In th, this message translates to:
  /// **'ข้าม {count} รายการ'**
  String priceSyncSkippedCount(int count);

  /// No description provided for @priceSyncFailedCount.
  ///
  /// In th, this message translates to:
  /// **'ดึงไม่สำเร็จ {count} รายการ'**
  String priceSyncFailedCount(int count);

  /// No description provided for @priceSyncStatusUpdated.
  ///
  /// In th, this message translates to:
  /// **'อัปเดตแล้ว'**
  String get priceSyncStatusUpdated;

  /// No description provided for @priceSyncStatusSkipped.
  ///
  /// In th, this message translates to:
  /// **'ข้าม'**
  String get priceSyncStatusSkipped;

  /// No description provided for @priceSyncStatusFailed.
  ///
  /// In th, this message translates to:
  /// **'ไม่สำเร็จ'**
  String get priceSyncStatusFailed;

  /// No description provided for @priceSyncReasonBondManual.
  ///
  /// In th, this message translates to:
  /// **'พันธบัตร/หุ้นกู้ (คงราคาหน้าตั๋ว)'**
  String get priceSyncReasonBondManual;

  /// No description provided for @priceSyncReasonManualMode.
  ///
  /// In th, this message translates to:
  /// **'ตั้งค่าเป็นกรอกมือ'**
  String get priceSyncReasonManualMode;

  /// No description provided for @priceSyncReasonWebProxyNeeded.
  ///
  /// In th, this message translates to:
  /// **'บน Web App ต้องติดตั้งตัวกลาง Supabase Edge Function ก่อนจึงจะดึงราคาหุ้นได้'**
  String get priceSyncReasonWebProxyNeeded;

  /// No description provided for @priceSyncReasonFetchError.
  ///
  /// In th, this message translates to:
  /// **'ไม่สามารถเชื่อมต่อแหล่งข้อมูลได้ชั่วคราว'**
  String get priceSyncReasonFetchError;

  /// No description provided for @priceSyncReasonGpfManual.
  ///
  /// In th, this message translates to:
  /// **'กบข. (GPF) ไม่มีระบบดึงราคาอัตโนมัติ (กรอกมือได้)'**
  String get priceSyncReasonGpfManual;

  /// No description provided for @priceSyncReasonFundNotFound.
  ///
  /// In th, this message translates to:
  /// **'ไม่พบชื่อย่อกองทุนนี้ในฐานข้อมูล (ลองระบุชื่อย่อใหม่ในช่องรหัสอ้างอิงเสริม)'**
  String get priceSyncReasonFundNotFound;

  /// No description provided for @priceSyncReasonWebProxyUpdateNeeded.
  ///
  /// In th, this message translates to:
  /// **'กรุณาอัปเดตโค้ด Supabase Edge Function (market-price-proxy) เป็นเวอร์ชันล่าสุดเพื่อดึงกองทุนรวมไทยบน Web App'**
  String get priceSyncReasonWebProxyUpdateNeeded;

  /// No description provided for @priceSyncSectionTitle.
  ///
  /// In th, this message translates to:
  /// **'การซิงก์ราคาอัตโนมัติ (Price Sync)'**
  String get priceSyncSectionTitle;

  /// No description provided for @priceSyncModeLabel.
  ///
  /// In th, this message translates to:
  /// **'แหล่งดึงราคา'**
  String get priceSyncModeLabel;

  /// No description provided for @priceSyncSymbolLabel.
  ///
  /// In th, this message translates to:
  /// **'รหัสอ้างอิงเสริม (ไม่บังคับ)'**
  String get priceSyncSymbolLabel;

  /// No description provided for @priceSyncSymbolHint.
  ///
  /// In th, this message translates to:
  /// **'เช่น NVDA, PTT.BK, K-SET50, KF-QUALITYSSF, BTCUSDT'**
  String get priceSyncSymbolHint;

  /// No description provided for @priceSyncModeAuto.
  ///
  /// In th, this message translates to:
  /// **'อัตโนมัติ (แนะนำ)'**
  String get priceSyncModeAuto;

  /// No description provided for @priceSyncModeYahoo.
  ///
  /// In th, this message translates to:
  /// **'Yahoo Finance (หุ้น/ETF)'**
  String get priceSyncModeYahoo;

  /// No description provided for @priceSyncModeThaiMutualFund.
  ///
  /// In th, this message translates to:
  /// **'กองทุนรวมไทย (NAV)'**
  String get priceSyncModeThaiMutualFund;

  /// No description provided for @priceSyncModeGoldSpotUsd.
  ///
  /// In th, this message translates to:
  /// **'ทองคำโลก 99.99% (USD/oz)'**
  String get priceSyncModeGoldSpotUsd;

  /// No description provided for @priceSyncModeGoldTh965.
  ///
  /// In th, this message translates to:
  /// **'ทองคำแท่งไทย 96.5% (บาทละ)'**
  String get priceSyncModeGoldTh965;

  /// No description provided for @priceSyncModeBinance.
  ///
  /// In th, this message translates to:
  /// **'Binance (คริปโต USDT)'**
  String get priceSyncModeBinance;

  /// No description provided for @priceSyncModeManual.
  ///
  /// In th, this message translates to:
  /// **'ไม่ซิงก์ (กรอกมือเท่านั้น)'**
  String get priceSyncModeManual;

  /// No description provided for @priceSyncFxFetchFailed.
  ///
  /// In th, this message translates to:
  /// **'ไม่สามารถดึงอัตราแลกเปลี่ยนได้ ใช้ค่าเดิม'**
  String get priceSyncFxFetchFailed;

  /// No description provided for @priceSyncNoAssets.
  ///
  /// In th, this message translates to:
  /// **'ยังไม่มีสินทรัพย์ให้ซิงก์ราคา'**
  String get priceSyncNoAssets;

  /// No description provided for @priceSyncAppliedToForm.
  ///
  /// In th, this message translates to:
  /// **'เติมราคาตลาดลงฟอร์มแล้ว {count} รายการ (ตรวจทานก่อนกดบันทึก)'**
  String priceSyncAppliedToForm(int count);

  /// No description provided for @priceSyncClose.
  ///
  /// In th, this message translates to:
  /// **'ปิด'**
  String get priceSyncClose;

  /// No description provided for @priceSyncCancel.
  ///
  /// In th, this message translates to:
  /// **'ยกเลิก'**
  String get priceSyncCancel;

  /// No description provided for @priceSyncSaveAll.
  ///
  /// In th, this message translates to:
  /// **'บันทึกราคา ({count} รายการ)'**
  String priceSyncSaveAll(int count);

  /// No description provided for @priceSyncSaveFxOnly.
  ///
  /// In th, this message translates to:
  /// **'บันทึกอัตราแลกเปลี่ยน'**
  String get priceSyncSaveFxOnly;

  /// No description provided for @priceSyncSaving.
  ///
  /// In th, this message translates to:
  /// **'กำลังบันทึก...'**
  String get priceSyncSaving;

  /// No description provided for @priceSyncSavedSuccess.
  ///
  /// In th, this message translates to:
  /// **'บันทึกราคาตลาดล่าสุดเรียบร้อยแล้ว ({count} รายการ)'**
  String priceSyncSavedSuccess(int count);

  /// No description provided for @priceSyncPreviewHint.
  ///
  /// In th, this message translates to:
  /// **'ตรวจสอบราคาก่อนกดบันทึก (ยังไม่กระทบข้อมูลจนกว่าจะกดบันทึก)'**
  String get priceSyncPreviewHint;

  /// No description provided for @portfolioValueShort.
  ///
  /// In th, this message translates to:
  /// **'มูลค่าพอร์ตรวม'**
  String get portfolioValueShort;

  /// No description provided for @portfolioCostShort.
  ///
  /// In th, this message translates to:
  /// **'ต้นทุน'**
  String get portfolioCostShort;

  /// No description provided for @portfolioPricePnlShort.
  ///
  /// In th, this message translates to:
  /// **'กำไรราคา'**
  String get portfolioPricePnlShort;

  /// No description provided for @portfolioFxPnlShort.
  ///
  /// In th, this message translates to:
  /// **'กำไรค่าเงิน'**
  String get portfolioFxPnlShort;

  /// No description provided for @portfolioAllocationShort.
  ///
  /// In th, this message translates to:
  /// **'สัดส่วนสินทรัพย์'**
  String get portfolioAllocationShort;

  /// No description provided for @portfolioGroupAllocationShort.
  ///
  /// In th, this message translates to:
  /// **'สัดส่วนตามพอร์ต'**
  String get portfolioGroupAllocationShort;

  /// No description provided for @recordDividendInterest.
  ///
  /// In th, this message translates to:
  /// **'บันทึกเงินปันผล / ดอกเบี้ย'**
  String get recordDividendInterest;

  /// No description provided for @summaryTitle.
  ///
  /// In th, this message translates to:
  /// **'สรุปภาพรวม'**
  String get summaryTitle;

  /// No description provided for @summaryHeaderVault.
  ///
  /// In th, this message translates to:
  /// **'FINANCIAL SUMMARY'**
  String get summaryHeaderVault;

  /// No description provided for @summaryFinancialOverview.
  ///
  /// In th, this message translates to:
  /// **'สรุปภาพรวมการเงิน'**
  String get summaryFinancialOverview;

  /// No description provided for @summaryRefresh.
  ///
  /// In th, this message translates to:
  /// **'รีเฟรช'**
  String get summaryRefresh;

  /// No description provided for @summaryToggleComparison.
  ///
  /// In th, this message translates to:
  /// **'ตารางเปรียบเทียบช่วงเวลา'**
  String get summaryToggleComparison;

  /// No description provided for @summaryGranularityDay.
  ///
  /// In th, this message translates to:
  /// **'รายวัน'**
  String get summaryGranularityDay;

  /// No description provided for @summaryGranularityWeek.
  ///
  /// In th, this message translates to:
  /// **'สัปดาห์'**
  String get summaryGranularityWeek;

  /// No description provided for @summaryGranularityMonth.
  ///
  /// In th, this message translates to:
  /// **'เดือน'**
  String get summaryGranularityMonth;

  /// No description provided for @summaryGranularityQuarter.
  ///
  /// In th, this message translates to:
  /// **'ไตรมาส'**
  String get summaryGranularityQuarter;

  /// No description provided for @summaryGranularityYear.
  ///
  /// In th, this message translates to:
  /// **'ปี'**
  String get summaryGranularityYear;

  /// No description provided for @summaryGranularityAll.
  ///
  /// In th, this message translates to:
  /// **'ทั้งหมด'**
  String get summaryGranularityAll;

  /// No description provided for @summaryGranularityCustom.
  ///
  /// In th, this message translates to:
  /// **'กำหนดเอง'**
  String get summaryGranularityCustom;

  /// No description provided for @summaryJumpCurrent.
  ///
  /// In th, this message translates to:
  /// **'ช่วงนี้'**
  String get summaryJumpCurrent;

  /// No description provided for @summaryWorkPeriod.
  ///
  /// In th, this message translates to:
  /// **'ตามรอบงาน'**
  String get summaryWorkPeriod;

  /// No description provided for @summaryCashBasis.
  ///
  /// In th, this message translates to:
  /// **'เงินเข้าจริง'**
  String get summaryCashBasis;

  /// No description provided for @summaryAllTime.
  ///
  /// In th, this message translates to:
  /// **'ข้อมูลทั้งหมด (All Time)'**
  String get summaryAllTime;

  /// No description provided for @summaryYearPrefix.
  ///
  /// In th, this message translates to:
  /// **'ปี {year}'**
  String summaryYearPrefix(int year);

  /// No description provided for @summarySavingsRate.
  ///
  /// In th, this message translates to:
  /// **'ออมได้ {percent}%'**
  String summarySavingsRate(String percent);

  /// No description provided for @summaryDeficitRate.
  ///
  /// In th, this message translates to:
  /// **'เกินรายรับ {percent}%'**
  String summaryDeficitRate(String percent);

  /// No description provided for @summarySavingsShort.
  ///
  /// In th, this message translates to:
  /// **'ออมได้'**
  String get summarySavingsShort;

  /// No description provided for @summaryDeficitShort.
  ///
  /// In th, this message translates to:
  /// **'เกินรับ'**
  String get summaryDeficitShort;

  /// No description provided for @summaryIncome.
  ///
  /// In th, this message translates to:
  /// **'รายรับ'**
  String get summaryIncome;

  /// No description provided for @summaryExpense.
  ///
  /// In th, this message translates to:
  /// **'รายจ่าย'**
  String get summaryExpense;

  /// No description provided for @summaryInvestment.
  ///
  /// In th, this message translates to:
  /// **'เงินลงทุน'**
  String get summaryInvestment;

  /// No description provided for @summaryNetSavings.
  ///
  /// In th, this message translates to:
  /// **'เงินออมสุทธิ'**
  String get summaryNetSavings;

  /// No description provided for @summaryRemainingCash.
  ///
  /// In th, this message translates to:
  /// **'คงเหลือหลังลงทุน'**
  String get summaryRemainingCash;

  /// No description provided for @summaryAccruedBadge.
  ///
  /// In th, this message translates to:
  /// **'+ค้างรับ {amount}'**
  String summaryAccruedBadge(String amount);

  /// No description provided for @summaryVsPrevious.
  ///
  /// In th, this message translates to:
  /// **'เทียบช่วงก่อน'**
  String get summaryVsPrevious;

  /// No description provided for @summaryCompareTitle.
  ///
  /// In th, this message translates to:
  /// **'เปรียบเทียบช่วงเวลา'**
  String get summaryCompareTitle;

  /// No description provided for @summaryCompareTapHint.
  ///
  /// In th, this message translates to:
  /// **'แตะเพื่อเปิดตารางเทียบ'**
  String get summaryCompareTapHint;

  /// No description provided for @summaryCompareJumpHint.
  ///
  /// In th, this message translates to:
  /// **'แตะแถวใดก็ได้เพื่อดูรายละเอียดช่วงนั้น'**
  String get summaryCompareJumpHint;

  /// No description provided for @summaryPreset3M.
  ///
  /// In th, this message translates to:
  /// **'3 เดือน'**
  String get summaryPreset3M;

  /// No description provided for @summaryPreset6M.
  ///
  /// In th, this message translates to:
  /// **'6 เดือน'**
  String get summaryPreset6M;

  /// No description provided for @summaryPreset12M.
  ///
  /// In th, this message translates to:
  /// **'12 เดือน'**
  String get summaryPreset12M;

  /// No description provided for @summaryPresetYoY.
  ///
  /// In th, this message translates to:
  /// **'เทียบปีก่อน'**
  String get summaryPresetYoY;

  /// No description provided for @summaryPresetDays.
  ///
  /// In th, this message translates to:
  /// **'{count} วัน'**
  String summaryPresetDays(int count);

  /// No description provided for @summaryPresetWeeks.
  ///
  /// In th, this message translates to:
  /// **'{count} สัปดาห์'**
  String summaryPresetWeeks(int count);

  /// No description provided for @summaryPresetQuarters.
  ///
  /// In th, this message translates to:
  /// **'{count} ไตรมาส'**
  String summaryPresetQuarters(int count);

  /// No description provided for @summaryPresetYears.
  ///
  /// In th, this message translates to:
  /// **'{count} ปี'**
  String summaryPresetYears(int count);

  /// No description provided for @summaryPresetCustomCompare.
  ///
  /// In th, this message translates to:
  /// **'เทียบช่วงก่อน & ปีก่อน'**
  String get summaryPresetCustomCompare;

  /// No description provided for @summaryFormatCompact.
  ///
  /// In th, this message translates to:
  /// **'ย่อ'**
  String get summaryFormatCompact;

  /// No description provided for @summaryFormatFull.
  ///
  /// In th, this message translates to:
  /// **'เต็ม'**
  String get summaryFormatFull;

  /// No description provided for @summaryColPeriod.
  ///
  /// In th, this message translates to:
  /// **'ช่วงเวลา'**
  String get summaryColPeriod;

  /// No description provided for @summaryColSavingsRate.
  ///
  /// In th, this message translates to:
  /// **'ออม%'**
  String get summaryColSavingsRate;

  /// No description provided for @summaryRowAverage.
  ///
  /// In th, this message translates to:
  /// **'เฉลี่ย'**
  String get summaryRowAverage;

  /// No description provided for @summaryRowTotal.
  ///
  /// In th, this message translates to:
  /// **'รวม'**
  String get summaryRowTotal;

  /// No description provided for @summaryInvestmentSection.
  ///
  /// In th, this message translates to:
  /// **'กิจกรรมและผลผลิตการลงทุน'**
  String get summaryInvestmentSection;

  /// No description provided for @summaryInvestmentEmpty.
  ///
  /// In th, this message translates to:
  /// **'กิจกรรมลงทุน: ไม่มีรายการในช่วงนี้'**
  String get summaryInvestmentEmpty;

  /// No description provided for @summaryDividendsInterest.
  ///
  /// In th, this message translates to:
  /// **'ปันผล & ดอกเบี้ย'**
  String get summaryDividendsInterest;

  /// No description provided for @summaryDividendShort.
  ///
  /// In th, this message translates to:
  /// **'ปันผล'**
  String get summaryDividendShort;

  /// No description provided for @summaryInterestShort.
  ///
  /// In th, this message translates to:
  /// **'ดอกเบี้ย'**
  String get summaryInterestShort;

  /// No description provided for @summaryRealizedGain.
  ///
  /// In th, this message translates to:
  /// **'กำไรขายที่รับรู้'**
  String get summaryRealizedGain;

  /// No description provided for @summaryRealizedTaxNote.
  ///
  /// In th, this message translates to:
  /// **'ไม่รวมภาษีทั่วไป'**
  String get summaryRealizedTaxNote;

  /// No description provided for @summaryCapitalBuy.
  ///
  /// In th, this message translates to:
  /// **'ซื้อเพิ่ม'**
  String get summaryCapitalBuy;

  /// No description provided for @summaryCapitalSell.
  ///
  /// In th, this message translates to:
  /// **'ขายคืน'**
  String get summaryCapitalSell;

  /// No description provided for @summaryCapitalNet.
  ///
  /// In th, this message translates to:
  /// **'เงินสดสุทธิ'**
  String get summaryCapitalNet;

  /// No description provided for @summarySpendingTrend.
  ///
  /// In th, this message translates to:
  /// **'แนวโน้มรายจ่ายสะสมในเดือน'**
  String get summarySpendingTrend;

  /// No description provided for @summaryExpenseByCategory.
  ///
  /// In th, this message translates to:
  /// **'รายจ่ายแยกตามหมวดหมู่'**
  String get summaryExpenseByCategory;

  /// No description provided for @summaryIncomeByCategory.
  ///
  /// In th, this message translates to:
  /// **'รายรับแยกตามหมวดหมู่'**
  String get summaryIncomeByCategory;

  /// No description provided for @summaryNoTransactions.
  ///
  /// In th, this message translates to:
  /// **'ไม่มีรายการในหมวดหมู่นี้'**
  String get summaryNoTransactions;

  /// No description provided for @summaryUncategorized.
  ///
  /// In th, this message translates to:
  /// **'ไม่ระบุหมวดหมู่'**
  String get summaryUncategorized;

  /// No description provided for @summaryCompareEmpty.
  ///
  /// In th, this message translates to:
  /// **'ยังไม่มีข้อมูลสำหรับเปรียบเทียบ'**
  String get summaryCompareEmpty;

  /// No description provided for @summaryQuickExpenseDelta.
  ///
  /// In th, this message translates to:
  /// **'จ่าย {delta}%'**
  String summaryQuickExpenseDelta(String delta);

  /// No description provided for @summaryQuickSavingsDelta.
  ///
  /// In th, this message translates to:
  /// **'ออม {delta}%'**
  String summaryQuickSavingsDelta(String delta);

  /// No description provided for @recurringTitle.
  ///
  /// In th, this message translates to:
  /// **'รายการอัตโนมัติ (Recurring)'**
  String get recurringTitle;

  /// No description provided for @recurringProcessTooltip.
  ///
  /// In th, this message translates to:
  /// **'ตรวจสอบและทำรายการที่ถึงกำหนด'**
  String get recurringProcessTooltip;

  /// No description provided for @recurringTabSaved.
  ///
  /// In th, this message translates to:
  /// **'กฎที่บันทึกไว้'**
  String get recurringTabSaved;

  /// No description provided for @recurringTabForecast.
  ///
  /// In th, this message translates to:
  /// **'พยากรณ์ 30 วัน'**
  String get recurringTabForecast;

  /// No description provided for @recurringNewRule.
  ///
  /// In th, this message translates to:
  /// **'สร้างกฎใหม่'**
  String get recurringNewRule;

  /// No description provided for @recurringProcessedCount.
  ///
  /// In th, this message translates to:
  /// **'ประมวลผลสำเร็จ: ทำรายการอัตโนมัติแล้ว {count} รายการ'**
  String recurringProcessedCount(int count);

  /// No description provided for @recurringNoneDue.
  ///
  /// In th, this message translates to:
  /// **'ไม่มีรายการที่ถึงกำหนดรอบในขณะนี้'**
  String get recurringNoneDue;

  /// No description provided for @recurringPostedSingle.
  ///
  /// In th, this message translates to:
  /// **'บันทึกรายการ \"{title}\" เรียบร้อยแล้ว'**
  String recurringPostedSingle(String title);

  /// No description provided for @recurringMonthlyIn.
  ///
  /// In th, this message translates to:
  /// **'รับประจำ/เดือน'**
  String get recurringMonthlyIn;

  /// No description provided for @recurringMonthlyOut.
  ///
  /// In th, this message translates to:
  /// **'จ่ายประจำ/เดือน'**
  String get recurringMonthlyOut;

  /// No description provided for @recurringFilterAll.
  ///
  /// In th, this message translates to:
  /// **'ทั้งหมด'**
  String get recurringFilterAll;

  /// No description provided for @recurringFilterExpense.
  ///
  /// In th, this message translates to:
  /// **'รายจ่าย'**
  String get recurringFilterExpense;

  /// No description provided for @recurringFilterIncome.
  ///
  /// In th, this message translates to:
  /// **'รายรับ'**
  String get recurringFilterIncome;

  /// No description provided for @recurringFilterTransfer.
  ///
  /// In th, this message translates to:
  /// **'โอนเงิน'**
  String get recurringFilterTransfer;

  /// No description provided for @recurringEmptyTitle.
  ///
  /// In th, this message translates to:
  /// **'ยังไม่มีกฎรายการอัตโนมัติ'**
  String get recurringEmptyTitle;

  /// No description provided for @recurringEmptyDesc.
  ///
  /// In th, this message translates to:
  /// **'สร้างกฎเพื่อช่วยบันทึกรายรับรายจ่ายประจำอัตโนมัติ เช่น เงินเดือน ค่าเช่า หรือค่าน้ำไฟ'**
  String get recurringEmptyDesc;

  /// No description provided for @recurringEmptyCategory.
  ///
  /// In th, this message translates to:
  /// **'ไม่พบรายการในหมวดนี้'**
  String get recurringEmptyCategory;

  /// No description provided for @recurringBadgeAuto.
  ///
  /// In th, this message translates to:
  /// **'Auto'**
  String get recurringBadgeAuto;

  /// No description provided for @recurringBadgeManual.
  ///
  /// In th, this message translates to:
  /// **'รอยืนยัน'**
  String get recurringBadgeManual;

  /// No description provided for @recurringBadgePaused.
  ///
  /// In th, this message translates to:
  /// **'ปิดอยู่'**
  String get recurringBadgePaused;

  /// No description provided for @recurringPostNow.
  ///
  /// In th, this message translates to:
  /// **'ทำรายการ'**
  String get recurringPostNow;

  /// No description provided for @recurringNextShort.
  ///
  /// In th, this message translates to:
  /// **'รอบถัดไป'**
  String get recurringNextShort;

  /// No description provided for @recurringOptions.
  ///
  /// In th, this message translates to:
  /// **'ตัวเลือก'**
  String get recurringOptions;

  /// No description provided for @recurringEdit.
  ///
  /// In th, this message translates to:
  /// **'แก้ไข'**
  String get recurringEdit;

  /// No description provided for @recurringDelete.
  ///
  /// In th, this message translates to:
  /// **'ลบ'**
  String get recurringDelete;

  /// No description provided for @recurringDeleteTitle.
  ///
  /// In th, this message translates to:
  /// **'ยืนยันลบกฎ'**
  String get recurringDeleteTitle;

  /// No description provided for @recurringDeleteConfirm.
  ///
  /// In th, this message translates to:
  /// **'คุณต้องการลบ \"{title}\" หรือไม่?'**
  String recurringDeleteConfirm(String title);

  /// No description provided for @recurringFreqDaily.
  ///
  /// In th, this message translates to:
  /// **'รายวัน'**
  String get recurringFreqDaily;

  /// No description provided for @recurringFreqWeekly.
  ///
  /// In th, this message translates to:
  /// **'สัปดาห์'**
  String get recurringFreqWeekly;

  /// No description provided for @recurringFreqMonthly.
  ///
  /// In th, this message translates to:
  /// **'รายเดือน'**
  String get recurringFreqMonthly;

  /// No description provided for @recurringFreqYearly.
  ///
  /// In th, this message translates to:
  /// **'รายปี'**
  String get recurringFreqYearly;

  /// No description provided for @recurringEveryNDays.
  ///
  /// In th, this message translates to:
  /// **'ทุก {n} วัน'**
  String recurringEveryNDays(int n);

  /// No description provided for @recurringEveryNWeeks.
  ///
  /// In th, this message translates to:
  /// **'ทุก {n} สัปดาห์'**
  String recurringEveryNWeeks(int n);

  /// No description provided for @recurringEveryNMonths.
  ///
  /// In th, this message translates to:
  /// **'ทุก {n} เดือน'**
  String recurringEveryNMonths(int n);

  /// No description provided for @recurringEveryNYears.
  ///
  /// In th, this message translates to:
  /// **'ทุก {n} ปี'**
  String recurringEveryNYears(int n);

  /// No description provided for @recurringDayOfMonthShort.
  ///
  /// In th, this message translates to:
  /// **'วันที่ {day}'**
  String recurringDayOfMonthShort(int day);

  /// No description provided for @recurringEveryDayOfMonth.
  ///
  /// In th, this message translates to:
  /// **'ทุกวันที่ {day}'**
  String recurringEveryDayOfMonth(int day);

  /// No description provided for @recurringForecastCashFlow.
  ///
  /// In th, this message translates to:
  /// **'กระแสเงินสด 30 วัน'**
  String get recurringForecastCashFlow;

  /// No description provided for @recurringForecastItemsCount.
  ///
  /// In th, this message translates to:
  /// **'{count} รายการ'**
  String recurringForecastItemsCount(int count);

  /// No description provided for @recurringExpectedIn.
  ///
  /// In th, this message translates to:
  /// **'คาดว่าจะรับ'**
  String get recurringExpectedIn;

  /// No description provided for @recurringExpectedOut.
  ///
  /// In th, this message translates to:
  /// **'คาดว่าจะจ่าย'**
  String get recurringExpectedOut;

  /// No description provided for @recurringExpectedNet.
  ///
  /// In th, this message translates to:
  /// **'สุทธิ'**
  String get recurringExpectedNet;

  /// No description provided for @recurringForecastEmpty.
  ///
  /// In th, this message translates to:
  /// **'ไม่มีรายการที่คาดว่าจะเกิดขึ้นใน 30 วันข้างหน้า'**
  String get recurringForecastEmpty;

  /// No description provided for @recurringDueToday.
  ///
  /// In th, this message translates to:
  /// **'วันนี้'**
  String get recurringDueToday;

  /// No description provided for @recurringDueTomorrow.
  ///
  /// In th, this message translates to:
  /// **'พรุ่งนี้'**
  String get recurringDueTomorrow;

  /// No description provided for @recurringDueInDays.
  ///
  /// In th, this message translates to:
  /// **'อีก {days} วัน'**
  String recurringDueInDays(int days);

  /// No description provided for @recurringFormCreateTitle.
  ///
  /// In th, this message translates to:
  /// **'สร้างรายการอัตโนมัติ'**
  String get recurringFormCreateTitle;

  /// No description provided for @recurringFormEditTitle.
  ///
  /// In th, this message translates to:
  /// **'แก้ไขรายการอัตโนมัติ'**
  String get recurringFormEditTitle;

  /// No description provided for @recurringSectionBasic.
  ///
  /// In th, this message translates to:
  /// **'ข้อมูลรายการ'**
  String get recurringSectionBasic;

  /// No description provided for @recurringSectionAccount.
  ///
  /// In th, this message translates to:
  /// **'บัญชีและหมวดหมู่'**
  String get recurringSectionAccount;

  /// No description provided for @recurringSectionSchedule.
  ///
  /// In th, this message translates to:
  /// **'รอบเวลาและการทำงาน'**
  String get recurringSectionSchedule;

  /// No description provided for @recurringSectionExtra.
  ///
  /// In th, this message translates to:
  /// **'ตั้งค่าเพิ่มเติม'**
  String get recurringSectionExtra;

  /// No description provided for @recurringFieldTitle.
  ///
  /// In th, this message translates to:
  /// **'ชื่อรายการ *'**
  String get recurringFieldTitle;

  /// No description provided for @recurringFieldTitleHint.
  ///
  /// In th, this message translates to:
  /// **'เช่น ค่าเช่าห้อง, เงินเดือน, Coway'**
  String get recurringFieldTitleHint;

  /// No description provided for @recurringFieldTitleRequired.
  ///
  /// In th, this message translates to:
  /// **'กรุณาระบุชื่อรายการ'**
  String get recurringFieldTitleRequired;

  /// No description provided for @recurringFieldAmount.
  ///
  /// In th, this message translates to:
  /// **'จำนวนเงิน (บาท) *'**
  String get recurringFieldAmount;

  /// No description provided for @recurringFieldAmountRequired.
  ///
  /// In th, this message translates to:
  /// **'กรุณาระบุจำนวนเงิน'**
  String get recurringFieldAmountRequired;

  /// No description provided for @recurringFieldAmountInvalid.
  ///
  /// In th, this message translates to:
  /// **'จำนวนเงินไม่ถูกต้อง'**
  String get recurringFieldAmountInvalid;

  /// No description provided for @recurringFieldFromAccount.
  ///
  /// In th, this message translates to:
  /// **'จากบัญชี'**
  String get recurringFieldFromAccount;

  /// No description provided for @recurringFieldToAccount.
  ///
  /// In th, this message translates to:
  /// **'เข้าบัญชี'**
  String get recurringFieldToAccount;

  /// No description provided for @recurringFieldDestAccount.
  ///
  /// In th, this message translates to:
  /// **'ไปยังบัญชี'**
  String get recurringFieldDestAccount;

  /// No description provided for @recurringFieldSelectAccount.
  ///
  /// In th, this message translates to:
  /// **'กรุณาเลือกบัญชี'**
  String get recurringFieldSelectAccount;

  /// No description provided for @recurringFieldCategory.
  ///
  /// In th, this message translates to:
  /// **'หมวดหมู่'**
  String get recurringFieldCategory;

  /// No description provided for @recurringFieldNoCategory.
  ///
  /// In th, this message translates to:
  /// **'-- ไม่ระบุหมวดหมู่ --'**
  String get recurringFieldNoCategory;

  /// No description provided for @recurringFieldInterval.
  ///
  /// In th, this message translates to:
  /// **'ทุกๆ (รอบ)'**
  String get recurringFieldInterval;

  /// No description provided for @recurringFieldIntervalInvalid.
  ///
  /// In th, this message translates to:
  /// **'ต้อง ≥ 1'**
  String get recurringFieldIntervalInvalid;

  /// No description provided for @recurringFieldDayOfMonth.
  ///
  /// In th, this message translates to:
  /// **'วันที่ของเดือน (1–31)'**
  String get recurringFieldDayOfMonth;

  /// No description provided for @recurringFieldDayInvalid.
  ///
  /// In th, this message translates to:
  /// **'ระบุ 1–31'**
  String get recurringFieldDayInvalid;

  /// No description provided for @recurringFieldNextRun.
  ///
  /// In th, this message translates to:
  /// **'รอบถัดไป'**
  String get recurringFieldNextRun;

  /// No description provided for @recurringFieldEndDate.
  ///
  /// In th, this message translates to:
  /// **'วันสิ้นสุด'**
  String get recurringFieldEndDate;

  /// No description provided for @recurringFieldNoEndDate.
  ///
  /// In th, this message translates to:
  /// **'ไม่มีวันสิ้นสุด'**
  String get recurringFieldNoEndDate;

  /// No description provided for @recurringFieldClearEndDate.
  ///
  /// In th, this message translates to:
  /// **'ล้างวันสิ้นสุด'**
  String get recurringFieldClearEndDate;

  /// No description provided for @recurringAutoPostTitle.
  ///
  /// In th, this message translates to:
  /// **'บันทึกอัตโนมัติ (Auto-Post)'**
  String get recurringAutoPostTitle;

  /// No description provided for @recurringAutoPostOnDesc.
  ///
  /// In th, this message translates to:
  /// **'ลงบัญชีให้อัตโนมัติเมื่อถึงกำหนดรอบ'**
  String get recurringAutoPostOnDesc;

  /// No description provided for @recurringAutoPostOffDesc.
  ///
  /// In th, this message translates to:
  /// **'แจ้งเตือนให้คุณกดยืนยันเองก่อนลงบัญชี'**
  String get recurringAutoPostOffDesc;

  /// No description provided for @recurringIncomeSettingsTitle.
  ///
  /// In th, this message translates to:
  /// **'ตั้งค่ารายรับค้างรับ & ภาษี'**
  String get recurringIncomeSettingsTitle;

  /// No description provided for @recurringAccruedTitle.
  ///
  /// In th, this message translates to:
  /// **'บันทึกเป็นรายรับค้างรับ (Accrued)'**
  String get recurringAccruedTitle;

  /// No description provided for @recurringAccruedDesc.
  ///
  /// In th, this message translates to:
  /// **'ตั้งเป็นค้างรับไว้ก่อน ยังไม่เพิ่มยอดบัญชีจนกว่าจะกดรับเงิน'**
  String get recurringAccruedDesc;

  /// No description provided for @recurringWorkPeriodLabel.
  ///
  /// In th, this message translates to:
  /// **'รอบเดือนทำงาน (Work Period)'**
  String get recurringWorkPeriodLabel;

  /// No description provided for @recurringWorkPeriodPrev.
  ///
  /// In th, this message translates to:
  /// **'เดือนก่อนหน้า (N-1) เช่น เงินเดือน/P4P'**
  String get recurringWorkPeriodPrev;

  /// No description provided for @recurringWorkPeriodSame.
  ///
  /// In th, this message translates to:
  /// **'เดือนเดียวกัน (N)'**
  String get recurringWorkPeriodSame;

  /// No description provided for @recurringTaxCategoryLabel.
  ///
  /// In th, this message translates to:
  /// **'ประเภทเงินได้พึงประเมิน (ภาษี)'**
  String get recurringTaxCategoryLabel;

  /// No description provided for @recurringTaxNone.
  ///
  /// In th, this message translates to:
  /// **'-- ไม่ระบุภาษี / เงินได้ทั่วไป --'**
  String get recurringTaxNone;

  /// No description provided for @recurringTax40_1.
  ///
  /// In th, this message translates to:
  /// **'40(1) เงินเดือน / โบนัส / ค่าจ้างประจำ'**
  String get recurringTax40_1;

  /// No description provided for @recurringTax40_2.
  ///
  /// In th, this message translates to:
  /// **'40(2) ค่าจ้างทั่วไป / เบี้ยเลี้ยง / ฟรีแลนซ์'**
  String get recurringTax40_2;

  /// No description provided for @recurringTax40_4.
  ///
  /// In th, this message translates to:
  /// **'40(4) ดอกเบี้ย / เงินปันผล'**
  String get recurringTax40_4;

  /// No description provided for @recurringTaxExempt.
  ///
  /// In th, this message translates to:
  /// **'เงินได้ที่ได้รับยกเว้นภาษี'**
  String get recurringTaxExempt;

  /// No description provided for @recurringFieldNote.
  ///
  /// In th, this message translates to:
  /// **'บันทึกช่วยจำ (ไม่บังคับ)'**
  String get recurringFieldNote;

  /// No description provided for @recurringBtnSave.
  ///
  /// In th, this message translates to:
  /// **'บันทึกการแก้ไข'**
  String get recurringBtnSave;

  /// No description provided for @recurringBtnCreate.
  ///
  /// In th, this message translates to:
  /// **'สร้างรายการ'**
  String get recurringBtnCreate;

  /// No description provided for @recurringPreviewAuto.
  ///
  /// In th, this message translates to:
  /// **'บันทึกอัตโนมัติ'**
  String get recurringPreviewAuto;

  /// No description provided for @recurringPreviewManual.
  ///
  /// In th, this message translates to:
  /// **'แจ้งเตือนรอยืนยัน'**
  String get recurringPreviewManual;

  /// No description provided for @syncForcePushPartialTablesNotice.
  ///
  /// In th, this message translates to:
  /// **'เขียนทับคลาวด์และสำรองครบ 25 ตารางลง Master Snapshot สำเร็จ (ยังเหลือ {count} ตารางบน Supabase ที่ต้องรัน SQL Migration เพื่อให้ Auto-Sync ทำงานอัตโนมัติ)'**
  String syncForcePushPartialTablesNotice(int count);

  /// No description provided for @syncForcePullSnapshotFallbackNotice.
  ///
  /// In th, this message translates to:
  /// **'ดึงข้อมูลทับเครื่องนี้สำเร็จ! กู้คืนตารางที่ยังไม่มีบนคลาวด์ {count} ตาราง (รวมสินทรัพย์ที่ถือครอง) จาก Master Snapshot ให้ครบแล้ว'**
  String syncForcePullSnapshotFallbackNotice(int count);

  /// No description provided for @portfolioAssignToPortfolio.
  ///
  /// In th, this message translates to:
  /// **'จัดเข้าพอร์ตการลงทุน'**
  String get portfolioAssignToPortfolio;

  /// No description provided for @portfolioSelectPortfolioTitle.
  ///
  /// In th, this message translates to:
  /// **'เลือกพอร์ตการลงทุน'**
  String get portfolioSelectPortfolioTitle;

  /// No description provided for @portfolioUnassignedOption.
  ///
  /// In th, this message translates to:
  /// **'ทั่วไป (ไม่มีพอร์ต)'**
  String get portfolioUnassignedOption;

  /// No description provided for @portfolioAssignedSuccess.
  ///
  /// In th, this message translates to:
  /// **'อัปเดตพอร์ตของ {symbol} เรียบร้อยแล้ว'**
  String portfolioAssignedSuccess(String symbol);

  /// No description provided for @portfolioEditAssetInfo.
  ///
  /// In th, this message translates to:
  /// **'แก้ไขข้อมูลสินทรัพย์'**
  String get portfolioEditAssetInfo;

  /// No description provided for @portfolioCreateNew.
  ///
  /// In th, this message translates to:
  /// **'สร้างพอร์ตลงทุนใหม่'**
  String get portfolioCreateNew;

  /// No description provided for @portfolioRowMoreTooltip.
  ///
  /// In th, this message translates to:
  /// **'ตัวเลือกสินทรัพย์'**
  String get portfolioRowMoreTooltip;

  /// No description provided for @txFilterAll.
  ///
  /// In th, this message translates to:
  /// **'ทั้งหมด'**
  String get txFilterAll;

  /// No description provided for @txFilterIncome.
  ///
  /// In th, this message translates to:
  /// **'รายรับ'**
  String get txFilterIncome;

  /// No description provided for @txFilterExpense.
  ///
  /// In th, this message translates to:
  /// **'รายจ่าย'**
  String get txFilterExpense;

  /// No description provided for @txFilterTransfer.
  ///
  /// In th, this message translates to:
  /// **'โอนเงิน'**
  String get txFilterTransfer;

  /// No description provided for @txSearchHint.
  ///
  /// In th, this message translates to:
  /// **'ค้นหาบันทึกย่อ หรือ tag...'**
  String get txSearchHint;

  /// No description provided for @txNoMatchFound.
  ///
  /// In th, this message translates to:
  /// **'ไม่พบรายการที่ตรงกับเงื่อนไข'**
  String get txNoMatchFound;

  /// No description provided for @txReceiveAction.
  ///
  /// In th, this message translates to:
  /// **'รับเงิน'**
  String get txReceiveAction;

  /// No description provided for @txToday.
  ///
  /// In th, this message translates to:
  /// **'วันนี้'**
  String get txToday;

  /// No description provided for @txYesterday.
  ///
  /// In th, this message translates to:
  /// **'เมื่อวานนี้'**
  String get txYesterday;

  /// No description provided for @accountsCashFlowTitle.
  ///
  /// In th, this message translates to:
  /// **'กระแสเงินสดรวม'**
  String get accountsCashFlowTitle;

  /// No description provided for @accountsAddAccount.
  ///
  /// In th, this message translates to:
  /// **'เพิ่มบัญชี'**
  String get accountsAddAccount;

  /// No description provided for @accountsEditAccount.
  ///
  /// In th, this message translates to:
  /// **'แก้ไขบัญชี'**
  String get accountsEditAccount;

  /// No description provided for @accountsPortfolioSummaryLabel.
  ///
  /// In th, this message translates to:
  /// **'พอร์ตลงทุน'**
  String get accountsPortfolioSummaryLabel;

  /// No description provided for @accountsCreditCardDebtLabel.
  ///
  /// In th, this message translates to:
  /// **'ยอดบัตรเครดิต'**
  String get accountsCreditCardDebtLabel;

  /// No description provided for @accountsDomesticBankSection.
  ///
  /// In th, this message translates to:
  /// **'บัญชีเงินบาทในประเทศ'**
  String get accountsDomesticBankSection;

  /// No description provided for @accountsFcdSection.
  ///
  /// In th, this message translates to:
  /// **'บัญชีเงินตราต่างประเทศ (FCD)'**
  String get accountsFcdSection;

  /// No description provided for @accountsOffshoreSection.
  ///
  /// In th, this message translates to:
  /// **'บัญชีต่างประเทศ (Offshore)'**
  String get accountsOffshoreSection;

  /// No description provided for @accountsPortfolioSection.
  ///
  /// In th, this message translates to:
  /// **'พอร์ตการลงทุน'**
  String get accountsPortfolioSection;

  /// No description provided for @accountsCreditCardsSection.
  ///
  /// In th, this message translates to:
  /// **'บัตรเครดิต'**
  String get accountsCreditCardsSection;

  /// No description provided for @accountsPortfolioSubtitle.
  ///
  /// In th, this message translates to:
  /// **'หุ้น, กองทุน, คริปโต, ทองคำ'**
  String get accountsPortfolioSubtitle;

  /// No description provided for @accountsDefaultBadge.
  ///
  /// In th, this message translates to:
  /// **'บัญชีหลัก'**
  String get accountsDefaultBadge;

  /// No description provided for @accountsInactiveBadge.
  ///
  /// In th, this message translates to:
  /// **'ปิดใช้งาน'**
  String get accountsInactiveBadge;

  /// No description provided for @accountsOutstandingLabel.
  ///
  /// In th, this message translates to:
  /// **'ยอดคงค้าง'**
  String get accountsOutstandingLabel;

  /// No description provided for @accountsZeroBalanceLabel.
  ///
  /// In th, this message translates to:
  /// **'ไม่มียอดค้าง'**
  String get accountsZeroBalanceLabel;

  /// No description provided for @accountsCardCycleInfo.
  ///
  /// In th, this message translates to:
  /// **'ตัดรอบ {closingDay} · ครบชำระ {dueDay}'**
  String accountsCardCycleInfo(int closingDay, int dueDay);

  /// No description provided for @budgetTapRowHint.
  ///
  /// In th, this message translates to:
  /// **'แตะหมวดเพื่อดูรายการ'**
  String get budgetTapRowHint;

  /// No description provided for @budgetEmptyCategories.
  ///
  /// In th, this message translates to:
  /// **'ยังไม่ได้ตั้งงบประมาณสำหรับหมวดหมู่ใดๆ'**
  String get budgetEmptyCategories;

  /// No description provided for @budgetSetCategoryAction.
  ///
  /// In th, this message translates to:
  /// **'ตั้งงบประมาณหมวดหมู่'**
  String get budgetSetCategoryAction;

  /// No description provided for @budgetOverByLabel.
  ///
  /// In th, this message translates to:
  /// **'เกินงบ'**
  String get budgetOverByLabel;

  /// No description provided for @budgetEmptyProjects.
  ///
  /// In th, this message translates to:
  /// **'ยังไม่มีโครงการพิเศษที่กำลังดำเนินการ'**
  String get budgetEmptyProjects;

  /// No description provided for @budgetNewProjectAction.
  ///
  /// In th, this message translates to:
  /// **'สร้างโครงการใหม่'**
  String get budgetNewProjectAction;

  /// No description provided for @budgetProjectDaysLeft.
  ///
  /// In th, this message translates to:
  /// **'เหลือ {days} วัน'**
  String budgetProjectDaysLeft(int days);

  /// No description provided for @budgetEditLimitTooltip.
  ///
  /// In th, this message translates to:
  /// **'แก้ไขงบ'**
  String get budgetEditLimitTooltip;

  /// No description provided for @invRealizedAllYears.
  ///
  /// In th, this message translates to:
  /// **'ทุกปี'**
  String get invRealizedAllYears;

  /// No description provided for @invRealizedCumulativeTitle.
  ///
  /// In th, this message translates to:
  /// **'กำไร/ขาดทุนรับรู้สะสม'**
  String get invRealizedCumulativeTitle;

  /// No description provided for @invRealizedTotalSales.
  ///
  /// In th, this message translates to:
  /// **'ยอดขายรวม'**
  String get invRealizedTotalSales;

  /// No description provided for @invRealizedCostSold.
  ///
  /// In th, this message translates to:
  /// **'ต้นทุนที่ขาย'**
  String get invRealizedCostSold;

  /// No description provided for @invRealizedBoughtThisYear.
  ///
  /// In th, this message translates to:
  /// **'ซื้อเพิ่ม'**
  String get invRealizedBoughtThisYear;

  /// No description provided for @invRealizedPricePnl.
  ///
  /// In th, this message translates to:
  /// **'กำไรราคา'**
  String get invRealizedPricePnl;

  /// No description provided for @invRealizedFxPnl.
  ///
  /// In th, this message translates to:
  /// **'กำไร FX'**
  String get invRealizedFxPnl;

  /// No description provided for @invRealizedFee.
  ///
  /// In th, this message translates to:
  /// **'ค่าธรรมเนียม'**
  String get invRealizedFee;

  /// No description provided for @invRealizedViewFifoLots.
  ///
  /// In th, this message translates to:
  /// **'ดู Lot FIFO'**
  String get invRealizedViewFifoLots;

  /// No description provided for @invRealizedEmpty.
  ///
  /// In th, this message translates to:
  /// **'ยังไม่มีประวัติกำไร/ขาดทุนที่รับรู้แล้ว (ยังไม่มีการขายสินทรัพย์)'**
  String get invRealizedEmpty;

  /// No description provided for @invTradeGroupByTime.
  ///
  /// In th, this message translates to:
  /// **'ตามเวลา'**
  String get invTradeGroupByTime;

  /// No description provided for @invTradeGroupByAsset.
  ///
  /// In th, this message translates to:
  /// **'ตามสินทรัพย์'**
  String get invTradeGroupByAsset;

  /// No description provided for @invTradeFilterAll.
  ///
  /// In th, this message translates to:
  /// **'ทั้งหมด'**
  String get invTradeFilterAll;

  /// No description provided for @invTradeFilterBuy.
  ///
  /// In th, this message translates to:
  /// **'ซื้อ'**
  String get invTradeFilterBuy;

  /// No description provided for @invTradeFilterSell.
  ///
  /// In th, this message translates to:
  /// **'ขาย'**
  String get invTradeFilterSell;

  /// No description provided for @invTradeSearchHint.
  ///
  /// In th, this message translates to:
  /// **'ค้นหาชื่อหุ้น หรือบัญชี...'**
  String get invTradeSearchHint;

  /// No description provided for @invTradeNoMatch.
  ///
  /// In th, this message translates to:
  /// **'ไม่พบรายการซื้อ-ขายที่ตรงกับเงื่อนไข'**
  String get invTradeNoMatch;

  /// No description provided for @invTradeRecordAction.
  ///
  /// In th, this message translates to:
  /// **'บันทึก ซื้อ / ขาย'**
  String get invTradeRecordAction;

  /// No description provided for @invTradeDeleteAction.
  ///
  /// In th, this message translates to:
  /// **'ลบรายการนี้'**
  String get invTradeDeleteAction;

  /// No description provided for @invTradeCountLabel.
  ///
  /// In th, this message translates to:
  /// **'{count} รายการ'**
  String invTradeCountLabel(int count);

  /// No description provided for @budgetExcludedSummary.
  ///
  /// In th, this message translates to:
  /// **'ไม่รวมรายการคงที่/โครงการ {amount}'**
  String budgetExcludedSummary(String amount);

  /// No description provided for @budgetManageExcludedButton.
  ///
  /// In th, this message translates to:
  /// **'หมวดที่ละเว้น'**
  String get budgetManageExcludedButton;

  /// No description provided for @budgetManageExcludedTitle.
  ///
  /// In th, this message translates to:
  /// **'ตั้งค่าหมวดหมู่ที่ละเว้น (Fix Cost)'**
  String get budgetManageExcludedTitle;

  /// No description provided for @budgetManageExcludedSubtitle.
  ///
  /// In th, this message translates to:
  /// **'เลือกรายจ่ายคงที่ เช่น ค่าน้ำ ค่าไฟ ค่าภาษี ประกัน ที่ไม่ต้องการให้นับรวมในงบประมาณรายเดือน'**
  String get budgetManageExcludedSubtitle;

  /// No description provided for @budgetExcludedCountBadge.
  ///
  /// In th, this message translates to:
  /// **'ละเว้น {count} หมวด'**
  String budgetExcludedCountBadge(int count);

  /// No description provided for @budgetUnbudgetedSectionTitle.
  ///
  /// In th, this message translates to:
  /// **'หมวดอื่นๆ ที่ยังไม่ตั้งงบ'**
  String get budgetUnbudgetedSectionTitle;

  /// No description provided for @budgetUnbudgetedSectionHint.
  ///
  /// In th, this message translates to:
  /// **'นับรวมในงบเดือนนี้'**
  String get budgetUnbudgetedSectionHint;

  /// No description provided for @budgetQuickSetAction.
  ///
  /// In th, this message translates to:
  /// **'ตั้งงบ'**
  String get budgetQuickSetAction;

  /// No description provided for @budgetExcludedSectionTitle.
  ///
  /// In th, this message translates to:
  /// **'รายการที่ละเว้นในเดือนนี้ (Fix Cost / โครงการ)'**
  String get budgetExcludedSectionTitle;

  /// No description provided for @budgetExcludedBadge.
  ///
  /// In th, this message translates to:
  /// **'ยกเว้นจากงบ'**
  String get budgetExcludedBadge;

  /// No description provided for @budgetSpecialProjectItemsLabel.
  ///
  /// In th, this message translates to:
  /// **'รายการโครงการพิเศษ'**
  String get budgetSpecialProjectItemsLabel;

  /// No description provided for @budgetUncategorizedLabel.
  ///
  /// In th, this message translates to:
  /// **'ไม่ระบุหมวดหมู่'**
  String get budgetUncategorizedLabel;

  /// No description provided for @budgetSaveExclusionSuccess.
  ///
  /// In th, this message translates to:
  /// **'บันทึกหมวดหมู่ที่ละเว้นเรียบร้อยแล้ว'**
  String get budgetSaveExclusionSuccess;

  /// No description provided for @categoryExcludeFromBudgetLabel.
  ///
  /// In th, this message translates to:
  /// **'ละเว้นจากงบประมาณรายเดือน (Fix Cost)'**
  String get categoryExcludeFromBudgetLabel;

  /// No description provided for @categoryExcludeFromBudgetSubtitle.
  ///
  /// In th, this message translates to:
  /// **'รายจ่ายในหมวดนี้จะไม่ถูกนำไปหักงบประมาณรายเดือน (เช่น ค่าน้ำ ค่าไฟ ค่าภาษี ประกัน)'**
  String get categoryExcludeFromBudgetSubtitle;

  /// No description provided for @specialProjectModeTitle.
  ///
  /// In th, this message translates to:
  /// **'โหมดโครงการพิเศษ'**
  String get specialProjectModeTitle;

  /// No description provided for @specialProjectModeActiveLabel.
  ///
  /// In th, this message translates to:
  /// **'กำลังอยู่ในโหมดโครงการพิเศษ'**
  String get specialProjectModeActiveLabel;

  /// No description provided for @specialProjectModeDescription.
  ///
  /// In th, this message translates to:
  /// **'เมื่อเปิด หน้าบันทึกด่วนจะผูกโครงการให้อัตโนมัติและเปลี่ยนสีให้เห็นชัดเจนจนกว่าคุณจะกดปิด'**
  String get specialProjectModeDescription;

  /// No description provided for @specialProjectModeOffAction.
  ///
  /// In th, this message translates to:
  /// **'ปิดโหมด'**
  String get specialProjectModeOffAction;

  /// No description provided for @specialProjectModeOnAction.
  ///
  /// In th, this message translates to:
  /// **'เปิดโหมด'**
  String get specialProjectModeOnAction;

  /// No description provided for @specialProjectModeSwitchProject.
  ///
  /// In th, this message translates to:
  /// **'สลับโครงการ'**
  String get specialProjectModeSwitchProject;

  /// No description provided for @specialProjectModeSaveButton.
  ///
  /// In th, this message translates to:
  /// **'บันทึกลงโครงการ: {name}'**
  String specialProjectModeSaveButton(String name);

  /// No description provided for @specialProjectModeActiveBadge.
  ///
  /// In th, this message translates to:
  /// **'ใช้งานโหมดนี้อยู่'**
  String get specialProjectModeActiveBadge;

  /// No description provided for @specialProjectModeNoActiveProjects.
  ///
  /// In th, this message translates to:
  /// **'กรุณาสร้างโครงการพิเศษก่อนเปิดใช้งานโหมดนี้'**
  String get specialProjectModeNoActiveProjects;

  /// No description provided for @homeWidgetSettingsTitle.
  ///
  /// In th, this message translates to:
  /// **'Widget หน้าจอหลัก (Android)'**
  String get homeWidgetSettingsTitle;

  /// No description provided for @homeWidgetSettingsSubtitle.
  ///
  /// In th, this message translates to:
  /// **'ปรับสีพื้นหลัง ความโปร่งใส และดูตัวอย่างทั้ง 3 ขนาด'**
  String get homeWidgetSettingsSubtitle;

  /// No description provided for @homeWidgetPreviewLabel.
  ///
  /// In th, this message translates to:
  /// **'ตัวอย่าง Widget บนหน้าจอหลัก'**
  String get homeWidgetPreviewLabel;

  /// No description provided for @homeWidgetSize4x2.
  ///
  /// In th, this message translates to:
  /// **'4×2 เต็มตา'**
  String get homeWidgetSize4x2;

  /// No description provided for @homeWidgetSize2x2.
  ///
  /// In th, this message translates to:
  /// **'2×2 กะทัดรัด'**
  String get homeWidgetSize2x2;

  /// No description provided for @homeWidgetSize4x1.
  ///
  /// In th, this message translates to:
  /// **'4×1 แถวเดียว'**
  String get homeWidgetSize4x1;

  /// No description provided for @homeWidgetBgModeTitle.
  ///
  /// In th, this message translates to:
  /// **'รูปแบบพื้นหลัง'**
  String get homeWidgetBgModeTitle;

  /// No description provided for @homeWidgetBgTheme.
  ///
  /// In th, this message translates to:
  /// **'ตามธีมแอป'**
  String get homeWidgetBgTheme;

  /// No description provided for @homeWidgetBgTransparent.
  ///
  /// In th, this message translates to:
  /// **'โปร่งใสล้วน'**
  String get homeWidgetBgTransparent;

  /// No description provided for @homeWidgetBgGlass.
  ///
  /// In th, this message translates to:
  /// **'กระจกใส'**
  String get homeWidgetBgGlass;

  /// No description provided for @homeWidgetBgCustom.
  ///
  /// In th, this message translates to:
  /// **'เลือกสีเอง'**
  String get homeWidgetBgCustom;

  /// No description provided for @homeWidgetCustomColorTitle.
  ///
  /// In th, this message translates to:
  /// **'สีพื้นหลัง'**
  String get homeWidgetCustomColorTitle;

  /// No description provided for @homeWidgetCustomColorOther.
  ///
  /// In th, this message translates to:
  /// **'สีอื่น'**
  String get homeWidgetCustomColorOther;

  /// No description provided for @homeWidgetOpacityTitle.
  ///
  /// In th, this message translates to:
  /// **'ความทึบพื้นหลัง'**
  String get homeWidgetOpacityTitle;

  /// No description provided for @homeWidgetTextToneTitle.
  ///
  /// In th, this message translates to:
  /// **'สีตัวอักษร'**
  String get homeWidgetTextToneTitle;

  /// No description provided for @homeWidgetToneAuto.
  ///
  /// In th, this message translates to:
  /// **'อัตโนมัติ'**
  String get homeWidgetToneAuto;

  /// No description provided for @homeWidgetToneDark.
  ///
  /// In th, this message translates to:
  /// **'เข้ม'**
  String get homeWidgetToneDark;

  /// No description provided for @homeWidgetToneLight.
  ///
  /// In th, this message translates to:
  /// **'ขาว'**
  String get homeWidgetToneLight;

  /// No description provided for @homeWidgetTapHint.
  ///
  /// In th, this message translates to:
  /// **'แตะตรงไหนบน Widget ก็เด้งเข้าหน้าบันทึกไวอัตโนมัติ'**
  String get homeWidgetTapHint;

  /// No description provided for @homeWidgetApplyButton.
  ///
  /// In th, this message translates to:
  /// **'อัปเดต Widget ทันที'**
  String get homeWidgetApplyButton;

  /// No description provided for @homeWidgetResetDefault.
  ///
  /// In th, this message translates to:
  /// **'รีเซ็ตค่าเริ่มต้น'**
  String get homeWidgetResetDefault;

  /// No description provided for @homeWidgetUpdatedMessage.
  ///
  /// In th, this message translates to:
  /// **'อัปเดต Widget หน้าจอหลักเรียบร้อยแล้ว'**
  String get homeWidgetUpdatedMessage;

  /// No description provided for @homeWidgetAndroidOnlyNote.
  ///
  /// In th, this message translates to:
  /// **'การแสดงผล Widget ใช้ได้บนมือถือ Android (OPPO Find X9) แต่คุณสามารถลองปรับและบันทึกค่าไว้ล่วงหน้าได้'**
  String get homeWidgetAndroidOnlyNote;

  /// No description provided for @homeWidgetColorHexHint.
  ///
  /// In th, this message translates to:
  /// **'รหัสสี เช่น #FFEBF3'**
  String get homeWidgetColorHexHint;

  /// No description provided for @recurringNotificationDeleteTxTitle.
  ///
  /// In th, this message translates to:
  /// **'ลบรายการนี้?'**
  String get recurringNotificationDeleteTxTitle;

  /// No description provided for @recurringNotificationDeleteTxConfirm.
  ///
  /// In th, this message translates to:
  /// **'คุณต้องการลบรายการ \"{title}\" ออกจากบัญชีใช่หรือไม่? (การลบจะถูกบันทึกลง Audit Log)'**
  String recurringNotificationDeleteTxConfirm(String title);

  /// No description provided for @recurringNotificationRuleDeleted.
  ///
  /// In th, this message translates to:
  /// **'ลบรายการประจำ \"{title}\" เรียบร้อยแล้ว'**
  String recurringNotificationRuleDeleted(String title);

  /// No description provided for @recurringNotificationTxDeleted.
  ///
  /// In th, this message translates to:
  /// **'ลบรายการ \"{title}\" เรียบร้อยแล้ว'**
  String recurringNotificationTxDeleted(String title);

  /// No description provided for @recurringNotificationEditTransaction.
  ///
  /// In th, this message translates to:
  /// **'แก้ไขรายการ'**
  String get recurringNotificationEditTransaction;

  /// No description provided for @recurringNotificationDeleteTransaction.
  ///
  /// In th, this message translates to:
  /// **'ลบรายการ'**
  String get recurringNotificationDeleteTransaction;

  /// No description provided for @calculatorToggleTooltip.
  ///
  /// In th, this message translates to:
  /// **'เครื่องคิดเลข'**
  String get calculatorToggleTooltip;

  /// No description provided for @calculatorDivideByTwoTooltip.
  ///
  /// In th, this message translates to:
  /// **'หารครึ่ง (÷2)'**
  String get calculatorDivideByTwoTooltip;

  /// No description provided for @calculatorBackspaceTooltip.
  ///
  /// In th, this message translates to:
  /// **'ลบทีละตัว'**
  String get calculatorBackspaceTooltip;

  /// No description provided for @calculatorApplyTooltip.
  ///
  /// In th, this message translates to:
  /// **'คำนวณผลลัพธ์ (=)'**
  String get calculatorApplyTooltip;

  /// No description provided for @calculatorDivByZeroError.
  ///
  /// In th, this message translates to:
  /// **'หารด้วย 0 ไม่ได้'**
  String get calculatorDivByZeroError;

  /// No description provided for @calculatorInvalidExpression.
  ///
  /// In th, this message translates to:
  /// **'สูตรคำนวณไม่ถูกต้อง'**
  String get calculatorInvalidExpression;

  /// No description provided for @calculatorPreviewPrefix.
  ///
  /// In th, this message translates to:
  /// **'ผลลัพธ์'**
  String get calculatorPreviewPrefix;

  /// No description provided for @spendingCalendarTitle.
  ///
  /// In th, this message translates to:
  /// **'ปฏิทินรายจ่าย'**
  String get spendingCalendarTitle;

  /// No description provided for @spendingCalendarTooltip.
  ///
  /// In th, this message translates to:
  /// **'ปฏิทินรายจ่ายรายวัน'**
  String get spendingCalendarTooltip;

  /// No description provided for @spendingCalendarTotalExpense.
  ///
  /// In th, this message translates to:
  /// **'รายจ่ายรวม'**
  String get spendingCalendarTotalExpense;

  /// No description provided for @spendingCalendarTotalIncome.
  ///
  /// In th, this message translates to:
  /// **'รายรับรวม'**
  String get spendingCalendarTotalIncome;

  /// No description provided for @spendingCalendarDailyAvg.
  ///
  /// In th, this message translates to:
  /// **'เฉลี่ย/วัน'**
  String get spendingCalendarDailyAvg;

  /// No description provided for @spendingCalendarNoSpendDays.
  ///
  /// In th, this message translates to:
  /// **'วันไม่ใช้เงิน'**
  String get spendingCalendarNoSpendDays;

  /// No description provided for @spendingCalendarDaysUnit.
  ///
  /// In th, this message translates to:
  /// **'{count} วัน'**
  String spendingCalendarDaysUnit(int count);

  /// No description provided for @spendingCalendarExcludeFixCost.
  ///
  /// In th, this message translates to:
  /// **'ตัด Fix Cost'**
  String get spendingCalendarExcludeFixCost;

  /// No description provided for @spendingCalendarExcludedNote.
  ///
  /// In th, this message translates to:
  /// **'ซ่อน Fix Cost/โครงการ {amount}'**
  String spendingCalendarExcludedNote(String amount);

  /// No description provided for @spendingCalendarAddOnDay.
  ///
  /// In th, this message translates to:
  /// **'จดรายการวันนี้'**
  String get spendingCalendarAddOnDay;

  /// No description provided for @spendingCalendarNoTransactions.
  ///
  /// In th, this message translates to:
  /// **'ไม่มีรายการในวันนี้'**
  String get spendingCalendarNoTransactions;

  /// No description provided for @spendingCalendarNoSpendBadge.
  ///
  /// In th, this message translates to:
  /// **'วันไม่ใช้เงิน ✨'**
  String get spendingCalendarNoSpendBadge;

  /// No description provided for @spendingCalendarHeatLegendLow.
  ///
  /// In th, this message translates to:
  /// **'น้อย'**
  String get spendingCalendarHeatLegendLow;

  /// No description provided for @spendingCalendarHeatLegendHigh.
  ///
  /// In th, this message translates to:
  /// **'หนัก'**
  String get spendingCalendarHeatLegendHigh;

  /// No description provided for @spendingCalendarTodayChip.
  ///
  /// In th, this message translates to:
  /// **'วันนี้'**
  String get spendingCalendarTodayChip;

  /// No description provided for @spendingCalendarDayItemsCount.
  ///
  /// In th, this message translates to:
  /// **'{count} รายการ'**
  String spendingCalendarDayItemsCount(int count);

  /// No description provided for @spendingCalendarHighestDay.
  ///
  /// In th, this message translates to:
  /// **'วันจ่ายหนักสุด: วันที่ {day} ({amount})'**
  String spendingCalendarHighestDay(int day, String amount);

  /// No description provided for @netWorthTrendTitle.
  ///
  /// In th, this message translates to:
  /// **'กราฟความมั่งคั่งสุทธิ'**
  String get netWorthTrendTitle;

  /// No description provided for @netWorthTrendSubtitle.
  ///
  /// In th, this message translates to:
  /// **'ติดตามการเติบโตของสินทรัพย์สุทธิย้อนหลัง'**
  String get netWorthTrendSubtitle;

  /// No description provided for @netWorthTrendRange6M.
  ///
  /// In th, this message translates to:
  /// **'6 เดือน'**
  String get netWorthTrendRange6M;

  /// No description provided for @netWorthTrendRange1Y.
  ///
  /// In th, this message translates to:
  /// **'1 ปี'**
  String get netWorthTrendRange1Y;

  /// No description provided for @netWorthTrendRange2Y.
  ///
  /// In th, this message translates to:
  /// **'2 ปี'**
  String get netWorthTrendRange2Y;

  /// No description provided for @netWorthTrendRangeAll.
  ///
  /// In th, this message translates to:
  /// **'ทั้งหมด'**
  String get netWorthTrendRangeAll;

  /// No description provided for @netWorthTrendSeriesNet.
  ///
  /// In th, this message translates to:
  /// **'ความมั่งคั่งสุทธิ'**
  String get netWorthTrendSeriesNet;

  /// No description provided for @netWorthTrendSeriesAssets.
  ///
  /// In th, this message translates to:
  /// **'สินทรัพย์รวม'**
  String get netWorthTrendSeriesAssets;

  /// No description provided for @netWorthTrendSeriesLiabilities.
  ///
  /// In th, this message translates to:
  /// **'หนี้สินรวม'**
  String get netWorthTrendSeriesLiabilities;

  /// No description provided for @netWorthTrendIncludeInsurance.
  ///
  /// In th, this message translates to:
  /// **'รวมประกันออมทรัพย์'**
  String get netWorthTrendIncludeInsurance;

  /// No description provided for @netWorthTrendMomChange.
  ///
  /// In th, this message translates to:
  /// **'เทียบเดือนก่อน'**
  String get netWorthTrendMomChange;

  /// No description provided for @netWorthTrendYtdChange.
  ///
  /// In th, this message translates to:
  /// **'เทียบต้นปี (YTD)'**
  String get netWorthTrendYtdChange;

  /// No description provided for @netWorthTrendAllTimeHigh.
  ///
  /// In th, this message translates to:
  /// **'สูงสุดในช่วงนี้'**
  String get netWorthTrendAllTimeHigh;

  /// No description provided for @netWorthTrendAvgMonthly.
  ///
  /// In th, this message translates to:
  /// **'เฉลี่ย/เดือน'**
  String get netWorthTrendAvgMonthly;

  /// No description provided for @netWorthTrendBreakdownCash.
  ///
  /// In th, this message translates to:
  /// **'เงินสด/บัญชี'**
  String get netWorthTrendBreakdownCash;

  /// No description provided for @netWorthTrendBreakdownInvest.
  ///
  /// In th, this message translates to:
  /// **'พอร์ตลงทุน'**
  String get netWorthTrendBreakdownInvest;

  /// No description provided for @netWorthTrendBreakdownInsurance.
  ///
  /// In th, this message translates to:
  /// **'ประกันออมทรัพย์'**
  String get netWorthTrendBreakdownInsurance;

  /// No description provided for @netWorthTrendBreakdownDebt.
  ///
  /// In th, this message translates to:
  /// **'หนี้สินรวม'**
  String get netWorthTrendBreakdownDebt;

  /// No description provided for @netWorthTrendMonthlyTable.
  ///
  /// In th, this message translates to:
  /// **'สรุปรายเดือน'**
  String get netWorthTrendMonthlyTable;

  /// No description provided for @netWorthTrendLandscapeTooltip.
  ///
  /// In th, this message translates to:
  /// **'สลับแนวนอนเต็มจอ'**
  String get netWorthTrendLandscapeTooltip;

  /// No description provided for @netWorthTrendEmpty.
  ///
  /// In th, this message translates to:
  /// **'ยังไม่มีข้อมูลเพียงพอสำหรับสร้างกราฟ'**
  String get netWorthTrendEmpty;

  /// No description provided for @notificationSettingsTitle.
  ///
  /// In th, this message translates to:
  /// **'การแจ้งเตือน'**
  String get notificationSettingsTitle;

  /// No description provided for @notificationSettingsSubtitle.
  ///
  /// In th, this message translates to:
  /// **'เตือนวันจ่ายบัตรเครดิต บิลประจำ ประกัน และจดรายจ่าย'**
  String get notificationSettingsSubtitle;

  /// No description provided for @notificationMasterToggle.
  ///
  /// In th, this message translates to:
  /// **'เปิดใช้งานการแจ้งเตือน'**
  String get notificationMasterToggle;

  /// No description provided for @notificationMasterToggleDesc.
  ///
  /// In th, this message translates to:
  /// **'ส่งแจ้งเตือนจริงบนมือถือ Android แม้ไม่ได้เปิดแอป'**
  String get notificationMasterToggleDesc;

  /// No description provided for @notificationAndroidOnlyNote.
  ///
  /// In th, this message translates to:
  /// **'การแจ้งเตือนแบบเด้งบนหน้าจอทำงานบนแอป Android (OPPO Find X9) แต่คุณสามารถตั้งค่าและดูตารางแจ้งเตือนล่วงหน้าได้ที่นี่'**
  String get notificationAndroidOnlyNote;

  /// No description provided for @notificationCreditCardTitle.
  ///
  /// In th, this message translates to:
  /// **'วันครบกำหนดจ่ายบัตรเครดิต'**
  String get notificationCreditCardTitle;

  /// No description provided for @notificationRecurringTitle.
  ///
  /// In th, this message translates to:
  /// **'รายการประจำและบิล'**
  String get notificationRecurringTitle;

  /// No description provided for @notificationInsuranceTitle.
  ///
  /// In th, this message translates to:
  /// **'วันครบกำหนดชำระเบี้ยประกัน'**
  String get notificationInsuranceTitle;

  /// No description provided for @notificationDailyTitle.
  ///
  /// In th, this message translates to:
  /// **'เตือนจดรายจ่ายประจำวัน'**
  String get notificationDailyTitle;

  /// No description provided for @notificationDailyDesc.
  ///
  /// In th, this message translates to:
  /// **'เตือนให้สรุปจดรายรับ-รายจ่ายประจำวัน'**
  String get notificationDailyDesc;

  /// No description provided for @notificationDaysBefore.
  ///
  /// In th, this message translates to:
  /// **'เตือนล่วงหน้า {days} วัน'**
  String notificationDaysBefore(int days);

  /// No description provided for @notificationSameDayOnly.
  ///
  /// In th, this message translates to:
  /// **'วันครบกำหนดเท่านั้น'**
  String get notificationSameDayOnly;

  /// No description provided for @notificationReminderTime.
  ///
  /// In th, this message translates to:
  /// **'เวลาแจ้งเตือน'**
  String get notificationReminderTime;

  /// No description provided for @notificationBillTimeTitle.
  ///
  /// In th, this message translates to:
  /// **'เวลาเตือนบิลและกำหนดชำระ'**
  String get notificationBillTimeTitle;

  /// No description provided for @notificationSendTestButton.
  ///
  /// In th, this message translates to:
  /// **'ส่งแจ้งเตือนทดสอบ'**
  String get notificationSendTestButton;

  /// No description provided for @notificationTestSent.
  ///
  /// In th, this message translates to:
  /// **'ส่งแจ้งเตือนทดสอบแล้ว (ตรวจสอบแถบแจ้งเตือนด้านบน)'**
  String get notificationTestSent;

  /// No description provided for @notificationTestAndroidOnly.
  ///
  /// In th, this message translates to:
  /// **'ปุ่มทดสอบแจ้งเตือนใช้ได้บนแอป Android เท่านั้น'**
  String get notificationTestAndroidOnly;

  /// No description provided for @notificationResynced.
  ///
  /// In th, this message translates to:
  /// **'อัปเดตตารางแจ้งเตือนเรียบร้อยแล้ว ({count} รายการ)'**
  String notificationResynced(int count);

  /// No description provided for @notificationUpcomingHeader.
  ///
  /// In th, this message translates to:
  /// **'ตารางแจ้งเตือนล่วงหน้า ({count})'**
  String notificationUpcomingHeader(int count);

  /// No description provided for @notificationUpcomingEmpty.
  ///
  /// In th, this message translates to:
  /// **'ยังไม่มีรายการแจ้งเตือนล่วงหน้าในช่วงนี้'**
  String get notificationUpcomingEmpty;

  /// No description provided for @notificationDailyRepeatLabel.
  ///
  /// In th, this message translates to:
  /// **'เตือนซ้ำทุกวัน'**
  String get notificationDailyRepeatLabel;

  /// No description provided for @slipScannerSettingsTitle.
  ///
  /// In th, this message translates to:
  /// **'สแกนสลิปด้วย AI (Gemini)'**
  String get slipScannerSettingsTitle;

  /// No description provided for @slipScannerSettingsSubtitle.
  ///
  /// In th, this message translates to:
  /// **'ตั้งค่า Gemini API Key ฟรี เพื่ออ่านสลิปธนาคารไทยอัตโนมัติ'**
  String get slipScannerSettingsSubtitle;

  /// No description provided for @slipScannerButtonLabel.
  ///
  /// In th, this message translates to:
  /// **'สแกนสลิป'**
  String get slipScannerButtonLabel;

  /// No description provided for @slipScannerApiKeyLabel.
  ///
  /// In th, this message translates to:
  /// **'Gemini API Key'**
  String get slipScannerApiKeyLabel;

  /// No description provided for @slipScannerApiKeyHint.
  ///
  /// In th, this message translates to:
  /// **'วาง API Key จาก Google AI Studio (aistudio.google.com)'**
  String get slipScannerApiKeyHint;

  /// No description provided for @slipScannerApiKeyGuide.
  ///
  /// In th, this message translates to:
  /// **'รับ API Key ฟรีได้ที่ aistudio.google.com → Get API key → Create API key จากนั้นนำมาวางที่นี่ (เก็บแบบเข้ารหัสในเครื่องของคุณเท่านั้น)'**
  String get slipScannerApiKeyGuide;

  /// No description provided for @slipScannerModelLabel.
  ///
  /// In th, this message translates to:
  /// **'โมเดล AI ที่ใช้'**
  String get slipScannerModelLabel;

  /// No description provided for @slipScannerSaveKey.
  ///
  /// In th, this message translates to:
  /// **'บันทึก API Key'**
  String get slipScannerSaveKey;

  /// No description provided for @slipScannerClearKey.
  ///
  /// In th, this message translates to:
  /// **'ลบคีย์'**
  String get slipScannerClearKey;

  /// No description provided for @slipScannerTestConnection.
  ///
  /// In th, this message translates to:
  /// **'ทดสอบการเชื่อมต่อ'**
  String get slipScannerTestConnection;

  /// No description provided for @slipScannerKeySaved.
  ///
  /// In th, this message translates to:
  /// **'บันทึก Gemini API Key เรียบร้อยแล้ว'**
  String get slipScannerKeySaved;

  /// No description provided for @slipScannerKeyCleared.
  ///
  /// In th, this message translates to:
  /// **'ลบ Gemini API Key ออกจากเครื่องแล้ว'**
  String get slipScannerKeyCleared;

  /// No description provided for @slipScannerTestSuccess.
  ///
  /// In th, this message translates to:
  /// **'เชื่อมต่อ Gemini AI สำเร็จ พร้อมสแกนสลิปแล้ว!'**
  String get slipScannerTestSuccess;

  /// No description provided for @slipScannerReviewTitle.
  ///
  /// In th, this message translates to:
  /// **'ผลการอ่านสลิป'**
  String get slipScannerReviewTitle;

  /// No description provided for @slipScannerScanning.
  ///
  /// In th, this message translates to:
  /// **'กำลังอ่านสลิปด้วย Gemini AI...'**
  String get slipScannerScanning;

  /// No description provided for @slipScannerMissingKeyTitle.
  ///
  /// In th, this message translates to:
  /// **'ยังไม่ได้ตั้งค่า Gemini API Key'**
  String get slipScannerMissingKeyTitle;

  /// No description provided for @slipScannerMissingKeyDesc.
  ///
  /// In th, this message translates to:
  /// **'ตั้งค่า API Key ฟรี 1 ครั้ง เพื่ออ่านสลิปธนาคารไทยอัตโนมัติครบทุกช่อง'**
  String get slipScannerMissingKeyDesc;

  /// No description provided for @slipScannerOpenSettings.
  ///
  /// In th, this message translates to:
  /// **'ไปตั้งค่า API Key'**
  String get slipScannerOpenSettings;

  /// No description provided for @slipScannerApplyButton.
  ///
  /// In th, this message translates to:
  /// **'เติมลงหน้าจดรายการ'**
  String get slipScannerApplyButton;

  /// No description provided for @slipScannerPickAnother.
  ///
  /// In th, this message translates to:
  /// **'เลือกรูปอื่น'**
  String get slipScannerPickAnother;

  /// No description provided for @slipScannerDuplicateWarning.
  ///
  /// In th, this message translates to:
  /// **'พบรายการที่คล้ายกันในระบบแล้ว (สลิปนี้อาจเคยบันทึกไปแล้ว)'**
  String get slipScannerDuplicateWarning;

  /// No description provided for @slipScannerFieldAmount.
  ///
  /// In th, this message translates to:
  /// **'จำนวนเงิน'**
  String get slipScannerFieldAmount;

  /// No description provided for @slipScannerFieldFee.
  ///
  /// In th, this message translates to:
  /// **'ค่าธรรมเนียม'**
  String get slipScannerFieldFee;

  /// No description provided for @slipScannerFieldDate.
  ///
  /// In th, this message translates to:
  /// **'วันและเวลา'**
  String get slipScannerFieldDate;

  /// No description provided for @slipScannerFieldBank.
  ///
  /// In th, this message translates to:
  /// **'ธนาคารต้นทาง'**
  String get slipScannerFieldBank;

  /// No description provided for @slipScannerFieldAccount.
  ///
  /// In th, this message translates to:
  /// **'บัญชีที่จับคู่ได้'**
  String get slipScannerFieldAccount;

  /// No description provided for @slipScannerFieldRecipient.
  ///
  /// In th, this message translates to:
  /// **'ผู้รับ / ร้านค้า'**
  String get slipScannerFieldRecipient;

  /// No description provided for @slipScannerFieldCategory.
  ///
  /// In th, this message translates to:
  /// **'หมวดหมู่ที่แนะนำ'**
  String get slipScannerFieldCategory;

  /// No description provided for @slipScannerFieldRef.
  ///
  /// In th, this message translates to:
  /// **'รหัสอ้างอิง'**
  String get slipScannerFieldRef;

  /// No description provided for @slipScannerErrorInvalidKey.
  ///
  /// In th, this message translates to:
  /// **'API Key ไม่ถูกต้อง กรุณาตรวจสอบในหน้าตั้งค่า'**
  String get slipScannerErrorInvalidKey;

  /// No description provided for @slipScannerErrorQuota.
  ///
  /// In th, this message translates to:
  /// **'โควต้า API ชั่วคราวเต็ม กรุณารอสักครู่แล้วลองใหม่'**
  String get slipScannerErrorQuota;

  /// No description provided for @slipScannerErrorNotSlip.
  ///
  /// In th, this message translates to:
  /// **'รูปภาพนี้ไม่ใช่สลิปโอนเงินหรือไม่สามารถอ่านยอดเงินได้'**
  String get slipScannerErrorNotSlip;

  /// No description provided for @slipScannerErrorNetwork.
  ///
  /// In th, this message translates to:
  /// **'ไม่สามารถเชื่อมต่ออินเทอร์เน็ตได้ กรุณาตรวจสอบสัญญาณแล้วลองใหม่'**
  String get slipScannerErrorNetwork;

  /// No description provided for @slipScannerShareTip.
  ///
  /// In th, this message translates to:
  /// **'เคล็ดลับบน Android: โอนเงินเสร็จในแอปธนาคารแล้วกด \'แชร์\' → เลือก \'OURS\' เพื่อสแกนทันที'**
  String get slipScannerShareTip;

  /// No description provided for @slipScannerKeyConfigured.
  ///
  /// In th, this message translates to:
  /// **'ตั้งค่า API Key แล้ว'**
  String get slipScannerKeyConfigured;

  /// No description provided for @slipScannerKeyNotConfigured.
  ///
  /// In th, this message translates to:
  /// **'ยังไม่ได้ตั้งค่า API Key'**
  String get slipScannerKeyNotConfigured;

  /// No description provided for @slipScannerRetry.
  ///
  /// In th, this message translates to:
  /// **'ลองใหม่'**
  String get slipScannerRetry;

  /// No description provided for @slipScannerAuthRequiredTitle.
  ///
  /// In th, this message translates to:
  /// **'กรุณาเข้าสู่ระบบก่อนสแกนสลิป'**
  String get slipScannerAuthRequiredTitle;

  /// No description provided for @slipScannerAuthRequiredDesc.
  ///
  /// In th, this message translates to:
  /// **'เพื่อความปลอดภัยของระบบ AI กรุณาเข้าสู่ระบบบัญชีของคุณก่อนใช้งานสแกนสลิป'**
  String get slipScannerAuthRequiredDesc;

  /// No description provided for @slipScannerSignInButton.
  ///
  /// In th, this message translates to:
  /// **'เข้าสู่ระบบ'**
  String get slipScannerSignInButton;

  /// No description provided for @slipScannerErrorServerUnavailable.
  ///
  /// In th, this message translates to:
  /// **'บริการสแกนสลิปบนเซิร์ฟเวอร์ยังไม่พร้อมใช้งาน กรุณาตรวจสอบการตั้งค่า Supabase'**
  String get slipScannerErrorServerUnavailable;

  /// No description provided for @slipScannerErrorImageTooLarge.
  ///
  /// In th, this message translates to:
  /// **'ไฟล์รูปภาพมีขนาดใหญ่เกิน 10 MB กรุณาเลือกรูปที่เล็กลง'**
  String get slipScannerErrorImageTooLarge;

  /// No description provided for @slipScannerErrorAiFailed.
  ///
  /// In th, this message translates to:
  /// **'ไม่สามารถอ่านสลิปได้ชั่วคราว กรุณาลองใหม่อีกครั้ง'**
  String get slipScannerErrorAiFailed;

  /// No description provided for @notificationTestShort.
  ///
  /// In th, this message translates to:
  /// **'ทดสอบ'**
  String get notificationTestShort;

  /// No description provided for @notificationShowAllUpcoming.
  ///
  /// In th, this message translates to:
  /// **'ดูทั้งหมด ({count})'**
  String notificationShowAllUpcoming(int count);

  /// No description provided for @notificationShowLessUpcoming.
  ///
  /// In th, this message translates to:
  /// **'ย่อรายการ'**
  String get notificationShowLessUpcoming;

  /// No description provided for @whtQuickCalcLabel.
  ///
  /// In th, this message translates to:
  /// **'คำนวณอัตโนมัติ'**
  String get whtQuickCalcLabel;

  /// No description provided for @whtEnterAmountFirst.
  ///
  /// In th, this message translates to:
  /// **'กรุณากรอกจำนวนเงินก่อนกดคำนวณภาษี'**
  String get whtEnterAmountFirst;

  /// No description provided for @whtFieldLabel.
  ///
  /// In th, this message translates to:
  /// **'ภาษีหัก ณ ที่จ่าย (บาท)'**
  String get whtFieldLabel;

  /// No description provided for @whtShortLabel.
  ///
  /// In th, this message translates to:
  /// **'หัก ณ ที่จ่าย'**
  String get whtShortLabel;

  /// No description provided for @whtRateNone.
  ///
  /// In th, this message translates to:
  /// **'ไม่หัก'**
  String get whtRateNone;

  /// No description provided for @whtGrossAmountLabel.
  ///
  /// In th, this message translates to:
  /// **'จำนวนเงินก่อนหักภาษี (บาท)'**
  String get whtGrossAmountLabel;

  /// No description provided for @whtNetCreditedLabel.
  ///
  /// In th, this message translates to:
  /// **'ยอดสุทธิเข้าบัญชีจริง'**
  String get whtNetCreditedLabel;

  /// No description provided for @whtBatchRateLabel.
  ///
  /// In th, this message translates to:
  /// **'ภาษีหัก ณ ที่จ่ายทั้งรอบ'**
  String get whtBatchRateLabel;

  /// No description provided for @whtBatchGrossTotal.
  ///
  /// In th, this message translates to:
  /// **'ยอดรวมก่อนหัก'**
  String get whtBatchGrossTotal;

  /// No description provided for @whtBatchTotal.
  ///
  /// In th, this message translates to:
  /// **'รวมภาษีหัก ณ ที่จ่าย'**
  String get whtBatchTotal;

  /// No description provided for @invTabDividends.
  ///
  /// In th, this message translates to:
  /// **'ปันผล/ดอกเบี้ย'**
  String get invTabDividends;

  /// No description provided for @invDividendHeroTitle.
  ///
  /// In th, this message translates to:
  /// **'ปันผล/ดอกเบี้ยสุทธิรวม'**
  String get invDividendHeroTitle;

  /// No description provided for @invDividendHeroYearTitle.
  ///
  /// In th, this message translates to:
  /// **'ปันผล/ดอกเบี้ย ปี ค.ศ. {year}'**
  String invDividendHeroYearTitle(int year);

  /// No description provided for @invDividendGrossLabel.
  ///
  /// In th, this message translates to:
  /// **'ก่อนหักภาษี'**
  String get invDividendGrossLabel;

  /// No description provided for @invDividendWhtLabel.
  ///
  /// In th, this message translates to:
  /// **'หัก ณ ที่จ่าย'**
  String get invDividendWhtLabel;

  /// No description provided for @invDividendCountLabel.
  ///
  /// In th, this message translates to:
  /// **'จำนวนรายการ'**
  String get invDividendCountLabel;

  /// No description provided for @invDividendItemsCount.
  ///
  /// In th, this message translates to:
  /// **'{count} รายการ'**
  String invDividendItemsCount(int count);

  /// No description provided for @invDividendEmpty.
  ///
  /// In th, this message translates to:
  /// **'ยังไม่มีประวัติเงินปันผลหรือดอกเบี้ย'**
  String get invDividendEmpty;

  /// No description provided for @invDividendNoMatch.
  ///
  /// In th, this message translates to:
  /// **'ไม่พบรายการปันผลที่ตรงกับคำค้นหา'**
  String get invDividendNoMatch;

  /// No description provided for @invDividendSearchHint.
  ///
  /// In th, this message translates to:
  /// **'ค้นหาชื่อหุ้น บัญชี หรือบันทึก...'**
  String get invDividendSearchHint;

  /// No description provided for @invDividendRecordAction.
  ///
  /// In th, this message translates to:
  /// **'บันทึกปันผล / ดอกเบี้ย'**
  String get invDividendRecordAction;

  /// No description provided for @invDividendEditTitle.
  ///
  /// In th, this message translates to:
  /// **'แก้ไขเงินปันผล / ดอกเบี้ย'**
  String get invDividendEditTitle;

  /// No description provided for @invDividendSaveChanges.
  ///
  /// In th, this message translates to:
  /// **'บันทึกการแก้ไข'**
  String get invDividendSaveChanges;

  /// No description provided for @invDividendDateLabel.
  ///
  /// In th, this message translates to:
  /// **'วันที่รับปันผล / ดอกเบี้ย'**
  String get invDividendDateLabel;

  /// No description provided for @invDividendTypeDividend.
  ///
  /// In th, this message translates to:
  /// **'ปันผล'**
  String get invDividendTypeDividend;

  /// No description provided for @invDividendTypeInterest.
  ///
  /// In th, this message translates to:
  /// **'ดอกเบี้ย'**
  String get invDividendTypeInterest;

  /// No description provided for @invDividendTypeCoupon.
  ///
  /// In th, this message translates to:
  /// **'คูปอง'**
  String get invDividendTypeCoupon;

  /// No description provided for @invDividendTypeOther.
  ///
  /// In th, this message translates to:
  /// **'อื่นๆ'**
  String get invDividendTypeOther;

  /// No description provided for @invDividendForeignBadge.
  ///
  /// In th, this message translates to:
  /// **'ต่างประเทศ'**
  String get invDividendForeignBadge;

  /// No description provided for @invDividendThaiBadge.
  ///
  /// In th, this message translates to:
  /// **'ในประเทศ'**
  String get invDividendThaiBadge;

  /// No description provided for @invDividendViewForAsset.
  ///
  /// In th, this message translates to:
  /// **'ดูประวัติปันผลของสินทรัพย์นี้'**
  String get invDividendViewForAsset;

  /// No description provided for @invDividendEditAction.
  ///
  /// In th, this message translates to:
  /// **'แก้ไขรายการปันผล'**
  String get invDividendEditAction;

  /// No description provided for @invDividendDeleteAction.
  ///
  /// In th, this message translates to:
  /// **'ลบรายการปันผล'**
  String get invDividendDeleteAction;

  /// No description provided for @invDividendDeleteTitle.
  ///
  /// In th, this message translates to:
  /// **'ยืนยันลบรายการปันผล'**
  String get invDividendDeleteTitle;

  /// No description provided for @invDividendDeleteBody.
  ///
  /// In th, this message translates to:
  /// **'ต้องการลบรายการปันผล/ดอกเบี้ยของ {symbol} ใช่หรือไม่? รายการในบัญชีเงินสดจะถูกลบไปด้วย'**
  String invDividendDeleteBody(String symbol);

  /// No description provided for @invDividendDeleted.
  ///
  /// In th, this message translates to:
  /// **'ลบรายการปันผลเรียบร้อยแล้ว'**
  String get invDividendDeleted;

  /// No description provided for @invDividendTotalReceived.
  ///
  /// In th, this message translates to:
  /// **'ปันผลสะสม'**
  String get invDividendTotalReceived;

  /// No description provided for @invManageInInvestments.
  ///
  /// In th, this message translates to:
  /// **'จัดการในหน้าการลงทุน'**
  String get invManageInInvestments;

  /// No description provided for @invManageDividendHint.
  ///
  /// In th, this message translates to:
  /// **'แก้ไขข้อมูลและภาษีได้ที่แท็บปันผล/ดอกเบี้ย'**
  String get invManageDividendHint;

  /// No description provided for @invManageTradeHint.
  ///
  /// In th, this message translates to:
  /// **'ดูและจัดการได้ที่หน้าพอร์ตการลงทุน'**
  String get invManageTradeHint;

  /// No description provided for @invLinkedBuyTitle.
  ///
  /// In th, this message translates to:
  /// **'ซื้อสินทรัพย์ลงทุน'**
  String get invLinkedBuyTitle;

  /// No description provided for @invLinkedSellTitle.
  ///
  /// In th, this message translates to:
  /// **'ขายสินทรัพย์ลงทุน'**
  String get invLinkedSellTitle;

  /// No description provided for @invLinkedIncomeTitle.
  ///
  /// In th, this message translates to:
  /// **'เงินปันผล / ดอกเบี้ย'**
  String get invLinkedIncomeTitle;

  /// No description provided for @invLinkedTradeInfo.
  ///
  /// In th, this message translates to:
  /// **'รายการนี้เชื่อมโยงกับพอร์ตการลงทุน เพื่อรักษาความถูกต้องของข้อมูล FIFO และกำไร/ขาดทุน กรุณาจัดการผ่านเมนูการลงทุน'**
  String get invLinkedTradeInfo;

  /// No description provided for @invLinkedIncomeInfo.
  ///
  /// In th, this message translates to:
  /// **'รายการนี้เชื่อมโยงกับประวัติปันผลในพอร์ตการลงทุน เพื่อรักษาความถูกต้องของภาษีและยอดสรุป กรุณาแก้ไขหรือลบผ่านแท็บ \"ปันผล/ดอกเบี้ย\" ในเมนูการลงทุน'**
  String get invLinkedIncomeInfo;

  /// No description provided for @invOpenInvestments.
  ///
  /// In th, this message translates to:
  /// **'ไปที่เมนูลงทุน'**
  String get invOpenInvestments;

  /// No description provided for @invTaxStatusLabel.
  ///
  /// In th, this message translates to:
  /// **'ประเภทภาษีเงินได้'**
  String get invTaxStatusLabel;

  /// No description provided for @invExportMenuTitle.
  ///
  /// In th, this message translates to:
  /// **'ส่งออกพอร์ตเพื่อจัดพอร์ต / Rebalance'**
  String get invExportMenuTitle;

  /// No description provided for @invExportSheetSubtitle.
  ///
  /// In th, this message translates to:
  /// **'ส่งออกสินทรัพย์ทั้งหมดพร้อมสูตรคำนวณ Rebalance หรือคัดลอกให้ AI วิเคราะห์'**
  String get invExportSheetSubtitle;

  /// No description provided for @invExportScopeLabel.
  ///
  /// In th, this message translates to:
  /// **'ขอบเขตข้อมูล'**
  String get invExportScopeLabel;

  /// No description provided for @invExportScopeAll.
  ///
  /// In th, this message translates to:
  /// **'ทั้งพอร์ตรวม'**
  String get invExportScopeAll;

  /// No description provided for @invExportScopeCurrent.
  ///
  /// In th, this message translates to:
  /// **'เฉพาะพอร์ต · {name}'**
  String invExportScopeCurrent(String name);

  /// No description provided for @invExportIncludeCashTitle.
  ///
  /// In th, this message translates to:
  /// **'รวมเงินสด / FCD / เงินรอลงทุนต่างประเทศ'**
  String get invExportIncludeCashTitle;

  /// No description provided for @invExportIncludeCashDesc.
  ///
  /// In th, this message translates to:
  /// **'เพิ่มแถว Cash (THB, FCD, Offshore) เพื่อดูสัดส่วนเงินสดเทียบพอร์ตลงทุน (ไม่ใส่เลขบัญชี)'**
  String get invExportIncludeCashDesc;

  /// No description provided for @invExportPreviewAssets.
  ///
  /// In th, this message translates to:
  /// **'{count} สินทรัพย์'**
  String invExportPreviewAssets(int count);

  /// No description provided for @invExportPreviewCashBuckets.
  ///
  /// In th, this message translates to:
  /// **'{count} กลุ่มเงินสด'**
  String invExportPreviewCashBuckets(int count);

  /// No description provided for @invExportPreviewTotal.
  ///
  /// In th, this message translates to:
  /// **'มูลค่ารวมที่จะส่งออก'**
  String get invExportPreviewTotal;

  /// No description provided for @invExportExcelAction.
  ///
  /// In th, this message translates to:
  /// **'ส่งออกไฟล์ Excel พร้อมสูตร Rebalance (.xlsx)'**
  String get invExportExcelAction;

  /// No description provided for @invExportCopyAiAction.
  ///
  /// In th, this message translates to:
  /// **'คัดลอกสรุปส่งให้ AI (Markdown)'**
  String get invExportCopyAiAction;

  /// No description provided for @invExportShareAiAction.
  ///
  /// In th, this message translates to:
  /// **'แชร์ข้อความสรุป'**
  String get invExportShareAiAction;

  /// No description provided for @invExportExcelSuccess.
  ///
  /// In th, this message translates to:
  /// **'ส่งออกไฟล์ Excel เรียบร้อยแล้ว'**
  String get invExportExcelSuccess;

  /// No description provided for @invExportCopiedAi.
  ///
  /// In th, this message translates to:
  /// **'คัดลอกสรุปพอร์ตพร้อมส่งให้ AI แล้ว'**
  String get invExportCopiedAi;

  /// No description provided for @invExportStalePriceNote.
  ///
  /// In th, this message translates to:
  /// **'มี {count} สินทรัพย์ที่ราคายังไม่อัปเดตเกิน 7 วัน'**
  String invExportStalePriceNote(int count);

  /// No description provided for @invExportEmptyNote.
  ///
  /// In th, this message translates to:
  /// **'ยังไม่มีสินทรัพย์หรือยอดเงินสดให้ส่งออก'**
  String get invExportEmptyNote;

  /// No description provided for @editTxSetRecurringTitle.
  ///
  /// In th, this message translates to:
  /// **'ตั้งเป็นรายการประจำ (Recurring)'**
  String get editTxSetRecurringTitle;

  /// No description provided for @editTxSetRecurringSubtitle.
  ///
  /// In th, this message translates to:
  /// **'สร้างกฎบันทึกซ้ำอัตโนมัติจากรายการนี้'**
  String get editTxSetRecurringSubtitle;

  /// No description provided for @editTxRecurringLinkedTitle.
  ///
  /// In th, this message translates to:
  /// **'ผูกกับรายการประจำแล้ว'**
  String get editTxRecurringLinkedTitle;

  /// No description provided for @editTxRecurringEditRule.
  ///
  /// In th, this message translates to:
  /// **'แก้ไขกฎ'**
  String get editTxRecurringEditRule;

  /// No description provided for @editTxRecurringFrequency.
  ///
  /// In th, this message translates to:
  /// **'ความถี่ (Frequency)'**
  String get editTxRecurringFrequency;

  /// No description provided for @editTxRecurringFreqDaily.
  ///
  /// In th, this message translates to:
  /// **'ทุกวัน (Daily)'**
  String get editTxRecurringFreqDaily;

  /// No description provided for @editTxRecurringFreqWeekly.
  ///
  /// In th, this message translates to:
  /// **'ทุกสัปดาห์ (Weekly)'**
  String get editTxRecurringFreqWeekly;

  /// No description provided for @editTxRecurringFreqMonthly.
  ///
  /// In th, this message translates to:
  /// **'ทุกเดือน (Monthly)'**
  String get editTxRecurringFreqMonthly;

  /// No description provided for @editTxRecurringFreqYearly.
  ///
  /// In th, this message translates to:
  /// **'ทุกปี (Yearly)'**
  String get editTxRecurringFreqYearly;

  /// No description provided for @editTxRecurringDayOfMonth.
  ///
  /// In th, this message translates to:
  /// **'ทุกวันที่ของเดือน'**
  String get editTxRecurringDayOfMonth;

  /// No description provided for @editTxRecurringDayOfMonthItem.
  ///
  /// In th, this message translates to:
  /// **'วันที่ {day} ของทุกเดือน'**
  String editTxRecurringDayOfMonthItem(int day);

  /// No description provided for @editTxRecurringDayOfWeek.
  ///
  /// In th, this message translates to:
  /// **'ทุกวันในสัปดาห์'**
  String get editTxRecurringDayOfWeek;

  /// No description provided for @editTxRecurringAutoPostTitle.
  ///
  /// In th, this message translates to:
  /// **'บันทึกรายการอัตโนมัติ (Auto-post)'**
  String get editTxRecurringAutoPostTitle;

  /// No description provided for @editTxRecurringAutoPostSubtitle.
  ///
  /// In th, this message translates to:
  /// **'บันทึกเข้าบัญชีทันทีเมื่อถึงกำหนด'**
  String get editTxRecurringAutoPostSubtitle;

  /// No description provided for @editTxRecurringNextRunPreview.
  ///
  /// In th, this message translates to:
  /// **'รอบถัดไป: {date}'**
  String editTxRecurringNextRunPreview(String date);

  /// No description provided for @editTxRecurringSelectAccount.
  ///
  /// In th, this message translates to:
  /// **'กรุณาเลือกบัญชีก่อนตั้งเป็นรายการประจำ'**
  String get editTxRecurringSelectAccount;

  /// No description provided for @assetTaxDeductionLabel.
  ///
  /// In th, this message translates to:
  /// **'สิทธิ์ลดหย่อนภาษี (กองทุนรวม)'**
  String get assetTaxDeductionLabel;

  /// No description provided for @assetTaxDeductionAuto.
  ///
  /// In th, this message translates to:
  /// **'อัตโนมัติ (ตรวจจากชื่อกองทุน)'**
  String get assetTaxDeductionAuto;

  /// No description provided for @assetTaxDeductionNone.
  ///
  /// In th, this message translates to:
  /// **'ไม่ใช่กองทุนลดหย่อนภาษี'**
  String get assetTaxDeductionNone;

  /// No description provided for @assetTaxDeductionRmf.
  ///
  /// In th, this message translates to:
  /// **'RMF (กองทุนรวมเพื่อการเลี้ยงชีพ)'**
  String get assetTaxDeductionRmf;

  /// No description provided for @assetTaxDeductionThaiEsg.
  ///
  /// In th, this message translates to:
  /// **'ThaiESG (กองทุนรวมไทยเพื่อความยั่งยืน)'**
  String get assetTaxDeductionThaiEsg;

  /// No description provided for @assetTaxDeductionThaiEsgx.
  ///
  /// In th, this message translates to:
  /// **'ThaiESGX (ไทยเพื่อความยั่งยืนแบบพิเศษ)'**
  String get assetTaxDeductionThaiEsgx;

  /// No description provided for @assetTaxDeductionSsf.
  ///
  /// In th, this message translates to:
  /// **'SSF (กองทุนรวมเพื่อการออม)'**
  String get assetTaxDeductionSsf;

  /// No description provided for @assetTaxDeductionDetected.
  ///
  /// In th, this message translates to:
  /// **'ตรวจพบอัตโนมัติ: {label}'**
  String assetTaxDeductionDetected(String label);

  /// No description provided for @assetTaxDeductionDetectedNone.
  ///
  /// In th, this message translates to:
  /// **'ตรวจพบอัตโนมัติ: กองทุนทั่วไป (ไม่ลดหย่อน)'**
  String get assetTaxDeductionDetectedNone;

  /// No description provided for @taxDeductionsAuditTitle.
  ///
  /// In th, this message translates to:
  /// **'ตรวจสอบค่าลดหย่อนและกองทุนลดหย่อนภาษี'**
  String get taxDeductionsAuditTitle;

  /// No description provided for @taxDeductionsAuditSubtitle.
  ///
  /// In th, this message translates to:
  /// **'รวมสิทธิ์ลดหย่อน {amount} • กองทุนลดหย่อนภาษี {count} รายการซื้อ'**
  String taxDeductionsAuditSubtitle(String amount, int count);

  /// No description provided for @taxDeductionsAuditEmpty.
  ///
  /// In th, this message translates to:
  /// **'ยังไม่มีรายการลดหย่อนเพิ่มเติมในปีภาษีนี้'**
  String get taxDeductionsAuditEmpty;

  /// No description provided for @taxSavingFundsSectionTitle.
  ///
  /// In th, this message translates to:
  /// **'รายการซื้อกองทุนลดหย่อนภาษีที่นำมาคำนวณ'**
  String get taxSavingFundsSectionTitle;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'th'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'th':
      return AppLocalizationsTh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
