# บันทึกความคืบหน้าโครงการ MyFinance (PROGRESS.md)

อัปเดตล่าสุด: 30 ธันวาคม 2026 (กู้คืนสินทรัพย์/ล็อตกองทุนที่ชื่อมีช่องว่างอัตโนมัติ เช่น KKP INRMF และเสริมระบบซิงค์สินทรัพย์)

- [x] **Auto-Recover Missing Investment Assets & Multi-Word Fund Symbols (`investments_dao.dart`, `app_database.dart`, `sync_service.dart`, `missing_asset_recovery_test.dart`) (30 ธ.ค. 2026)**:
  - **แก้ตัวอ่านข้อความซื้อ-ขายรองรับชื่อกองทุนที่มีช่องว่าง (`investments_dao.dart`)**:
    - เพิ่ม `parseBuyNote` และ `inferRecoveredAssetType` และปรับ regex ใน `parseSellQuantityFromNote` จาก `\S+` เป็น `.+?` เพื่อให้ชื่อกองทุนอย่าง `KKP INRMF` อ่านจำนวนหน่วย (`3473.5288`) และราคา (`17.2735`) ได้ถูกต้อง
  - **อัปเกรด `repairOrphanedBuyLotsFromTransactions` + เรียกอัตโนมัติใน `AppDatabase.beforeOpen`**:
    - หากพบธุรกรรม `investment_buy:` ที่ยังใช้งานอยู่แต่ตัวสินทรัพย์หายหรือถูกลบชั่วคราว ระบบจะกู้คืน/สร้าง `Asset` กลับด้วย ID เดิม (ตั้งประเภทเป็น `mutual_fund` อัตโนมัติสำหรับกองทุนลดหย่อนภาษีเพื่อให้หน้าภาษีนับเป็น RMF ทันที), คืนค่า `transactions.asset_id`, กู้ล็อต และคำนวณ FIFO ให้ครบถ้วนทันทีเมื่อเปิดแอป
  - **เสริมความแข็งแรงของระบบซิงค์สินทรัพย์ (`sync_service.dart`)**:
    - ใน `quickStartupSync` ดึง `_syncAssets(userId, null, pullOnly: true)` **ก่อน** ดึงล็อต/รายการขายเมื่อมีการ reconcile ธุรกรรม
    - ใน `_syncAssets` อัปโหลดสินทรัพย์ในเครื่องที่ยังขาดบนคลาวด์ และบังคับดึง `assets` เต็มชุดเมื่อมีธุรกรรมลงทุนอ้างอิงสินทรัพย์ที่ยังไม่อยู่ในเครื่อง รวมถึงคืนสถานะสินทรัพย์ที่ถูกลบหากฝั่งคลาวด์ยังใช้งานอยู่
    - ใน `_healAndReconcileInvestmentsAfterSync` อัปโหลด `_syncAssets` **ก่อน** `_syncInvestmentLots` และ `_syncInvestmentSales`
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test -j 2` ผ่าน **583/583** tests (+3 tests ใหม่ใน `missing_asset_recovery_test.dart`)

- [x] **Fresh-Device Sync Protection, Edit-Transaction Recurring & Tax-Saving Mutual Fund Deductions (`seed_data.dart`, `categories_dao.dart`, `sync_service.dart`, `cloud_vault_snapshot_helper.dart`, `recurring_engine.dart`, `edit_transaction_dialog.dart`, `tax_saving_fund_classifier.dart`, `tax_calculator_engine.dart`, `financial_reports_service.dart`, `asset_form_dialog.dart`, `tax_screen.dart`, `app_th.arb`, `app_en.arb`, tests) (30 ธ.ค. 2026)**:
  - **ป้องกันเครื่องใหม่ที่ Log in ครั้งแรกเขียนทับหมวดหมู่ Fix Cost และเครื่องเดิม (`seed_data.dart`, `categories_dao.dart`, `sync_service.dart`, `cloud_vault_snapshot_helper.dart`)**:
    - เปลี่ยนเวลาตั้งต้นของข้อมูลเริ่มต้นทั้งหมด (`accounts`, `categories`, `financial_health_settings`, `tax_rules`, `tax_residency_records` และหมวดระบบที่สร้างอัตโนมัติ) เป็น `SeedData.seedEpoch` (`2000-01-01 UTC`) ไม่ให้ดูใหม่กว่าข้อมูลจริงของผู้ใช้
    - เพิ่ม `SyncService.isDatabaseVirginSeedOnly` และตัวป้องกันใน `syncAll`: เมื่อเครื่องใหม่ที่ยังไม่มีข้อมูลผู้ใช้ Log in ครั้งแรกและพบข้อมูลบนคลาวด์ ให้ดึงข้อมูลจากคลาวด์ลงเครื่องอย่างเดียว (Force Pull) โดยไม่ส่งข้อมูลตั้งต้นขึ้นไปทับ
    - เปลี่ยน `_syncAccounts`, `_syncCategories`, และ `_syncFinancialHealthSettings` เป็น **Pull-before-Push** กรองด้วย `SyncService.shouldPushRowOverCloud` และบันทึก `categories.exclude_from_budget` ลง `missingCloudColumns` หากคลาวด์ไม่มีคอลัมน์นี้
    - อัปเดต `CloudVaultSnapshotHelper.mergeMissingMetadataFromBackupData` ให้กู้คืน `exclude_from_budget` และ `sort_order` ด้วย
  - **เพิ่มตัวเลือกตั้งเป็นรายการประจำ (Recurring) ในหน้าแก้ไขรายการ (`recurring_engine.dart`, `edit_transaction_dialog.dart`)**:
    - เพิ่ม `RecurringEngine.computeFirstNextRunDateForExistingTransaction` คำนวณวันรันรอบถัดไปในอนาคตที่อยู่หลังทั้งวันทำรายการและวันนี้ (รองรับ daily/weekly/monthly/yearly และวันสิ้นเดือน)
    - เพิ่มกล่อง **"ตั้งเป็นรายการประจำ (Recurring)"** ใน `EditTransactionDialog` (ใช้ `Material` เพื่อให้ ink splash ถูกต้อง) รองรับรายจ่าย/รายรับ/โอนเงินสกุลเดียวกัน สร้างกฎและผูก `recurringRuleId`/`occurrenceKey` ให้ทันที พร้อมการ์ดแสดงกฎเดิมและปุ่ม **"แก้ไขกฎ"** เมื่อรายการนั้นผูกกับรายการประจำอยู่แล้ว
  - **คำนวณค่าลดหย่อนกองทุนลดหย่อนภาษีในปีภาษีนั้นๆ (`tax_saving_fund_classifier.dart`, `tax_calculator_engine.dart`, `financial_reports_service.dart`, `asset_form_dialog.dart`, `tax_screen.dart`)**:
    - เพิ่ม `TaxSavingFundClassifier` รองรับ **RMF, ThaiESG, ThaiESGX และ SSF** แบบตรวจจับอัตโนมัติจากชื่อย่อ/ชื่อกองทุนรวม พร้อมตัวเลือกกำหนดเองหรือยกเว้น (`none`) ใน `AssetFormDialog` เก็บใน `extraDetailsJson`
    - อัปเดต `TaxCalculatorEngine` รองรับเพดาน `ThaiESGX` (30% สูงสุด 300,000 บาท) และแจกแจงรายละเอียด `กบข./RMF/SSF/PVD` ใน Audit Trail
    - อัปเดต `FinancialReportsService.generateTaxPreparationReport` ดึงยอดต้นทุนซื้อ `investment_lots` ในปีภาษีที่เลือกมารวมคำนวณอัตโนมัติ (ไม่นับซ้ำกับ `tax_deductions`, ไม่นับปีอื่น, รองรับ tag `deduction:rmf/ssf/thai_esg/thai_esgx`) และเพิ่มหัวข้อ **"ตรวจสอบค่าลดหย่อนและกองทุนลดหย่อนภาษี"** ใน `TaxScreen`
  - **การทดสอบ**: `flutter gen-l10n` ผ่าน, `flutter analyze` **0 issues**, `flutter test -j 2` ผ่าน **580/580** tests (+16 tests ใหม่ใน `fresh_device_sync_protection_test.dart`, `edit_transaction_recurring_test.dart`, `tax_saving_fund_deduction_test.dart`)

- [x] **Portfolio Allocation & Rebalance Export (`portfolio_rebalance_export_service.dart`, `portfolio_export_sheet.dart`, `portfolio_screen.dart`, `app_th.arb`, `app_en.arb`, `portfolio_rebalance_export_test.dart`) (27 ธ.ค. 2026)**:
  - **บริการสร้างไฟล์ Export (`PortfolioRebalanceExportService`)**:
    - แบบ Read-only ไม่แก้ไขข้อมูลและไม่เปิดเผยชื่อ/เลขบัญชีธนาคาร
    - รองรับขอบเขตทั้งพอร์ตรวมหรือเฉพาะพอร์ตย่อยที่กำลังกรองอยู่ และรองรับเปิด/ปิดรวมเงินสด 3 กลุ่ม (`CASH-THB`, `CASH-FCD`, `CASH-OFFSHORE`) ที่มียอด > 0 (ไม่รวมหนี้บัตรเครดิต/ยอดติดลบ)
    - สร้างไฟล์ **Excel 3 ชีต (`.xlsx`)** พร้อมสูตร Rebalance แบบไม่ต้องเขียนเอง (`Rebalance Planner` มีช่องกรอกเงินเติมเพิ่มและ Target %, `Allocation Summary` แยกประเภท/สกุลเงิน/พอร์ตย่อย/Cash Breakdown, `Holdings Detail` ละเอียดครบทุกตัวรวม Price P&L vs FX P&L และวันที่อัปเดตราคา)
    - สร้างข้อความสรุป **Markdown** พร้อมส่งให้ AI วิเคราะห์การจัดพอร์ตและ Rebalance
    - รองรับครบทุกแพลตฟอร์ม: Windows Save Dialog, Android Share Sheet, และ Web PWA Direct Download
  - **UI & เมนู (`PortfolioExportSheet`, `PortfolioScreen`)**:
    - เพิ่มเฉพาะในเมนูเพิ่มเติม **3 จุด** ของหน้าพอร์ตการลงทุน (`export_rebalance`) ตามที่ผู้ใช้กำหนด (ไม่เพิ่มปุ่มไอคอนบนแถบ AppBar)
    - รองรับ 2 ภาษา (TH/EN), ธีม **VAULT & Lumi** (Light/Dark), Responsive ทั้งมือถือ 360px (OPPO Find X9) และ PC/Tablet
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test -j 2` ผ่าน **564/564** tests (+6 unit/widget tests ใหม่ใน `portfolio_rebalance_export_test.dart`)

- [x] **Tax Fix — Exclude Unremitted Foreign Dividends & Foreign WHT from Thai Tax Report (`financial_reports_service.dart`, `tax_calculator_engine.dart`, `foreign_dividend_wht_tax_test.dart`) (27 ธ.ค. 2026)**:
  - **`FinancialReportsService.generateTaxPreparationReport`**:
    - โหลดบัญชีครั้งเดียวก่อนลูปรายรับเพื่อแยกบัญชีในประเทศ (`isDomestic == true`) vs ต่างประเทศ (`!isDomestic || accountType == 'offshore'`)
    - ข้ามรายรับจากต่างประเทศ (`40_4_dividend_foreign`, `40_4_foreign_stock_gain`, `investment_incomes.isForeignIncome == true`) ที่ยังพักอยู่ในบัญชีต่างประเทศ เพื่อไม่ให้คิดภาษีล่วงหน้าหรือคิดซ้ำกับ `foreign_remittances` เมื่อโอนเข้าไทย
    - ไม่นำภาษีหัก ณ ที่จ่ายต่างประเทศ (เช่น US WHT 15%) ไปรวมในยอด WHT ของไทย (`wht = 0` สำหรับรายได้จากต่างประเทศ)
  - **`TaxCalculatorEngine.calculateTax`**:
    - ไม่บวก `withholdingTaxSatang` ของ `40_4_dividend_foreign` และ `40_4_foreign_stock_gain` เข้า `totalWht` (คงไว้เฉพาะ `40_4_crypto` และรายได้ในไทย)
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test -j 2` ผ่าน **558/558** tests (+4 tests ใหม่ใน `foreign_dividend_wht_tax_test.dart`)

- [x] **Code Review Audit Phase 4 — App Sizing Reduction & Dead Code/Asset Cleanup (`pubspec.yaml`, `pubspec.lock`, `lumi_mascot_avatar.dart`, `assets/images/*`, `lib/features/dashboard/*`, `lib/features/home/presentation/widgets/lumi/goals_card.dart`, `lib/core/services/file_saver/*`, `android/app/build.gradle.kts`, `android/app/proguard-rules.pro`, `android/app/src/main/res/raw/keep.xml`) (27 ธ.ค. 2026)**:
  - **ลบรูปซ้ำและรูปที่ไม่ได้ใช้งาน (`assets/images/`)** — ลดขนาดทั้ง Android & Web ทันที **~774 KB**:
    - เปลี่ยน `LumiMascotAvatar` ให้ชี้ไปที่ `assets/images/app_logo.png` แทน และลบ `lumi_cat_crisp.png` (649.5 KB — ซ้ำกับ `app_logo.png` ทุกไบต์)
    - ลบ `lumi_budget_character.png` (64.8 KB), `lumi_summary_header.png` (40.5 KB), และ `lumi_savings_cat.png` (18.9 KB)
    - คงรูปมาสคอต Lumi ทั้ง 6 รูปและไอคอน Web PWA ไว้ครบทั้งหมด
  - **ถอดแพ็กเกจที่ไม่ได้ใช้ (`pubspec.yaml` + `flutter pub get`)**:
    - ลบ `cupertino_icons` (ลดฟอนต์ `CupertinoIcons.ttf` 113.2 KB ที่ไม่ได้ใช้), `vector_math` (ย้ายเป็น transitive อัตโนมัติ), และ `csv`
  - **ลบไฟล์โค้ดตาย Tier 1 (0 references ทั้งใน `lib/` และ `test/`)**:
    - ลบ `lib/features/dashboard/presentation/dashboard_screen.dart` (28.8 KB), `lib/features/home/presentation/widgets/lumi/goals_card.dart` (10.7 KB), และโฟลเดอร์ `lib/core/services/file_saver/` (4 ไฟล์)
    - คงไฟล์ Tier 2 ที่มีเทสต์ครอบคลุมไว้ครบ (ระบบ build ตัดออกให้อัตโนมัติ 0 ไบต์ในแอปจริง)
  - **เปิด Android R8 Code & Resource Shrinking อย่างปลอดภัย**:
    - ตั้ง `isMinifyEnabled = true` และ `isShrinkResources = true` ใน `android/app/build.gradle.kts`
    - เพิ่มกฎ `-keep` ใน `android/app/proguard-rules.pro` คุ้มครอง `MainActivity`, Home Widget (`home_widget`), การแจ้งเตือน (`flutter_local_notifications`, `gson`), `flutter_secure_storage` (`tink`), สแกนนิ้ว/ใบหน้า (`androidx.biometric`), และ SQLite (`org.sqlite`)
    - เพิ่ม `android/app/src/main/res/raw/keep.xml` ล็อกทรัพยากร `@mipmap/ic_launcher`, `@drawable/widget_*`, `@layout/widget_*`, `@xml/widget_info_*`
  - **ผลวัดขนาดไฟล์ติดตั้งจริงหลังปรับปรุง**:
    - **Android `app-arm64-v8a-release.apk` (สำหรับ OPPO Find X9)**: **17.41 MB** (ลดจากเดิม `app-release.apk` **47.82 MB** → **ลดลง 63.6% / ประหยัดไป 30.41 MB!**)
    - **Android `app-armeabi-v7a-release.apk`**: **17.46 MB**, **`app-x86_64-release.apk`**: **17.66 MB**
    - **Web PWA (`build/web`)**: **50.82 MB** (build ผ่านสมบูรณ์พร้อม deploy ขึ้น GitHub Pages)
  - **สถานะแผนปรับปรุงทั้ง 4 ชุด**: เสร็จสมบูรณ์ครบทุกชุดแล้ว (Phase 1 `ac4f365`, Phase 2 `11f05e6`, Phase 3 `66c43fe`, Phase 4 ล่าสุด)
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test -j 2` ผ่าน **554/554** tests, `flutter build apk --release --split-per-abi` ผ่าน, `flutter build web --release --base-href /myfinance/` ผ่าน

- [x] **Code Review Audit Phase 3 — Performance, SQL Indexes v17, N+1 Fixes, Single-Pass Trend Engine & Background AES Isolate (`app_database.dart`, `categories_dao.dart`, `investments_dao.dart`, `sync_dao.dart`, `accounts_dao.dart`, `financial_health_dao.dart`, `financial_reports_service.dart`, `sqlite_reader_native.dart`, `sqlite_reader_web.dart`, `backup_crypto_helper.dart`, `backup_restore_service.dart`, `net_worth_trend_engine.dart`, `vault_home_screen.dart`, `accounts_screen.dart`, `portfolio_screen.dart`, `transaction_list_screen.dart`, `main_shell.dart`, `market_price_sync_controller.dart`, `time_machine_service.dart`, `sync_service.dart`, `phase3_performance_and_algorithm_test.dart`, `investments_dao_test.dart`) (27 ธ.ค. 2026)**:
  - **Schema v17 & SQL Indexes (`app_database.dart`)**:
    - อัปเกรด `schemaVersion` จาก 16 → 17 พร้อมเพิ่ม **24 SQL Indexes** ครอบคลุมตาราง `transactions`, `asset_prices`, `fx_rates`, `investment_lots`, `investment_sales`, `investment_incomes`, `foreign_remittances`, `audit_logs`, `budgets`, `tax_deductions`, `recurring_rules`, `accounts`, `categories`
    - เรียก `_ensureAllIndexesExist()` ทั้งใน `onCreate` และ `onUpgrade` (`from < 17`) และเพิ่มฟังก์ชันย้อนกลับ `rollbackV17ToV16()` (ลบเฉพาะ index ไม่แตะต้องข้อมูล)
  - **แก้ Read Path ให้ไม่เขียนทับ DB & ลด N+1 / O(N²) Queries**:
    - `CategoriesDao`: ถอด `ensureEssentialTaxCategories()` ออกจากฟังก์ชันอ่าน และใส่เงื่อนไขกันเขียนซ้ำใน `updateStandardIncomeCategoryTaxTypes()`
    - `InvestmentsDao`: เพิ่มพารามิเตอร์ `syncFxRate` ใน `recordAssetPrice`, เพิ่ม `getLatestPricesForAllAssets()`, ถอด `deduplicateAssetPrices()` ออกจาก `getPortfolioSummary()` (คงการลบซ้ำไว้ในเส้นทางเขียน/ซิงก์) และยุบ query ต่อสินทรัพย์ `3N` เหลือ **2 bulk queries**, ปรับ `getRealizedGainLossByYear()` เป็น Single-Pass `Map` grouping, และ parse JSON audit log ครั้งเดียวนอกลูปใน `repairOrphanedBuyLotsFromTransactions()`
    - `SyncDao.countPendingSync` และ `AccountsDao.countTransactionsForAccount`: เปลี่ยนจากโหลดทั้งแถวมา `.length` เป็น SQL `COUNT(*)`
    - `FinancialHealthDao.getFinancialHealthSummary`: ใช้ค่า `liquidAssets` และ `portfolioSummary` ที่คำนวณไว้แล้วซ้ำ + โหลด `getAllSettings()` ครั้งเดียว
    - `FinancialReportsService.generateAnnualSummary`: เปลี่ยนจาก query รายเดือน 12 รอบ เป็น query ทั้งปีครั้งเดียวแล้วแบ่ง bucket 12 เดือน
    - `sqlite_reader_native.dart` & `sqlite_reader_web.dart`: อ่านตารางจาก `sqlite_master` ครั้งเดียวแล้วกระจายจาก `allTables` พร้อมชื่อไฟล์ชั่วคราวกันชนกัน (microseconds + counter/random)
    - `BackupRestoreService`: แคช `_cachedLocalDbFile` และรวม `INSERT OR REPLACE` หลายแถวเป็นชุด (`chunkSize <= 50` คุมไม่เกินขีดจำกัด 999 params ของ SQLite)
  - **Single-Pass `NetWorthTrendEngine` (`net_worth_trend_engine.dart`)**:
    - เรียงลำดับข้อมูลและจับคู่รายการชำระหนี้ระยะยาวไว้ล่วงหน้าครั้งเดียว แล้วเลื่อนตัวชี้ (cursor) ไปข้างหน้าทีละเดือนแบบ O(N + M) ให้ผลลัพธ์ตรงกับเดิม 100%
  - **เร่งความเร็วหน้าจอ UI & โหลดข้อมูลแบบขนาน**:
    - `VaultHomeScreen`: โหลดข้อมูลอิสระพร้อมกันด้วย `Future.wait(...)` (รวมถึงสรุปบัตรเครดิตทุกใบ)
    - `AccountsScreen`: preload ยอดบัญชีและสรุปบัตรเครดิตทั้งหมดใน `_reloadData()` แล้วถอด `FutureBuilder` รายแถวออก
    - `PortfolioScreen`: สร้าง `portfolioNameById` lookup ครั้งเดียว และเรียงรายการซื้อขาย/ปันผลรายเดือนนอก `itemBuilder`
    - `TransactionListScreen`: คำนวณ `_groupedSections` และยอดสุทธิรายวันเฉพาะตอนโหลดข้อมูลและหลังลบรายการ (ไม่คำนวณซ้ำใน `build()`)
    - `MainShell`: ใช้ `MediaQuery.sizeOf(context).width` และสร้างเฉพาะแท็บที่เปิดอยู่ด้วย `switch (_currentIndex)`
  - **ย้ายการเข้ารหัสไป Background Isolate & กันซิงก์ซ้ำซ้อน**:
    - `BackupCryptoHelper`: เพิ่ม `encryptDatabaseAsync` / `decryptDatabaseAsync` ผ่าน `compute(...)` และปรับ `BackupRestoreService` ทุกจุดที่เข้ารหัส/ถอดรหัสให้เรียกใช้แบบไม่บล็อกหน้าจอ
    - `MarketPriceSyncController`: preload `getLatestPricesForAllAssets()` ครั้งเดียวและส่ง `syncFxRate: false` ใน `_persistAssetWithPreviousReference`
    - `TimeMachineService` + `SyncService`: เพิ่ม `_inFlightAutoCheckpoint` กันเรียกสร้าง checkpoint พร้อมกัน และลบการเรียก `maybeAutoCheckpoint` ซ้ำซ้อน 2 จุด (`_pushMasterSnapshot`, `syncAll`)
  - **งานที่เหลือในแผนปรับปรุง**: ชุดที่ 4 (ลดขนาดแอป APK/Web + ลบโค้ด/รูป/dependency ที่ไม่ใช้)
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test -j 2` ผ่าน **554/554** tests (+7 tests ใหม่ใน `phase3_performance_and_algorithm_test.dart`, อัปเดต `investments_dao_test.dart` ให้แยกตรวจ read-only vs `deduplicateAssetPrices()`)

- [x] **Code Review Audit Phase 2 — UI, State, Lifecycle & Resource-Leak Fixes (`backup_restore_service.dart`, `accrued_income_screen.dart`, `quick_add_screen.dart`, `recent_activity_card.dart`, `lumi_desktop_layout.dart`, `vault_home_screen.dart`, `spending_calendar_screen.dart`, `app_lock_resume_policy.dart`, `main_shell.dart`, `recurring_transactions_dao.dart`, `export_pdf_service.dart`, `plan_screen.dart`, `transaction_list_screen.dart`, `monthly_summary_screen.dart`, `market_price_service.dart`, `market_price_sync_controller.dart`, `gemini_slip_scanner_service.dart`, `slip_scan_review_sheet.dart`, `monthly_valuation_screen.dart`, `login_screen.dart`, `backup_restore_screen.dart`, `web_theme_helper_web.dart`, `web_theme_helper_stub.dart`, `sync_service.dart`, `recurring_notifications_sheet.dart`, `accounts_screen.dart`, `account_detail_screen.dart`, `credit_card_summary_screen.dart`, `lot_inspection_screen.dart`, `portfolio_screen.dart`, `budget_screen.dart`, `liabilities_insurance_screen.dart`, `foreign_remittance_screen.dart`, `phase2_ui_state_and_leak_fixes_test.dart`) (27 ธ.ค. 2026)**:
  - **ปิด Stream Leak & ลดการโหลดตาราง (`backup_restore_service.dart`)**:
    - เปลี่ยนการเปิดตัวดักฟัง Auto-Backup เป็น opt-in (`enableAutoBackup: false` โดยค่าเริ่มต้น และเปิดเฉพาะใน `backupRestoreServiceProvider`) พร้อมเปลี่ยนจาก `db.select(db.transactions).watch()` (โหลดทั้งตารางทุกครั้งที่เขียน) เป็น `db.tableUpdates(TableUpdateQuery.onTable(db.transactions))`
  - **แก้บั๊กหน้าจอใช้งานจริง (`accrued_income_screen.dart`, `quick_add_screen.dart`, `recent_activity_card.dart`, `lumi_desktop_layout.dart`, `vault_home_screen.dart`, `spending_calendar_screen.dart`, `app_lock_resume_policy.dart`, `recurring_transactions_dao.dart`)**:
    - `AccruedIncomeScreen`: แคช `_accruedStream` ใน `initState()` ไม่ให้ช่องค้นหาหลุดโฟกัส/หมุนโหลดทุกตัวอักษรที่พิมพ์ และอัปเดต `transactionsVersionProvider` หลังเพิ่ม/ลบรายการ
    - `QuickAddScreen`: โหลด `_remainingForeignPrincipalSatang` ครั้งเดียวใน `_loadInitialData()`, ถอด `FutureBuilder` ทั้ง 2 ตัวออกจากโหมดโอนเงินต่างประเทศ, ตัด `_updateWidget()` ที่เรียกซ้ำซ้อน, และเพิ่ม `mounted` guard หลัง `await`
    - โหมด Lumi (`RecentActivityCard` / `LumiDesktopLayout` / `VaultHomeScreen`): แยก `onTransactionChanged` ไม่ให้แก้รายการแล้วเด้งหน้าเพิ่มรายการใหม่ (`VaultAddSheet`), และแก้ข้อความเตือนวันตัดรอบบัตรเครดิตหลายใบทับกันโดยเลือกใบที่ใกล้ตัดรอบที่สุด
    - `SpendingCalendarScreen`: กัน null-check crash ด้วยหน้าต่างแสดง Error และปุ่มลองใหม่ (`Retry`)
    - `AppLockResumePolicy` + `MainShell`: เพิ่ม `onResumeChecked(locked: ...)` เพื่อล้าง `pausedAt` เมื่อกลับเข้าแอปก่อนครบกำหนดล็อก ไม่ให้เกิดการล็อกเร็วผิดปกติในรอบถัดไป
    - `RecurringTransactionsDao.postSingleOccurrence`: เปลี่ยนค่าเริ่มต้น `isCleared = true` เพื่อให้รายรับที่กดยืนยันแบบ Manual เข้าบัญชีทันที (ยังคง `false` เฉพาะ `[accrued]`)
  - **ฟอนต์ PDF ออฟไลน์ (`export_pdf_service.dart`)**:
    - โหลดฟอนต์ `assets/fonts/NotoSansThai-Regular.ttf` และ `Bold.ttf` ในเครื่องพร้อมแคชและ `fontFallback: [pw.Font.helvetica(), pw.Font.helveticaBold()]` (แปลง `–`/`—` เป็น `-`) ทำงานได้ 100% แม้ไม่มีอินเทอร์เน็ตและไม่มี warning อักษรตกหล่น
  - **เสถียรภาพ State & Resource Cleanup (`plan_screen.dart`, `transaction_list_screen.dart`, `monthly_summary_screen.dart`, `market_price_service.dart`, `gemini_slip_scanner_service.dart`, `slip_scan_review_sheet.dart`, `monthly_valuation_screen.dart`, `login_screen.dart`, `backup_restore_screen.dart`, `web_theme_helper_*.dart`, `sync_service.dart`, และ Dialog ต่างๆ)**:
    - `PlanScreen` เปลี่ยนเป็น `ConsumerStatefulWidget` ที่แคชข้อมูลและรองรับ Pull-to-Refresh จริง + แสดงเงินต้นต่างประเทศด้วย `Money(...)`
    - `TransactionListScreen` เพิ่ม `.skip(1)`, search debounce 250ms, `_loadGeneration` race guard, และอัปเดต `transactionsVersionProvider` หลังทำซ้ำ/ลบ
    - `MonthlySummaryScreen` ล้าง `_lastLoadedReportCache` ใน `_invalidateCaches()` และจำกัดแคชสูงสุด 18 รายการ
    - เพิ่ม `dispose()` ปิด `http.Client` ใน `MarketPriceService`/`GeminiSlipScannerService`, ย้าย `setState` หลัง `if (!mounted) return;` ใน `MonthlyValuationScreen`, ลบ `assets/images/google_logo.png` ที่ไฟล์หายออก, แคชค่าสีใน `web_theme_helper_web.dart`/`_stub.dart`, เช็ก `isBackgroundSyncing` ใน `MainShell`, ใส่ `_setState()` + `_isWritingFromSync = true` ใน `SyncService`, และปิด `TextEditingController` ใน Dialog ครบทั้ง 10 หน้า
  - **งานที่เหลือในแผนปรับปรุง**: ชุดที่ 3 (SQL Index, N+1 Query, Isolate), ชุดที่ 4 (ลดขนาดแอป APK/Web + ลบโค้ด/รูปตาย)
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test -j 2` ผ่าน **547/547** tests (+6 tests ใหม่ใน `phase2_ui_state_and_leak_fixes_test.dart`)

- [x] **Code Review Audit Phase 1 — Financial, Tax, Database & Cloud Sync Safety Fixes (`seed_data.dart`, `app_database.dart`, `tax_calculator_engine.dart`, `financial_reports_service.dart`, `investments_dao.dart`, `accounts_dao.dart`, `net_worth_trend_engine.dart`, `transactions_dao.dart`, `import_batches_dao.dart`, `credit_card_dao.dart`, `financial_health_calculator.dart`, `backup_restore_service.dart`, `sync_service.dart`, `accounts_screen.dart`, `phase1_financial_safety_fixes_test.dart`, tests) (27 ธ.ค. 2026)**:
  - **สำรองเวอร์ชันก่อนแก้ไข**: สร้าง Git Branch `backup/pre-phase1-20261227` + Tag `v2.0.0-pre-phase1-backup` บน GitHub และคัดลอก APK ล่าสุด + ตั้งค่า AppData เก็บไว้ที่ `c:\Projects\myfinance_backups\2026-12-27_pre-phase1\`
  - **ภาษี & รายงานภาษี (`seed_data.dart`, `tax_calculator_engine.dart`, `financial_reports_service.dart`, `app_database.dart`)**:
    - แก้บั๊กขั้นภาษี 35% พิมพ์เลข 0 ตก (`50000001` → `500000001` สตางค์ = 5,000,000.01 บาท) พร้อม Migration Schema v15 → v16 (`applyV16DataRepairs` + `rollbackV16ToV15`) ซ่อมข้อมูลเดิมอัตโนมัติ
    - แก้ `TaxCalculatorEngine`: บวกเครดิตภาษีปันผลกลับเป็นรายได้พึงประเมินตาม ม.47 ทวิ, ไม่นำ WHT ปันผลไทยไปขอคืนเมื่อเลือก Final Tax 10%, แก้สูตรเทียบ `compareDividendStrategy` ให้ถูกต้องทั้งฐานภาษีต่ำและสูง, แก้ขอบเขตขั้นบันได/เพดานบริจาค/ลดหย่อนคู่สมรส และเปลี่ยนการคำนวณเปอร์เซ็นต์ทั้งหมดเป็น `Decimal`
    - แก้ `generateTaxPreparationReport`: ใช้ `Category.taxIncomeType` เป็น fallback, ดึงยอดปันผลก่อนหักภาษีและเครดิตภาษีจริงจาก `investment_incomes`, ข้าม `non_taxable`, ไม่นับ กบข./ประกันซ้ำกับ `tax_deductions`, และไม่คำนวณ `calculateTax` ซ้ำ 2 รอบ
  - **ยอดเงินสดปันผล, เงินขายหุ้น, ค่าเงินสกุลอื่น & งบดุล (`investments_dao.dart`, `accounts_dao.dart`, `net_worth_trend_engine.dart`, `financial_reports_service.dart`, `accounts_screen.dart`)**:
    - แก้หัก WHT ปันผลซ้ำ 2 รอบโดยบันทึก `amountThbSatang = grossThbSatang` และ `feeThbSatang = 0` พร้อมรองรับการหัก WHT ในสกุลเงินต่างประเทศ (USD/อื่นๆ) และซ่อมแถวปันผลเดิมใน Migration v16
    - ใส่ `sourceAccountId` ใน `recordSellTrade` และรองรับ `income` ที่มีเฉพาะ `destinationAccountId` ใน `AccountsDao` / `NetWorthTrendEngine` ให้เงินขายหุ้นเข้ายอดทันทีโดยไม่ต้องรีสตาร์ตแอป
    - แก้ `recordAssetPrice` ให้บันทึกเรตตรงตามสกุลเงินของสินทรัพย์จริง (ไม่ทับ `USD/THB`) เพิ่ม `getLatestFxRate(currencyCode)`, ตัดทุนประกันชีวิต (กรณีเสียชีวิต) ออกจากความมั่งคั่งสุทธิในหน้างบดุลส่วนบุคคล (เหลือเฉพาะประกันออมทรัพย์สะสม), ดึงยอดปันผลรวมทั้งหมดจาก `investment_incomes` ในรายงานพอร์ต, และเปลี่ยนหัวข้อบัญชีใน `AccountsScreen` เป็น `Wrap` + `Flexible` กัน RenderFlex overflow เมื่อยอดเงินสูงบนจอมือถือแคบ
  - **Foreign Key Safety, บัตรเครดิต, สุขภาพการเงิน & Safety Backup (`transactions_dao.dart`, `import_batches_dao.dart`, `investments_dao.dart`, `accounts_dao.dart`, `credit_card_dao.dart`, `financial_health_calculator.dart`, `backup_restore_service.dart`)**:
    - ลบแถวลูกก่อนลบแถวแม่ใน `cleanupExpiredDeletedTransactions`, `permanentlyDeleteTransaction`, `permanentlyDeleteAsset`, `permanentlyDeleteAccount`, `rollbackBatch`, `resetUnbatchedInvestments` ป้องกัน FK Crash ตอนเปิดแอป
    - แก้ `CreditCardDao.getSummary` ไม่ให้ crash `RangeError` เมื่อยอดหนี้ติดลบ (จ่ายเกิน/รีฟันด์), ปัดวันสิ้นเดือน ก.พ. ไม่ให้ล้นเดือน, และกรองตาม `asOf`
    - แก้ `FinancialHealthCalculator` ไม่ให้นับเงินลงทุนซ้ำในอัตราการออม และแก้ชื่อโค้ด/หน่วยเปอร์เซ็นต์ใน `seed_data.dart` + Migration v16
    - แก้ `BackupRestoreService.restoreDatabase` ให้ทำ WAL checkpoint + `_createSafetyBackup` **ก่อน** เขียนทับฐานข้อมูล และ `rethrow` เมื่อ live injection ล้มเหลว
  - **ความปลอดภัยระบบซิงก์คลาวด์ (`sync_service.dart`)**:
    - เพิ่ม `_fetchAllCloudRows` แบบแบ่งหน้า (Pagination) พร้อม clock-skew overlap 60 วินาที ครอบคลุมครบทุก 21 ตาราง, เพิ่ม `clearError: true` ใน `SyncState.copyWith`, ไม่กลืน error / ไม่เลื่อน `_lastPushAt` เมื่อ silent push ล้มเหลว, เพิ่มคอลัมน์ที่หายไปของ `_syncProjects`, และเปลี่ยน `forcePushLocalToCloud` เป็น Upsert-then-Prune (อัปโหลดให้เสร็จก่อนค่อยลบแถวค้าง)
  - **งานที่เหลือในแผนปรับปรุง**: ชุดที่ 2 (บั๊ก UI/State/Memory Leak), ชุดที่ 3 (SQL Index, N+1 Query, Isolate), ชุดที่ 4 (ลดขนาดแอป APK/Web + ลบโค้ด/รูปตาย)
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test -j 2` ผ่าน **541/541** tests (+9 tests ใหม่ใน `phase1_financial_safety_fixes_test.dart`)

- [x] **WHT Quick Chips & Accrued Receipt WHT + Dividend Lock & Tracking Tab (`wht_calculator.dart`, `wht_quick_rate_chips.dart`, `transactions_dao.dart`, `accrued_income_screen.dart`, `transaction_list_screen.dart`, `edit_transaction_dialog.dart`, `investment_tx_helper.dart`, `investment_linked_tx_dialog.dart`, `account_detail_screen.dart`, `vault_home_screen.dart`, `recent_activity_card.dart`, `spending_calendar_screen.dart`, `investments_dao.dart`, `dividend_income_dialog.dart`, `portfolio_screen.dart`, `app_th.arb`, `app_en.arb`, tests) (26 ธ.ค. 2026)**:
  - **ภาษีหัก ณ ที่จ่าย (WHT) ในรายการตกเบิก + ปุ่มคำนวณอัตโนมัติ 5%, 7%, 10% ทั่วแอป (`wht_calculator.dart`, `wht_quick_rate_chips.dart`, `transactions_dao.dart`, `accrued_income_screen.dart`, `transaction_list_screen.dart`, `edit_transaction_dialog.dart`, `dividend_income_dialog.dart`)**:
    - เพิ่ม `WhtCalculator` (คำนวณแบบจำนวนเต็มหน่วยสตางค์ `int` ปัดเศษแบบ half-up ไม่ใช้ `double`) และ `WhtQuickRateChips` ปุ่มลัดแคปซูลกะทัดรัดแถวเดียว (**สูง ~26px, ไม่มี label "คำนวณอัตโนมัติ"**, `FittedBox` กันล้นจอ) **`5%`, `7%`, `10%`** (และเพิ่ม **`15%`** ในหน้าปันผลหุ้นต่างประเทศ) รองรับครบ 4 โหมดสี (VAULT/Lumi × กลางวัน/กลางคืน)
    - อัปเดต `TransactionsDao.markIncomeAsReceived` ให้รองรับ `withholdingTaxSatang` พร้อมบันทึกก่อน/หลังลง `audit_logs` และคงค่าเดิมเมื่อไม่ได้ส่งค่ามา
    - เพิ่มช่องกรอกภาษีหัก ณ ที่จ่าย + ปุ่ม `5%`, `7%`, `10%` + แถบสรุป **ยอดสุทธิเข้าบัญชีจริง** ในหน้าต่างรับเงินตกเบิกรายตัวและรับทั้งรอบเดือน (`AccruedIncomeScreen`) รวมถึงอัปเกรดหน้าต่างรับเงินด่วน (`TransactionListScreen`) เป็น `showAdaptiveFormModal` แบบเดียวกัน
    - เพิ่มปุ่ม `5%`, `7%`, `10%` ใต้ช่อง WHT ใน `EditTransactionDialog` และ `DividendIncomeDialog`
  - **ปิดช่องโหว่กดค้างแก้ไขปันผลทุกจุดในแอป (`investment_tx_helper.dart`, `investment_linked_tx_dialog.dart`, `transaction_list_screen.dart`, `account_detail_screen.dart`, `vault_home_screen.dart`, `recent_activity_card.dart`, `spending_calendar_screen.dart`)**:
    - รวมตัวตรวจ `InvestmentTxHelper` (`investment_buy:`, `investment_sell:`, `investment_income:`) และหน้าต่างอ่านอย่างเดียว `showInvestmentLinkedTxDialog` ไว้จุดเดียว แก้บั๊กกดค้างในหน้ารายการที่เดิมเช็กแท็กเก่า `dividend:`/`interest:` จนหลุดเข้าไปแก้รายการปันผลได้ รวมถึงปิดช่องโหว่เดียวกันในหน้าบัญชี, หน้าแรก VAULT/Lumi และปฏิทินรายจ่าย
  - **แท็บที่ 4 "ปันผล/ดอกเบี้ย" แบบ Boardless ในหน้าพอร์ตการลงทุน (`investments_dao.dart`, `dividend_income_dialog.dart`, `portfolio_screen.dart`)**:
    - เพิ่ม `InvestmentIncomeRecord`, `getInvestmentIncomes`, `updateInvestmentIncome` (อัปเดตทั้ง `investment_incomes` และ `transactions` พร้อมกันใน transaction + ลง `audit_logs`) และ `softDeleteInvestmentIncome`
    - เพิ่ม **ตัวเลือกวันที่รับปันผล/ดอกเบี้ย** (ปี ค.ศ.) และรองรับ **โหมดแก้ไขรายการเดิม** ใน `DividendIncomeDialog`
    - เพิ่มแท็บที่ 4 **`ปันผล/ดอกเบี้ย`** ใน `PortfolioScreen` ดีไซน์ Boardless เข้าชุดกับแท็บกำไรที่รับรู้แล้ว/ประวัติซื้อ-ขาย (การ์ดสรุปสุทธิ/ก่อนหักภาษี/WHT/จำนวนรายการ, ตัวกรองปี, สลับมุมมองตามเวลา/ตามสินทรัพย์, ค้นหา, Bottom Sheet รายละเอียดพร้อมปุ่มแก้ไขและลบ) และเพิ่มยอดปันผลสะสม + ปุ่ม **"ดูประวัติปันผลของสินทรัพย์นี้"** ในหน้าต่างตัวเลือกหุ้นแต่ละตัว
  - **แก้เทสต์ผูกวันที่ (`notification_settings_screen_test.dart`)**: ปรับ `dueDay` ของ `SCB CardX` จากค่าคงที่ `20` เป็นวันถัดไป (`now.add(Duration(days: 1)).day`) เพื่อให้ผ่านทุกวันของเดือน
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test -j 2` ผ่าน **532/532** tests (เพิ่มเทสต์ยืนยันปุ่มลัด WHT แถวเดียว สูง ≤28px และไม่มี label ในจอแคบ 280px)

- [x] **Slip Scanner Stability — เปลี่ยนโมเดลหลักเป็นรุ่น Flash-Lite ที่ไวและ traffic ต่ำกว่า (`supabase/functions/slip-scanner-proxy/index.ts`) (19 ธ.ค. 2026)**:
  - เปลี่ยนโมเดลหลักจาก `gemini-4-hydrogen` (รุ่นใหม่ที่ traffic สูงและคิดนาน) เป็น **`gemini-3.5-flash-lite`** (`thinking_level: 'minimal'`) พร้อม fallback อัตโนมัติตามลำดับ **`gemini-3.1-flash-lite`** → **`gemini-3.6-flash`** (รองรับ Override ด้วย Secret `GEMINI_SLIP_MODEL` เหมือนเดิม)
  - ขยายเงื่อนไขสลับโมเดลสำรองอัตโนมัติให้ครอบคลุม HTTP `429` (rate limit/quota), `500/502/503/504` (เซิร์ฟเวอร์โหลดหนัก/ล่ม), timeout (`12s` ต่อโมเดล), network error, ผลลัพธ์ว่าง และ `400` กรณีไม่รองรับ `thinking_level` (รีลองโมเดลเดิมแบบไม่ส่ง `thinking_level` ก่อน) โดยหยุดทันทีถ้าเป็น error คีย์ API (`401/403`)
  - *ไม่ต้อง build APK ใหม่* — อัปเดตโค้ดใน **Supabase Dashboard → Edge Functions → `slip-scanner-proxy` → Code** แล้วกด Deploy ได้เลย

- [x] **Typography & Layout Polish — ชิปกราฟความมั่งคั่งสุทธิบรรทัดเดียว & AppBar Title สม่ำเสมอทั้งแอป (`net_worth_trend_screen.dart`, `vault_theme.dart`, `money_screen.dart`, `plan_screen.dart`, `settings_screen.dart`, `notification_settings_screen.dart`, `monthly_summary_screen.dart`, `spending_calendar_screen.dart`, `period_comparison_screen.dart`, `transaction_list_screen.dart`, `net_worth_trend_screen_test.dart`) (19 ธ.ค. 2026)**:
  - **ชิป 3 ตัวในหน้ากราฟความมั่งคั่งสุทธิไม่หล่นบรรทัด (`net_worth_trend_screen.dart`)**:
    - เปลี่ยนจาก `Wrap` เป็น `Row` ภายใน `FittedBox(fit: BoxFit.scaleDown)` พร้อมลด padding/icon/gap ลงเล็กน้อย ให้ `สินทรัพย์รวม`, `หนี้สินรวม`, `รวมประกันออมทรัพย์` อยู่บนบรรทัดเดียวกันเสมอทุกระดับความกว้างหน้าจอ (เพิ่ม test ยืนยันพิกัดแนวตั้ง `dy` เท่ากันใน `net_worth_trend_screen_test.dart`)
  - **ปรับ AppBar Title ให้เหมือนหน้า "พอร์ตการลงทุน" (`vault_theme.dart` และทุกแท็บหลัก/หน้ารายงาน/ตั้งค่า)**:
    - ปรับ `VaultTheme.appBarTheme.titleTextStyle` เป็น `Noto Sans Thai`, `fontSize: 20`, `fontWeight: FontWeight.w700`, `letterSpacing: 0.2` ให้ตรงกับ `LumiTheme` และถอด `style:` override เดิมที่ทำให้ขนาดเล็กหรือช่องไฟกว้างผิดปกติ (`16.5–18px`, `letterSpacing: 0.5–2.5`) ออกจาก `MoneyScreen`, `PlanScreen`, `SettingsScreen`, `NotificationSettingsScreen`, `MonthlySummaryScreen`, `NetWorthTrendScreen`, `SpendingCalendarScreen`, `PeriodComparisonScreen`, `TransactionListScreen`
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test` ผ่าน **520/520** tests

- [x] **UX/Calculation Polish — สูตรความมั่งคั่งสุทธิตรงกันทั้งแอป, หน้ากราฟความมั่งคั่งสุทธิ, หน้าสรุปภาพรวม และหน้าแจ้งเตือน (`accounts_dao.dart`, `plan_screen.dart`, `net_worth_trend_screen.dart`, `monthly_summary_screen.dart`, `notification_settings_screen.dart`, `app_dropdown.dart`, tests) (19 ธ.ค. 2026)**:
  - **ความมั่งคั่งสุทธิหน้าหลักตรงกับหน้ากราฟ (`accounts_dao.dart`, `plan_screen.dart`, `credit_card_engine_test.dart`)**:
    - ปรับ `getTotalNetWorthSatang()` ให้หักทั้ง **หนี้บัตรเครดิต** และ **หนี้สินระยะยาวที่ไม่ได้ผูกกับบัญชีบัตรเครดิต** ตามสูตรเดียวกับ `NetWorthTrendEngine` (ใช้ `int` สตางค์และกันการนับหนี้ซ้ำ) พร้อมเอาการหักซ้ำออกจาก `PlanScreen`
  - **หน้ากราฟความมั่งคั่งสุทธิ (`net_worth_trend_screen.dart`)**:
    - ลดความเป็น "card board" โดยถอดกรอบสี่เหลี่ยมซ้ำซ้อนออกแล้วคั่นแต่ละส่วนด้วยเส้น `Divider` บางๆ
    - ลดความหนาแถบเลือกช่วงเวลา (`6 เดือน / 1 ปี / 2 ปี / ทั้งหมด`) เหลือ `30px` แบบไร้เส้นกรอบหนา
    - เปลี่ยน `FilterChip` หนาๆ ทั้ง 3 (`สินทรัพย์รวม`, `หนี้สินรวม`, `รวมประกันออมทรัพย์`) เป็นปุ่มแคปซูลกะทัดรัด (`height: 28px`, `fontSize: 11.5`) ให้เรียงลงตัวบนหน้าจอมือถือ พร้อมปิดแอนิเมชันสะบัด (`duration: Duration.zero`) และแก้ระยะห่างป้ายชื่อเดือนแกน X ไม่ให้ซ้อนทับกัน (`ก.ค. 2ส.ค. 26`, `พ.ย. 2ธ.ค. 26`)
  - **หน้าสรุปภาพรวม (`monthly_summary_screen.dart`)**:
    - ลบไอคอนลัด **กราฟความมั่งคั่งสุทธิ** (`summary_appbar_networth_btn`) และปุ่ม **รีเฟรช/ซิงค์** ออกจาก AppBar เหลือเฉพาะปฏิทินรายจ่ายและเปรียบเทียบช่วงเวลา เพื่อให้ชื่อหน้าไม่ถูกตัด
    - แก้กราฟ **แนวโน้มรายจ่ายสะสมในเดือน** วิ่งเป็นเส้นยุ่งเหยิงตอนเปิดหน้า: ไม่วาดชุดข้อมูลจำลอง 5 จุดระหว่างรอโหลด (`isLoading`) และตั้ง `duration: Duration.zero` บน `LineChart`
  - **หน้าตั้งค่าแจ้งเตือน & กันข้อความล้นใน Dropdown (`notification_settings_screen.dart`, `app_dropdown.dart`)**:
    - ลบปุ่ม **ทดสอบ** (`notif_test_btn`) ออกจาก AppBar และเปลี่ยน `PopupMenuButton<int>` ทั้ง 3 หมวดเป็น `AppDropdownButton<int>` ดีไซน์เดียวกับหน้าตั้งค่า
    - เพิ่ม `Flexible` และ `widthFactor: 1.0` ใน `AppDropdownButton` เพื่อป้องกัน RenderFlex overflow เมื่อข้อความไทยยาวหรือฟอนต์ขยายใหญ่
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test` ผ่าน **520/520** tests

- [x] **UX/Bugfix — หน้าแจ้งเตือน Minimal, แถบเครื่องคิดเลขคงที่ และแก้บั๊กสแกนสลิป Gemini (`notification_settings_screen.dart`, `calculator_amount_bar.dart`, `supabase/functions/slip-scanner-proxy/index.ts`, `gemini_slip_scanner_service.dart`, `slip_scan_review_sheet.dart`, `app_th.arb`, `app_en.arb`, tests) (19 ธ.ค. 2026)**:
  - **ปรับหน้าแจ้งเตือนให้ Minimal และกระชับ (`notification_settings_screen.dart`)**:
    - ยุบรวมปุ่มด้านล่างออก เหลือปุ่ม **ทดสอบ** แบบเรียบง่ายใน AppBar (และ auto-sync ทันทีเมื่อเปลี่ยนค่า), เปลี่ยนตัวเลือกวันล่วงหน้าจากกลุ่มชิป 12 ปุ่มเป็น Dropdown แบบอินไลน์ที่สะอาดตา, ลดระยะห่างในการ์ดให้กะทัดรัด, และจำกัดตัวอย่างตารางแจ้งเตือนล่วงหน้าเหลือสูงสุด **3 รายการ** (พร้อมปุ่ม `ดูทั้งหมด` / `ย่อรายการ` ด้านล่างเมื่อมีเกิน 3 รายการ)
  - **ปรับแถบเครื่องคิดเลขในหน้าจดรายการ (`calculator_amount_bar.dart`)**:
    - ตัดปุ่ม **หารสอง (`÷2`)** ออก เหลือปุ่มหลัก 6 ปุ่ม (`+`, `−`, `×`, `÷`, `⌫`, `=`) และเอาแถวแสดงผลลัพธ์ระหว่างพิมพ์ออกเพื่อไม่ให้หน้าจอขยับจนกดพลาด
  - **แก้บั๊ก Gemini AI สแกนสลิปขึ้นข้อความไม่มีอินเทอร์เน็ต (`supabase/functions/slip-scanner-proxy/index.ts`, `gemini_slip_scanner_service.dart`, `slip_scan_review_sheet.dart`)**:
    - แก้สาเหตุที่แท้จริงใน `Api-Revision: 2026-05-20` ซึ่ง Gemini ส่งคำตอบกลับมาในฟิลด์ `steps` แทน `outputs` (และกำหนด `thinking_level: 'low'` เพื่อให้อ่านไวขึ้น) จน Edge Function เดิมส่ง HTTP 502 และฝั่งแอปแยกเป็น `networkError` ("ไม่มีอินเทอร์เน็ต")
    - อัปเดตตัวอ่าน `steps` ทั้งฝั่ง Edge Function และแอป พร้อมแยก `SlipScanException.upstreamError` ออกจาก `networkError` ชัดเจน
  - **การทดสอบ & บิลด์**: `flutter analyze` **0 issues**, `flutter test` ผ่าน **518/518** tests, `flutter build apk --release` สำเร็จ (`app-release.apk` 47.7MB)

- [x] **Supabase Edge Function Slip Scanner Proxy & ซ่อนเมนู API Key (`supabase/functions/slip-scanner-proxy/index.ts`, `gemini_slip_scanner_service.dart`, `slip_scan_review_sheet.dart`, `settings_screen.dart`, `app_th.arb`, `app_en.arb`, `slip_scanner_unit_test.dart`, `slip_scanner_ui_test.dart`) (18 ธ.ค. 2026)**:
  - **ย้ายระบบอ่านสลิปไปหลังบ้าน (`supabase/functions/slip-scanner-proxy/index.ts`)**:
    - สร้าง Supabase Edge Function `slip-scanner-proxy` สำหรับเก็บ `GEMINI_API_KEY` เป็น Secret บนเซิร์ฟเวอร์อย่างปลอดภัย (ไม่มีคีย์หลุดในไฟล์แอปหรือ GitHub) รองรับทั้ง Android, Windows PC และ Web App (PWA)
    - ตรวจสอบสิทธิ์ผู้ใช้งานด้วย Supabase Auth JWT (`/auth/v1/user`), จำกัดขนาดไฟล์ภาพไม่เกิน 10 MB, เรียก Gemini Interactions API (`gemini-4-hydrogen` พร้อม fallback `gemini-3.5-flash-lite`) และคืนผล JSON ที่ตรวจสคีมาแล้ว
  - **เอาเมนูตั้งค่า API Key ออกจากแอป (`settings_screen.dart`, `slip_scan_review_sheet.dart`, ลบ `slip_scanner_settings_screen.dart` และ `gemini_slip_config.dart`)**:
    - ลบเมนู **"สแกนสลิปด้วย AI (Gemini)"** ออกจากหน้า Settings ทุกแพลตฟอร์ม และลบหน้าจอตั้งค่า API Key + ตัวเก็บคีย์บนเครื่องออกทั้งหมด
    - ปรับ `GeminiSlipScannerService` ให้ส่งภาพไปประมวลผลที่ `/functions/v1/slip-scanner-proxy` พร้อมแนบ Session Token ของผู้ใช้ที่ล็อกอินอยู่ (หากยังไม่ล็อกอิน หน้าตรวจสลิปจะขึ้นปุ่ม **เข้าสู่ระบบ** แทนการให้กรอก API Key)
  - **การทดสอบ & บิลด์**: `flutter analyze` **0 issues**, `flutter test` ผ่าน **515/515** tests, `flutter build apk --release` สำเร็จ (`app-release.apk` 47.7MB)

- [x] **Phase 5/5 — สแกนสลิปธนาคารไทยอัตโนมัติด้วย Gemini AI + แชร์สลิปเข้าแอป (`AndroidManifest.xml`, `MainActivity.kt`, `share_intent_service.dart`, `slip_parse_result.dart`, `gemini_slip_config.dart`, `gemini_slip_scanner_service.dart`, `slip_scanner_settings_screen.dart`, `slip_scan_review_sheet.dart`, `quick_add_screen.dart`, `settings_screen.dart`, `main_shell.dart`, `app_th.arb`, `app_en.arb`, `slip_scanner_unit_test.dart`, `slip_scanner_ui_test.dart`) (18 ธ.ค. 2026)**:
  - **แชร์สลิปจากแอปธนาคารเข้า OURS ทันทีบน Android (`AndroidManifest.xml`, `MainActivity.kt`, `share_intent_service.dart`, `main_shell.dart`)**:
    - เพิ่ม `ACTION_SEND` (`image/*`) และช่องทาง Native MethodChannel ใน `MainActivity.kt` ให้เลือก **"OURS"** จากเมนูแชร์ของแอปธนาคารบน OPPO Find X9 แล้วเปิดหน้าตรวจสลิปและกรอกฟอร์ม `QuickAddScreen` อัตโนมัติหลังผ่าน PIN/สแกนนิ้ว (ไม่กระทบ Windows/Web)
  - **ตัวอ่านสลิป Gemini AI Vision (ทางเลือก C — เบาที่สุด ไม่เพิ่ม ML Kit) (`gemini_slip_config.dart`, `gemini_slip_scanner_service.dart`, `slip_parse_result.dart`)**:
    - เก็บ Gemini API Key แบบเข้ารหัสเฉพาะในเครื่อง (`FlutterSecureStorage`) พร้อมหน้าตั้งค่า (`SlipScannerSettingsScreen`) ที่มีปุ่มทดสอบการเชื่อมต่อและเลือกโมเดล (`gemini-4-hydrogen` พร้อม fallback `gemini-3.5-flash-lite`)
    - อ่านยอดเงิน (`Decimal` → `int` สตางค์), ค่าธรรมเนียม, วันเวลา (แปลง พ.ศ. → ค.ศ.), ธนาคารต้นทาง (จับคู่บัญชี `bank:<id>` ให้อัตโนมัติ), ชื่อร้าน/ผู้รับ, โน้ต, รหัสอ้างอิง (`slip_ref:...`), แนะนำหมวดหมู่, และ **เตือนสลิปซ้ำ** จากประวัติเดิม
  - **สแกนจากปุ่มในหน้าบันทึกด่วน (`quick_add_screen.dart`, `slip_scan_review_sheet.dart`)**:
    - เพิ่มปุ่ม **สแกนสลิป** ในแถบหัวข้อของ `QuickAddScreen` ใช้ได้ครบทั้ง Android, Windows PC และ Web App (PWA)
  - **สรุปชุดพัฒนา 5 Phase**: ครบสมบูรณ์ทั้งหมด 5/5 Phase (Phase 1 เครื่องคิดเลข, Phase 2 ปฏิทินรายจ่าย, Phase 3 กราฟความมั่งคั่งสุทธิ, Phase 4 แจ้งเตือน Android, Phase 5 สแกนสลิป AI)
  - **การทดสอบ & บิลด์**: `flutter analyze` **0 issues**, `flutter test` ผ่าน **512/512** tests, `flutter build apk --release` สำเร็จ (`app-release.apk` 47.8MB)

- [x] **Safe Manifest Reconciliation Sync & FK Protection (`sync_service.dart`, `backup_restore_screen.dart`, `sync_status_widget.dart`, `full_auto_sync_test.dart`) (18 ธ.ค. 2026)**:
  - **แก้ปัญหาซิงก์แล้วรายการเก่ายังขาด (`sync_service.dart`)**:
    - เปลี่ยนปุ่ม **"ซิงค์ตอนนี้"** บนหน้าสำรองข้อมูลและกู้คืน (`backup_restore_screen.dart`) และหน้าสถานะซิงก์ (`sync_status_widget.dart`) จากเดิมที่ดึงเฉพาะ delta (`updated_at > lastSync`) มาเป็น `reconcileAndSyncAll(silent: false)` ซึ่งตรวจสอบเทียบข้อมูลแบบสองทางครบทั้งตารางอ้างอิงและรายการธุรกรรมทั้งหมด
    - เพิ่ม `TransactionManifestEntry`, `SyncService.computeTransactionReconciliationPlan(...)`, `_reconcileTransactionsWithCloud(...)` เพื่อเทียบ manifest (`id`, `updated_at`, `deleted_at`) ของฝั่งเครื่องกับ Supabase Cloud: รายการที่ active บนเครื่องแต่ขาดบนคลาวด์จะถูกผลักขึ้น, รายการที่ active บนคลาวด์แต่ขาดบนเครื่อง (เช่น รายการวันที่ 7/8/2026) จะถูกดึงลงมาโดยอัตโนมัติ, รายการที่มีการแก้ไขใหม่กว่า (เกิน tolerance 2 วินาที) จะชนะเสมอ และไม่ปลุกคืนรายการที่ถูกลบอย่างตั้งใจ
    - เพิ่ม `fullSafePull` และตัวกันการเขียนทับข้อมูลที่แก้ไขใหม่กว่าฝั่งเครื่อง (`!cloudUpdated.isAfter(localUpdated)`) ในตารางหลักทั้งหมด (`accounts`, `categories`, `investment_portfolios`, `assets`, `insurance`, `liabilities`, `budgets`, `projects`, `credit_card_installments` และตารางต่อเนื่อง)
    - เพิ่ม `quickStartupSync` ให้ตรวจสอบ `total_transactions` จาก cloud metadata เพื่อแจ้งเตือน/ตรวจจับความไม่ตรงกันของจำนวนรายการโดยไม่เพิ่ม API request
  - **ป้องกัน Foreign Key ตกหล่นใน SQLite (`sync_service.dart`)**:
    - เพิ่ม `SyncService.sanitizeTransactionForeignKeys(...)` และ `_insertPulledTransactionsSafely(...)` สำหรับล้าง reference ที่ปลายทางไม่มีอยู่ (`source_account_id`, `destination_account_id`, `category_id`, `asset_id`, `import_batch_id` -> `null`, และ `currency_code` ที่ไม่รู้จัก -> `'THB'`) พร้อม fallback insert แบบทีละแถวหาก batch มีปัญหา
  - **การทดสอบและแพ็กไฟล์ (`flutter analyze`, `flutter test`, `flutter build apk --release`)**:
    - เพิ่ม unit test ครอบคลุม `computeTransactionReconciliationPlan` และ `sanitizeTransactionForeignKeys` ใน `test/core/full_auto_sync_test.dart` (13/13 tests pass)
    - ผล `flutter analyze`: 0 issues (`No issues found!`)
    - ผล `flutter test`: ผ่านทั้งหมด 503/503 tests
    - สร้างไฟล์ Android APK สำเร็จ: `build/app/outputs/flutter-apk/app-release.apk` (47.6MB)

- [x] **FIFO Fractional Mutual Fund Precision & `investment_sales` Sync Recovery (`investments_dao.dart`, `sync_service.dart`, `time_machine_service.dart`, `transactions_dao.dart`, `investments_dao_test.dart`, `full_auto_sync_test.dart`) (18 ธ.ค. 2026)**:
  - **แก้บั๊กคำนวณ FIFO ใหม่ (`investments_dao.dart`)**:
    - หุ้ม `recordSellTrade` ใน database transaction + บันทึก `assetId` และ `pricePerUnitOriginal` ใน `audit_logs`
    - เขียน `recalculateFifoForAsset` ใหม่ให้คำนวณในหน่วยความจำจนเสร็จก่อนบันทึกลง DB แบบ Atomic (ถ้า Lot ไม่พอหรืออ่านจำนวนไม่ได้จะไม่ลบข้อมูลการขายเดิมทิ้ง), รองรับหน่วยกองทุนรวมทศนิยม 4 ตำแหน่ง (เช่น K-ATECH `1322.2609`, K-SET50 `488.7694`) ด้วย `scaleOnInfinitePrecision: 8`, ส่ง `pricePerUnitOriginal` เข้า `FifoEngine.processSell`, และใช้ Soft Delete แทนการลบถาวรเพื่อกันซ้ำข้ามอุปกรณ์
    - เพิ่ม `repairOrphanedSellSalesFromTransactions()`, `deduplicateInvestmentLots()`, `deduplicateInvestmentSales()` (คงรายการต้นฉบับที่สร้างก่อนเป็นหลัก), และ `reconcileLotsWithActiveSales()` พร้อมปรับ `getInvestmentTrades` ให้ไม่โชว์ป้าย `กำไร +฿0.00` เมื่อยังไม่มีแถว `investment_sales`
  - **อัปเกรดระบบซิงก์คลาวด์และ Time Machine (`sync_service.dart`, `time_machine_service.dart`, `transactions_dao.dart`)**:
    - ให้เครื่องที่ข้อมูลครบ (เช่น iPad) ส่ง `investment_lots` / `investment_sales` ที่ขาดหายหรือถูกลบบนคลาวด์ขึ้นไปเติมอัตโนมัติ และให้เครื่องที่ข้อมูลหาย (เช่น Android) บังคับดึง `investment_lots` และ `investment_sales` ทั้งหมดจากคลาวด์เมื่อมีรายการซื้อ/ขายที่ขาดข้อมูลลูก พร้อมป้องกันไม่ให้ Soft Delete จากคลาวด์ทับข้อมูลขายที่ยังใช้งานอยู่
    - เพิ่มการซ่อม/ตัดซ้ำ/ปรับสถานะ Lot อัตโนมัติหลัง `quickStartupSync`, `_executeFullSync`, `_performForcePullCloudToLocal`, และ `TimeMachineService.restoreCheckpoint` รวมทั้งปกป้องธุรกรรมขายใน `TransactionsDao.deduplicateTransactions`
  - **การทดสอบ & บิลด์**: `flutter analyze` **0 issues**, `flutter test` ผ่าน **499/499** tests, `flutter build apk --release` สำเร็จ (`app-release.apk` 47.6MB)

- [x] **Phase 4/5 — แจ้งเตือนจริงบนมือถือ Android (Local Push Notifications) (`pubspec.yaml`, `build.gradle.kts`, `AndroidManifest.xml`, `notification_config.dart`, `notification_schedule_planner.dart`, `notification_service.dart`, `notification_settings_screen.dart`, `settings_screen.dart`, `main.dart`, `main_shell.dart`, `app_th.arb`, `app_en.arb`, `notification_schedule_planner_test.dart`, `notification_settings_screen_test.dart`) (18 ธ.ค. 2026)**:
  - **การตั้งค่า Android & แพ็กเกจแจ้งเตือน (`pubspec.yaml`, `build.gradle.kts`, `AndroidManifest.xml`)**:
    - เพิ่ม `flutter_local_notifications` (`^18.0.1`) และ `timezone` (`^0.10.0`), เปิดใช้งาน `isCoreLibraryDesugaringEnabled = true` (`desugar_jdk_libs:2.1.4`) และเพิ่มสิทธิ์ `POST_NOTIFICATIONS` / `RECEIVE_BOOT_COMPLETED` / `VIBRATE` พร้อม Receiver ให้แจ้งเตือนทำงานต่อได้หลังรีสตาร์ตมือถือ
  - **ตัววางแผนและระบบแจ้งเตือนข้ามแพลตฟอร์มอย่างปลอดภัย (`notification_config.dart`, `notification_schedule_planner.dart`, `notification_service.dart`)**:
    - วางแผนแจ้งเตือนครบ 4 หมวด: วันครบกำหนดจ่ายบัตรเครดิต, รายการประจำ/บิล, วันครบกำหนดชำระเบี้ยประกัน, และเตือนจดรายจ่ายประจำวัน (รองรับการปัดวันที่ 31 ในเดือนสั้น/ก.พ. และตั้งเวลาเตือนล่วงหน้าได้)
    - ใช้ `AndroidScheduleMode.inexactAllowWhileIdle` (ไม่ติดข้อจำกัด Exact Alarm บน Android 14+/OPPO Find X9) และแยกการทำงานให้ Windows/Web/Test ไม่เกิด Error พร้อม Deep Link แตะแจ้งเตือนเพื่อเปิดตรงไปยังหน้าเป้าหมายหลังผ่าน PIN/สแกนนิ้ว
  - **หน้าตั้งค่าแจ้งเตือน & พรีวิวตารางล่วงหน้า (`notification_settings_screen.dart`, `settings_screen.dart`)**:
    - เปิด/ปิดแยกหมวด, เลือกจำนวนวันเตือนล่วงหน้า, เลือกเวลาแจ้งเตือน, ปุ่ม **ส่งแจ้งเตือนทดสอบ**, ปุ่มซิงก์ตารางทันที, และดูตารางแจ้งเตือนล่วงหน้าได้ทันที รองรับครบ 4 โหมดสี
    - ซ่อนเมนู **Widget หน้าจอหลัก** และ **การแจ้งเตือน** ในหน้า Settings อัตโนมัติเมื่อไม่ได้รันบนแอป Android APK (เช่น บน Windows Desktop หรือ Web PWA) เพื่อไม่ให้ผู้ใช้แพลตฟอร์มอื่นสับสน
  - **แผนงานที่เหลือในชุด 5 Phase**: Phase 5 (สแกนสลิปธนาคารไทยด้วย Gemini AI + Share-to-OURS)
  - **การทดสอบ & บิลด์**: `flutter analyze` **0 issues**, `flutter test` ผ่าน **501/501** tests, `flutter build apk --release` สำเร็จ (`app-release.apk` 47.6MB)

- [x] **Phase 3/5 — กราฟเส้นความมั่งคั่งสุทธิย้อนหลัง (Net Worth Trend) (`net_worth_trend_engine.dart`, `net_worth_trend_screen.dart`, `vault_home_screen.dart`, `financial_overview_card.dart`, `lumi_desktop_layout.dart`, `plan_screen.dart`, `monthly_summary_screen.dart`, `app_th.arb`, `app_en.arb`, `net_worth_trend_engine_test.dart`, `net_worth_trend_screen_test.dart`) (18 ธ.ค. 2026)**:
  - **เครื่องยนต์คำนวณความมั่งคั่งสุทธิย้อนหลัง (`net_worth_trend_engine.dart`)**:
    - สร้างยอดสินทรัพย์/หนี้สิน ณ สิ้นเดือนย้อนหลัง (6 เดือน / 1 ปี / 2 ปี / ทั้งหมด) จากข้อมูลจริงในระบบโดยไม่ต้องแก้ Schema: เงินสด/บัญชีทุกสกุลเงิน (`FxRates` + `Decimal`), มูลค่าพอร์ตลงทุนจาก `InvestmentLots` / `InvestmentSales` × `AssetPrices` (หรือต้นทุนตามสัดส่วน), ประกันออมทรัพย์, หักหนี้บัตรเครดิตและหนี้สินระยะยาว พร้อมตัวชี้วัด `MoM`, `YTD`, `สูงสุดในช่วงนี้` และ `เฉลี่ย/เดือน` (คำนวณด้วย `int` สตางค์และ `Decimal` แท้)
  - **หน้ากราฟอินเทอร์แอคทีฟ (`net_worth_trend_screen.dart`)**:
    - กราฟเส้นโค้ง `fl_chart` พร้อม Tooltip แตะดูรายละเอียดรายเดือน, ชิปเปิด/ปิดเส้น (`ความมั่งคั่งสุทธิ`, `สินทรัพย์รวม`, `หนี้สินรวม`), สวิตช์ **รวม/ไม่รวมประกันออมทรัพย์**, ปุ่มดู **แนวนอนเต็มจอ** บนมือถือ และตารางสรุปรายเดือนด้านล่าง รองรับครบ 4 โหมดสีและปี ค.ศ.
  - **จุดเข้าถึง 4 จุด**: แตะการ์ดสินทรัพย์สุทธิบนหน้าแรกทั้งโหมด **VAULT (`VaultHomeScreen`)** และ **Lumi (`FinancialOverviewCard`)**, การ์ดบนสุดในหน้า **Plan (`PlanScreen`)**, และปุ่มกราฟเส้น 📈 บนแถบหัวข้อหน้า **สรุปภาพรวม (`MonthlySummaryScreen`)**
  - **แผนงานที่เหลือในชุด 5 Phase**: Phase 4 (แจ้งเตือนจริงบนมือถือ Android), Phase 5 (สแกนสลิปธนาคารไทยด้วย Gemini AI + Share-to-OURS)
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test` ผ่าน **485/485** tests

- [x] **Phase 2/5 — ปฏิทินรายจ่ายรายวัน (Spending Calendar) (`spending_calendar_engine.dart`, `spending_calendar_screen.dart`, `transaction_list_screen.dart`, `monthly_summary_screen.dart`, `quick_add_screen.dart`, `app_th.arb`, `app_en.arb`, `spending_calendar_engine_test.dart`, `spending_calendar_screen_test.dart`) (18 ธ.ค. 2026)**:
  - **เครื่องยนต์สรุปรายจ่ายรายวัน (`spending_calendar_engine.dart`)**:
    - สรุปยอดรายวันตรงจากตาราง `transactions` ด้วยจำนวนเต็มหน่วยสตางค์ (`int`) โดยไม่สร้างตารางแยกเดือน/ปี, แยกความเข้มสี Heat-map 4 ระดับเทียบกับงบเฉลี่ยต่อวัน, นับ **วันไม่ใช้เงิน (No-Spend Day)** เฉพาะวันที่ผ่านมาแล้วถึงวันนี้, รองรับตัวกรอง **ตัด Fix Cost/โครงการพิเศษ**, ระบุวันจ่ายหนักสุด และจัดการเดือนกุมภาพันธ์ปีอธิกสุรทิน (29 วัน)
  - **หน้าจอปฏิทินแบบ Responsive (`spending_calendar_screen.dart`)**:
    - รองรับครบ 4 โหมดสี (VAULT/Lumi × กลางวัน/กลางคืน) แสดงปี ค.ศ. ตามกฎ, ปัดซ้าย-ขวาเปลี่ยนเดือนได้, มือถือ (OPPO Find X9) แสดงแนวตั้งพร้อมรายการของวันที่เลือกด้านล่าง และ PC/Tablet (≥ 840px) แสดงแบบ 2 คอลัมน์คู่กัน
    - แตะปุ่ม **จดรายการวันนี้** เพื่อเปิด `QuickAddScreen` โดยตั้งวันที่ (`initialDate`) ให้ตรงกับวันที่เลือกบนปฏิทินอัตโนมัติ และแตะรายการเดิมเพื่อแก้ไขได้ทันที
  - **จุดเข้าถึง 2 จุด**: ปุ่มไอคอนปฏิทิน 📅 บนแถบเครื่องมือหน้า **รายการธุรกรรม (`TransactionListScreen`)** และบนแถบหัวข้อหน้า **สรุปภาพรวม (`MonthlySummaryScreen`)**
  - **แผนงานที่เหลือในชุด 5 Phase**: Phase 3 (กราฟเส้นความมั่งคั่งสุทธิย้อนหลัง), Phase 4 (แจ้งเตือนจริงบนมือถือ Android), Phase 5 (สแกนสลิปธนาคารไทยด้วย Gemini AI + Share-to-OURS)
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test` ผ่าน **480/480** tests

- [x] **Phase 1/5 — เครื่องคิดเลขในช่องกรอกเงิน (Inline Calculator) (`amount_expression_evaluator.dart`, `amount_expression_input_formatter.dart`, `calculator_amount_bar.dart`, `quick_add_screen.dart`, `edit_transaction_dialog.dart`, `app_th.arb`, `app_en.arb`, `amount_expression_evaluator_test.dart`, `inline_calculator_widget_test.dart`) (18 ธ.ค. 2026)**:
  - **เครื่องยนต์คำนวณด้วย `Decimal` แท้ (`amount_expression_evaluator.dart`, `amount_expression_input_formatter.dart`)**:
    - รองรับ `+`, `−`, `×`, `÷`, วงเล็บ, ลำดับความสำคัญของเครื่องหมาย, จัดรูปแบบจุลภาค (`,`) อัตโนมัติ, ตรวจจับการหารด้วย 0 และปัดเศษเป็นจำนวนเต็มหน่วยสตางค์ (`int`) โดยไม่ใช้ `double`/`float`
  - **แถบเครื่องคิดเลขในหน้าจดรายการ & แก้ไขรายการ (`calculator_amount_bar.dart`, `quick_add_screen.dart`, `edit_transaction_dialog.dart`)**:
    - เพิ่มปุ่มเปิด/ปิดเครื่องคิดเลข (🧮) ในหน้า `QuickAddScreen` และ `EditTransactionDialog` พร้อมปุ่ม `+`, `−`, `×`, `÷`, `÷2` (หารครึ่ง), `⌫`, `=` ขนาดสัมผัส ≥ 44px และแถบพรีวิวผลลัพธ์สด รองรับครบ 4 โหมดสี (VAULT/Lumi × กลางวัน/กลางคืน) + โหมดโครงการพิเศษ + กด `บันทึกรายการ` ได้ทันทีโดยคำนวณอัตโนมัติ
    - อัปเกรดการคำนวณยอดเงินใน `EditTransactionDialog` จาก `double` เป็น `Decimal` / `int` สตางค์ทั้งหมด
  - **แผนงานที่เหลือในชุด 5 Phase**: Phase 2 (ปฏิทินรายจ่ายรายวัน), Phase 3 (กราฟเส้นความมั่งคั่งสุทธิย้อนหลัง), Phase 4 (แจ้งเตือนจริงบนมือถือ Android), Phase 5 (สแกนสลิปธนาคารไทยด้วย Gemini AI + Share-to-OURS)
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test` ผ่าน **474/474** tests

- [x] **Multi-User Cloud Sync & iPhone PWA Google OAuth Hardening (`phase_5_multi_user_composite_pk.sql`, `supabase_schema.sql`, `sync_all_missing_tables.sql`, `sync_service.dart`, `time_machine_service.dart`, `auth_service.dart`, `manifest.json`, `index.html`, `multi_user_sync_and_pwa_auth_test.dart`) (17 ธ.ค. 2026)**:
  - **รองรับหลายบัญชีผู้ใช้บน Supabase (`phase_5_multi_user_composite_pk.sql`, `supabase_schema.sql`, `sync_all_missing_tables.sql`)**:
    - สร้าง Migration เปลี่ยน Primary Key ของตารางข้อมูลทั้ง 21 ตารางจาก `(id)` เป็น `(user_id, id)` เพื่อแยกข้อมูลแต่ละบัญชี Google ออกจากกัน 100% โดยรหัสตั้งต้น (บัญชี/หมวดหมู่/สุขภาพการเงิน/ภาษี/Time Machine) ไม่ชนกันและไม่กระทบข้อมูลเดิมบนคลาวด์
  - **อัปเดตระบบซิงก์ & Time Machine (`sync_service.dart`, `time_machine_service.dart`)**:
    - อัปเดต `upsert` ทุกจุดใน `SyncService` และ `TimeMachineService` ให้ใช้ `onConflict: 'user_id,id'` พร้อม Fallback กลับไปใช้ `id` อัตโนมัติหากฝั่งคลาวด์ยังไม่ได้รันสคริปต์ Migration (`42P10`) และเพิ่ม `.eq('user_id', userId)` ในคำสั่งอัปเดต/ลบรายการซ้ำทุกจุด
  - **เสริมความเสถียรการล็อกอิน Google บน iPhone Home Screen PWA (`auth_service.dart`, `manifest.json`, `index.html`)**:
    - ตัด `/index.html` และ query/hash ออกจาก Redirect URL ใน `AuthService.buildWebRedirectUrl`, เพิ่ม `"scope": "./"` ใน `manifest.json` และข้ามการสั่งรีโหลดหน้าอัตโนมัติของ Service Worker ระหว่างรับ OAuth callback
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test` ผ่าน **460/460** tests

- [x] **Android Home Screen Widgets Overhaul (`MyFinanceWidgetProvider.kt`, `widget_4x1.xml`, `widget_2x2.xml`, `widget_4x2.xml`, `widget_config.dart`, `widget_snapshot_builder.dart`, `widget_service.dart`, `widget_settings_screen.dart`, `settings_screen.dart`, `main_shell.dart`) (17 ธ.ค. 2026)**:
  - **ออกแบบ Widget หน้าจอหลัก Android ครบ 3 ขนาด (`4×1`, `2×2`, `4×2`)**:
    - แสดงเฉพาะข้อมูลการเงินล้วน (ไม่ใส่มาสคอตหรือปุ่มเกะกะ) โดยให้ **"วันนี้ใช้ไป"** เด่นที่สุด ตามด้วย **"ใช้ไป / งบประมาณ"** + แถบสีไล่ระดับ + เปอร์เซ็นต์ และวาง **"คงเหลือ / เกินงบ"** ให้ดูจางลงไม่เด่นเกินไป
    - ขนาด `4×2` ใช้การ์ดเดียวโล่งสบายตา คั่นด้วยเส้นบาง (Hairline Divider) แสดงรายจ่ายล่าสุด 2 รายการไว้ฝั่งขวา และขนาดตัวเลขทุกช่องใช้ `autoSizeTextType="uniform"` เพื่อป้องกันยอดเงินโดนตัดเป็น `30,0...`
    - กดตรงไหนก็ได้บน Widget เพื่อเปิดหน้า **Quick Add** อัตโนมัติผ่าน Deep Link (`ours://widget/quick-add`) หลังผ่านล็อก PIN/Biometric
  - **หน้าปรับแต่งสีพื้นหลัง & ความโปร่งใส Widget (`widget_settings_screen.dart`)**:
    - เพิ่มเมนู `Widget หน้าจอหลัก (Android)` ในหน้า Settings รองรับโหมดตามธีมแอป (LUMI / VAULT ทั้งกลางวันและกลางคืน), โปร่งใส 0%, กระจกขุ่น (Glass), สีตามใจชอบ + แถบปรับความโปร่งใส 0–100% และโทนสีตัวอักษร พร้อมตัวอย่างจำลองสดทั้ง 3 ขนาด
  - **คำนวณและซิงก์ข้อมูลแม่นยำ**:
    - ใช้หน่วยสตางค์จำนวนเต็ม (`int`), หัก Fix Cost ตาม `BudgetsDao.getMonthlyBudgetOverview` และรองรับโหมดโปรเจกต์พิเศษ (`Special Project Mode`) พร้อมจำกัดขนาด Bitmap สำหรับหน้าจอความละเอียดสูงอย่าง OPPO Find X9
  - **การทดสอบ & บิลด์**: `flutter analyze` **0 issues**, `flutter test` ผ่าน **446/446** tests, `flutter build apk --release` สำเร็จ (`app-release.apk` 47.9MB)

- [x] **Recurring Accrued WorkPeriod & Cross-Account Deduplication Fix (`recurring_transactions_dao.dart`, `recurring_link_and_backfill_test.dart`) (12 ธ.ค. 2026)**:
  - **ป้องกันการสร้างรายการประจำรายได้ค้างรับซ้ำ (`recurring_transactions_dao.dart`)**:
    - เพิ่มฟังก์ชัน `_expectedWorkPeriodFor` และ `_cleanRuleNote` ให้ `isOccurrenceAlreadyPosted` และ `postSingleOccurrence` ตรวจสอบจาก **รอบเดือนงาน (`workPeriod`)** สำหรับกฎรายได้ค้างรับ/รอบเดือนก่อนหน้า (`[accrued]`, `[work_period:prev_month]`) โดย **ไม่จำกัดบัญชีรับเงิน**
    - ป้องกันไม่ให้การรับเงินตกเบิกของรอบเดือนเก่า (เช่น รับยอด ต.ค. 2026 ในเดือน ธ.ค.) มาขวางหรือสับสนกับรอบ พ.ย. 2026 และไม่สร้างซ้ำหากผู้ใช้กดรับหรือบันทึกยอดรอบนั้นเข้าบัญชีอื่นไปแล้ว
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test` ผ่าน **427/427** tests

- [x] **Adaptive Asset Form Sheet, Crisp Logo Framing, Dedicated Comparison Screen & Wider Yield Strip (`asset_form_dialog.dart`, `category_icon_helper.dart`, `asset_search_service.dart`, `period_comparison_screen.dart`, `period_comparison_panel.dart`, `monthly_summary_screen.dart`, `asset_search_service_test.dart`, `monthly_summary_screen_test.dart`) (12 ธ.ค. 2026)**:
  - **หน้าเพิ่ม/แก้ไขสินทรัพย์แบบ Adaptive (`asset_form_dialog.dart`)**:
    - เปลี่ยนจากหน้าเต็มจอมาใช้ `showAdaptiveFormModal` + `AdaptiveFormModalShell` แบบเดียวกับหน้าสร้างบัญชี (บนมือถือเลื่อนขึ้นมาจากด้านล่างพอดีเนื้อหา ไม่มีพื้นที่โล่ง / บน PC เปิดเป็น Dialog)
  - **แก้โลโก้หุ้นเบี้ยว & จัดกรอบโลโก้ให้สม่ำเสมอ (`category_icon_helper.dart`, `asset_search_service.dart`)**:
    - เพิ่มกรอบพื้นหลังสีขาวมุมโค้งมนพร้อมระยะขอบด้านใน (`BoxFit.contain` ไม่ใช้ `cacheWidth` ที่ทำให้ภาพเพี้ยน) สำหรับโลโก้ `bank:` และ `logo:`
    - แก้ URL โลโก้หุ้นไทยที่ต้นฉบับ Parqet สัดส่วนเบี้ยว (เช่น `BDMS.BK`, `ADVANC.BK`) และหุ้นธนาคารไทยให้ใช้โลโก้ที่คมชัดสมส่วน
  - **แยกหน้าเปรียบเทียบช่วงเวลา + กราฟแท่งเลื่อนซ้าย-ขวาได้ + ปุ่มดูแนวนอน (`period_comparison_screen.dart`, `period_comparison_panel.dart`, `monthly_summary_screen.dart`)**:
    - สร้างหน้าแยก `PeriodComparisonScreen` (กดจากปุ่มกราฟแท่งมุมขวาบนและปัดกลับได้) พร้อมปุ่ม **สลับดูแนวนอนเต็มจอ** สำหรับมือถือ และคืนแนวตั้งอัตโนมัติเมื่อออกจากหน้า
    - ปรับแผนภูมิแท่งแนวตั้ง (`BarChart`) ให้ **เลื่อนแนวนอนได้** และคงความกว้างแท่งที่อ่านง่าย ไม่บีบเบียดกันแม้เปิดดู 12 เดือน
  - **ขยับช่อง "กำไรขายที่รับรู้" ไปด้านขวา (`monthly_summary_screen.dart`)**:
    - ปรับสัดส่วนแถบผลผลิตการลงทุนเป็น `62% / 38%` (`flex: 62` / `flex: 38`, `maxLines: 2`) เพื่อเพิ่มพื้นที่ให้ฝั่ง **"ปันผล & ดอกเบี้ย"** แสดงยอดดอกเบี้ยครบถ้วนไม่โดนตัด `...`
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test` ผ่าน **425/425** tests

- [x] **Asset Form Emoji Chips & Summary Card, Portfolio Custom Icons & Overview Bar Chart Modal (`asset_form_dialog.dart`, `portfolio_icon_helper.dart`, `portfolio_screen.dart`, `summary_report_engine.dart`, `period_comparison_panel.dart`, `monthly_summary_screen.dart`, `portfolio_icon_helper_test.dart`, `summary_comparison_budget_filter_test.dart`, `monthly_summary_screen_test.dart`) (12 ธ.ค. 2026)**:
  - **ปรับหน้าเพิ่ม/แก้ไขสินทรัพย์ (`asset_form_dialog.dart`)**:
    - ปรับ **Chip ประเภทสินทรัพย์** ให้เรียงกระชับขึ้นแบบแคปซูลพร้อมอีโมจิประกอบ (`🇹🇭 หุ้นไทย`, `🇺🇸 หุ้น ตปท.`, `📊 ETF`, `🏦 กองทุนรวม`, `🪙 คริปโต`, `🥇 ทองคำ`, `📜 พันธบัตร`, `✏️ อื่นๆ`)
    - ตัดข้อความอธิบายที่ไม่จำเป็นเกี่ยวกับไอคอนและการล็อกข้อมูลออก
    - เมื่อเลือกสินทรัพย์จากระบบ → ซ่อนช่องอินพุตที่ถูกล็อกทั้ง 5 ช่องและแสดงเป็น **การ์ดสรุปข้อมูล (Summary Card)** เรียงเป็นข้อความสะอาดตาพร้อมไอคอนที่แตะเปลี่ยนได้ เหลือเฉพาะช่องที่ผู้ใช้เลือก/กรอกเอง (`บัญชีที่ถือครอง`, `พอร์ตลงทุน`, `บันทึกช่วยจำ`) ส่วนประเภท `อื่นๆ` ยังแก้ไขได้ทุกช่องเหมือนเดิม
  - **พอร์ตลงทุนเปลี่ยนไอคอนได้ (`portfolio_icon_helper.dart`, `portfolio_screen.dart`, `asset_form_dialog.dart`)**:
    - เพิ่ม `PortfolioIconHelper` เก็บรหัสไอคอนในคอลัมน์ `color` เดิมด้วยรูปแบบ `icon:<key>` โดยไม่ทำลาย schema และรองรับค่าสี hex เดิมได้อย่างปลอดภัย
    - เพิ่มตัวเลือกแตะเปลี่ยนไอคอนพอร์ตลงทุนผ่าน `AppIconSelector` (รวมไอคอนมาตรฐาน, โลโก้ธนาคาร/แอป และรูปอัปโหลดเฉพาะในเครื่อง) พร้อมแสดงไอคอนในชิปเลือกพอร์ต, หน้าจัดการพอร์ต และฟอร์มเพิ่มสินทรัพย์
  - **อัปเกรดหน้าสรุปภาพรวม & กราฟแท่งเปรียบเทียบ (`summary_report_engine.dart`, `period_comparison_panel.dart`, `monthly_summary_screen.dart`)**:
    - ลบแถบพับ `"เปรียบเทียบช่วงเวลา"` กลางหน้าสรุปภาพรวมออก ให้หน้าแรกโล่งสะอาดตา
    - เปลี่ยนปุ่มมุมขวาบนเป็น **ไอคอนกราฟแท่งแนวตั้ง** (`Icons.bar_chart_rounded`) กดเปิด Modal แสดง **แผนภูมิแท่งแนวตั้ง (`BarChart`)** คู่กับ **ตารางเปรียบเทียบช่วงเวลา**
    - เพิ่มตัวเลือกกรอง **"เฉพาะหมวดที่ตั้งงบ (ตัด Fix Cost)"** เพื่อเปรียบเทียบรายจ่ายเฉพาะหมวดหมู่ที่ตั้งงบประมาณไว้และไม่ได้ตั้งเป็นค่าใช้จ่ายคงที่ (คำนวณเป็นจำนวนเต็มหน่วยสตางค์)
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test` ผ่าน **425/425** tests

- [x] **Real Logos, Asset Type Chips + Market Lock, Local-Only Icon Upload & Duplicate `+` Fix (`portfolio_screen.dart`, `local_custom_icon_store.dart`, `app_icon_selector.dart`, `bank_catalog.dart`, `category_icon_helper.dart`, `asset_search_service.dart`, `asset_form_dialog.dart`, `bank_catalog_test.dart`, `asset_search_service_test.dart`, `category_icon_helper_test.dart`) (12 ธ.ค. 2026)**:
  - **แก้ไขปุ่ม `+` ซ้ำซ้อน (`portfolio_screen.dart`)**: ลบเครื่องหมาย `+` ออกจากข้อความปุ่ม **"เพิ่มสินทรัพย์ใหม่"** ให้เหลือเฉพาะไอคอนวงกลมบวกด้านหน้า
  - **เพิ่มโลโก้จริงสำหรับธนาคารไทย, โบรกเกอร์, หุ้นไทย, หุ้น US, ETF และคริปโต (`bank_catalog.dart`, `asset_search_service.dart`, `category_icon_helper.dart`)**:
    - เพิ่ม `logoUrl` ให้ธนาคารไทย 14 แห่ง (KBANK, SCB, BBL, KTB, BAY, ttb, GSB, BAAC, GHB, KKP, UOB, CIMB, LHB, TISCO) และแอป/โบรกเกอร์ (TrueMoney, KTC, CardX, Dime!, Finnomena, Bitkub, Binance, IBKR, Webull) พร้อมป้ายสีแบรนด์สำรองเมื่อออฟไลน์
    - ดึงโลโก้หุ้นไทย (`.BK`), หุ้น US และ ETF จาก Parqet Logo CDN และคริปโตจาก CoinGecko โดยเก็บใน DB แค่รหัสสั้นๆ (`bank:...` / `logo:SYM|URL`)
  - **ปรับ UX หน้าเพิ่มสินทรัพย์ (`asset_form_dialog.dart`)**:
    - วาง **Chip เลือกประเภทสินทรัพย์** (หุ้นไทย, หุ้น US/ตปท., ETF, กองทุนรวม, คริปโต, ทองคำ, พันธบัตร, และ **`อื่นๆ / สร้างเอง`**) ไว้ด้านบนสุดและให้ช่อง `Symbol` ทำหน้าที่ค้นหาในตัวเดียว
    - เมื่อเลือกสินทรัพย์จากระบบ → ปิด dropdown ผลค้นหาอัตโนมัติและ **ล็อกถาวร** 5 ช่องหลัก (ชื่อสินทรัพย์, ประเภท, สกุลเงิน, ตลาด, การซิงก์ราคา) พร้อมบันทึก `source: market` ไว้ใน `extraDetailsJson`
    - เมื่อเลือก **`อื่นๆ / สร้างเอง`** → ปิดการค้นหาออนไลน์และปลดล็อกให้กรอกและแก้ไขเองได้ทุกช่อง
  - **เพิ่มอัปโหลดรูปไอคอนเฉพาะในเครื่อง (`local_custom_icon_store.dart`, `app_icon_selector.dart`)**:
    - ย่อขนาดรูปเป็น PNG 160×160 ด้วย `dart:ui` และเก็บในเครื่อง (`local_icon:<uuid>.png`) **ไม่ซิงก์ขึ้นคลาวด์และไม่รวมใน Time Machine**
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test` ผ่าน **420/420** tests

- [x] **Bank Catalog Quick-Pick, Live Asset Search, Lightweight Logo/Ticker Badges & Remove Import Feature (`bank_catalog.dart`, `category_icon_helper.dart`, `app_icon_selector.dart`, `add_account_dialog.dart`, `asset_search_service.dart`, `asset_form_dialog.dart`, `income_tax_classifier.dart`, `settings_screen.dart`, `bank_catalog_test.dart`, `asset_search_service_test.dart`, `category_icon_helper_test.dart`) (12 ธ.ค. 2026)**:
  - **คลังธนาคาร & ป้าย Ticker อัตโนมัติ (`bank_catalog.dart`, `category_icon_helper.dart`, `add_account_dialog.dart`)**:
    - สร้างคลังธนาคารไทย, บัตรเครดิต, วอลเล็ต และโบรกเกอร์ 27 แห่ง พร้อมช่องค้นหาและปุ่มเลือกด่วนใน 1 คลิก (`AddAccountDialog`) เติมชื่อ, โลโก้ `bank:...`, ประเภทบัญชี และสกุลเงินให้อัตโนมัติ (ประหยัดพื้นที่ฐานข้อมูลกว่า 1,000 เท่าเทียบกับ Base64 PNG)
    - อัปเกรด `CategoryIconHelper` ให้รองรับ `bank:<id>`, `ticker:<SYMBOL>`, และ `logo:<SYMBOL>|<URL>` พร้อมป้าย Ticker อัตโนมัติเมื่อออฟไลน์ (ยังคงแสดงรูป Base64 เดิมที่เคยบันทึกไว้ได้)
  - **ค้นหาสินทรัพย์ออนไลน์อัตโนมัติ (`asset_search_service.dart`, `asset_form_dialog.dart`)**:
    - เพิ่มช่องค้นหาหุ้นไทย/ต่างประเทศ/ETF/กองทุน (**Yahoo Finance Search API**) และคริปโต (**CoinGecko Search API**) พร้อมรายการยอดนิยมแบบออฟไลน์ แตะเลือก 1 ทีเติมสัญลักษณ์, ชื่อเต็ม, ตลาด, สกุลเงิน, โหมดซิงก์ราคา และโลโก้/Ticker ให้อัตโนมัติ
  - **ตัดปุ่มอัปโหลดรูปภาพจากเครื่อง (`app_icon_selector.dart`)**:
    - ลบปุ่มอัปโหลดรูปภาพและ `image_cropper_dialog.dart` ออก และเพิ่มหมวด **"ธนาคาร & แอปการเงิน"** ในหน้าเลือกไอคอนแทน
  - **ลบระบบนำเข้าข้อมูล CSV / Excel (`income_tax_classifier.dart`, `settings_screen.dart`)**:
    - แยกกฎภาษีรายได้การแพทย์ไปที่ `IncomeTaxClassifier` และลบ `lib/features/import/` กับเมนูนำเข้าออกจาก `SettingsScreen` (ไม่ลบข้อมูลที่นำเข้าไว้แล้วในเครื่อง)
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test` ผ่าน **418/418** tests

- [x] **Time Machine Auto-Backup, Biometric Resume Loop Fix, Mascot Resize & Remove Notion Import (`time_machine_diff_calculator.dart`, `time_machine_service.dart`, `cloud_vault_snapshot_helper.dart`, `sync_service.dart`, `backup_restore_screen.dart`, `app_lock_resume_policy.dart`, `main_shell.dart`, `pin_lock_dialog.dart`, `budget_hero_card.dart`, `vault_home_screen.dart`, `csv_import_parser.dart`, `import_wizard_screen.dart`, `settings_screen.dart`, `app_th.arb`, `app_en.arb`, `time_machine_diff_calculator_test.dart`, `app_lock_resume_policy_test.dart`) (12 ธ.ค. 2026)**:
  - **ระบบซิงค์อัตโนมัติ + Time Machine (`time_machine_service.dart`, `time_machine_diff_calculator.dart`, `backup_restore_screen.dart`, `sync_service.dart`)**:
    - ตัดหน้าสำรองไฟล์ `.db` แบบเดิม, โฟลเดอร์ 3 เวอร์ชัน, Repair Lots, Clean Duplicates, Force Push/Pull และ Safety Backups ออกจากหน้า `BackupRestoreScreen` (คงระบบซ่อม Lot และล้างรายการซ้ำทำงานอัตโนมัติเบื้องหลัง)
    - สร้างระบบ **Time Machine** บันทึกจุดย้อนเวลาอัตโนมัติ 100% สูงสุด 10 จุดล่าสุดทั้งบน Cloud (Supabase `projects` รหัส `__time_machine__:*`) และในเครื่อง (ไม่มีปุ่มกดสร้างจุดเอง) พร้อมหน้าต่าง **Diff Preview** แสดงรายการที่จะนำกลับมา (+), จะหายไป (-), จะย้อนกลับค่าเดิม (~), หมวดข้อมูลที่เปลี่ยน และตัวอย่างรายการสูงสุด 10 รายการ ก่อนกดย้อนเวลา (พร้อมบันทึกจุด "ก่อนย้อนเวลา" ให้อัตโนมัติ)
  - **แก้บัคสแกนนิ้วซ้ำๆ แล้วยังเข้าแอปไม่ได้เมื่อสลับกลับเข้าแอป (`app_lock_resume_policy.dart`, `main_shell.dart`, `pin_lock_dialog.dart`)**:
    - ไม่บันทึก `_pausedTime` ระหว่างหน้าต่าง BiometricPrompt ของระบบเปิดอยู่, เพิ่ม Grace Window 3 วินาทีหลังปลดล็อกสำเร็จไม่ให้สัญญาณ `resumed` จากการปิด BiometricPrompt สั่งล็อกซ้ำ และตั้ง `autoTriggerBiometric: false` เมื่อเปิด `PinLockDialog` ต่อจาก BiometricPrompt
  - **ขยายรูปมาสคอต Lumi ให้ตัวใหญ่ขึ้น (`budget_hero_card.dart`, `vault_home_screen.dart`)**:
    - ขยายมาสคอต Lumi ในการ์ดงบจาก `136×140 / 148×154` เป็น `168×174 / 184×190` และใน `VaultHomeScreen` (`125×135` → `156×168`, Header `44` → `52`, Tip `32` → `38`) พร้อมจัด padding ไม่ให้บังตัวเลข
  - **ลบระบบ Notion Import (`csv_import_parser.dart`, `import_wizard_screen.dart`, `settings_screen.dart`, `app_th.arb`, `app_en.arb`)**:
    - ลบไฟล์โค้ด Notion Import 10 ไฟล์ใน `lib/features/import/` และชุดทดสอบ Notion 5 ไฟล์ใน `test/`, ถอดเทมเพลต Notion ทั้ง 6 แบบออก เหลือเฉพาะ Money BIG PLAN (Excel), เงินปันผล US (ปันผล.xlsx), และ CSV ทั่วไป โดยไม่ลบข้อมูลที่นำเข้าแล้วและโฟลเดอร์ `Notion data/` ในเครื่อง
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test` ผ่าน **425/425** tests

- [x] **v2.0.0 UX, Investment Lot Sync/Recovery & Android Backup Folder Polish (`app_dropdown.dart`, `vault_theme.dart`, `lumi_theme.dart`, `main_shell.dart`, `portfolio_screen.dart`, `login_screen.dart`, `settings_screen.dart`, `budget_hero_card.dart`, `lumi_mascot_avatar.dart`, `investments_dao.dart`, `transactions_dao.dart`, `sync_service.dart`, `cloud_vault_snapshot_helper.dart`, `backup_restore_service.dart`, `backup_restore_screen.dart`, `v2_ux_improvements_test.dart`, `backup_folder_validation_test.dart`, `investments_dao_test.dart`) (12 ธ.ค. 2026)**:
  - **โลโก้ใหม่ & ลบการปรับแต่งรูป Lumi เอง**: แปลง `New logo.jpeg` เป็น PNG ครบ 12 ไฟล์ (แอป, Web/PWA, Android `mipmap-*`) และลบส่วนอัปโหลดรูปมาสคอต/พื้นหลังการ์ด Lumi ออกจาก `SettingsScreen`, `BudgetHeroCard`, `SyncService` และ `CloudVaultSnapshotHelper`
  - **แก้ปัญหาข้อมูลการซื้อหุ้น (BDMS / `investment_lots`) หาย & ระบบกู้คืนอัตโนมัติ**: ห่อ `recordBuyTrade` ใน database transaction + ผูก `assetId`, อัปเดต `restoreTransaction` ให้กู้คืน `investment_lots` และคำนวณ FIFO ใหม่, แก้คิว auto-sync ไม่ให้ทิ้งการแก้ไขระหว่างซิงค์ (`_isWritingFromSync`), เพิ่ม `repairOrphanedBuyLotsFromTransactions` ใน `InvestmentsDao` พร้อมปุ่มตรวจสอบในหน้าสำรองข้อมูล
  - **UI/UX Dropdown, Switch, Swipe-Back & Google Login**:
    - เปลี่ยนปุ่มสลับโหมดหมวดหมู่/พอร์ตใน `PortfolioScreen` เป็น Sliding Pill Switch แบบเดียวกับ `BudgetScreen`
    - สร้าง `AppDropdownButton` / `AppDropdownFormField` (`app_dropdown.dart`) แอนิเมชัน Pop โค้งมนแทนที่ Dropdown ทั้ง 56 จุดทั่ว 21 ไฟล์ และปรับ `popupMenuTheme` + `PopupMenuButton` ทั้ง 5 จุด
    - เพิ่มประวัติสลับแท็บ + ตัวจับปัดขอบซ้ายใน `MainShell` และ `CupertinoPageTransitionsBuilder` บน Android ให้ปัดย้อนกลับได้ทุกปุ่มลัด/หน้าย่อย
    - อัปเกรด `LoginScreen` และ `BackupRestoreScreen` ให้แสดงสถานะ `"เข้าสู่ระบบสำเร็จ"` พร้อมอีเมลทันทีหลังล็อกอิน Google
  - **แก้บั๊กเลือกโฟลเดอร์ Backup Google Drive บน Android (`errno = 30`)**: เพิ่ม `BackupFolderAccessException` ดักจับ path ต้องห้าม (`/` หรือ `content://`) และสิทธิ์เขียน, เพิ่มปุ่มตั้งโฟลเดอร์สำรองในเครื่องอัตโนมัติ 1 คลิก และปุ่มแชร์ไฟล์สำรองส่งเข้า Google Drive
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test` ผ่าน **449/449** tests

- [x] **OURS v2.0.0 Branding, Optimized Lumi Mascots & Release APK (`pubspec.yaml`, `app_th.arb`, `app_en.arb`, `settings_screen.dart`, `assets/images/*`, `web/icons/*`, `android/app/src/main/res/mipmap-*`) (11 ธ.ค. 2026)**:
  - **โลโก้แอป OURS โฉมใหม่ครบทุกแพลตฟอร์ม**: แปลงและปรับขนาดจาก `app_logo.jpeg` เป็น PNG คมชัดไปยัง `assets/images/app_logo.png`, `assets/images/lumi_cat_crisp.png`, ไอคอน Web App / PWA (`web/favicon.png`, `web/icons/Icon-*.png`), และไอคอนแอป Android ครบ 5 ความละเอียด (`mipmap-{mdpi..xxxhdpi}/ic_launcher.png`) พร้อมลบไฟล์ `.jpeg` ซ้ำออก
  - **ปรับขนาดรูปมาสคอต Lumi 6 สถานะ (`smile`, `warning`, `shock` × Light/Dark)**: ย่อจาก `2048×2048` (~54 MB รวม) เป็น `512×512` PNG พร้อมคงพื้นหลังโปร่งใสครบถ้วน (เหลือรวม ~2.0 MB) ช่วยให้โหลดเร็วและประหยัดพื้นที่บนมือถือและเว็บ
  - **อัปเดตเวอร์ชันแอปเป็น `2.0.0+2`**: อัปเดต `pubspec.yaml`, `app_th.arb`, `app_en.arb`, รัน `flutter gen-l10n`, อัปเดตข้อความสำรองใน `settings_screen.dart`, และเพิ่มการตรวจสอบข้อความ `OURS v2.0.0` ใน `phase3_settings_screens_test.dart`
  - **การทดสอบและสร้างไฟล์ติดตั้ง**: `flutter analyze` **0 issues**, `flutter test` ผ่าน **441/441** tests, และ `flutter build apk --release` สร้าง `myfinance-release.apk` (46.8 MB) สำเร็จ

- [x] **ANR/Freeze Fix via Background Isolate Snapshots & Zero-Flash Budget Tab Switcher (`cloud_vault_snapshot_helper.dart`, `sync_service.dart`, `budget_screen.dart`, `phase6_ui_and_sync_fixes_test.dart`, `money_screen_ui_test.dart`) (11 ธ.ค. 2026)**:
  - **แก้อาการแอปค้างและหลุด (ANR) หลังอัปเดต (`cloud_vault_snapshot_helper.dart`, `sync_service.dart`)**:
    - ย้ายการแพ็กและแตกไฟล์ ZIP+GZip+Base64 ของ **Master Snapshot** ไปรันใน Background Isolate (`compute(...)`), อ่านไฟล์ SQLite โดยตรงบน Android/Windows แทนการวนดึงทีละแถว และตัดการบีบอัดซ้ำ 2 รอบออก (`Deflate.NO_COMPRESSION` ในชั้น ZIP แล้ว GZip ชั้นเดียว)
    - นำคำสั่งสร้าง/แตก Master Snapshot ออกจาก `pushLocalChangesSilently`, `quickStartupSync` และ `_executeFullSync` เพื่อให้การซิงค์หลังแก้หมวดหมู่/บัญชีเสร็จทันทีไม่ค้างเกิน 5 วินาที (คงการแพ็กไว้เฉพาะตอนกด Force Push และกู้คืนใน Force Pull)
  - **ตัดข้อความแนะนำและแก้หน้าจอกระพริบเวลาสลับแท็บในหน้างบประมาณ (`budget_screen.dart`)**:
    - ลบข้อความ `"แตะหมวดเพื่อดูรายการ"` ออกจากหัวข้อ **"งบประมาณแยกตามหมวดหมู่"** ให้ไอคอน **"จัดการหมวดหมู่"** อยู่ขวาสุดเรียบร้อย
    - ลบ `_tabController.addListener(setState)` ออก ใช้ `AnimatedBuilder` ครอบเฉพาะปุ่ม `+`, แคชข้อมูลของทั้งสองแท็บคู่กับ `initialData` ใน `FutureBuilder`, และห่อด้วย `_KeepAliveTab` (`AutomaticKeepAliveClientMixin`) เพื่อไม่ให้สร้าง Future ใหม่และไม่โชว์ตัวหมุนโหลดกระพริบเวลาสลับแท็บไปมา
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test` ผ่าน **441/441** tests

- [x] **Transfer Blue, Equal Sliding Budget Switcher, Compact Fix Cost, Lumi Overlap & Icon/Portfolio Sync Resilience (`vault_theme.dart`, `app_theme.dart`, `quick_add_screen.dart`, `budget_screen.dart`, `category_form_dialog.dart`, `budget_hero_card.dart`, `vault_home_screen.dart`, `sync_all_missing_tables.sql`, `image_cropper_dialog.dart`, `app_icon_selector.dart`, `investments_dao.dart`, `sqlite_backup_data.dart`, `sqlite_reader_native.dart`, `sqlite_reader_web.dart`, `backup_restore_service.dart`, `cloud_vault_snapshot_helper.dart`, `sync_service.dart`, `backup_sync_icons_and_portfolios_test.dart`, `phase6_ui_and_sync_fixes_test.dart`) (11 ธ.ค. 2026)**:
  - **โทนสีฟ้าสำหรับรายการโอนเงิน (`vault_theme.dart`, `app_theme.dart`, `quick_add_screen.dart`)**:
    - เปลี่ยน `VaultTheme.transferColor` และ `AppTheme.transferColor` เป็นสีฟ้าปรับตามโหมดสีอัตโนมัติ (กลางวัน `#2563EB` พื้น `#EFF6FF`, กลางคืน `#60A5FA` พื้น `#0F2537`) และนำไปใช้กับตัวเลข กรอบจำนวนเงิน ไอคอนลูกศร ปุ่มโหมดโอนเงิน และปุ่มบันทึกใน `QuickAddScreen` (คงโทนฟ้า-ขาวก้อนเมฆของโหมดโครงการพิเศษไว้เหมือนเดิม)
  - **ปุ่มสลับงบประมาณขนาดคงที่พร้อมสไลด์ต่อเนื่อง & ลบปุ่มตั้งค่า Fix Cost (`budget_screen.dart`, `category_form_dialog.dart`)**:
    - ทำให้แถวบนของ `BudgetScreen` คงโครงสร้างกว้างเท่ากันทั้งแท็บ "งบประมาณรายเดือน" และ "โครงการพิเศษ" พร้อมแถบสีพื้นหลังสไลด์ต่อเนื่องตาม `_tabController.animation`, ลบปุ่มตั้งค่า Fix Cost และ `_showExcludedCategoriesModal` ออกจาก `BudgetScreen` (คงทางลัด "จัดการหมวดหมู่" ไว้ในหัวข้อส่วนงบแยกหมวดหมู่)
    - ปรับสวิตช์ Fix Cost ใน `CategoryFormDialog` ให้เหลือ 1 บรรทัดกระชับ (`Fix Cost (ไม่นับรวมงบเดือน)`)
  - **แก้ข้อความ Fix Cost ซ้อนทับรูปน้อง Lumi (`budget_hero_card.dart`, `vault_home_screen.dart`)**:
    - ยกตำแหน่งรูปน้อง Lumi ขึ้นเมื่อมีข้อความ Fix Cost (`bottom: 34`) และห่อข้อความ Fix Cost ด้วยป้ายพื้นหลังกึ่งทึบขอบบาง ให้อ่านชัดเจนทั้งกลางวัน กลางคืน และเมื่อตั้งพื้นหลังการ์ดเอง
  - **แก้บั๊ก Backup & Sync ไอคอนบัญชี/หมวดหมู่ และการจัดพอร์ตการลงทุนหาย (`sync_all_missing_tables.sql`, `cloud_vault_snapshot_helper.dart`, `sync_service.dart`, `backup_restore_service.dart`, `sqlite_reader_*.dart`, `app_icon_selector.dart`)**:
    - เพิ่มคอลัมน์ `accounts.icon`, `accounts.is_default`, `categories.icon`, `categories.color`, `categories.sort_order`, `categories.exclude_from_budget` ใน `sync_all_missing_tables.sql`
    - เพิ่มเมธอด `mergeMissingMetadataFromCompressedBase64` ใน `CloudVaultSnapshotHelper` และเรียกผสานคืน `accounts.icon`, `categories.icon`/`color`, `investment_portfolios`, และ `assets.portfolio_id` จาก Cloud Master Snapshot อัตโนมัติหลัง Force Pull / Sync เมื่อคลาวด์ยังไม่มีคอลัมน์หรือส่งค่าว่าง
    - แบ่งส่ง `accounts`/`categories`/`assets` เป็นชุดย่อยด้วย `_upsertWithOptionalColumnFallback`, รักษา `localColorMap` ใน `_syncCategories`, อัปเดต Master Snapshot แบบหน่วงเวลาหลังแก้เมตาดาต้า, ลดขนาดครอปไอคอนใน `AppIconSelector` เหลือ `160×160` และเพิ่ม `investment_portfolios` เข้าใน Local SQLite Backup/Restore
  - **การทดสอบ**: เพิ่ม `backup_sync_icons_and_portfolios_test.dart` และ `phase6_ui_and_sync_fixes_test.dart` (`flutter analyze` **0 issues**, `flutter test` ผ่าน **441/441** tests)

- [x] **Phase 5 Final Polish — Hardcoded Colors Cleanup, Localization Parity & Multi-Theme Verification (`quick_add_screen.dart`, `backup_restore_screen.dart`, `recurring_rule_dialog.dart`, `phase5_final_polish_test.dart`) (11 ธ.ค. 2026)**:
  - **เก็บสีฝังตายตัวใน `QuickAddScreen` (`quick_add_screen.dart`)**:
    - เปลี่ยนสี `Colors.*` ที่ฝังตายตัวในแผ่นประวัติ (`_showHistorySheet`), ปุ่มบันทึกโหมดปกติ, แบนเนอร์กรมธรรม์ประกัน (`_buildSelectedPolicyBanner`), แผ่นเลือกกรมธรรม์ (`_selectInsurancePolicy`), แผ่นเลือกบัญชี และส่วนโอนเงินต่างประเทศ ให้ใช้ `VaultTheme` (`primaryText`, `secondaryText`, `border`, `surface`, `surfaceSubtle`, `positive`, `negative`, `accent`) พร้อมคงโทนฟ้า-ขาว/เมฆของโหมดโครงการพิเศษไว้ครบถ้วน และเพิ่ม `isExpanded: true` + `TextOverflow.ellipsis` กันข้อความ Dropdown ล้นบนจอมือถือ `390px`
  - **เก็บสีฝังตายตัวใน `BackupRestoreScreen` และ `RecurringRuleDialog` (`backup_restore_screen.dart`, `recurring_rule_dialog.dart`)**:
    - เปลี่ยนสีไอคอน ปุ่ม Dialog ป้ายเตือน และสถานะซิงค์ใน `BackupRestoreScreen` จาก `Colors.teal`/`amber`/`orange`/`red`/`grey`/`blue` เป็น `VaultTheme` และสีเตือนแบบ Adaptive ที่ตัดกับพื้นหลังชัดเจนทั้ง 4 โหมดสี
    - เปลี่ยนสี `CircularProgressIndicator` บนปุ่มบันทึกใน `RecurringRuleDialog` จาก `Colors.white` เป็น `Theme.of(context).colorScheme.onPrimary`
  - **ตรวจสอบความครบถ้วนของภาษาและการทดสอบ (`app_th.arb`, `app_en.arb`, `phase5_final_polish_test.dart`)**:
    - ตรวจสอบไฟล์คำแปล `app_th.arb` และ `app_en.arb` ตรงกันครบ **476/476** คีย์ (ไม่มีคีย์ตกหล่น)
    - เพิ่ม `phase5_final_polish_test.dart` ทดสอบ `QuickAddScreen`, `BackupRestoreScreen` และ `RecurringRuleDialog` ครบทั้ง **4 โหมดสี × 2 ขนาดหน้าจอ (`390×844`, `1280×900`)** รวม **24** กรณีผ่านทั้งหมด (`flutter analyze` **0 issues**, `flutter test` ผ่าน **405/405** tests)

- [x] **Phase 4 Investments Secondary, Reports, Import & Account/Detail Screens Overhaul (`portfolio_screen.dart`, `asset_form_dialog.dart`, `dividend_income_dialog.dart`, `lot_inspection_screen.dart`, `monthly_valuation_screen.dart`, `reports_screen.dart`, `import_wizard_screen.dart`, `import_history_screen.dart`, `account_detail_screen.dart`, `credit_card_summary_screen.dart`, `accrued_income_screen.dart`, `phase4_secondary_screens_test.dart`) (10 ธ.ค. 2026)**:
  - **1. กลุ่มการลงทุนรอง (`portfolio_screen.dart`, `asset_form_dialog.dart`, `dividend_income_dialog.dart`, `lot_inspection_screen.dart`, `monthly_valuation_screen.dart`)**:
    - แปลงหน้าต่างสร้าง/แก้ไขพอร์ต (`_showCreateOrEditPortfolioDialog`) และแก้ไข Lot ซื้อ (`_showEditLotDialog`) เป็น `AdaptiveFormModal` ครบ 4 โหมดสี
    - อัปเกรด `AssetFormDialog`, `DividendIncomeDialog`, `LotInspectionScreen`, `MonthlyValuationScreen` ใช้ `VaultTheme`, `AppBar` ไร้เงา + เส้นแบ่งบาง, `SafeArea`, คุม `maxWidth` บนจอใหญ่ (`720px`/`920px`), ยุบ `Card` เป็นแถว Minimal Flat คั่นเส้นบาง, เปลี่ยนการคำนวณเงินปันผล/ภาษี/ค่าธรรมเนียมจาก `double` เป็น `Decimal` / `Money` หน่วยสตางค์ทั้งหมด, และล้างสีฝังตายตัวออกทั้งหมด
  - **2. รายงานการเงิน & นำเข้าข้อมูล (`reports_screen.dart`, `import_wizard_screen.dart`, `import_history_screen.dart`)**:
    - ปรับรายงานทั้ง 7 รูปแบบใน `ReportsScreen` จาก `Card` เป็น Minimal Flat + `SafeArea` + `maxWidth: 960` + ตัวเลข `Money` หน่วยสตางค์ แสดงปี ค.ศ.+พ.ศ. บนรายงานเตรียมยื่นภาษี
    - รวมศูนย์กล่องยืนยันนำเข้าสำเร็จ 6 จุดใน `ImportWizardScreen` เป็นเมธอดเดียวตาม `VaultTheme`, เพิ่ม `SafeArea` + `maxWidth: 920`, ปรับ `ImportHistoryScreen` เป็นแถว Minimal Flat ล้างสีเทา/ขาวฝังตายตัวทั้งหมด
  - **3. รายละเอียดบัญชี บัตรเครดิต และรายได้ค้างรับ (`account_detail_screen.dart`, `credit_card_summary_screen.dart`, `accrued_income_screen.dart`)**:
    - อัปเกรด `AccountDetailScreen` ใช้ `VaultTheme` Minimal Flat + `SafeArea` + `maxWidth: 920` + แปลง `_editAccount` เป็น `AdaptiveFormModal` และป้องกันข้อความสรุปแถวล้นจอมือถือ
    - เพิ่ม `SafeArea`, `maxWidth: 920` และแปลงหน้าต่างบันทึกชำระหนี้บัตรเครดิตใน `CreditCardSummaryScreen` เป็น `AdaptiveFormModal` + `Money.tryParse`
    - ปรับ `AccruedIncomeScreen` เป็น Minimal Flat + แปลงหน้าต่างเพิ่ม/รับเงินทั้ง 3 จุดเป็น `AdaptiveFormModal` + ใช้ปี ค.ศ. ในหัวข้อรอบเดือน (`_formatWorkPeriod`) และล้างสีฝังตายตัวทั้งหมด
  - **4. การทดสอบ**: เพิ่ม `phase4_secondary_screens_test.dart` ทดสอบครบ 4 ธีม × มือถือ/PC (`flutter analyze` **0 issues**, `flutter test` ผ่าน **373/373** tests)

- [x] **Sculpted Cumulus Clouds, Home Special Project Hero Card, Centralized Mode Toggle & Project Icon Picker (`project_icon_helper.dart`, `special_project_flight_overlay.dart`, `special_project_hero_card.dart`, `vault_home_screen.dart`, `lumi_desktop_layout.dart`, `budget_screen.dart`, `vault_add_sheet.dart`, `quick_add_screen.dart`, `budget_exclusion_and_project_mode_ui_test.dart`) (10 ธ.ค. 2026)**:
  - **เมฆคิวมูลัสทรงนุ่มมีมิติ (`special_project_flight_overlay.dart`)**:
    - เปลี่ยนวิธีวาดเมฆจากวงกลมซ้อนกันมาใช้เส้นโค้ง Bézier ต่อเนื่อง (`_buildCumulusCloudPath` + `_drawSculptedCumulusCloud`) พร้อมฐานเมฆโค้งเรียบ ไล่เฉดแสง-เงา เงาฟุ้งอ่อน และขอบแสงด้านบน ทั้งในฉากหลัง 2 ชั้น (`SkyCloudsBackground`) และอนิเมชั่นเครื่องบินบินผ่าน (`_FlightSkyCloudsPainter`) รวมถึงเพิ่มจุดดาวอ่อนๆ ใน Dark Mode
  - **การ์ดงบโครงการพิเศษบนหน้าหลัก (`special_project_hero_card.dart`, `vault_home_screen.dart`, `lumi_desktop_layout.dart`)**:
    - แสดงการ์ดงบโครงการพิเศษโทนฟ้า-ขาวเฉพาะเมื่อเปิดโหมดโครงการพิเศษอยู่ พร้อมภาพเครื่องบินสีขาว-ฟ้าและปุยเมฆ (`SpecialProjectHeroAirplaneIllustration`) วางฝั่งขวาหลังแถบความคืบหน้าคล้ายตำแหน่งน้อง Lumi รองรับทั้งหน้าหลัก Lumi และ VAULT ทั้ง Light/Dark และแตะเพื่อเปิดแท็บ "โครงการพิเศษ" ได้โดยตรง (`budgetRequestedTabProvider`)
  - **รวมศูนย์การเปิด-ปิดโหมด (`budget_screen.dart`, `vault_add_sheet.dart`)**:
    - ลบการ์ดสวิตช์เปิด-ปิดโหมดและช่องสลับโครงการด้านบนแท็บ "โครงการพิเศษ", ลบป้าย "ใช้งานโหมดนี้อยู่" และปุ่ม "เปิดโหมด/ปิดโหมด" ในเมนูย่อยของโครงการ รวมถึงลบแบนเนอร์/ปุ่ม "ปิดโหมด" ออกจาก `VaultAddSheet`
  - **เลือกและปรับแต่งไอคอนโครงการ (`project_icon_helper.dart`, `budget_screen.dart`, `quick_add_screen.dart`)**:
    - เพิ่ม `ProjectIconHelper` คัดสรร 25 ไอคอน 3 หมวดหมู่ (ใช้คอลัมน์ `icon` เดิมในตาราง `Projects` ไม่ต้องทำ migration) พร้อมตัวอย่างและแผงเลือกไอคอนปุ่มสัมผัสขนาด `44×44` ในฟอร์มสร้าง/แก้ไขโครงการ และแสดงไอคอนเดียวกันทั้งในแท็บโครงการ การ์ดหน้าหลัก และปุ่ม/แผ่นสลับโครงการใน Quick Add
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test` ผ่าน **369/369** tests

- [x] **Exact 2px Row Spacing, Cute White-Blue Airplane & Sky-Clouds Special Project Mode (`portfolio_screen.dart`, `recurring_rules_screen.dart`, `special_project_flight_overlay.dart`, `quick_add_screen.dart`, `vault_home_screen.dart`, `lumi_desktop_layout.dart`, `budget_exclusion_and_project_mode_ui_test.dart`, `portfolio_holding_options_test.dart`) (10 ธ.ค. 2026)**:
  - **ระยะห่างบรรทัด `2px` เท่ารายการปกติ (`portfolio_screen.dart`, `recurring_rules_screen.dart`)**:
    - เปลี่ยน `PopupMenuButton(icon: ...)` ที่สร้างกล่อง `IconButton` สูง `40px` แฝง เป็น `PopupMenuButton(child: SizedBox(width: 22, height: 20, ...))` และห่อข้อความในเมนูย่อยด้วย `Flexible` ป้องกันการล้นขอบ
    - ใช้ `vertical: 9` และ `SizedBox(height: 2)` ให้ระยะบรรทัดเท่าหน้ารายการธุรกรรมปกติทั้งสองหน้า
  - **ปุ่มเครื่องบินการ์ตูน + เครื่องบินลำโตสีขาว-ฟ้า + โทนฟ้าขาวเมฆโอบล้อม (`special_project_flight_overlay.dart`, `quick_add_screen.dart`)**:
    - สร้างปุ่มเครื่องบินการ์ตูนสีขาว-ฟ้าลอยขยับขึ้น-ลงและเอียงปีกเบาๆ (`FloatingAirplaneButton`, ปิด infinite repeat อัตโนมัติใน Widget Test)
    - สร้างแอนิเมชันเครื่องบินโดยสารลำโต (`156px`) สีขาว-ฟ้า บินเฉียงข้ามจอพร้อมเมฆปุยและเส้นควันไอพ่นคู่, พื้นหลังเมฆสีฟ้า-ขาวโอบล้อมด้านบนและล่าง (`SkyCloudsBackground`), และเปลี่ยนโทน Quick Add ทั้งหมดเป็นฟ้า-ขาวทั้ง Light & Dark Mode
  - **หน้าหลักสะอาดตา (`vault_home_screen.dart`, `lumi_desktop_layout.dart`)**: ถอดแบนเนอร์โหมดโครงการพิเศษออกจากหน้าหลักทั้ง VAULT และ Lumi
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test` ผ่าน **369/369** tests

- [x] **Portfolio/Recurring Row Spacing, Floating Airplane Project Mode & Thousands Comma Formatter (`portfolio_screen.dart`, `recurring_rules_screen.dart`, `quick_add_screen.dart`, `special_project_flight_overlay.dart`, `thousands_separator_input_formatter.dart`, `thousands_separator_input_formatter_test.dart`, `budget_exclusion_and_project_mode_ui_test.dart`, `portfolio_holding_options_test.dart`) (10 ธ.ค. 2026)**:
  - **พอร์ตการลงทุน & รายการประจำ (`portfolio_screen.dart`, `recurring_rules_screen.dart`)**:
    - บีบขนาด `PopupMenuButton` ด้วย `MaterialTapTargetSize.shrinkWrap` + `24×24` แก้ระยะห่างบรรทัดถ่างผิดสัดส่วน, จัดไอคอนซ้ายให้อยู่กึ่งกลางแนวตั้งสมดุล, ตัดป้าย `THB/USD` ออก (ดูจาก `฿`/`$` แทน) เหลือ 2 บรรทัดกระชับ (แสดงชื่อพอร์ตย่อยเฉพาะเมื่อกำหนดไว้), และคืนแถว 2 บรรทัดให้รายการอัตโนมัติพร้อมชื่อบัญชีต่อท้าย
  - **โหมดโครงการพิเศษแบบไอคอนเครื่องบินลอย (`special_project_flight_overlay.dart`, `quick_add_screen.dart`)**:
    - ถอดกล่องแบนเนอร์ใหญ่ด้านบนออก เปลี่ยนเป็นปุ่ม **ไอคอนเครื่องบินลอย** มุมขวาล่าง (`FloatingAirplaneButton`) เมื่อแตะจะมี **เอฟเฟกต์เครื่องบินบินเฉียงข้ามทั้งจอพร้อมเส้นควัน** แล้วค่อยเปลี่ยนธีมหน้าจออย่างนุ่มนวล (`AnimatedContainer` + `AnimatedSwitcher`)
    - แสดงชื่อโครงการแบบแตะสลับได้ใต้หัวข้อ Quick Add (`✈️ ชื่อโครงการ ▾`) กดเพื่อสลับไปโครงการอื่น ดูยอดคงเหลือ หรือออกจากโหมดได้ทันที
  - **ลูกน้ำคั่นหลักพันใน Quick Add (`thousands_separator_input_formatter.dart`, `quick_add_screen.dart`)**:
    - ใส่ `,` คั่นทุก 3 หลักอัตโนมัติขณะพิมพ์ (เช่น `1,000`, `1,234,567`, `123,456,789.50`) พร้อมย่อฟอนต์อัตโนมัติเมื่อตัวเลขยาว และเปลี่ยนการคำนวณยอดเงินใน `_submitTransaction()` ทั้งหมดเป็น `Money`/`Decimal` (`int` สตางค์) แทน `double`
  - **การทดสอบ**: เพิ่ม `thousands_separator_input_formatter_test.dart` และอัปเดต UI tests (`flutter analyze` **0 issues**, `flutter test` ผ่าน **369/369** tests)

- [x] **Portfolio Holdings & Recurring Rules Anti-Truncation Layout (`portfolio_screen.dart`, `recurring_rules_screen.dart`, `app_th.arb`, `app_en.arb`, `portfolio_holding_options_test.dart`, `recurring_rules_ui_test.dart`) (10 ธ.ค. 2026)**:
  - **พอร์ตการลงทุน → สินทรัพย์ที่ถือครอง & รอเข้าซื้อ (`portfolio_screen.dart`)**:
    - ปรับแถวถือครองเป็น **3 บรรทัดกะทัดรัด**: บรรทัดที่ 1 แสดงชื่อสินทรัพย์เต็มพื้นที่คู่กับมูลค่าปัจจุบันและปุ่ม `⋮` ขนาดเล็ก, บรรทัดที่ 2 แสดงราคาทุน→ราคาปัจจุบันคู่กับยอดกำไร/ขาดทุนเต็มความกว้างแถว พร้อม `FittedBox.scaleDown` กันตัดเลข 4 ตำแหน่ง, บรรทัดที่ 3 แสดงสกุลเงินและชื่อพอร์ตย่อยด้านล่างไม่เบียดชื่อสินทรัพย์
    - ปรับแถวสินทรัพย์รอเข้าซื้อให้แยกชื่อสินทรัพย์, ชื่อเต็ม, และพอร์ตย่อยออกเป็น 3 บรรทัดชัดเจน
  - **รายการอัตโนมัติ (`recurring_rules_screen.dart`, `app_th.arb`, `app_en.arb`)**:
    - แยกบรรทัดชื่อรายการ+จำนวนเงินให้อยู่ด้านบนเต็มความกว้าง และย้ายสวิตช์เปิด-ปิด (`SizedBox(width: 38, height: 24)` + `FittedBox` แก้ปัญหา Switch จองพื้นที่เกินจริง) ลงมาอยู่ฝั่งขวาของบรรทัดที่ 2 คู่กับปุ่ม `⋮`
    - เพิ่มคำแปล `recurringEveryDayOfMonth` (`ทุกวันที่ {day}` / `Every day {day}`) ลดความยาวคำรอบเดือน ทำให้เห็นวันที่รอบถัดไปครบ, แสดงชื่อบัญชีแยกในบรรทัดล่างบนจอมือถือ, ปรับปุ่มกรอง 4 ช่องให้พอดีจอ `390px` และเพิ่ม `bottom padding` เป็น `104px` หลบปุ่ม FAB
  - **การทดสอบ**: `flutter analyze` **0 issues**, `flutter test` ผ่าน **365/365** tests (100%)

- [x] **Fix Reactive Auth State in `currentUserProvider` & Auto-Refresh Backup Stats (`auth_service.dart`, `backup_restore_screen.dart`, `auth_reactive_user_provider_test.dart`) (10 ธ.ค. 2026)**:
  - แก้ `currentUserProvider` ใน `auth_service.dart` ให้คอยฟัง `authStateProvider` (`ref.watch(authStateProvider)`) เพื่อให้หน้า `BackupRestoreScreen`, `SettingsScreen` และ `SyncStatusWidget` อัปเดตสถานะเชื่อมต่อ Google และแสดงปุ่มซิงค์/เครื่องมือขั้นสูงทันทีหลังเข้าสู่ระบบหรือออกจากระบบโดยไม่ต้องปิดเปิดแอปใหม่
  - เพิ่ม Listener ของ `transactionsVersionProvider` และ `currentUserProvider` ใน `BackupRestoreScreen` ให้รีเฟรชจำนวนบัญชี รายการธุรกรรม และขนาดฐานข้อมูลทันทีหลังซิงค์เสร็จ
  - เพิ่ม Unit Test `auth_reactive_user_provider_test.dart` (`flutter analyze` 0 issues, `flutter test` ผ่าน **364/364** tests)

- [x] **Budget Category Exclusion (Fix Cost) & Persistent Special Project Mode (`categories_table.dart`, `app_database.dart`, `categories_dao.dart`, `budgets_dao.dart`, `financial_health_dao.dart`, `sync_service.dart`, `special_project_mode_provider.dart`, `budget_screen.dart`, `vault_home_screen.dart`, `budget_hero_card.dart`, `lumi_desktop_layout.dart`, `quick_add_screen.dart`, `vault_add_sheet.dart`, `category_form_dialog.dart`, `categories_screen.dart`, `phase_3_budget_exclusion.sql`, `budget_exclusion_and_project_mode_test.dart`, `budget_exclusion_and_project_mode_ui_test.dart`) (10 ธ.ค. 2026)**:
  - **1. ฐานข้อมูล v14 & การซิงค์คลาวด์ (`categories_table.dart`, `app_database.dart`, `categories_dao.dart`, `sync_service.dart`, `phase_3_budget_exclusion.sql`, `sync_all_missing_tables.sql`)**:
    - เพิ่มคอลัมน์ `exclude_from_budget` (`BoolColumn`, ค่าเริ่มต้น `false`) ในตาราง `categories` พร้อม Migration v13 → v14, เมธอด `setExcludeFromBudget` / `bulkUpdateExcludeFromBudget`, การซิงค์คลาวด์แบบมี `PGRST204` fallback, และไฟล์สคริปต์ SQL migration + rollback สำหรับ Supabase
  - **2. ศูนย์กลางคำนวณงบประมาณ (`budgets_dao.dart`, `financial_health_dao.dart`)**:
    - เพิ่ม `getMonthlyBudgetOverview()` คำนวณงบประมาณจากจุดเดียว (ใช้ `int` สตางค์ทั้งหมด): ละเว้นหมวดหมู่ `excludeFromBudget = true` และรายจ่ายที่ผูกโครงการพิเศษ (`project:`), นับรวมรายจ่ายผันแปรที่ยังไม่ตั้งงบย่อยเข้าในงบรวม, และส่งออก `dailyCountedExpenses` + `totalExcludedSpentSatang` เพื่อใช้ร่วมกันทั้งหน้าแรก, กราฟแนวโน้ม, Run-Rate, หน้างบประมาณ และ Widget มือถือ (โดยไม่กระทบยอดรายจ่ายจริงในหน้าสรุปภาพรวม/ภาษี/ความมั่งคั่งสุทธิ)
  - **3. หน้าแรก หน้างบประมาณ และจัดการหมวดหมู่ (`vault_home_screen.dart`, `budget_hero_card.dart`, `lumi_desktop_layout.dart`, `budget_screen.dart`, `categories_screen.dart`, `category_form_dialog.dart`)**:
    - หน้าแรก (VAULT & Lumi ทั้ง Light/Dark) แสดงข้อความย่อย *"ไม่รวมรายการคงที่/โครงการ ฿..."* ใต้แถบงบเมื่อมียอดละเว้น
    - หน้างบประมาณเพิ่มปุ่ม **"หมวดที่ละเว้น"** (Adaptive Modal ติ๊กเปิด/ปิดได้หลายหมวดพร้อมกัน), ส่วน **"หมวดอื่นๆ ที่ยังไม่ตั้งงบ"** พร้อมปุ่มตั้งงบด่วน, และส่วนพับเก็บได้ **"รายการที่ละเว้นในเดือนนี้ (Fix Cost / โครงการ)"**
    - หน้าเพิ่ม/แก้ไขหมวดหมู่เพิ่มสวิตช์ **"ละเว้นจากงบประมาณรายเดือน (Fix Cost)"** และป้ายกำกับ *"ยกเว้นจากงบ"* บนแถวหมวดหมู่
  - **4. สวิตช์โหมดโครงการพิเศษ (`special_project_mode_provider.dart`, `quick_add_screen.dart`, `vault_add_sheet.dart`, `budget_screen.dart`)**:
    - สร้าง `SpecialProjectModeNotifier` บันทึกสถานะใน `SharedPreferences` ให้จำข้ามการเปิด-ปิดแอปจนกว่าผู้ใช้จะกดสวิตช์ปิด
    - เมื่อเปิดโหมดอยู่ หน้า `QuickAddScreen` เปลี่ยนโทนสี AppBar/กล่องกรอกเงิน, แสดงแบนเนอร์โครงการพิเศษพร้อมงบคงเหลือและสวิตช์ปิด/สลับโครงการ, เปลี่ยนปุ่มบันทึกเป็น *"บันทึกลงโครงการ: [ชื่อ]"*, และผูกโครงการให้อัตโนมัติทั้งตอนเปิดหน้าและหลังบันทึกเสร็จ พร้อมแถบแจ้งเตือนบนหน้าแรกและ `VaultAddSheet`
  - **5. การแปลภาษาและการทดสอบ**:
    - เพิ่มคำแปลไทย/อังกฤษใน `app_th.arb` / `app_en.arb` (`flutter gen-l10n`), เพิ่ม Unit Tests (`budget_exclusion_and_project_mode_test.dart`) และ Widget Tests (`budget_exclusion_and_project_mode_ui_test.dart`) ครบ 4 โหมดสี × PC/Mobile
    - `flutter analyze`: **0 errors, 0 warnings** (`No issues found!`)
    - `flutter test`: **363/363 tests passed (100%)**

- [x] **Phase 3 Settings, PIN, Liabilities, Insurance, Categories & Foreign Remittance Overhaul (`pin_setup_dialog.dart`, `pin_lock_dialog.dart`, `settings_screen.dart`, `liabilities_insurance_screen.dart`, `liability_form_dialog.dart`, `insurance_form_dialog.dart`, `insurance_policies_screen.dart`, `categories_screen.dart`, `foreign_remittance_screen.dart`, `adaptive_form_modal.dart`, `phase3_settings_screens_test.dart`) (10 ธ.ค. 2026)**:
  - **1. หน้าต่างรหัสผ่าน PIN (`PinSetupDialog`, `PinLockDialog`)**:
    - เปลี่ยนมาใช้สีและเส้นขอบตาม `VaultTheme` (รองรับ VAULT & Lumi กลางวัน/กลางคืน 100%), ล้างสีเทา/แดงตายตัวออก, เพิ่ม `SafeArea` + `maxWidth: 360` + `SingleChildScrollView` กันล้นบนจอมือถือขนาดเล็ก
  - **2. หน้าการตั้งค่าหลัก (`SettingsScreen`)**:
    - `AppBar` ไร้เงา + เส้นแบ่งบาง, ครอบ `SafeArea` + `maxWidth: 920` บนจอ PC, จัดแนวสวิตช์ธีม Lumi ให้ตรงกับแถวอื่นๆ, และล้างสีฝังตายตัวทั้งส่วนแสดงรูปมาสคอต Lumi / พื้นหลัง / ป้ายซิงค์คลาวด์ออกทั้งหมด
  - **3. ทะเบียนหนี้สินและหน้าต่างฟอร์ม (`LiabilitiesInsuranceScreen`, `LiabilityFormDialog`, `InsuranceFormDialog`)**:
    - ยุบ `Scaffold` ซ้อนกัน, เปลี่ยน `Card` เป็นบล็อก Minimal Flat คั่นด้วย `Divider`, แปลงหน้าต่างฟอร์มหนี้สิน/ชำระค่างวด/ประกันภัยทั้งหมดเป็น `AdaptiveFormModal` + ใช้ `Money.tryParse` (ไม่มี `double` เรื่องเงิน)
    - แก้บั๊ก `AdaptiveFormModalShell` ในโหมดแผ่นล่างมือถือให้ห่อด้วย `Material` (แก้ปัญหา `SwitchListTile` แจ้งเตือนบนมือถือ)
  - **4. กรมธรรม์ประกันภัย (`InsurancePoliciesScreen`) & จัดการหมวดหมู่ (`CategoriesScreen`)**:
    - เปลี่ยนหน้าประกันภัยจากระบบ `Card` และสีฝังตายตัว เป็นตารางสรุป Minimal Flat + แถวรายการคั่นด้วยเส้นบาง พร้อมป้ายสถานะคอนทราสต์สูงทั้งกลางวันและกลางคืน
    - ปรับแถบ `TabBar` หน้าหมวดหมู่ให้สูงเพียง `44px` ข้อความล้วน, แถวหมวดหมู่ Minimal Flat รองรับลากเรียงลำดับ (`onReorderItem`), และครอบ `SafeArea` + `maxWidth: 920`
  - **5. ติดตามเงินได้ต่างประเทศ (`ForeignRemittanceScreen`)**:
    - เปลี่ยนเป็น Minimal Flat + `SafeArea` + `maxWidth: 920`, แสดงปี **ค.ศ. และ พ.ศ.**, ใช้ `Money`/`Decimal` คำนวณเงินและ FX (`6` ตำแหน่ง) แทน `double`, และแปลงหน้าต่างเพิ่ม/แก้ไข/กำหนดวันทั้ง 3 จุดเป็น `AdaptiveFormModal`
  - **6. การทดสอบ**: เพิ่ม Widget Tests (`phase3_settings_screens_test.dart`) ครอบคลุม 4 ธีม × มือถือ/PC (`flutter analyze` 0 issues, `flutter test` ผ่าน **347/347** tests)

- [x] **Phase 2 Settings Screens & Modals Overhaul (`tax_screen.dart`, `tax_rules_edit_dialog.dart`, `financial_health_screen.dart`, `health_settings_dialog.dart`, `metric_detail_sheet.dart`, `trash_bin_screen.dart`, `phase2_settings_screens_test.dart`) (5 ธ.ค. 2026)**:
  - **วางแผนภาษี (`TaxScreen` + `TaxRulesEditDialog`)**:
    - เปลี่ยนจากพื้นหลังและ `Card` แบบเดิมเป็น **VaultTheme (Minimal Flat)** ทั้ง **VAULT และ Lumi** (กลางวัน/กลางคืน 4 สภาวะสี), `AppBar` elevation 0 + เส้นคั่น hairline, ครอบด้วย `SafeArea(top: false)` และจำกัด `maxWidth: 920` บนจอใหญ่
    - ปรับแถบเลือกปีภาษีเป็น Compact Pills ที่แสดง **ทั้งปี ค.ศ. และ พ.ศ.** (ตามกฎหน้าภาษี), ตาราง ภ.ง.ด. แบบ Minimal Flat ใช้ `Money.format` (`int` สตางค์) และหัวข้อรายละเอียด 3 ส่วนแบบกางเปิด/ปิดไม่มีกรอบซ้อน
    - แปลง `TaxRulesEditDialog` เป็น `AdaptiveFormModal` + ใช้ `Money.tryParse` (ไม่มี `double` เรื่องเงิน)
  - **สุขภาพการเงิน (`FinancialHealthScreen` + `HealthSettingsDialog` + `MetricDetailSheet`)**:
    - เปลี่ยนเป็น `VaultTheme` Minimal Flat UI, ลบกรอบ `Card` รอบตัวชี้วัดทั้ง 8 ตัวออก (ใช้แถวโล่งคั่นด้วยเส้น `Divider`), เพิ่มคอนทราสต์สีข้อความ/แถบสถานะใน Dark Mode ให้อ่านชัด 100%
    - แปลง `HealthSettingsDialog` และ `MetricDetailSheet` เป็น `AdaptiveFormModal` และป้องกันตัวเลขล้นในจอแคบด้วย `Expanded` + `FittedBox.scaleDown`
  - **ถังขยะ (`TrashBinScreen`)**:
    - ปรับเป็น `VaultTheme` พร้อม `TabBar` แบบ Compact สูง 44px ข้อความล้วน (`รายการ`, `บัญชี`, `หุ้น / สินทรัพย์`), `SafeArea`, `maxWidth: 920`, ป้ายจำนวนวันคงเหลือและปุ่มกู้คืน/ลบถาวรที่คมชัดทั้งกลางวันและกลางคืน
  - **การทดสอบ**: เพิ่ม Widget Tests (`phase2_settings_screens_test.dart`) ครอบคลุม 4 ธีม × มือถือ/PC (`flutter analyze` 0 issues, `flutter test` ผ่าน **343/343** tests)

- [x] **Phase 1 Adaptive Form Modals Unification (`adaptive_form_modal.dart`, `add_account_dialog.dart`, `edit_credit_card_dialog.dart`, `accounts_screen.dart`, `budget_screen.dart`, `category_form_dialog.dart`, `edit_transaction_dialog.dart`, `phase1_adaptive_modals_test.dart`) (4 ธ.ค. 2026)**:
  - **1. สร้างชิ้นส่วนกลาง `AdaptiveFormModal` ([adaptive_form_modal.dart](file:///c:/Projects/myfinance/lib/core/widgets/adaptive_form_modal.dart))**:
    - เพิ่ม `showAdaptiveFormModal`, `AdaptiveFormModalShell` (Bottom Sheet เต็มความกว้างหลบคีย์บอร์ด + `SafeArea` บนมือถือ `< 600px` และ Dialog คุม `maxWidth` กึ่งกลางบน PC/Tablet `>= 600px`), `AdaptiveFormModalShell.inputDecoration` รองรับครบ 4 โหมดสี (VAULT/Lumi × Light/Dark), และ `AdaptiveFormFooter` (ใช้ `MainAxisAlignment.end` + `FittedBox.scaleDown` กันปุ่ม `"บันทึกการแก้ไข"` ถูกตัดคำบนจอมือถือ)
  - **2. อัปเกรดหน้าต่าง Add/Edit บัญชีและบัตรเครดิต (`add_account_dialog.dart`, `edit_credit_card_dialog.dart`, `accounts_screen.dart`)**:
    - เปลี่ยนเป็น Adaptive Modal ทั้ง 3 จุด, จัดระยะหัวข้อกับปุ่มไอคอนใหม่, และเปลี่ยนการคำนวณเงินเริ่มต้น/วงเงินบัตรเครดิตเป็น `Money.tryParse` (หน่วย `int` สตางค์) แทน `double`
  - **3. อัปเกรดหน้าต่างงบประมาณรายเดือน & โครงการพิเศษ (`budget_screen.dart`)**:
    - รวม `_showAddBudgetDialog` + preselect เป็นเมธอดเดียว ปรับ `_showAddBudgetDialog`, `_showEditBudgetDialog` (ปุ่มลบด้านซ้าย + ยืนยันลบ), และ `_showProjectFormDialog` เป็น Adaptive Modal พร้อมเปลี่ยนการแปลงยอดงบเป็น `Money.tryParse`
  - **4. อัปเกรดหน้าต่างเพิ่ม/แก้ไขหมวดหมู่ (`category_form_dialog.dart`) และแก้ไขธุรกรรม (`edit_transaction_dialog.dart`)**:
    - แปลง `CategoryFormDialog` จากหน้าจอเต็มจอเป็น Adaptive Modal พร้อมล้างสี `Colors.grey`/`black`/`white` ที่จมในโหมดมืดออกทั้งหมด
    - แปลง `EditTransactionDialog` เป็น Adaptive Modal, ปรับป้ายสถานะ/ปุ่ม Duplicate & Delete ให้ใช้สีคอนทราสต์สูงตามธีม (`VaultTheme`) ทั้งโหมดกลางวัน/กลางคืน
  - **5. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่ม Widget Test ใน `test/features/phase1_adaptive_modals_test.dart` ทดสอบครบทุกหน้าต่าง Add/Edit ทั้ง 4 โหมดสีบนทั้งจอมือถือ (`390×844`) และพีซี (`1280×900`)
    - `flutter analyze`: **0 errors, 0 warnings** (`No issues found!`)
    - `flutter test`: **339/339 tests passed (100%)**

- [x] **Portfolio Compact TabBar & Realized P&L / Trade History Minimal Flat Redesign (`portfolio_screen.dart`, `app_th.arb`, `app_en.arb`, `portfolio_tabs_ui_test.dart`) (4 ธ.ค. 2026)**:
  - **1. ลดขนาดแถบ Tab ด้านบน (`portfolio_screen.dart`)**:
    - เปลี่ยน `AppBar` เป็นไร้เงา (`elevation: 0`) และใช้ `TabBar` แบบข้อความกะทัดรัดสูง `44px` พร้อมเส้นแบ่งบางด้านล่าง (ลดความสูงจากเดิม ~`72px` ช่วยประหยัดพื้นที่แนวตั้งบนจอมือถือและพีซี) และครอบเนื้อหาด้วย `SafeArea(top: false)`
    - โหลดข้อมูลของทั้ง 3 แท็บพร้อมกันใน `_reloadFuture()` เพื่อให้สลับแท็บได้ทันทีไม่กระพริบ
  - **2. แท็บ "กำไรที่รับรู้แล้ว" (`_buildRealizedGainLossTab`)**:
    - ปรับให้คงธีมสีเดิมของ VAULT และ Lumi (Light/Dark) พร้อมจำกัดความกว้าง `maxWidth: 920` บนจอ PC
    - เพิ่มกล่องสรุปยอดกำไรรับรู้สะสมด้านบน + ปุ่มเลือกปีภาษีแบบ Pill (เมื่อมีมากกว่า 1 ปี) และเปลี่ยนรายการแยกตามปี/สินทรัพย์เป็นแถว Minimal Flat ไร้กรอบซ้อน กางดูตัวเลขแยก (ยอดขาย, ต้นทุน, กำไรราคา, กำไร FX, ค่าธรรมเนียม, ซื้อเพิ่ม) พร้อมปุ่มลัด **"ดู Lot FIFO"**
  - **3. แท็บ "ประวัติการซื้อ-ขาย" (`_buildTradeHistoryTab`)**:
    - เพิ่มตัวสลับมุมมองการจัดกลุ่ม 2 แบบ (**ตามเวลา** จัดกลุ่มรายเดือน/ปี และ **ตามสินทรัพย์** พับ/กางรายหุ้นพร้อมปุ่มลัด Lot FIFO), ปุ่มกรองประเภทแบบ Pill (**ทั้งหมด / ซื้อ / ขาย**), ช่องค้นหาย่อ/ขยายได้, และปุ่ม `+` บันทึกรายการใหม่
    - เปลี่ยนการ์ดหนาเดิมเป็นแถวบาง 2 บรรทัดไร้กรอบคั่นด้วยเส้นแบ่งบาง พร้อมเมนู Bottom Sheet เมื่อแตะแถว (ดู Lot FIFO หรือลบรายการอย่างปลอดภัย)
  - **4. การแปลภาษาและการทดสอบ**:
    - เพิ่มข้อความภาษาไทย/อังกฤษลง `app_th.arb` / `app_en.arb` (`flutter gen-l10n`) และเพิ่ม Widget Test ใน `test/features/portfolio_tabs_ui_test.dart` ครบ 4 โหมดสีบนทั้งจอมือถือ (`390×844`) และพีซี (`1280×900`)
    - `flutter analyze`: **0 errors, 0 warnings** (`No issues found!`)
    - `flutter test`: **335/335 tests passed (100%)**

- [x] **Money Screen 3-Tab Minimal Flat & Compact UI Redesign (`money_screen.dart`, `transaction_list_screen.dart`, `accounts_screen.dart`, `budget_screen.dart`, `app_th.arb`, `app_en.arb`, `money_screen_ui_test.dart`) (4 ธ.ค. 2026)**:
  - **1. ภาพรวมหน้าการเงิน (`money_screen.dart`)**:
    - ปรับ AppBar ให้ไร้เงา (`elevation: 0`) พร้อมเส้นคั่นบางๆ (`Divider`), ครอบด้วย `SafeArea(top: false)` ป้องกันกล้องหน้า/Navigation Bar บังบนมือถือ, และส่ง `showAppBar: false` ให้หน้าบัญชีเพื่อลดหัวข้อซ้ำซ้อน
  - **2. แท็บ "รายการ" (`transaction_list_screen.dart`)**:
    - เปลี่ยนปุ่มกรองประเภทจาก `FilterChip` ทรงหนา เป็นปุ่ม Pill ไร้ขอบแบบกะทัดรัด, เพิ่มจุดแจ้งเตือนเมื่อมีตัวกรองเพิ่มเติม, แสดงชื่อบัญชี/หมวดหมู่จริงใน `InputChip` พร้อมช่องค้นหาแบบย่อ/ขยายได้
    - ยุบกรอบ `Card` รายวันเป็นรายการแถวบางไร้กรอบ (Minimal Flat List) คั่นด้วยเส้นบาง, แถวรายการ 2 บรรทัดกระชับ, ป้ายกำกับ (`buildMicroBadge`) รองรับข้อความยาวด้วย `Flexible` + ellipsis และปุ่ม **"รับเงิน"** คอนทราสต์สูงทั้ง Dark/Light Mode
  - **3. แท็บ "บัญชี" (`accounts_screen.dart`)**:
    - เพิ่มการ์ดสรุปหัวหน้าเพจเพียง 1 จุด (**กระแสเงินสดรวม** + ปุ่ม **+ เพิ่มบัญชี** + ยอดย่อย **พอร์ตลงทุน** / **ยอดบัตรเครดิต**)
    - เปลี่ยนแถวบัญชีทุกประเภท (เงินสด/ธนาคาร/บัตรเครดิต/ออมทรัพย์/หนี้สิน/รวมถึงบัญชีที่ไม่ใช้งาน) จาก `Card` เป็นแถวบางไร้กรอบคั่นด้วยเส้นแบ่งบาง พร้อมไอคอนโปร่งแสงขนาด `36×36` และปุ่มเมนู `⋮` แก้ไข/จัดการบัญชี ภายใต้ `SafeArea` + `maxWidth: 920`
  - **4. แท็บ "งบประมาณ" (`budget_screen.dart`)**:
    - ปรับตัวสลับโหมด (**งบประมาณรายเดือน** / **โครงการพิเศษ**) เป็น Pill Toggle เรียบหรู คงความคุมความกว้าง `maxWidth: 920`
    - ยุบกรอบรายหมวดหมู่เป็นแถว 3 บรรทัดกระชับไร้กรอบ, เพิ่มคำแนะนำรวมครั้งเดียวด้านบน (ลดข้อความซ้ำทุกแถว), ปรับคอนทราสต์ข้อความหัวข้อ/สถานะโครงการพิเศษให้ชัดทั้ง Dark/Light Mode
  - **5. การแปลภาษาและการทดสอบ**:
    - เพิ่มข้อความภาษาไทย/อังกฤษลง `app_th.arb` และ `app_en.arb` (`flutter gen-l10n`)
    - เพิ่ม Widget Test ใน `test/features/money_screen_ui_test.dart` ทดสอบครบทั้ง 3 แท็บ ครบทั้ง 4 โหมดสี (VAULT/Lumi × Light/Dark) ทั้งจอมือถือ (390×844) และพีซี (1280×900)
    - `flutter analyze`: **0 errors, 0 warnings** (`No issues found!`)
    - `flutter test`: **331/331 tests passed (100%)**

- [x] **Restore Edit Asset Action, Add Quick Portfolio Assignment & Fix Sync Lock Contention (`portfolio_screen.dart`, `sync_service.dart`, `app_th.arb`, `app_en.arb`, `portfolio_holding_options_test.dart`, `full_auto_sync_test.dart`) (4 ธ.ค. 2026)**:
  - **1. แก้หน้าต่างตัวเลือกสินทรัพย์ที่ถือครองถูกตัดขอบ + เพิ่มปุ่มจัดเข้าพอร์ต (`portfolio_screen.dart`)**:
    - เปิด `isScrollControlled: true` และห่อด้วย `ConstrainedBox(maxHeight: 85%)` + `SingleChildScrollView` ใน `_showHoldingOptions()` เพื่อให้เห็นปุ่ม **"แก้ไขข้อมูลสินทรัพย์"** ครบ 100% ทั้งบนคอมโน้ตบุ๊ก (1280×720) และมือถือ
    - เพิ่มฟังก์ชัน `_showAssignPortfolioSheet()` สำหรับกดเลือกย้ายสินทรัพย์เข้าพอร์ตย่อย / ตั้งเป็นทั่วไป / สร้างพอร์ตใหม่ได้ทันทีจากหน้าเดียว
    - เพิ่มปุ่มเมนู 3 จุด (`⋮`) ด้านขวาของแต่ละแถวสินทรัพย์ที่ถือครอง (รวมทั้งเพิ่มเมนู "จัดเข้าพอร์ตการลงทุน" ในแถวสินทรัพย์รอเข้าซื้อด้วย)
  - **2. แก้การชนกันของ Force Pull/Push กับซิงค์เบื้องหลัง (`sync_service.dart`)**:
    - เพิ่ม `_activeSyncCompleter` ให้ปุ่ม Force Pull / Force Push รอซิงค์เบื้องหลังจบก่อนอัตโนมัติ (ไม่เด้ง Error สีแดงหลอกเวลาเพิ่งเปิดเว็บ) พร้อมระบุข้อความสาเหตุชัดเจน
    - แก้ `quickStartupSync()` ให้เรียก `onSyncCompleted` และ `onPreferencesSynced` ทันทีเมื่อทำ Auto Force Pull สำเร็จผ่านพารามิเตอร์ `didAutoForcePull` ใน `shouldNotifyUiAfterSync()`
  - **3. การแปลภาษาและการทดสอบ**:
    - เพิ่มข้อความเข้าไฟล์ `app_th.arb` / `app_en.arb` (`flutter gen-l10n`) และเพิ่ม Widget Test ใน `test/features/portfolio_holding_options_test.dart` (ทดสอบครบ 4 โหมดสี VAULT/Lumi × Light/Dark ทั้งจอ 1280×720 และ 390×844) + Unit Test ใน `test/core/full_auto_sync_test.dart`
    - `flutter analyze`: **0 errors, 0 warnings** (`No issues found!`)
    - `flutter test`: **327/327 tests passed (100%)**

- [x] **Fix Investment Lots & Phase 2 Missing Cloud Tables Sync via Auto Master Snapshot Fallback (`sync_service.dart`, `cloud_vault_snapshot_helper.dart`, `backup_restore_service.dart`, `backup_restore_screen.dart`, `sync_all_missing_tables.sql`, `full_auto_sync_test.dart`) (4 ธ.ค. 2026)**:
  - **1. กู้คืนตารางที่ยังไม่มีบนคลาวด์อัตโนมัติตอน Force Pull (`backup_restore_service.dart`, `cloud_vault_snapshot_helper.dart`, `sync_service.dart`)**:
    - เพิ่ม `restoreSelectedTables()` ใน `BackupRestoreService` และ `unpackSelectedTablesFromCompressedBase64()` ใน `CloudVaultSnapshotHelper` สำหรับแตกเฉพาะตารางที่ขาดหาย (เช่น `investment_lots`, `investment_sales`, `investment_incomes`, `asset_prices`, `fx_rates`, `investment_portfolios`, ตารางภาษี/สุขภาพการเงิน และรูปตกแต่ง Lumi) จาก Master Snapshot มาเติมให้ครบโดยไม่ทับตารางที่ดึงจากคลาวด์สำเร็จแล้ว
    - อัปเกรด `SyncService` ให้ตรวจจับข้อผิดพลาดตารางขาดบน Supabase (`isMissingCloudTableError` รองรับทั้ง PostgREST `PGRST205` และ Postgres `42P01`), บันทึก `missingCloudTables` ใน `SyncState`, แนบธุรกรรมอ้างอิงของล็อตลงทุนที่ยังใช้งานใน `selectForcePushTransactions()` และทำให้ `_performForcePullCloudToLocal()` ดึง Master Snapshot มาเติมตารางที่ขาดให้อัตโนมัติ
  - **2. แจ้งเตือนชัดเจนในหน้า Backup & Sync และรวมไฟล์ SQL Migration ชุดเดียว (`backup_restore_screen.dart`, `app_th.arb`, `app_en.arb`, `sync_all_missing_tables.sql`)**:
    - เพิ่มข้อความแจ้งเตือนเมื่อ Force Push/Force Pull พบตารางบน Supabase ที่ยังต้องรัน SQL Migration (`syncForcePushPartialTablesNotice`, `syncForcePullSnapshotFallbackNotice`)
    - จัดทำไฟล์ `supabase/migrations/sync_all_missing_tables.sql` รวมทุกตาราง/คอลัมน์/Index/RLS Policy ของ Phase B และ Phase 2 ในชุดเดียว (พร้อม `NOTIFY pgrst, 'reload schema'`) เพื่อให้กด Run ครั้งเดียวเปิดใช้งาน Auto-Sync ครบทุกโมดูล
  - **3. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่ม Unit Test ใน `test/core/full_auto_sync_test.dart` (`isMissingCloudTableError`, `selectForcePushTransactions`, และการกู้คืน `investment_lots`, `investment_sales`, `asset_prices`, รูปตกแต่ง Lumi แบบ End-to-End จาก Master Snapshot)
    - `flutter analyze`: **0 errors, 0 warnings** (`No issues found!`)
    - `flutter test`: **323/323 tests passed (100%)**

- [x] **Recurring Rules Minimal Flat List & Adaptive Create/Edit Modal Redesign (`recurring_rules_screen.dart`, `recurring_rule_dialog.dart`, `app_th.arb`, `app_en.arb`, `recurring_rules_ui_test.dart`) (4 ธ.ค. 2026)**:
  - **1. หน้ารายการอัตโนมัติแบบแถวบางไร้กรอบ (`recurring_rules_screen.dart`)**:
    - เปลี่ยนจาก `Card` ทรงใหญ่ 3 แถว เป็นแถวบาง 2 บรรทัดไร้กรอบ (Minimal Flat List) คั่นด้วยเส้นแบ่งบาง `Divider` ทั้งแท็บ **กฎที่บันทึกไว้** และ **พยากรณ์ 30 วัน** ทำให้เห็นรายการบนมือถือได้เพิ่มขึ้นเกือบเท่าตัว
    - เพิ่มแถบสรุปยอดรับ/จ่ายประจำรายเดือนด้านบน พร้อมปุ่มกรองประเภทแบบ Pill กะทัดรัด, `SafeArea`, และจำกัดความกว้าง `maxWidth: 920` บนจอ PC/Tablet
  - **2. ยกเครื่องหน้าต่างสร้าง/แก้ไขกฎเป็น Adaptive Modal (`recurring_rule_dialog.dart`)**:
    - ปรับเป็น Bottom Sheet เต็มความกว้างหลบคีย์บอร์ดอัตโนมัติบนมือถือ (`< 600px`) และ Dialog `540px` บน PC/Tablet (`>= 600px`)
    - จัดกลุ่มฟอร์มเป็น 4 ส่วนชัดเจน พร้อมปุ่มเลือกประเภท 3 ช่อง (`รายจ่าย / รายรับ / โอนเงิน`), ปุ่มเลือกความถี่ 4 ช่อง, ปุ่มเลือกวันรอบถัดไป/วันสิ้นสุด, กล่องพรีวิวรอบแบบ Live, และการแปลงจำนวนเงินเป็น `int` สตางค์ผ่าน `Money.tryParse`
    - ล้างแท็กภายใน (`[dom:X]`, `[work_period:...]`, `[accrued]`, `[tax_cat:...]`) ออกจากช่องบันทึกช่วยจำเมื่อแก้ไขและบันทึกกลับครบถ้วน
  - **3. การแปลภาษาและการทดสอบ**:
    - ย้ายข้อความทั้งหมดเข้าไฟล์ `app_th.arb` / `app_en.arb` (`flutter gen-l10n`)
    - เพิ่ม Widget Test ใน `test/features/recurring_rules_ui_test.dart` ครบ 4 โหมดสี (VAULT/Lumi × Light/Dark) ทั้งจอมือถือและ PC
    - `flutter analyze`: **0 errors, 0 warnings** (`No issues found!`)
    - `flutter test`: **320/320 tests passed (100%)**

- [x] **Support Supabase v1 `recurring_rules` Schema & Safe Upsert-Then-Prune on Force Push (`sync_service.dart`, `full_auto_sync_test.dart`) (4 ธ.ค. 2026)**:
  - **1. สาเหตุและแนวทางแก้**:
    - ตาราง `recurring_rules` จริงบน Supabase บางโปรเจกต์ถูกสร้างจากสคีมา v1 (`name`, `account_id`, `next_due_date` ไม่มี `title`/`source_account_id`/`next_run_date`) ทำให้ชุดอัปโหลดเดิมล้มเหลวทุกชุดหลังจากลบข้อมูลเก่าไปแล้ว
    - ถอด `'recurring_rules'` ออกจาก `forcePushResetTables` (ไม่ลบล่วงหน้า) แล้วเปลี่ยนเป็น **Upsert-Then-Prune** คืออัปโหลดกฎจากเครื่องให้สำเร็จก่อนแล้วค่อยลบเฉพาะแถวเก่าที่ไม่ตรงกับรายการในเครื่อง และให้ Force Push แจ้ง error ทันทีหากอัปโหลดไม่ผ่าน
  - **2. รองรับทั้ง v2, v1 (`name`/`account_id`/`next_due_date`) และคอลัมน์ต่างกันแบบอัตโนมัติ**:
    - เพิ่ม Candidate สำหรับสคีมา v1 ใน `buildRecurringRuleUpsertCandidates()` พร้อมฝากเมตา (`[sync_next:YYYY-MM-DD]`, `[sync_auto:0|1]`, `[sync_int]`, `[sync_last]`, `[sync_end]`, `[sync_dest]`, `[sync_cur]`) ไว้ใน `note` และล้างแท็กออกเมื่อ `parseRecurringRuleFromCloud()` ดึงกลับมาเป็น SQLite เพื่อไม่ให้คลาดเคลื่อนแม้แต่วันเดียว
    - เพิ่ม Dynamic `PGRST204` fallback ที่ตัดคอลัมน์ซึ่งไม่มีบนคลาวด์ออกให้อัตโนมัติเมื่อเจอสคีมาผสม
  - **3. การทดสอบและการรับรองคุณภาพ**:
    - อัปเดต Unit Test ใน `test/core/full_auto_sync_test.dart` ทดสอบ Round-Trip ทั้งสคีมา v2 และ v1 (`name`/`account_id`/`next_due_date`) ครบทุกฟิลด์
    - `flutter analyze`: **0 errors, 0 warnings** (`No issues found!`)
    - `flutter test`: **314/314 tests passed (100%)**

- [x] **Fix Recurring Rules & Notifications Consistency Across Force Push / Force Pull (`sync_service.dart`, `full_auto_sync_test.dart`) (4 ธ.ค. 2026)**:
  - **1. ล้างและอัปโหลด `recurring_rules` ให้ตรงสคีมาจริงตอน Force Push (`sync_service.dart`)**:
    - เพิ่ม `'recurring_rules'` เข้าใน `forcePushResetTables` เพื่อล้างกฎเก่าที่ค้างบน Supabase ก่อนอัปโหลดกฎที่ยังใช้งานจริง (`activeOnly: true`)
    - เพิ่ม `buildRecurringRuleUpsertCandidates()` และ `parseRecurringRuleFromCloud()` โดยให้ชุดข้อมูลหลักส่งเฉพาะคอลัมน์มาตรฐานของ `supabase_schema.sql` (`title`, `source_account_id`, `day_of_month`, `next_run_date`, `last_posted_date`, `auto_post`) ไม่ส่งคอลัมน์เก่า `name`/`account_id` จนทำให้ PostgREST ปฏิเสธเงียบๆ
  - **2. แก้ลำดับการทำงานตอน Force Pull และล้างค่าแจ้งเตือนค้างในเครื่อง (`sync_service.dart`)**:
    - ถอด `repairErroneousAutoPostsAndAlignDates()` ออกจาก `_syncRecurring()` (Tier 2) เพื่อไม่ให้ซ่อมหรือรีเซ็ต `nextRunDate` เป็นวันปัจจุบันขณะที่ธุรกรรม (Tier 3) ยังไม่ถูกดึงลงมา (ให้รันหลัง `_runTieredSync()` ครบแล้วตามปกติ)
    - ล้าง `dismissed_recurring_notification_ids` ใน `SharedPreferences` เมื่อทำ Force Pull เพื่อให้การแจ้งเตือนอ้างอิงแท็ก `recurring_ack` จากคลาวด์ตรงกันทุกเครื่อง
  - **3. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่ม Unit Test ใน `test/core/full_auto_sync_test.dart` (`forcePushResetTables`, `buildRecurringRuleUpsertCandidates`, `parseRecurringRuleFromCloud` round-trip)
    - `flutter analyze`: **0 errors, 0 warnings** (`No issues found!`)
    - `flutter test`: **314/314 tests passed (100%)**

- [x] **Financial Summary ("สรุปภาพรวม") Compact Borderless Redesign, Donut Chart & Collapsible Period Comparison Table (4 ธ.ค. 2026)**:
  - **1. แยก Engine คำนวณและแก้จุดคลาดเคลื่อนช่วงก่อนหน้า (`summary_report_engine.dart`)**:
    - แยกตรรกะสรุปรายช่วงและการเปรียบเทียบหลายช่วงเวลาออกจาก UI (เก็บค่าเงินเป็น `int` สตางค์ทั้งหมด)
    - แก้ไขการคำนวณ `% เทียบช่วงก่อนหน้า (MoM/Delta)` ให้ใช้ `targetDate` ของแต่ละหน้าใน `PageView` และใช้เกณฑ์ `getTransactionsForSummary` เดียวกับหน้าหลัก (รองรับทั้งโหมดตามรอบงานและเงินเข้าจริง)
  - **2. ยกเครื่องหน้า "สรุปภาพรวม" ให้กระชับ ลด Card Board (`monthly_summary_screen.dart`)**:
    - ลดกล่องกรอบซ้อนกัน ~10 กรอบ เหลือเพียงส่วนสรุปหลัก 1 ส่วนและจัดส่วนลงทุน/แนวโน้ม/หมวดหมู่เป็น **Borderless Minimal** คั่นด้วยเส้นบาง `Divider` รองรับทั้ง **VAULT Light/Dark** และ **Lumi Light/Dark**
    - ปรับส่วนสรุปหลักเป็น **แผนภูมิวงกลม Donut (`PieChart`)** แสดงสัดส่วน `%` ของรายจ่าย เงินลงทุน และเงินออมคงเหลือ คู่กับแถวตัวเลขแบบไร้กรอบ (แตะดูรายการรายรับ/รายจ่ายได้เหมือนเดิม)
    - เพิ่ม `SafeArea` สำหรับ OPPO Find X9 และจัด Responsive Layout (1 คอลัมน์บนมือถือ, `maxWidth: 1040` พร้อมแบ่ง 2 คอลัมน์ส่วนล่างบนจอ PC/Tablet >= 960px)
  - **3. ตารางเปรียบเทียบช่วงเวลาแบบพับเก็บได้ (`period_comparison_panel.dart`)**:
    - ซ่อนไว้เป็นค่าเริ่มต้น (แถบ 1 บรรทัดพร้อมสรุป `%` เปลี่ยนแปลง + ปุ่มลัดบน AppBar) โหลดข้อมูลเฉพาะเมื่อผู้ใช้กดเปิดดู
    - รองรับการเลือกช่วงตามโหมดที่ดู (`3/6/12 เดือน`, `เทียบปีก่อน`, `7/14 วัน`, `4/8 สัปดาห์`, `4/8 ไตรมาส`, `3/5 ปี`, `เทียบช่วงก่อน & ปีก่อน`), สลับเลขย่อ (`k`) / เต็ม (`฿`), แถวสรุป `เฉลี่ย` / `รวม`, และแตะแถวใดก็ได้เพื่อข้ามไปดูช่วงเวลานั้นทันที
  - **4. การแปลภาษาและการทดสอบ (`app_th.arb`, `app_en.arb`, `summary_report_engine_test.dart`, `monthly_summary_screen_test.dart`)**:
    - ย้ายข้อความหน้าสรุปภาพรวมทั้งหมดเข้าไฟล์ ARB (`flutter gen-l10n`)
    - `flutter analyze`: **0 errors, 0 warnings** (`No issues found!`)
    - `flutter test`: **312/312 tests passed (100%)**

- [x] **Phase 2: Full 22-Source Auto-Sync, Force Pull Safety Guard & Redesigned Backup/Sync UI (4 ธ.ค. 2026)**:
  - **1. Supabase SQL Migration สำหรับ Auto-Sync เต็มรูปแบบ (`supabase/migrations/phase_2_full_auto_sync.sql`)**:
    - เพิ่มตาราง 8 โมดูล (`investment_lots`, `investment_sales`, `investment_incomes`, `tax_deductions`, `foreign_remittances`, `tax_residency_records`, `financial_health_settings`, `balance_snapshots`), ตาราง `user_preferences` สำหรับรูปมาสคอต/พื้นหลังการ์ด Lumi, และคอลัมน์ `sync_device_state.force_push_at` พร้อมดัชนีและ RLS Policy ครบ
  - **2. อัปเกรด `SyncService` เป็น Full Auto-Sync ครบ 22 แหล่งข้อมูล (`sync_service.dart`, `backup_restore_service.dart`, `lumi_mascot_avatar.dart`, `settings_screen.dart`)**:
    - ซิงค์อัตโนมัติครบทั้ง 21 ตาราง SQLite + `user_preferences` จัดลำดับเป็น 5 ชั้นแบบคู่ขนาน (`_runTieredSync`) พร้อม `importBatchId` sanitization และจัดการ `financial_health_settings.metricCode` ไม่ให้ชน
    - เพิ่ม `forcePullCloudToLocal()` ที่ตรวจคลาวด์ไม่ให้ว่างและสร้างจุดสำรองฉุกเฉิน (`createSafetyBackupSnapshot()`) ก่อนทับข้อมูลทุกครั้ง รวมถึง `shouldAutoForcePullOnCloudReset` กันเครื่องอื่นส่งข้อมูลเก่าย้อนกลับหลัง Force Push
  - **3. ยกเครื่องหน้า Backup & Sync และ Status Sheet (`backup_restore_screen.dart`, `sync_status_widget.dart`)**:
    - จัดหน้าซิงค์และสำรองข้อมูลใหม่เป็น 3 ส่วนสะอาดตาเข้าธีม VAULT & Lumi ทั้ง Light/Dark: 1) Auto Cloud Sync Hero Card (รวมสถิติ DB), 2) Offline File Backup & Auto-Backup Folder 3 เวอร์ชัน, 3) เครื่องมือขั้นสูงและฉุกเฉินแบบพับเก็บ (Full Re-sync, Clean Duplicates, Force Push, Force Pull, Safety Backups, Sign Out)
  - **4. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่มชุดทดสอบ `test/core/full_auto_sync_test.dart` และ `test/features/backup_restore_screen_test.dart`
    - `flutter analyze`: **0 errors, 0 warnings** (`No issues found!`)
    - `flutter test`: **299/299 tests passed (100%)**

- [x] **Phase 1: Lumi Insurance Due Alert, Compact Vault Recent Activity & Responsive Policy Form (3 ธ.ค. 2026)**:
  - **1. คืนการแจ้งเตือนครบกำหนดชำระเบี้ยประกันใน Theme Lumi (`lumi_desktop_layout.dart`, `vault_home_screen.dart`)**:
    - ส่งรายการ `upcomingDuePolicies` และ callback `onPayInsurancePremium` เข้าสู่ `LumiHomeDataBundle` / `LumiDesktopLayout` พร้อมสร้างการ์ด `_buildLumiInsuranceDueAlert` ที่คมชัดทั้ง Light/Dark Mode (รองรับทั้งโหมด PC และมือถือ แตะดูกรมธรรม์หรือกด "ชำระเบี้ย" ได้ทันที) และปรับปรุงคอนทราสต์ปุ่ม/ตัวอักษรใน Dark Mode ของ Theme VAULT ด้วย
  - **2. ปรับแถบรายการ Recent Activity ของ Theme Vault ให้กะทัดรัดเท่า Theme Lumi (`vault_home_screen.dart`)**:
    - เปลี่ยน `_buildRecentActivity` จาก `ListTile` เป็นแถว `Row` กะทัดรัด (`36px` icon, `13.5px` title, `11.5px` subtitle, `14px` amount via `Money`) ให้มีขนาดและจังหวะเดียวกับ Lumi
  - **3. ยกเครื่องหน้าต่างแก้ไข/เพิ่มกรมธรรม์ (`insurance_policy_form_dialog.dart`)**:
    - ปรับเป็น Adaptive Modal (Bottom Sheet เต็มความกว้างบนมือถือ <600px หลบคีย์บอร์ดอัตโนมัติ / Dialog 560px บน PC/Tablet) จัดฟอร์ม 4 ส่วน พร้อม Choice Chips ประเภทประกัน, ช่องกรอก `วงเงินค่ารักษาพยาบาล`, แยกแถวรอบชำระไม่ให้แคบ, กล่องพรีวิวแจ้งเตือนล่วงหน้า 30 วันแบบ Live, รองรับข้อมูลเก่า `endowment` และคำนวณเป็นหน่วยสตางค์ผ่าน `Money.tryParse`
  - **4. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่ม/อัปเดต Widget Tests ใน `test/features/lumi_home_dashboard_test.dart` และ `test/features/insurance_policy_form_dialog_test.dart`
    - `flutter analyze`: **0 errors, 0 warnings** (`No issues found!`)
    - `flutter test`: **294/294 tests passed (100%)**

- [x] **Portfolio Unit Price Comparison, Daily Cross-Device Auto-Sync (Option A), Airy Trend Spacing & Landscape Annual PDF (3 ธ.ค. 2026)**:
  - **1. พอร์ตลงทุนแสดงราคา/หน่วยเทียบวันก่อนหน้า + รายละเอียดเมื่อกดชื่อสินทรัพย์ (`portfolio_screen.dart`, `investments_dao.dart`, `market_price_service.dart`, `market_price_sync_controller.dart`)**:
    - หน้าหลักพอร์ตตัดการแสดงจำนวนหน่วยและต้นทุนออก เหลือแสดง `ราคาปิดก่อนหน้า (หรือ 00:00 น. สำหรับทอง/คริปโต) -> ราคา/หน่วยปัจจุบัน` แทน
    - เมื่อแตะที่ชื่อสินทรัพย์ (`_showHoldingOptions`) จะแสดง Chip สรุป **หน่วยถือครอง**, **ต้นทุนรวม**, และ **ราคา/หน่วยปัจจุบัน** ใต้ชื่อสินทรัพย์
    - รองรับการดึงราคาอ้างอิงวันก่อนหน้า (`previousClosePrice` สำหรับหุ้น/กองทุน และราคา 00:00 น. เมื่อวานจาก Binance `/klines` / Gold APIs) พร้อมอัปเดต `supabase/functions/market-price-proxy/index.ts`
  - **2. ซิงค์ราคาตลาดอัตโนมัติวันละ 1 ครั้งเมื่อเปิดแอป แบบแชร์ข้ามเครื่อง Option A (`main_shell.dart`, `market_price_sync_controller.dart`, `investments_dao.dart`)**:
    - เมื่อเปิดแอปครั้งแรกของวันใน Background 1 ครั้ง จะเช็ก `SharedPreferences` และตาราง `asset_prices` ที่ซิงค์ผ่าน Supabase ก่อน หากเครื่องอื่นดึงราคาของวันนี้ไปแล้วจะข้ามการดึงซ้ำ (Option A) และหากออฟไลน์/ซิงค์ไม่สำเร็จจะอนุญาตให้ลองใหม่ได้ในวันเดียวกัน
  - **3. เพิ่มพื้นที่ว่างให้แนวโน้มรายจ่ายบนหน้าแรก (`expense_trend_projection_chart.dart`, `lumi_desktop_layout.dart`, `vault_home_screen.dart`)**:
    - เพิ่ม Margin/Padding และความสูงกราฟแนวโน้มรายจ่ายทั้งธีม Lumi (มือถือ/PC) และ VAULT ให้โปร่งสบายตาขึ้น
  - **4. Export PDF สรุปรายปีแนวนอนแยกหมวดหมู่ครบ 12 เดือน (`financial_reports_service.dart`, `export_pdf_service.dart`, `reports_screen.dart`)**:
    - แท็บ "2. สรุปรายปี" เมื่อกด Export PDF จะสร้างเอกสาร A4 แนวนอน แสดงตารางเปรียบเทียบรายเดือน (ม.ค.–ธ.ค. + รวมทั้งปี) แยกหมวดหมู่ครบทั้ง **รายรับ, รายจ่าย, การลงทุน, การออม** พร้อมสรุปกระแสเงินสดสุทธิและอัตราการออม
  - **5. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่มชุดทดสอบ `test/features/daily_market_price_auto_sync_test.dart` และ `test/features/annual_landscape_pdf_report_test.dart`
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)
    - `flutter test`: **288/288 tests passed (100%)**

- [x] **Borderless Home Screen Redesign, Mascot Speech Bubble & Unified 5-Row Overview (3 ธ.ค. 2026)**:
  - **1. กล่องคำพูดจากมาสคอต Lumi (`lumi_tip_card.dart`, `budget_hero_card.dart`, `lumi_desktop_layout.dart`)**:
    - เปลี่ยน `LumiTipCard` ให้เป็นกล่องคำพูดเล็กๆ ไร้เส้นขอบที่มีหางสามเหลี่ยมชี้ขึ้นหาตัวมาสคอต และย้ายมาต่อติดใต้ `BudgetHeroCard` โดยตรง พร้อมลดเส้นขอบของ `BudgetHeroCard`
  - **2. ถอดกรอบกราฟและลดเส้นขอบทั้งหน้าแรก (`expense_trend_projection_chart.dart`, `recent_activity_card.dart`, `vault_home_screen.dart`)**:
    - ถอดกรอบสี่เหลี่ยม เส้นขอบ และเงาออกจาก `ExpenseTrendProjectionCard` (แสดงกราฟแนวโน้มรายจ่ายไว้ตลอดเหมือนเดิม) และส่วนรายการล่าสุด (`RecentActivityCard`) ทั้งธีม Lumi และ VAULT
  - **3. ตัดการ์ดพอร์ตแยกออก + รวมบัตรเครดิตเข้าในภาพรวมสถานะการเงิน (`financial_overview_card.dart`, `lumi_desktop_layout.dart`, `vault_home_screen.dart`)**:
    - ตัดการ์ดพอร์ตการลงทุนและการ์ดบัตรเครดิตที่แยกเดี่ยวออก แล้วรวมเป็น **5 แถวบางไร้เส้นขอบ** ใน `FinancialOverviewCard` และ `_buildFinancialPosition` (เงินสด/เงินฝาก, พอร์ตลงทุนพร้อม % กำไร/ขาดทุน, บัตรเครดิตพร้อมวันปิดยอด, เงินค้างรับ, สะสมประกัน) แตะเข้าดูแต่ละหน้าได้ทันที
  - **4. การทดสอบและการรับรองคุณภาพ**:
    - อัปเดต Widget Test ใน `test/features/lumi_home_dashboard_test.dart` (ทั้ง PC 1280×900 และมือถือ 390×844 ทั้ง Light/Dark)
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)
    - `flutter test`: **285/285 tests passed (100%)**

- [x] **Minimal Flat Asset List, Compact Home Bento UI & Silent Non-Flashing Sync (3 ธ.ค. 2026)**:
  - **1. รายการสินทรัพย์แบบแถวบางไร้กรอบ (`portfolio_screen.dart`)**:
    - เปลี่ยนรายการสินทรัพย์ที่ถือครองและรอเข้าซื้อจาก `Card` ทรงใหญ่มาเป็นแถวบางไร้กรอบ (Minimal Flat List) คั่นด้วยเส้นแบ่ง `Divider` จางๆ ไอคอนขนาด 34×34px ลดความสูงต่อแถวให้เห็นสินทรัพย์ได้มากขึ้นบนหน้าจอมือถือ พร้อมรักษาเมนูตัวเลือกเมื่อแตะสินทรัพย์ครบทุกฟังก์ชัน
  - **2. ปรับปรุงหน้าแรกให้กระชับและมินิมอล (`lumi_desktop_layout.dart`, `budget_hero_card.dart`, `expense_trend_projection_chart.dart`, `lumi_tip_card.dart`, `financial_overview_card.dart`, `portfolio_card.dart`, `credit_card_card.dart`, `recent_activity_card.dart`, `vault_home_screen.dart`)**:
    - คงกราฟแนวโน้มรายจ่ายแสดงไว้ตลอด (พร้อมแก้จุด overflow ในแถวข้อความ `Row` บนหน้าจอมือถือแคบ 390px) และคงมาสคอต Lumi ที่เปลี่ยนอารมณ์ตามสัดส่วนเงินที่ใช้ไว้ครบทั้งกลางวันและกลางคืน
    - จัดวาง **พอร์ตการลงทุน + บัตรเครดิต** แบบ **Bento 2 คอลัมน์** บนมือถือเพื่อลดระยะไถหน้าจอ ลดความหนาของเส้นขอบ เงา และระยะขอบด้านในให้กลมกลืนทั้งธีม **Lumi** และ **VAULT**
  - **3. แก้ระบบซิงค์ไม่ให้แอปรีเฟรชหรือกระพริบระหว่างใช้งาน (`sync_service.dart`, `sync_status_widget.dart`, `vault_home_screen.dart`, `accounts_screen.dart`)**:
    - ยกเลิกการตั้งเวลาดึงข้อมูลซ้ำทุก 2 นาทีขณะกำลังเปิดใช้งาน และขยายระยะเว้นช่วงเมื่อสลับกลับมาเปิดแอป (`syncOnAppResumed`) เป็น 3 นาทีแบบทำงานเงียบๆ (`isBackgroundSyncing`)
    - แยกการบันทึกข้อมูลในเครื่องเป็น `pushLocalChangesSilently()` (รอ 4 วินาทีแล้วส่งเฉพาะตารางที่แก้ขึ้น Supabase เบื้องหลัง โดยไม่ขยับ `lastSyncAt` และไม่สั่งรีเฟรชหน้าจอ)
    - ให้ `quickStartupSync()` สั่งแจ้งเตือนรีเฟรช UI เฉพาะเมื่อดึงข้อมูลใหม่จากคลาวด์หรือมีการอัปเดตจริงในเครื่อง (`shouldNotifyUiAfterSync`) เท่านั้น
    - ปรับ `VaultHomeScreen` และ `AccountsScreen` ให้เก็บข้อมูลเดิมแสดงค้างไว้ระหว่างโหลดเบื้องหลัง ไม่ลบหน้าจอเป็นวงกลมหมุนให้กระพริบหรือเด้งกลับบนสุด
  - **4. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่ม Unit Test `test/core/sync_service_silent_refresh_test.dart` และ Widget Test มือถือ 390×844 (Light & Dark) ใน `test/features/lumi_home_dashboard_test.dart`
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)
    - `flutter test`: **285/285 tests passed (100%)**

- [x] **Portfolio Screen Minimal Redesign & Asset-Tap Dividend Action (3 ธ.ค. 2026)**:
  - **1. ปรับดีไซน์หน้าหลักการลงทุน (`portfolio_screen.dart`, `app_th.arb`, `app_en.arb`)**:
    - นำปุ่มด่วนสีชมพูทั้ง 2 ปุ่ม (`อัปเดตราคาตลาด` และ `บันทึกเงินปันผล`) ออกจากหน้าหลัก (ปุ่มซิงก์ราคามีที่ไอคอนลูกศรวนบน AppBar แล้ว)
    - เพิ่มเมนู **"บันทึกเงินปันผล / ดอกเบี้ย"** เมื่อแตะที่สินทรัพย์ใดๆ (`_showHoldingOptions`) เพื่อเปิดหน้า `DividendIncomeDialog` โดยเลือกสินทรัพย์นั้นให้อัตโนมัติทันที
    - ย่อการ์ดสรุปมูลค่าพอร์ตด้านบนให้กะทัดรัด ใช้คำกระชับไม่ตัดบรรทัด (`มูลค่าพอร์ตรวม`, `ต้นทุน`, `กำไรราคา`, `กำไรค่าเงิน`) พร้อมเส้นคั่นแนวตั้งบาง
    - ปรับแผนภูมิสัดส่วน (`_buildAllocationChart`) ให้เป็นวงแหวนบางสไตล์มินิมอล แสดง % เด่นตรงกลาง + จุดสีวงกลมพร้อม % เรียงลำดับจากมากไปน้อย และถอดกรอบสี่เหลี่ยมด้านนอกออก
  - **2. การทดสอบและการรับรองคุณภาพ**:
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)
    - `flutter test`: **280/280 tests passed (100%)**

- [x] **Preview-Then-Save Confirmation for Market Price Sync (`price_sync_summary_sheet.dart`, `portfolio_screen.dart`, `market_price_sync_controller.dart`) (3 ธ.ค. 2026)**:
  - **1. ปรับปรุง Flow การซิงก์ราคาจากปุ่มไอคอนลูกศรวน**:
    - เมื่อแตะปุ่มซิงก์ราคาบนหน้าพอร์ต ระบบจะดึงราคามาแสดงตัวอย่าง (`ราคาเดิม → ราคาใหม่`) และค่าเงิน `USD/THB` ใน `PriceSyncSummarySheet` ก่อนโดยยังไม่เขียนลงฐานข้อมูล
    - เพิ่มปุ่ม **"ยกเลิก"** และ **"บันทึกราคา (X รายการ)"** ใน `PriceSyncSummarySheet` พร้อมข้อความแนะนำชัดเจน ให้ผู้ใช้ตรวจทานตัวเลขก่อนกดยืนยันบันทึกผ่าน `MarketPriceSyncController.applySyncReport()` แล้วรีเฟรชหน้าพอร์ตพร้อมแจ้งเตือน SnackBar
  - **2. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่ม Unit Test สำหรับ Flow `syncAllAssets(persistToDb: false)` → `applySyncReport()` ใน `test/features/market_price_sync_controller_test.dart`
    - `flutter test`: **280/280 tests passed (100%)**
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)

- [x] **Market Price Sync Persistence & Future End-of-Month Supersession Fix (3 ธ.ค. 2026)**:
  - **1. สาเหตุรากเหง้า (Root Cause)**:
    - หน้า `MonthlyValuationScreen` เดิมบันทึกราคาเดือนปัจจุบันด้วยวันที่สิ้นเดือนในอนาคต (เช่น `2026-12-31`) ในขณะที่ระบบซิงก์ราคาอัตโนมัติบันทึกด้วยวันที่วันนี้ (`2026-12-03`) ทำให้ `getLatestPriceForAsset` และ `getLatestUsdFxRate` ดึงแถววันที่ในอนาคตกลับมาแสดงทับราคาล่าสุดที่เพิ่งซิงก์
    - `InvestmentsDao.deduplicateAssetPrices()` เดิมเรียงด้วย `priceDate ASC` ก่อน `updatedAt DESC` ทำให้เมื่อมีราคา 2 แถวในวันเดียวกันระบบลบแถวใหม่กว่าทิ้ง และ `recordAssetPrice` เดิมจับคู่ `priceDate.equals` แบบรวมเวลาแทนการเทียบช่วงวันปฏิทิน
  - **2. การแก้ไข (`investments_dao.dart`, `market_price_sync_controller.dart`, `monthly_valuation_screen.dart`)**:
    - ปรับ `deduplicateAssetPrices()` ให้เรียง `updatedAt DESC`, `createdAt DESC`, `priceDate DESC` เพื่อเก็บแถวที่อัปเดตล่าสุดเสมอ
    - ปรับ `recordAssetPrice()` และ `recordFxRate()` ให้จับคู่แบบช่วงวันปฏิทิน `[dayStart, dayEnd)` และเพิ่มพารามิเตอร์ `supersedeFutureDates` เพื่อล้างเฉพาะแถววันที่อนาคตที่ล้าสมัยโดยยังรักษาประวัติเดือนก่อนหน้าทั้งหมด
    - ปรับ `MonthlyValuationScreen` ให้ Cache `_summaryFuture` ไม่รีโหลดฟอร์มซ้ำเมื่อกดดึงราคาอัตโนมัติ, บันทึกเดือนปัจจุบันด้วยวันที่วันนี้แทนวันสิ้นเดือนในอนาคต, และอัปเดต `transactionsVersionProvider` ทันทีหลังบันทึก
  - **3. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่ม Regression Tests ใน `test/features/market_price_sync_controller_test.dart`
    - `flutter test`: **279/279 tests passed (100%)**
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)

- [x] **Thai Mutual Fund NAV Auto-Sync & Cross-Device Price/FX Sync — Phase B (3 ธ.ค. 2026)**:
  - **1. ซิงก์ราคา NAV กองทุนรวมไทยอัตโนมัติฟรี 0 บาท (`market_price_config.dart`, `market_price_models.dart`, `market_price_service.dart`, `market_price_sync_controller.dart`)**:
    - เพิ่มโหมด `PriceSyncMode.thaiMutualFund` และจับคู่กองทุนรวมไทย (`mutual_fund`) อัตโนมัติกับ **Finnomena Public Fund Feed** (พร้อม Cache รายชื่อกองทุน 1 ชั่วโมง) รองรับการค้นหาแบบไม่สนตัวพิมพ์เล็ก-ใหญ่, ช่องว่างเกิน และเครื่องหมายขีด (`-`) รวมถึงรองรับรหัสอ้างอิงเสริมกรณีชื่อกองทุนเปลี่ยน (เช่น `KFGBRANSSF` → `KF-QUALITYSSF`)
    - ตรวจจับ **กบข. (`GPF` / `กบข.`)** อัตโนมัติเพื่อข้ามอย่างสุภาพ (`PriceSyncReasonCode.gpfManual`) และแจ้งเตือนชัดเจนเมื่อไม่พบชื่อย่อกองทุน (`fundNotFound`) หรือเมื่อต้องอัปเดตตัวกลาง Web Proxy (`webProxyUpdateNeeded`)
  - **2. อัปเกรด Supabase Edge Function (`supabase/functions/market-price-proxy/index.ts`)**:
    - รองรับพารามิเตอร์ `mutualFunds` สำหรับ Web App โดยดึง NAV จาก Finnomena เป็นหลัก พร้อมระบบสำรองอัตโนมัติจาก **SEC Thailand Open API** (ทำงานทันทีเมื่อตั้ง Secret Key `SEC_FACTSHEET_KEY` / `SEC_DAILYINFO_KEY` บน Supabase)
  - **3. ซิงก์ตาราง `fx_rates` และ `asset_prices` ข้ามเครื่อง (`sync_service.dart`, `supabase_schema.sql`, `supabase/migrations/phase_b_asset_prices_fx_rates.sql`)**:
    - เพิ่มตาราง `fx_rates` และ `asset_prices` พร้อม Index และ Row Level Security (RLS) บน Supabase
    - เพิ่ม `_syncFxRates()` และ `_syncAssetPrices()` ใน `SyncService` (Push, Pull, Auto-sync trigger, ตรวจสอบ Foreign Key, เปรียบเทียบ `updatedAt` และเรียก `deduplicateAssetPrices()` หลัง Pull) เพื่อให้ราคาล่าสุดและค่าเงินตรงกันทุกเครื่องทั้ง PC, OPPO Find X9, Tablet และ Web App
  - **4. ปรับปรุง UI & ภาษา (`asset_form_dialog.dart`, `price_sync_summary_sheet.dart`, `app_th.arb`, `app_en.arb`)**:
    - เพิ่มตัวเลือก `กองทุนรวมไทย (NAV)` ในหน้าฟอร์มสินทรัพย์ และเพิ่มข้อความสถานะสำหรับ กบข., กองทุนที่หาไม่พบ, และการอัปเดต Edge Function
  - **5. การทดสอบและการรับรองคุณภาพ**:
    - อัปเดตและเพิ่ม Unit Tests ใน `market_price_config_test.dart`, `market_price_service_test.dart` และ `market_price_sync_controller_test.dart`
    - `flutter test`: **277/277 tests passed (100%)**
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)

- [x] **Investment Market Price & FX Rate Auto-Sync — Phase A (3 ธ.ค. 2026)**:
  - **1. ระบบตั้งค่าและจับคู่แหล่งราคาฟรีอัตโนมัติ (`market_price_config.dart`, `market_price_models.dart`)**:
    - รองรับการดึง **อัตราแลกเปลี่ยน `USD/THB`** (Frankfurter ECB + สำรอง ExchangeRate-API), **หุ้นต่างประเทศ/ETF & หุ้นไทย `.BK`** (Yahoo Finance v8), **ทองคำโลก 99.99% USD/oz** (Gold-API + สำรอง Yahoo `GC=F`), **ทองแท่งไทย 96.5% ราคารับซื้อ** (`api.chnwt.dev` + สำรอง `ราคาทองไทย.com`) และ **คริปโตเคอร์เรนซี** (Binance Public API) แบบฟรี 0 บาท ไม่ต้องใช้ API Key
    - ข้ามกองทุนรวมไทย (`mutual_fund` — รอ Phase B ผ่าน SEC Open API) และพันธบัตร (`bond`) อย่างสุภาพโดยคงราคาเดิมไว้
    - จัดเก็บการตั้งค่าโหมดซิงก์ (`priceSyncMode`) และรหัสอ้างอิงเสริม (`priceSyncSymbol`) ลงใน `extraDetailsJson` โดยไม่แก้ Schema ฐานข้อมูลและคงข้อมูลพันธบัตรเดิมไว้ครบถ้วน
  - **2. ตัวดึงราคาและตัวประสานงานลงฐานข้อมูล (`market_price_service.dart`, `market_price_sync_controller.dart`, `investments_dao.dart`)**:
    - เพิ่ม Cache ในหน่วยความจำ 5 นาทีเพื่อลดการยิง API ซ้ำซ้อน
    - เพิ่ม `InvestmentsDao.recordFxRate()` และปรับการบันทึก `fx_rates` ให้จัดรูปทศนิยม 6 ตำแหน่งสม่ำเสมอ ไม่ซ้ำแถวภายในวันเดียวกัน และ **ไม่แก้ไข** ต้นทุนหรือเรตย้อนหลังใน `investment_lots` / FIFO
  - **3. ตัวกลางสำหรับ Web App (`supabase/functions/market-price-proxy/index.ts`)**:
    - สร้าง Supabase Edge Function Proxy เพื่อช่วยให้ Web App (GitHub Pages) ดึงราคาหุ้นจาก Yahoo Finance ได้โดยไม่ติดข้อจำกัด CORS ของเบราว์เซอร์
  - **4. ปรับปรุงหน้าจอและการรองรับ 2 ภาษา (`portfolio_screen.dart`, `monthly_valuation_screen.dart`, `asset_form_dialog.dart`, `price_sync_summary_sheet.dart`, `app_th.arb`, `app_en.arb`)**:
    - เพิ่มปุ่ม **"ซิงก์ราคาล่าสุด"** บนหน้าพอร์ตการลงทุน พร้อม BottomSheet สรุปผลแบบแบ่งกลุ่มสีอ่านชัดเจนทั้งธีม VAULT/Lumi โหมดกลางวันและกลางคืน
    - เพิ่มปุ่ม **"ดึงราคาปัจจุบันอัตโนมัติ"** ในหน้าอัปเดตราคาตลาดประจำเดือน เพื่อเติมค่าเงินและราคาตลาดลงในช่องกรอกให้ตรวจทานก่อนบันทึก
    - เพิ่มส่วนตั้งค่าแหล่งซิงก์ราคาและรหัสอ้างอิงในหน้าเพิ่ม/แก้ไขสินทรัพย์
  - **5. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่ม Unit Tests ใน `test/features/market_price_config_test.dart`, `test/features/market_price_service_test.dart` และ `test/features/market_price_sync_controller_test.dart`
    - `flutter test`: **275/275 tests passed (100%)**
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)

- [x] **Recurring Cross-Device Deduplication & Manual Entry Protection Fix (28 พ.ย. 2026)**:
  - **1. แก้ไข `deduplicateTransactions()` ให้รู้จักรายการ Recurring ทุกสถานะ (`lib/core/database/daos/transactions_dao.dart`)**:
    - **สาเหตุรากเหง้า (Root Cause)**: เดิมระบบล้างข้อมูลซ้ำตรวจจับเฉพาะแท็ก `recurring_auto` ทำให้เมื่อมีรายการที่ผู้ใช้ยืนยัน/แก้ไขเอง (`recurring_manual_confirmed` หรือ `recurring_early_posted`) จากมือถืออยู่คู่กับรายการ `recurring_auto` ที่เครื่องลูก (WebApp/Com) สร้างซ้ำ ระบบมองไม่เห็นตัวแรกและไม่ลบตัว `recurring_auto` ที่ซ้ำออก
    - **การแก้ไข**: ปรับปรุง `deduplicateTransactions()` ให้จัดกลุ่มรายการ Recurring ทุกประเภท (`recurring_auto`, `recurring_manual_confirmed`, `recurring_early_posted`) โดย **เก็บรายการที่ผู้ใช้ยืนยัน/แก้ไขไว้เสมอ** และลบเฉพาะตัว `recurring_auto` ที่ระบบสร้างซ้ำเท่านั้น
    - **การคุ้มครองรายการ Manual**: รายการที่ผู้ใช้สร้างเองแบบปกติ (ไม่มีแท็ก `recurring`) จะถูกข้ามทันที **ไม่ถูกลบเด็ดขาด** แม้ตั้งใจสร้างชื่อเดียวกัน ยอดเงินเท่ากัน ในวันเดียวกัน
  - **2. เคลียร์ตัวซ้ำหลังดึง Master Snapshot (`lib/core/sync/sync_service.dart`)**:
    - เรียก `deduplicateTransactions()` หลังจบ `pullMasterSnapshotFromCloud` เพื่อให้เครื่องที่ดึงข้อมูลสะอาดปราศจากรายการซ้ำ
  - **3. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่ม Unit Test ใน `test/features/recurring_dao_idempotency_test.dart`
    - `flutter test`: **259/259 tests passed (100%)**
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)

- [x] **Recurring Transaction Edit Protection, Timezone Shifting & Supabase Backup Safety Fix (28 พ.ย. 2026)**:
  - **1. ป้องกันการเลื่อนถอยหลังของวันเมื่อแก้ไขเวลาในหน้าจอแก้ไขธุรกรรม (`edit_transaction_dialog.dart`)**:
    - **สาเหตุรากเหง้า (Root Cause)**: ค่า `transactionDate` จากฐานข้อมูล SQLite/Drift ถูกเก็บเป็นเวลาสากล UTC (เช่น เวลา 00:00 น. ในไทย จะเก็บเป็น 17:00Z ของวันก่อนหน้า) เมื่อเปิดหน้า `EditTransactionDialog` ตัวแปร `_transactionDate` ไม่ได้ถูกแปลงด้วย `.toLocal()` ทำให้เมื่อผู้ใช้กดเลือกเวลา ปฏิทินตั้งต้นเป็นวันก่อนหน้าโดยอัตโนมัติ ส่งผลให้วันที่ของรายการขยับถอยหลังไป 1 วันโดยไม่ได้ตั้งใจ
    - **การแก้ไข**: บังคับแปลง `_transactionDate = tx.transactionDate.toLocal()` ใน `initState`, ในการเปิด `showDatePicker` / `showTimePicker` และในส่วนแสดงผลข้อความวันที่ทั้งหมด เพื่อให้เวลาและวันที่ตรงตามเวลาท้องถิ่นเสมอ
    - เมื่อผู้ใช้แก้ไขรายการประจำ จะปรับแท็กจาก `recurring_auto` ให้เป็น `recurring_manual_confirmed` เพื่อระบุชัดเจนว่ารายการนี้ผ่านการตรวจทานและยืนยันด้วยมือแล้ว
  - **2. ป้องกันไม่ให้ `repairErroneousAutoPostsAndAlignDates` ทำการ Soft Delete รายการที่ถูกต้องของผู้ใช้ (`recurring_transactions_dao.dart`)**:
    - **สาเหตุรากเหง้า (Root Cause)**: ฟังก์ชัน `repairErroneousAutoPostsAndAlignDates()` เดิมมีเงื่อนไขตรวจสอบว่า หากรายการประจำมีวันที่ในเดือนไม่ตรงกับวันที่ที่ตั้งไว้ในกฎ (`txDate.day != expectedDay`) ให้ตัดสินว่าเป็นรายการผิดพลาดและสั่ง Soft Delete ทิ้งทันที ซึ่งเงื่อนไขนี้กระทบกับทุกเดือนทั้งอดีตและอนาคต ทำให้เมื่อผู้ใช้แก้ไขเวลาจนวันขยับ หรือผู้ใช้ตั้งใจเปลี่ยนวันที่ทำรายการ รายการนั้นจะถูกระบบลบทิ้งทันที และถูกส่งคำสั่งลบไปยัง Supabase
    - **การแก้ไข**: จำกัดขอบเขตการลบของฟังก์ชันนี้ให้ทำงานเฉพาะกรณีที่เป็นผลสืบเนื่องจาก Sync Bug ของวันที่ 15 ต.ค. 2026 จริงๆ (`txDate.year == 2026 && txDate.month == 10 && txDate.day == 15 && expectedDay != 15`) และต้องเป็นรายการ `recurring_auto` ที่ไม่เคยผ่านการแก้ไขโดยผู้ใช้เท่านั้น รายการในเดือนอื่นๆ หรือรายการที่ผู้ใช้แก้ไขแล้ว จะ**ไม่ถูกลบโดยเด็ดขาด**
    - เพิ่มระบบกู้คืนอัตโนมัติ (Auto-restore) สำหรับรายการที่เคยถูกลบผิดพลาดก่อนหน้านี้ ให้กลับคืนมาเป็นปกติ (`deletedAt: null`) พร้อมสร้าง Audit Log กำกับ
  - **3. ปรับปรุงการตรวจสอบ `isOccurrenceAlreadyPosted` และการแสดงผลในกระดิ่งแจ้งเตือน (`recurring_transactions_dao.dart`, `vault_home_screen.dart`)**:
    - แปลง `targetDate` เป็นเวลาท้องถิ่นก่อนสร้างช่วงเวลาค้นหา (`rangeStart`, `rangeEnd`)
    - รองรับการตรวจจับรายการประจำที่บันทึกแล้วได้อย่างแม่นยำ แม้ผู้ใช้จะแก้ไขยอดเงิน หรือแก้ไขเวลา ก็ยังคงนับว่าบันทึกรอบของเดือนนั้นแล้วอย่างถูกต้อง ป้องกันไม่ให้รายการเด้งกลับไปแสดงซ้ำในกระดิ่งแจ้งเตือน
    - ปรับปรุงการตรวจจับแท็กใน `VaultHomeScreen` ให้ใช้ `.contains(...)` แทน `.equals(...)` เพื่อรองรับแท็กผสม (เช่น รายการที่มี work period ต่อท้าย)
  - **4. รับประกันความปลอดภัยและความสมบูรณ์ของการ Backup บน Supabase (`sync_service.dart`)**:
    - ป้องกันไม่ให้มีการส่งคำสั่งลบ (`deleted_at`) ไปยัง Supabase สำหรับรายการประจำที่ผู้ใช้แก้ไข
    - เมื่อมีการกู้คืนรายการที่เคยถูกลบผิดพลาด ระบบ Sync จะส่งคำสั่งคืนสถานะ (`deleted_at: null`) ไปอัปเดตบน Supabase ทันที ข้อมูลสำรองบน Cloud จึงถูกต้องและปลอดภัย 100%
  - **5. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่มชุดการทดสอบใหม่ใน `test/features/recurring_edit_protection_test.dart` (4/4 tests passed)
    - รันการทดสอบทั้งหมดในโปรเจกต์: **257/257 tests passed (100%)**
    - ตรวจสอบคุณภาพโค้ด: `flutter analyze` ได้ **0 errors, 0 warnings** (No issues found)

- [x] **iOS WebApp Bottom Chin Gap & Dynamic Safe Area Insets Fix (22 พ.ย. 2026)**:
  - **1. ปลดล็อกปัญหา WebKit Status Bar Bug ด้วยการเปลี่ยนจาก `black-translucent` เป็น `default` (`web/index.html`)**:
    - **สาเหตุรากเหง้า (Root Cause)**: ใน WebKit (iOS Safari/PWA) เมื่อเปิดใช้ `<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">` คู่กับ `viewport-fit=cover` จะเกิดบั๊กที่ WebKit ชิฟต์ Container ทั้งหมดขึ้นด้านบนเท่ากับความสูงของ Status Bar (~59px) ส่งผลให้เกิดช่องว่าง Chin Gap ขนาด ~59-74px ด้านล่างสุดเสมอ
    - **การแก้ไข**: เปลี่ยนเป็น `content="default"` เพื่อให้ iOS ใช้สี `theme-color` ประสานกับ Status Bar อย่างเป็นธรรมชาติโดยไม่ทำให้หน้าจอด้านล่างหดสั้นลง
  - **2. แก้ไขปัญหา Flutter Web Engine ลบ Tag `viewport-fit=cover` ทิ้ง และ Patch `document.documentElement.clientHeight` (`web/index.html`)**:
    - **สาเหตุรากเหง้า (Root Cause)**: ตัว Flutter Web engine (`FullPageEmbeddingStrategy._applyViewportMeta`) จะสั่งลบ `<meta name="viewport">` เดิมทิ้งแล้วแทนที่ด้วยแท็กใหม่ที่ไม่มี `viewport-fit=cover` และในคลาส `FullPageDimensionsProvider` บน iOS จะวัดความสูงหน้าจอจาก `document.documentElement.clientHeight` ซึ่ง WebKit จะหักค่า Safe Area ด้านล่างออกเสมอ ทำให้ Flutter วาดภาพสั้นกว่าจอจริง
    - **การแก้ไข**:
      - ติดตั้ง `MutationObserver` ใน JavaScript เพื่อดักจับและบังคับให้ `<meta name="viewport">` มี `viewport-fit=cover` เสมอแม้ Flutter Web engine จะพยายามเขียนทับ
      - Patch Getter `document.documentElement.clientHeight` ใน JavaScript ให้รวมค่า `getSafeAreaBottom()` เข้าไปด้วย ทำให้ Flutter Web Engine คำนวณความสูงหน้าจอบน iOS ได้เต็ม 100% ครอบคลุมถึงขอบล่าง
  - **3. ปรับปรุง CSS Layout และระบบ PWA Service Worker Auto-Update (`web/index.html`)**:
    - ปรับ CSS `html` และ `body` ให้ใช้ `height: 100dvh; min-height: -webkit-fill-available;` และกำหนด `@supports (-webkit-touch-callout: none)` ขยายทั้ง `html` และ `body` ด้วย `height: calc(100% + env(safe-area-inset-bottom, 0px)) !important`
    - ติดตั้งระบบ Auto-Update ให้กับ Service Worker เพื่อตรวจจับการปล่อยเวอร์ชันใหม่บน GitHub Pages และบังคับ Reload เพื่อให้ผู้ใช้ได้รับไฟล์ล่าสุดทันทีโดยไม่ต้องล้างแคชด้วยตนเอง
    - ติดตั้ง `<div id="safe-area-detector">` เพื่อใช้วัดค่า `env(safe-area-inset-bottom)` และ `env(safe-area-inset-top)` ในหน่วยพิกเซลจริง
  - **4. สร้างระบบอ่าน Safe Area ฝั่ง Web พร้อม Fallback อัตโนมัติ (`lib/core/utils/web_safe_area_web.dart`, `lib/main.dart`, `lib/core/widgets/main_shell.dart`)**:
    - ใน `web_safe_area_web.dart`: เพิ่มระบบตรวจจับอุปกรณ์ iOS หาก DOM detector ยังอ่านค่าไม่ได้ในเสี้ยววินาทีแรก จะมี Fallback ค่ามาตรฐาน 34.0 pt สำหรับ iPhone จอยาว เพื่อไม่ให้เกิดภาวะค่า Safe Area เป็น 0
    - ใน `MaterialApp.builder`: ดึงค่า Safe Area จาก detector/fallback มาฉีดเข้า `MediaQuery` (padding และ viewPadding)
    - ใน `MainShell`: ปรับการคำนวณ `safeBottom` ให้มี Fallback ดึงค่า Web Safe Area โดยตรง ทำให้แถบ Bottom Bar แผ่พื้นหลังสีขาวเต็มจรดขอบล่าง และไอคอน/ข้อความลอยอยู่เหนือ Home Indicator สวยงาม ไม่โดนขอบล่างบัง
  - **5. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่ม Unit Test ใน `test/core/web_safe_area_test.dart`
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)
    - `flutter test`: ผ่านทั้งหมด **253/253 tests passed** (100%)

- [x] **Financial Summary Dual-Basis (Cash vs Work Period), Arrears Attribution, Duplicate Transaction & Quick Add History (14 พ.ย. 2026)**:
  - **1. ปรับปรุงหน้าสรุปภาพรวมให้รองรับ 2 มุมมอง (Dual-Basis Accounting: Cash Basis & Work Period) (`monthly_summary_screen.dart`, `transactions_dao.dart`)**:
    - **สาเหตุรากเหง้า (Root Cause)**: หน้าสรุปภาพรวมเดิมจัดกลุ่มเฉพาะรายรับตามรอบการทำงาน (`workPeriod`) ในขณะที่รายจ่ายและเงินลงทุนจัดกลุ่มตามวันที่เงินเข้า/ออกจริง (`transactionDate`) ส่งผลให้เงินตกเบิก (เช่น P4P งวด ก.ย. ที่เงินเข้าจริง 26 ต.ค.) ไม่ถูกนับในสรุปภาพรวมเดือน ต.ค. และเมื่อผู้ใช้กดเข้าไปดูรายการ Transaction หน้ารายการกรองด้วย 1/10 - 31/10 ทำให้ยอดรวมไม่ตรงกัน
    - **การแก้ไข**:
      - เพิ่มปุ่มสลับมุมมองในหน้าสรุปภาพรวม: 📅 **ตามรอบงาน (Work Period)** (ดูรายได้และเงินค้างรับของงวดเดือนนั้น) และ 💳 **เงินเข้าจริง (Cash Basis)** (คิดตามวันที่เงินเข้าบัญชีจริง ยอดตรงกับ Statement ธนาคาร และตรงกับหน้ารายการธุรกรรม 100%)
      - เมื่อแตะการ์ดรายรับหรือหมวดหมู่เพื่อดู Transaction: หากอยู่ในโหมดรอบงาน จะส่ง `initialWorkPeriod` ไปกรอง ทำให้รายการที่ตกเบิกไปรับในเดือนถัดไป (เช่น รับ 11/11/2026) จะแสดงให้เห็นอย่างถูกต้องครบถ้วน
  - **2. ระบบรักษารอบเดือนอัตโนมัติเมื่อกดรับเงิน (`transactions_dao.dart`)**:
    - **สาเหตุรากเหง้า (Root Cause)**: เมื่อผู้ใช้กดรับเงินค้างรับและลงวันที่เป็นเดือนถัดไป (เช่น 11/11/2026) หากรายการเดิมไม่ได้ระบุ `workPeriod` การเปลี่ยน `transactionDate` จะทำให้รายการหลุดออกจากงวดเดือนเดิมทันที ทำให้ยอดในเดือน ต.ค. ไม่ขึ้น
    - **การแก้ไข**: ปรับปรุง `markIncomeAsReceived` ให้รักษารอบเดือนเดิมไว้เสมอ และหากเดิมยังไม่มี `workPeriod` ระบบจะดึงรอบเดือนจากวันที่เดิมก่อนเปลี่ยนให้อัตโนมัติ ป้องกันไม่ให้รายการสูญหายจากงวดเดิม
  - **3. แสดงป้าย `[ตกเบิก (รอบ...)]` ในหน้ารายการธุรกรรม (`transaction_list_screen.dart`)**:
    - หากรายการเป็นรายได้ที่ปี/เดือนของ `transactionDate` ไม่ตรงกับ `workPeriod` จะติดป้ายกำกับสีเขียวอมฟ้า `[ตกเบิก (รอบ...)]` อย่างชัดเจน
  - **4. เพิ่มฟีเจอร์ Duplicate Transaction (ทำซ้ำธุรกรรม) (`transactions_dao.dart`, `transaction_list_screen.dart`, `edit_transaction_dialog.dart`)**:
    - ใน `TransactionsDao`: เพิ่มฟังก์ชัน `duplicateTransaction(id, newDate)` คัดลอกข้อมูลทั้งหมดสร้างเป็นรายการใหม่
    - ใน `TransactionListScreen`: เมื่อกดค้าง (Long Press) ที่รายการ จะเปิดเมนูให้เลือกว่า `แก้ไข`, `ทำซ้ำรายการ (Duplicate)`, หรือ `ลบ`
    - ใน `EditTransactionDialog`: เพิ่มปุ่มไอคอน `copy_rounded` บน AppBar ให้กดทำซ้ำรายการเป็นของวันนี้ได้ทันที
  - **5. หน้า Quick Add: เปลี่ยนปุ่ม "ทำซ้ำล่าสุด" เป็น "History" (ประวัติ 1 เดือนตามโหมด) (`quick_add_screen.dart`, `transactions_dao.dart`)**:
    - เปลี่ยนปุ่มบน AppBar เป็น **"ประวัติ" (History)**
    - เมื่อกด จะเปิด BottomSheet แสดงรายการย้อนหลัง 30 วัน **เฉพาะโหมดที่กำลังบันทึกอยู่** (รายจ่าย/รายรับ/โอนเงิน)
    - มีช่องค้นหา และเมื่อแตะรายการใด ระบบจะดึงข้อมูลทั้งหมดมากรอกลงฟอร์ม Quick Add ให้อัตโนมัติทันที
  - **6. การทดสอบและการรับรองคุณภาพ**:
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)
    - `flutter test`: ผ่านทั้งหมด **251/251 tests passed** (100%)

- [x] **Recurring Tags Hiding, Work Period Financial Summary Attribution & Accrued Income Deposit Timing (1 พ.ย. 2026)**:
  - **1. ซ่อนแท็กระบบ Recurring ทุกประเภทจากหน้าจอผู้ใช้ (`transaction_list_screen.dart`, `edit_transaction_dialog.dart`, `accrued_income_screen.dart`)**:
    - **สาเหตุรากเหง้า (Root Cause)**: เดิมตัวกรองใน `TransactionListScreen` กรองเฉพาะคำว่า `recurring_auto` ทำให้แท็กระบบอื่น ๆ เช่น `recurring_early_posted` และ `recurring_manual_confirmed` หลุดออกมาแสดงผลเป็นป้ายแท็กบนหน้าจอรายการธุรกรรม และในหน้าต่างแก้ไข/หน้าติดตามเงินค้างรับ
    - **การแก้ไข**: ปรับตัวกรองแท็กระบบให้ครอบคลุมแท็กที่ขึ้นต้นด้วย `recurring` ทั้งหมด (`!t.startsWith('recurring')`) ซ่อนแท็กระบบภายในออกจากสายตาผู้ใช้ 100% พร้อมเพิ่ม Unit Test ใน `recurring_tags_filter_test.dart`
  - **2. ปรับปรุงการสรุปภาพรวมรายรับ-จ่ายตามรอบเดือนทำงานจริง (Work Period Financial Summary Attribution) (`transactions_dao.dart`, `monthly_summary_screen.dart`, `financial_reports_service.dart`)**:
    - **สาเหตุรากเหง้า (Root Cause)**: หน้าสรุปภาพรวมรายรับ-จ่าย (`MonthlySummaryScreen`) เดิมค้นหารายการธุรกรรมตามวันที่ทำรายการ (`transactionDate`) เพียงอย่างเดียว ทำให้รายการรายได้ค้างรับที่มีรอบการทำงานเป็นเดือนก่อนหน้า (เช่น บันทึกรายการวันที่ 10/10/69 แต่เป็นรายได้ของ ก.ย. 69 `workPeriod = '2026-09'`) ถูกนำไปแสดงเป็นยอดค้างรับของเดือน ต.ค. 69 แทน และเดือน ก.ย. 69 กลับไม่มียอดค้างรับนี้
    - **การแก้ไข**:
      - เพิ่มฟังก์ชัน `TransactionsDao.getTransactionsForSummary` ที่จัดกลุ่มรายการรายได้ตามรอบการทำงาน (`workPeriod`) ให้นำไปแสดงในรอบเดือนที่ทำงานจริง (เช่น ก.ย. 69) ไม่ว่าวันที่บันทึกรายการจะบันทึกในเดือนใด
      - หากเป็นรายการค้างรับ (`isCleared == false`) ยอดจะแสดงเป็น `+ค้างรับ` ในรอบเดือนที่ทำงานจริง และไม่หลุดไปปนในเดือนอื่น
      - เพิ่ม Unit Test ใน `summary_work_period_test.dart`
  - **3. ยอดเงินเข้าบัญชีเมื่อกดรับเงินแล้วเท่านั้น (Accrued Income Deposit Timing) (`quick_add_screen.dart`, `accrued_income_screen.dart`, `transactions_dao.dart`, `account_detail_screen.dart`, `transaction_list_screen.dart`)**:
    - **สาเหตุรากเหง้า (Root Cause)**: เมื่อผู้ใช้สร้างรายการค้างรับ ระบบเดิมผูก `sourceAccountId` เข้ากับบัญชีธนาคารทันที ทำให้ในหน้ารายละเอียดบัญชีแสดงรายการนี้ในประวัติเดินบัญชี และยอดรวมเงินเข้า (`totalInflow`) นำยอดไปคำนวณเสมือนเงินเข้าบัญชีแล้ว
    - **การแก้ไข**:
      - ใน `QuickAddScreen` และ `AccruedIncomeScreen`: เมื่อสร้างรายการค้างรับ (`isCleared == false`) จะกำหนด `sourceAccountId: null` เพื่อไม่ให้ยอดเงินผูกหรือไหลเข้าบัญชีธนาคารใด ๆ จนกว่าจะได้รับเงินจริง
      - เมื่อผู้ใช้กด "ค้างรับ/ตกเบิก" ใน `QuickAddScreen`: ระบบจะตั้งค่าเริ่มต้นรอบการทำงาน (`_accruedWorkPeriod`) เป็นเดือนก่อนหน้า (N-1) ให้อัตโนมัติ
      - ใน `TransactionsDao`: ปรับปรุง `watchTransactionsForAccount` และ `searchTransactions` สำหรับบัญชี ให้กรองเฉพาะรายการที่ได้รับเงินแล้ว (`t.isCleared == true`) รายการค้างรับจะไม่แสดงในประวัติเดินบัญชีของธนาคาร
      - ใน `AccountDetailScreen`: ปรับการคำนวณ `totalInflow` ให้คิดเฉพาะรายการที่เคลียร์แล้ว (`t.isCleared == true`)
      - ใน `TransactionListScreen`: เพิ่มปุ่มกด **"กดรับเงิน"** บนการ์ดธุรกรรมที่มีสถานะค้างรับโดยตรง เพื่อให้ผู้ใช้สามารถแตะเพื่อเลือกบัญชีที่เงินเข้าจริงและวันที่ได้รับเงินได้อย่างสะดวกรวดเร็ว
      - ใน `FinancialReportsService`: ยืนยันการคิดภาษีเงินได้บุคคลธรรมดาตาม **เกณฑ์เงินสด (Cash Basis)** โดยคิดเฉพาะรายได้ที่ได้รับจริงแล้ว (`tx.isCleared == true`) ถูกต้องตามกฎหมายสรรพากรไทย 100%
      - เพิ่ม Unit Test ใน `accrued_account_deposit_test.dart`
  - **4. การทดสอบและการรับรองคุณภาพ**:
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)
    - `flutter test`: ผ่านทั้งหมด 100%

- [x] **Transaction Deduplication User Protection, Asset Portfolio Cloud Sync, Portfolio Filter Independence & App Tour Removal (24 ต.ค. 2026)**:
  - **1. คุ้มครองรายการธุรกรรมทั่วไป ไม่ให้ถูกลบเมื่อชื่อ/ยอดเงิน/วันที่เหมือนกัน (`transactions_dao.dart`)**:
    - **สาเหตุรากเหง้า (Root Cause)**: ฟังก์ชัน `deduplicateTransactions` เดิมสร้าง Signature จากวันที่, ยอดเงิน, และโน้ต แล้วกวาดล้างรายการที่มี Signature ตรงกันทั้งหมดโดยไม่แยกว่าเป็นรายการที่ผู้ใช้บันทึกเอง ส่งผลให้การบันทึกรายการที่ชื่อและราคาเท่ากันในวันเดียวกัน (เช่น ซื้อกาแฟ 60 บาท 2 ครั้ง) ถูกระบบลบรายการที่ 2 ทิ้งอัตโนมัติระหว่าง Sync
    - **การแก้ไข**: ปรับปรุง `deduplicateTransactions` ให้ทำงานเฉพาะกับรายการที่เป็น Auto-post จาก Recurring (`recurring_auto`) เท่านั้น คุ้มครองรายการที่ผู้ใช้บันทึกเองทุกรายการห้ามลบเด็ดขาด พร้อมเพิ่ม Unit Test ใน `recurring_dao_idempotency_test.dart`
  - **2. แก้ไขปัญหาสินทรัพย์จัดเข้าพอร์ตแล้วเด้งกลับเป็น "ทั่วไป (ไม่มีพอร์ต)" (`sync_service.dart`, `supabase_schema.sql`)**:
    - **สาเหตุรากเหง้า (Root Cause)**: ในระบบ Sync เดิม ฟังก์ชัน `_syncAssets` ไม่ได้ส่งฟิลด์ `portfolio_id` ขึ้น Supabase และเมื่อดึงข้อมูลลงมา Drift ได้เขียนทับข้อมูลในเครื่องด้วยค่าว่าง (`null`) ทำให้พอร์ตของสินทรัพย์หลุดออกอัตโนมัติทุกครั้งที่เกิด Auto-sync อีกทั้งตาราง `investment_portfolios` ยังไม่มีการซิงค์
    - **การแก้ไข**:
      - ใน `SyncService`: ส่ง `portfolio_id` ขึ้น Supabase พร้อมระบบ Fallback และในขั้นตอน Pull ให้รักษาค่า `portfolio_id` ในเครื่องเดิมไว้เสมอ ไม่ทับด้วย `null`
      - เพิ่มฟังก์ชัน `_syncInvestmentPortfolios` (Push / Pull) เพื่อซิงค์ตารางพอร์ตการลงทุนอย่างสมบูรณ์
      - อัปเดต `supabase_schema.sql` ให้เพิ่มคอลัมน์ `portfolio_id` ในตาราง `assets` และเพิ่มตาราง `investment_portfolios` พร้อม Indexes และ RLS Policies
  - **3. ปรับระบบ Chip Filter การลงทุนให้เป็นอิสระและรีเซ็ตทุกครั้งที่สลับโหมด (`portfolio_screen.dart`)**:
    - **สาเหตุรากเหง้า (Root Cause)**: เมื่อผู้ใช้สลับระหว่างโหมด "ประเภทสินทรัพย์" และ "พอร์ต" ตัวกรองเดิมไม่ได้ถูกรีเซ็ตกลับเป็นค่าเริ่มต้น และ Logic การคำนวณนำทั้งสองตัวแปรมากรองซ้อนกัน ทำให้เกิดสภาวะฟิลเตอร์ทับซ้อนสองระบบ
    - **การแก้ไข**:
      - เมื่อผู้ใช้แตะปุ่มสลับโหมด จะรีเซ็ตค่าตัวกรองทั้งคู่เป็น `_selectedCategoryFilter = 'all'` และ `_selectedPortfolioFilter = null` ("ทั้งหมด" / "ทุกพอร์ต") ทันที
      - ปรับ Logic ของ `filteredHoldings` และ `filteredUninvestedAssets` ให้กรองตามโหมดที่กำลังเปิดใช้งานอยู่เท่านั้น ไม่นำเงื่อนไขของอีกโหมดมาตัดข้อมูลซ้ำซ้อน
      - อัปเดตการแสดงผลหัวการ์ดสรุปมูลค่าพอร์ตให้ตรงตามโหมดและชื่อพอร์ตที่เลือก
  - **4. นำคู่มือแนะนำการใช้งาน (App Tour) ออก (`settings_screen.dart`, `main_shell.dart`)**:
    - นำเมนู "คู่มือแนะนำการใช้งาน (App Tour)" ออกจากหน้าการตั้งค่า (`SettingsScreen`)
    - นำการเรียกแสดงป๊อปอัป Onboarding Tutorial อัตโนมัติออกจาก `MainShell`
    - ทำความสะอาด Unused Imports ให้โค้ดสะอาดและกระชับ
  - **5. การทดสอบและการรับรองคุณภาพ**:
    - `flutter test`: ผ่านทั้งหมด **241/241 tests passed** (100%)
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)
  - **1. แก้ไขปัญหากำหนดพอร์ตแล้วเด้งกลับเป็น "ทั่วไป (ไม่มีพอร์ต)" (`asset_form_dialog.dart`)**:
    - **สาเหตุรากเหง้า (Root Cause)**: ใน `AssetFormDialog` มีการใช้ `FutureBuilder` โหลดรายชื่อพอร์ตและบัญชีในฟังก์ชัน `build()` โดยตรง ในเฟรมแรกที่เปิดหน้าต่าง รายชื่อพอร์ตยังโหลดไม่เสร็จ (`snapshot.data == null`) ตัว Dropdown จึงมีเฉพาะค่า `null` ("ไม่จัดเข้าพอร์ต (ทั่วไป)") เมื่อค่า `_selectedPortfolioId` (ID ของ Growth) ไม่อยู่ในรายการ ณ ขณะนั้น Flutter จึงรีเซ็ตค่ากลับเป็น `null` อัตโนมัติ และเมื่อผู้ใช้กดบันทึกหรือเปิดหน้าแก้ไขขึ้นมาดูอีกที ค่าจึงถูกทับกลายเป็น "ทั่วไป"
    - **การแก้ไข**:
      - เปลี่ยนการโหลด `_accounts` และ `_portfolios` ให้โหลดเสร็จสมบูรณ์ตั้งแต่ `initState` ผ่านฟังก์ชัน `_loadInitialData()` ก่อนเรนเดอร์ตัวเลือก พร้อมแสดง Loading Indicator ชั่วขณะ
      - ปรับตัวเลือก Dropdown ของทั้งบัญชีและพอร์ตให้ผูกกับค่า `initialValue:` ที่มีข้อมูลครบถ้วนตั้งแต่เฟรมแรก ป้องกันการหลุดเป็นค่าว่าง 100%
      - เพิ่มพารามิเตอร์ `initialPortfolioId` ใน `AssetFormDialog` และ `AssetFormDialog.show()` เพื่อให้เมื่อผู้ใช้เปิดฟอร์มจากหน้าพอร์ตใด จะเลือกพอร์ตนั้นเป็นค่าเริ่มต้นทันที
  - **2. ปรับปรุงการแสดงผลสินทรัพย์รอเข้าซื้อและการกรองตามพอร์ต (`portfolio_screen.dart`)**:
    - เพิ่มการคำนวณ `filteredUninvestedAssets` ให้กรองตามพอร์ต (`_selectedPortfolioFilter`) และหมวดหมู่สินทรัพย์ที่ผู้ใช้กำลังเลือกดูอยู่
    - เพิ่มป้ายชื่อพอร์ต (Badge เช่น `[📁 Growth]`) บนการ์ดสินทรัพย์รอเข้าซื้อ เพื่อให้มองเห็นชัดเจนในทุกมุมมอง
    - ปรับปรุงข้อความเมื่อยังไม่มีรายการถือครองในพอร์ตว่า "(มีสินทรัพย์รอเข้าซื้อด้านล่าง)" เพื่อไม่ให้ผู้ใช้สับสน
    - แก้ไขปุ่มเพิ่มสินทรัพย์ใน Empty State ให้เรียก `_refreshData()` และส่ง `initialPortfolioId: _selectedPortfolioFilter`
  - **3. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่ม Unit Test ใน `test/features/investments_dao_test.dart` เพื่อทดสอบการบันทึกสินทรัพย์พร้อมจัดเข้าพอร์ต Growth, การดึงข้อมูล Uninvested Assets พร้อมพอร์ตที่สังกัด, การย้ายพอร์ต และการยกเลิกพอร์ต
    - `flutter test`: ผ่านทั้งหมด **240/240 tests passed** (100%)
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)

- [x] **Category Color & Order Preservation, Master Download Safe WAL Checkpoint, PWA Recurring Overdue Fix & Reactive Auto-Sync (16 ต.ค. 2026)**:
  - **1. แก้ปัญหาสีหมวดหมู่ (Category Color Customization Retention)**:
    - **สาเหตุรากเหง้า**: `CategoriesDao.getActiveCategories()` เรียก `ensureEssentialTaxCategories()` ทุกครั้ง ซึ่งภายในไปเรียก `updateDefaultCategoryColors()` ซ้ำทุกครั้ง โดยเขียนทับสีของหมวดหมู่ระบบกลับเป็นค่าสีเริ่มต้น (Hardcoded Palette) เสมอ ทำให้แม้ผู้ใช้จะเลือกสีใหม่และกดบันทึกแล้ว สีก็จะถูกทับกลับทันที
    - **การแก้ไข**:
      - ตัดการเรียก `updateDefaultCategoryColors()` ออกจาก `ensureEssentialTaxCategories()`
      - ปรับเงื่อนไขใน `updateDefaultCategoryColors()` ให้ทำงานเฉพาะแถวที่สียังเป็น null หรือว่างเปล่า (`color.isNull() | color.equals('')`) เท่านั้น จะไม่ทับสีที่ผู้ใช้กำหนดเองเด็ดขาด
      - ใน `CategoryFormDialog` เพิ่มการอัปเดต `syncVersion: Value(existing.syncVersion + 1)` เพื่อให้การแก้ไขสีถูกซิงก์ขึ้นคลาวด์อย่างสมบูรณ์
  - **2. แก้ปัญหาการเรียงลำดับหมวดหมู่ (Category Ordering Preservation)**:
    - **สาเหตุรากเหง้า**: เดิมใน `CategoriesDao.getActiveCategories` และ `watchActiveCategories` มีการเรียงลำดับด้วย `c.nameTh` เป็น Tie-breaker ทำให้เมื่อหมวดหมู่ที่ Restore มามี `sort_order` เป็น 0 เท่ากันทั้งหมด หมวดหมู่จะถูกจับเรียงตามตัวอักษรไทย ก-ฮ ทันที ส่งผลให้หมวดหมู่สำคัญอย่าง "อาหารและเครื่องดื่ม" กระเด็นตกไปอยู่ท้ายสุด
    - **การแก้ไข**:
      - ปรับการเรียงลำดับในฐานข้อมูลเป็น `c.sortOrder`, ตามด้วย `c.createdAt`, และ `c.id` ไม่เรียงตามตัวอักษรไทย
      - ใน `BackupRestoreService` เมื่อ Restore ข้อมูลหมวดหมู่และพบว่า `sort_order` เป็น 0 หรือ null ทั้งหมด จะทำการกำหนดตัวเลข `sort_order` เป็น 0, 1, 2, ... เรียงตามลำดับแถวเดิมในไฟล์สำรองให้อัตโนมัติ ทำให้หมวดหมู่เรียงตรงตามไฟล์แบ็กอัปเป๊ะ 100%
  - **3. แก้ปัญหา Master Download บน Android (`backup_restore_service.dart`)**:
    - **สาเหตุรากเหง้า**: หลังจาก Live Data Injection นำข้อมูลลง Drift Database สำเร็จ โค้ดเดิมยังพยายามไปเขียนทับไฟล์ดิบ `.sqlite` และสั่งลบไฟล์ `-wal` และ `-shm` ในขณะที่ SQLite Connection ของ Drift ในแอปยังเปิดค้างอยู่ ส่งผลให้เกิดข้อผิดพลาด I/O / Database Locked บน Android
    - **การแก้ไข**:
      - เมื่อ Live Data Injection เข้าสู่ Drift สำเร็จภายใน Transaction แล้ว จะทำการ Flush ข้อมูลทุกหน้าลงดิสก์อย่างปลอดภัยด้วย `PRAGMA wal_checkpoint(TRUNCATE);` โดยไม่ไปลบไฟล์ `-wal` หรือ `-shm` ที่ Connection ถืออยู่ ทำให้การดาวน์โหลด Master Snapshot สำเร็จราบรื่น 100%
  - **4. แก้ปัญหา PWA แจ้งเตือน Recurring เกินกำหนดผิดปกติ (PWA Recurring Ghost Due Fix)**:
    - **สาเหตุรากเหง้า**:
      - ฟังก์ชัน `calculateDueDates` ข้ามการเพิ่มวันเมื่อ `isSameLocalDate(lastPostedDate, current)` เป็นจริง ทำให้เมื่อ `dueDates` ว่างเปล่า `processDueRules` ไม่ได้คำนวณและเลื่อน `nextRunDate` ไปยังรอบถัดไป ส่งผลให้ `nextRunDate` ค้างอยู่ที่วันที่เดิมในอดีต (เช่น 10 ต.ค. และ 15 ต.ค.) จึงแสดงเป็น Overdue หลายวันบน PWA
      - ฟังก์ชัน `getUpcoming30Days` คำนวณวันล่วงหน้าโดยไม่ได้ตรวจสอบว่ารายการในรอบนั้นมี Transaction ถูกบันทึกล่วงหน้าไปแล้วหรือไม่ ทำให้รายการที่จ่ายล่วงหน้าแล้ว (เช่น ค่า ER Intern) ยังคงแสดงเตือนค้าง
    - **การแก้ไข**:
      - พัฒนา `isOccurrenceAlreadyPosted` ใน `RecurringTransactionsDao` เพื่อตรวจสอบการบันทึกรายการในรอบนั้นๆ อย่างแม่นยำ
      - ใน `processDueRules`: หากรอบนั้นถูกบันทึกไปแล้ว ให้คำนวณและเลื่อน `nextRunDate` ไปยังรอบถัดไปทันที
      - ใน `repairErroneousAutoPostsAndAlignDates`: จัดการรอบที่ค้างและโพสต์แล้วให้เลื่อนวันทันที
      - ใน `getUpcoming30Days`: กรองรายการที่บันทึกแล้วออกจากการแจ้งเตือนล่วงหน้า ทำให้ป้ายเตือนกระดิ่งไม่แสดงรายการที่จัดการไปแล้ว
  - **5. พัฒนาระบบ Reactive Auto-Sync เชื่อมต่อ Android และ PWA อัตโนมัติ (`sync_service.dart`, `main_shell.dart`)**:
    - **Debounced Local Auto-Sync**: ดักฟัง `_db.tableUpdates()` ของ Drift เมื่อผู้ใช้มีการเพิ่ม/แก้ไข/ลบรายการในตารางสำคัญ (transactions, categories, accounts, recurring_rules ฯลฯ) ระบบจะหน่วงเวลา 3 วินาที (Debounce) แล้วสั่ง Quick Startup Sync ส่งข้อมูลขึ้น Supabase อัตโนมัติ ป้องกันการยิง Request ถี่เกินไป
    - **Loopback Guard**: ป้องกันไม่ให้การเขียนข้อมูลจากคลาวด์ลง SQLite ย้อนกลับมาทริกเกอร์ Auto-sync ด้วยแฟล็ก `_isPerformingSync` และระยะ Cooldown 2 วินาที
    - **Periodic Background Sync**: ทำงานเบื้องหลังทุก 2 นาทีเพื่อดึงการเปลี่ยนแปลงใหม่จากคลาวด์เงียบๆ ขณะที่ผู้ใช้เปิดแอปค้างไว้
    - **App Resume Sync**: เมื่อผู้ใช้สลับหน้าจอกลับมาเปิดแอป (`AppLifecycleState.resumed`) ระบบจะตรวจสอบและดึงข้อมูลอัปเดตล่าสุดจากคลาวด์ทันที (Throttle 45 วินาที)
    - **Instant UI Refresh**: เชื่อมต่อ `onSyncCompleted` เข้ากับ `transactionsVersionProvider.notifier.state++` ทำให้หน้าจอหลัก, หน้าจอบัญชี, บัตรเครดิต, และสรุปผล รีโหลดข้อมูลใหม่จาก SQLite ทันทีโดยไม่ต้องสลับหน้าจอหรือรีสตาร์ตแอป
  - **6. การทดสอบและรับรองคุณภาพ**:
    - เพิ่ม Unit Tests ใน `test/features/category_order_and_color_test.dart` และ `test/features/recurring_dao_idempotency_test.dart`
    - รัน `flutter test` ผ่านทั้งหมด **239/239 tests passed** (100%)
    - รัน `flutter analyze`: **0 errors, 0 warnings** (No issues found)

- [x] **Recurring Transactions Duplication Purge, Cloud Sync Alignment & True Schedule Restoration (15 ต.ค. 2026)**:
  - **1. วิเคราะห์สาเหตุรากเหง้าของรายการซ้ำสองชุดและการรันพร้อมกันในวันที่ 15 (Root Cause)**:
    - **สาเหตุที่ 1 (Startup Race Condition)**: เมื่อผู้ใช้ลบแอปแล้วติดตั้งใหม่ เมื่อเปิดแอป `main_shell.dart` เรียก `processDueRules()` ก่อนที่ข้อมูลธุรกรรมจะถูกดึงลงมาจาก Supabase ทำให้ SQLite ในเครื่องที่ว่างเปล่าเข้าใจว่ายังไม่มีรายการ จึงสร้างธุรกรรมซ้ำขึ้นมาอีกชุด เมื่อ Cloud Sync ดึงรายการเก่ากลับมา จึงกลายเป็น 2 ชุด (Duplicate)
    - **สาเหตุที่ 2 (Cloud Retention of Duplicates)**: ฟังก์ชัน `deduplicateTransactions` เดิมสั่งลบเฉพาะในเครื่อง (`delete(transactions)`) แต่ไม่ได้สั่งลบแถวซ้ำบน Supabase (`supabase.from('transactions').delete()`) ทำให้เมื่อล็อกอินหรือดึงข้อมูลใหม่ รายการที่ซ้ำบนคลาวด์จะถูกดึงกลับมาเสมอ
    - **สาเหตุที่ 3 (Timezone Mismatch in Signature)**: `dateKey` ในการตรวจจับความซ้ำซ้อนใช้เวลา UTC (`tx.transactionDate`) ทำให้รายการเวลาเที่ยงคืนวันที่ 15 ในไทย (UTC+7 ซึ่งตรงกับ 17:00 วันที่ 14 ของ UTC) มีคีย์วันที่เป็น 2026-10-14 ไม่ตรงกับรายการในเครื่องที่เป็น 2026-10-15
    - **สาเหตุที่ 4 (Supabase Schema Missing Column `day_of_month`)**: ตาราง `recurring_rules` บน Supabase ไม่มีคอลัมน์ `day_of_month` หรือส่งค่ามาเป็น `null` ทำให้เมื่อดึงกฎลงมา กฎทั้งหมดสูญเสียรอบวันจริง และ `RecurringEngine.getUpcomingRunDate` จึงสำรองด้วยวันที่ปัจจุบัน (วันที่ 15) ส่งผลให้ทุกกฎตื่นขึ้นมาสร้างธุรกรรมพร้อมกันทั้งหมด
  - **2. การแก้ไขระบบตรวจจับความซ้ำซ้อนและการซิงก์คลาวด์ (`transactions_dao.dart`, `sync_service.dart`)**:
    - ใน `TransactionsDao.deduplicateTransactions()`:
      - ปรับ `dateKey` ให้ใช้ `.toLocal()` ตัดปัญหาความต่างของเขตเวลา UTC vs UTC+7
      - ลอกแท็กระบบ (`[work_period:...]`, `[dom:...]`, `'สร้างอัตโนมัติจากกฎ:'`) ออกจากข้อความก่อนเปรียบเทียบ Signature
      - เพิ่ม Secondary Signature สำหรับรายการ Recurring อัตโนมัติ: `dateKey | amountThbSatang | transactionType | sourceAccountId | recurring_auto`
      - ส่งคืนรายชื่อ Transaction IDs ที่ถูกลบ เพื่อให้ `SyncService` ส่งคำสั่งลบถาวรขึ้นไปยัง Supabase ด้วย
    - ใน `SyncService`:
      - นำ `repairErroneousAutoPostsAndAlignDates()` และ `deduplicateTransactions()` มารันหลังขั้นตอนที่ 10 (`_syncTransactions`) เสมอ
      - ลบรายการซ้ำและอัปเดต Soft-delete รายการที่ผิดพลาดบน Supabase ด้วย chunk batch
      - บันทึกและดึงข้อมูล `[dom:X]` แนบไว้ในฟิลด์ `note` ของกฎ เพื่อรักษาข้อมูลวันของเดือนไว้เสมอ แม้สกีมาบน Supabase จะไม่มีคอลัมน์ `day_of_month`
  - **3. กู้คืนรอบวันจริงของทุกกฎและการคืนยอดเงินอัตโนมัติ (`recurring_transactions_dao.dart`)**:
    - พัฒนาระบบค้นหารอบวันแท้จริง (`dayOfMonth`) อัตโนมัติ:
      1. ตรวจสอบแท็ก `[dom:X]` ในฟิลด์ `note` ของกฎ
      2. หากไม่มี ให้ค้นหาย้อนหลังในประวัติธุรกรรมจริงก่อนวันที่ 15 ต.ค. 2026 (Ledger History) ด้วยการจับคู่คำค้นหาแบบสองทิศทาง (Bidirectional) และคำสำคัญ (Tokens)
      3. หากเป็นเครื่องติดตั้งใหม่ที่ไม่มีประวัติเก่า ใช้ Domain Fallback สำหรับบิลและเงินเดือนมาตรฐาน (AIS -> วันที่ 8, กบข./เงินเดือน -> วันที่ 26, ค่าไฟ -> วันที่ 30, P4P/พตส -> วันที่ 20, ค่าเช่า -> วันที่ 23)
    - บันทึก `[dom:X]` คืนลงใน `note` และ `dayOfMonth` ของกฎในเครื่อง และสั่ง Push ซิงก์ขึ้นไปเก็บถาวรบน Supabase
    - ป้องกัน `processDueRules()` ไม่ให้สร้างซ้ำในเดือนเดียวกันสำหรับกฎรายเดือน (Monthly Idempotency Guard)
    - Soft-delete รายการที่ถูกสร้างผิดพลาดในวันที่ 15 ต.ค. ออกทั้งหมด และส่งสถานะไปลบ/อัปเดตบน Supabase
    - ยอดเงินงบประมาณ Master Budget คืนสู่สภาวะถูกต้องแท้จริง (จาก ฿0.00 กลายเป็นเหลือ ฿8,009.45 / 40%)
    - ตัวเลขป้ายกระดิ่งแจ้งเตือนลดลงจาก 10 รายการ เหลือเพียง 3 รายการแท้จริงที่เกิดขึ้นแล้วในเดือนนี้ (Spotify วันที่ 3, Netflix วันที่ 3, Coway วันที่ 5) และแสดงรายการที่กำลังจะมาถึงใน 7 วันข้างหน้าอย่างถูกต้อง (P4P 20 ต.ค., พตส. 20 ต.ค., ค่า ER Intern 21 ต.ค.)
  - **4. การทดสอบและการรับรองคุณภาพ (Unit Tests & Static Analysis)**:
    - เพิ่มการทดสอบครอบคลุมใน `test/features/recurring_repair_test.dart` (4 tests) และ `test/features/recurring_dao_idempotency_test.dart`
    - รัน `flutter test` ผ่านทั้งหมด **235/235 tests passed** (100%)
    - รัน `flutter analyze`: **0 errors, 0 warnings** (No issues found)
  - **5. Build และติดตั้งลงบนเครื่องจริง OPPO Find X9 (`3B15AF017PW00000`)**:
    - สร้าง Release APK (`myfinance-release.apk`) ขนาด 45.7MB
    - ติดตั้งผ่าน ADB และทดสอบบนหน้าจอจริงผ่านภาพถ่าย Screencap: ตัวเลขแจ้งเตือนเป็น 3, ยอดคงเหลือ ฿8,009.45, รายการซ้ำหมดสิ้น 100%

- [x] **Android APK Deep Link Fix, Backup .db Picker Fix & Colorful Non-Glowing Circular Icon Badges (15 ต.ค. 2026)**:
  - **1. แก้ไขปัญหา Android APK Login เด้งไปเข้า WebApp (`AndroidManifest.xml`, `auth_service.dart`)**:
    - **สาเหตุรากเหง้า (Root Cause)**: ใน `AndroidManifest.xml` ขาด `<intent-filter>` สำหรับรับ URL Scheme (`io.supabase.myfinance` และ `com.myfinance.myfinance`) ทำให้เมื่อยืนยันตัวตน Google OAuth บนเบราว์เซอร์เสร็จแล้ว ระบบ Android ไม่รู้ว่าต้องส่งผู้ใช้กลับมาเปิดแอปไหน และเซิร์ฟเวอร์ Supabase จึงเด้งไปเปิด Site URL ของ WebApp แทน
    - **การแก้ไข**:
      - เพิ่ม Intent Filter สำหรับ Deep Link Callback `io.supabase.myfinance://login-callback` และ `com.myfinance.myfinance://login-callback` ใน `AndroidManifest.xml` ภายใต้ MainActivity
      - ปรับปรุง `AuthService.signInWithGoogle`: บน Mobile ให้ใช้ `LaunchMode.externalApplication` เพื่อให้เบราว์เซอร์ส่ง Intent กลับมายังแอปของระบบปฏิบัติการได้อย่างถูกต้อง แม่นยำ
      - เพิ่มสิทธิ์ `READ_EXTERNAL_STORAGE` พร้อม `maxSdkVersion="32"` และเปิด `requestLegacyExternalStorage="true"` ใน `AndroidManifest.xml`
  - **2. แก้ไขปัญหาการเลือก/อัปโหลดไฟล์สำรอง (Backup Restore) บน Android (`backup_restore_screen.dart`)**:
    - **สาเหตุรากเหง้า (Root Cause)**: Android OS ไม่มีระบบจับคู่ MIME type อย่างเป็นทางการให้กับไฟล์นามสกุล `.db` หรือ `.sqlite` เมื่อโค้ดเดิมใช้ `FileType.custom` พร้อม `allowedExtensions: ['db', 'sqlite', 'txt']` ระบบ Storage Access Framework (SAF) ของ Android จึงทำการ "Gray out (ทำเป็นสีเทาและบล็อกไม่ให้แตะ)" ไฟล์ `.db` ทั้งหมด
    - **การแก้ไข**:
      - ปรับ `FilePicker.platform.pickFiles` บน Mobile/Android ให้ใช้ `FileType.any` ทำให้ระบบเปิดให้ผู้ใช้สามารถแตะเลือกไฟล์สำรอง `.db` ได้อย่างราบรื่น ไม่ติดบล็อกสีเทา
      - ย้ายการตรวจสอบความถูกต้องของไฟล์มาอยู่ที่โค้ดระดับแอป โดยตรวจสอบทั้งนามสกุลและ Magic Header ของฐานข้อมูลจริง (`SQLite format 3` หรือไฟล์สำรองที่เข้ารหัสด้วย AES-256) ป้องกันการนำเข้าไฟล์ที่ไม่ถูกต้อง
  - **3. ปรับปรุงไอคอนหมวดหมู่เป็นทรงกลม Colorful แบบไม่เรืองแสงตามภาพต้นแบบ (`category_color_helper.dart`)**:
    - **ดีไซน์ Flat Solid Circle ไร้เงาเรืองแสง (`CategoryColorHelper.buildCategoryCircleBadge`)**:
      - เปลี่ยนรูปทรงจาก Squircle เป็นวงกลมเรียบสมบูรณ์ (`BoxShape.circle`)
      - ใช้แผ่นวงกลมสีสดใสเต็มวง (Solid Vibrant Color) ตามชุดสี Curated Palette 16 หมวดหมู่หลัก
      - **ถอดเงาเรืองแสง (Glow Drop Shadow) ออก 100% (`boxShadow: null`)** สบายตา ไม่แสบตา และไม่รบกวนสายตา
      - ตัวสัญลักษณ์ไอคอนด้านในเป็นสีขาวคมชัด (หรือสีเข้มคมชัดกรณีพื้นหลังสีเหลืองสว่าง) ด้วยการคำนวณ Luminance คอนทราสต์ตัดกันชัดเจน 100%
      - คงเมธอดเดิม `buildCategorySquircleBadge` ไว้เป็น Alias ส่งต่อไปยัง `buildCategoryCircleBadge` ทำให้อัปเดตครอบคลุมทุกจุดในแอปแบบ 100% ทันที (Home, Budget, Categories, Quick Add, Transactions, Monthly Summary ฯลฯ)
  - **4. อัปเดตไฟล์ติดตั้ง Android Release APK สำหรับ OPPO Find X9 (`myfinance-release.apk`)**:
    - รันคำสั่ง `flutter build apk --release` ผ่าน Gradle สำเร็จสมบูรณ์ ได้ไฟล์ติดตั้งเวอร์ชันล่าสุดขนาด 45.6MB อยู่ที่รูทของโปรเจกต์ (`c:\Projects\myfinance\myfinance-release.apk`)
  - **5. การทดสอบและการรับรองคุณภาพ**:
    - อัปเดต Widget Test ใน `test/core/category_color_helper_test.dart` ตรวจสอบ `BoxShape.circle` และ `boxShadow == null`
    - `flutter test`: ผ่านทั้งหมด **229/229 tests passed** (100%)
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)

- [x] **Full Multi-Color Category Icons Overhaul & Database Auto-Update (13 ต.ค. 2026)**:
  - **1. ยกเลิกไอคอนสีเดี่ยว (Monocolor) และอัปเดตระบบไอคอนเป็นหลากสีสันสดใสตามภาพต้นแบบ**:
    - **ดีไซน์ Squircle Card Badge พร้อมเงาเรืองแสงนุ่มนวล (`CategoryColorHelper.buildCategorySquircleBadge`)**:
      - เปลี่ยนพื้นหลังเป็น Card Tile สีขาวสะอาด (ในโหมดสว่าง) หรือการ์ดเข้มโมเดิร์น (ในโหมดมืด)
      - ใส่เงาเรืองแสงละมุนแบบ Soft Ambient Drop Shadow (`BoxShadow` สีตามเฉดของแต่ละหมวดหมู่) และเส้นขอบละมุนรอบปุ่ม
      - ใส่ตัวสัญลักษณ์ไอคอนหมวดหมู่สีสดเต็มอิ่ม (Full Saturation) ตัดกับพื้นผิวการ์ด ชัดเจน 100% สวยงามทั้งธีม VAULT และ LUMI
    - **ชุดเฉดสี 16 หมวดหมู่หลัก (Curated Multi-Color Palette)**:
      - อาหารและเครื่องดื่ม: ส้มคอรัลอบอุ่น (`#FF6B6B`)
      - ที่อยู่อาศัย & ธุรกิจ: ส้มอำพัน (`#FF9F43`)
      - การลงทุน & ดอกเบี้ย/เงินปันผล: เหลืองทอง (`#FECA57`)
      - เงินเดือน & ประกันชีวิต: เขียวมรกตมิ้นต์ (`#10AC84`)
      - รับจ้าง / ค่าอยู่เวร: เขียวหยกสว่าง (`#1DD1A1`)
      - สาธารณูปโภค / ค่าน้ำค่าไฟ: ฟ้าเทอร์ควอยซ์สดใส (`#00D2D3`)
      - การเดินทาง & ท่องเที่ยว: น้ำเงินฟ้าสด Electric Blue (`#2E86DE`)
      - ค่าธรรมเนียม & โอนเงิน: น้ำเงินคราม Indigo Blue (`#54A0FF`)
      - บันเทิง & พักผ่อน: ม่วงสดใส Vivid Purple (`#5F27CD`)
      - ช้อปปิ้ง & เสื้อผ้า: ชมพูม่วง Violet Pink (`#9B59B6`)
      - ของขวัญ / ความงาม: ชมพูดอกกุหลาบ Rose Pink (`#FF6B8B`)
      - สุขภาพ & ยา: แดงกุหลาบ Crimson Rose (`#EE5253`)
      - ยูซุ / สัตว์เลี้ยง: น้ำตาลโกโก้อบอุ่น Warm Cocoa (`#A0522D`)
      - การศึกษา: กรมท่าน้ำทะเล Slate Navy (`#34495E`)
      - กองทุน กบข. & ขายสินทรัพย์: เขียวฟอเรสต์ Forest Sage (`#27AE60`)
      - ค่าใช้จ่ายอื่นๆ: ม่วงมาเจนต้า Sunset Magenta (`#E056FD`)
  - **2. อัปเดตสีเริ่มต้นใน Seed Data และฐานข้อมูลเดิมอัตโนมัติ (`seed_data.dart`, `categories_dao.dart`, `app_database.dart`)**:
    - อัปเดตตารางเริ่มต้น `seed_data.dart` ให้ใช้รหัสสีหลากสีใหม่ครบทุกหมวดหมู่
    - เพิ่มฟังก์ชัน `CategoriesDao.updateDefaultCategoryColors()` และเชื่อมโยงใน `beforeOpen` ของฐานข้อมูล เพื่ออัปเกรดสีของหมวดหมู่เดิมในเครื่องผู้ใช้ทันทีเมื่อเปิดแอปโดยไม่กระทบข้อมูลธุรกรรม
  - **3. อัปเดตหน้าแสดงผลที่เคยเป็นไอคอนสีเดียวหรือรูปถุงช้อปปิ้งสีชมพูซ้ำกัน**:
    - **หน้า Home การ์ดบันทึกรายการล่าสุด (`RecentActivityCard` & `_buildRecentActivity`)**:
      - แก้ไขจุดที่เคยฮาร์ดโค้ดเป็นไอคอนถุงช้อปปิ้งสีชมพูทุกรายการ ให้ดึง `tx.categoryId` และแสดงไอคอนพร้อมเฉดสีจริงของหมวดหมู่นั้นๆ ในรูปแบบ Squircle Badge เรืองแสงอย่างถูกต้อง
    - **หน้า Budget (`budget_screen.dart`)**:
      - เปลี่ยนไอคอนสีเทาใน Dropdown เมนูเลือกหมวดหมู่ตอนสร้าง/แก้ไขงบประมาณ เป็น Squircle Badge หลากสีสันสดใส
    - **หน้าสรุปรายเดือน (`monthly_summary_screen.dart`)**:
      - เปลี่ยนไอคอนวงกลมแบนเดิมเป็น Squircle Badge สวยงามเข้าชุดกัน
  - **4. อัปเดตไฟล์ติดตั้ง Android Release APK สำหรับ OPPO Find X9 (`myfinance-release.apk`)**:
    - รันคำสั่ง `flutter build apk --release` ได้ไฟล์ติดตั้งเวอร์ชันล่าสุดขนาด 45.6MB อยู่ที่รูทของโปรเจกต์
  - **5. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่ม Unit Test และ Widget Test ใน `test/core/category_color_helper_test.dart`
    - `flutter test`: ผ่านทั้งหมด **229/229 tests passed** (100%)
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)
  - **1. ปรับปรุงหลอดงบประมาณในหน้า Home ให้เป็นดีไซน์แคปซูลมนสไตล์ตัวเลขต่อท้าย (`BudgetProgressBar`)**:
    - **ธีม LUMI (`budget_hero_card.dart`)**:
      - เปลี่ยนแถบความคืบหน้าการใช้เงินเดิมมาใช้ `BudgetProgressBar` พร้อมป้ายเปอร์เซ็นต์ต่อท้ายหลอด `[=======   ] 38%` ในแถวเดียวกัน
      - เพิ่มออปชัน `opaqueBadge` ให้ป้ายเปอร์เซ็นต์มีพื้นหลังทึบละมุน ป้องกันไม่ให้ภาพมาสคอตน้องแมวหรือพื้นหลังลวดลายการ์ดบดบังตัวเลขเปอร์เซ็นต์
      - ตัดตัวแปรที่ซ้ำซ้อน (`percentUsed`, `progressRatio`) ออก ทำให้โค้ดกระชับ คลีน และบำรุงรักษาง่าย
    - **ธีม VAULT (`vault_home_screen.dart`)**:
      - ในการ์ด Master Budget (`_buildMasterBudgetCard`): แทนที่เส้นขีดบางเดิม 6px ด้วย `BudgetProgressBar` แคปซูลมนขนาด 10px ขอบคมชัด พร้อมป้ายตัวเลขเปอร์เซ็นต์ต่อท้ายในสไตล์ Quiet Luxury
      - ใน fallback branch ของ Lumi ใน `vault_home_screen.dart`: อัปเดตมาใช้ `BudgetProgressBar` เป็นมาตรฐานเดียวกัน
  - **2. ยกระดับ `BudgetProgressBar` Component (`budget_progress_bar.dart`)**:
    - รองรับ `opaqueBadge` (Color alpha-blend กับพื้นผิวการ์ดตามสภาวะแสง) เพื่อความคมชัด 100% ในทุกระดับสายตา
    - ปรับแต่งสีพื้นรางหลอด (Track) และเส้นขอบให้สวยงาม คอนทราสต์ตัดกันลงตัวทั้งในโหมดสว่างและโหมดมืด
  - **3. อัปเดตไฟล์ติดตั้ง Android Release APK สำหรับ OPPO Find X9 (`myfinance-release.apk`)**:
    - รัน `flutter build apk --release` อัปเดตไฟล์ติดตั้งเวอร์ชันล่าสุดขนาด 45.6MB ที่ `c:\Projects\myfinance\myfinance-release.apk`
  - **4. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่ม Integration Widget Tests ใน `test/features/home_budget_bar_test.dart` ครอบคลุมการแสดงผลในธีม Lumi, Lumi Dark, และ VAULT Desktop/Mobile
    - `flutter test`: ผ่านทั้งหมด **228/228 tests passed** (100%)
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)

- [x] **Budget Bar Trailing Percentage, Vibrant Category Icons & Android Release APK (13 ต.ค. 2026)**:
  - **1. ออกแบบและพัฒนา Budget Progress Bar สไตล์ตัวเลขเปอร์เซ็นต์ต่อท้าย (`budget_progress_bar.dart`)**:
    - สร้างวิดเจ็ต `BudgetProgressBar` พร้อมดีไซน์ขอบโค้งมนแบบแคปซูล (Rounded Capsule Track)
    - แสดงป้ายเปอร์เซ็นต์ต่อท้ายหลอด (`Trailing Percentage Badge`) เด่นชัด คมชัด ไม่ล้นขอบจอ และไม่บดบังเนื้อหา
    - รองรับสถานะปกติ (เขียว), เตือนใกล้หมด (เหลืองส้ม), และเกินงบประมาณ (แดงเรืองแสง) พร้อมรองรับทั้งกรณีงบประมาณเป็น 0 และกรณีใช้เกิน 100%
    - ใช้งานในหน้าหลักงบประมาณ (`budget_screen.dart`) ทั้งการ์ดภาพรวมยอดรวม, รายการงบตามหมวดหมู่, และแท็บงบตามโปรเจกต์
  - **2. เพิ่มสีสันสดใสให้ Category Icons และระบบ Palette Color Picker (`category_color_helper.dart`, `category_form_dialog.dart`, etc.)**:
    - สร้าง `CategoryColorHelper` พร้อมชุดสีสดใส (Vibrant Curated Palette) 16 เฉดสี ทั้งสำหรับธีม VAULT และ Lumi
    - แมปสีอัตโนมัติตามชื่อหมวดหมู่ภาษาไทย/อังกฤษ และมีระบบกำหนดสีคงที่แบบ Deterministic Hash กรณีหมวดหมู่ใหม่
    - แสดงผลด้วยไอคอนกรอบ Squircle ทรงโค้งมนโมเดิร์น พร้อมเงาเรืองแสงสีละมุน (Soft Glow Effect) คอนทราสต์ชัดเจนทั้งโหมดสว่างและมืด
    - เพิ่มแผงเลือกเฉดสี 16 สีในฟอร์มสร้าง/แก้ไขหมวดหมู่ (`category_form_dialog.dart`) พร้อมกล่องพรีวิวไอคอนแบบเรียลไทม์
    - อัปเดตแสดงผลไอคอนสีสันสดใสทั่วทั้งแอป: หน้างบประมาณ (`budget_screen.dart`), หน้ารายการหมวดหมู่ (`categories_screen.dart`), ตัวเลือกหมวดหมู่ (`category_picker_sheet.dart`), หน้าบันทึกรายการด่วน (`quick_add_screen.dart`), หน้ารายการธุรกรรม (`transaction_list_screen.dart`) และหน้าแก้ไขรายการ (`edit_transaction_dialog.dart`)
  - **3. บิลด์ Android Release APK สำหรับติดตั้งบนมือถือ OPPO Find X9 (`myfinance-release.apk`)**:
    - รัน `flutter build apk --release` ผ่าน Gradle สำเร็จสมบูรณ์ ได้ไฟล์ติดตั้งขนาด 45.6MB
    - คัดลอกไฟล์มาไว้ที่โฟลเดอร์หลักของโปรเจกต์: `c:\Projects\myfinance\myfinance-release.apk` สะดวกต่อการนำไปติดตั้ง
  - **4. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่ม Unit Test และ Widget Test: `test/core/category_color_helper_test.dart` และ `test/features/budget_progress_bar_test.dart`
    - `flutter test`: ผ่านทั้งหมด **225/225 tests passed** (100%)
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)

- [x] **Recurring Auto-Post Duplication Fix & Recurring UI Typography Overhaul (9 ต.ค. 2026)**:
  - **1. แก้ไขบั๊กตัวเลขเปอร์เซ็นต์งบประมาณโดนมาสคอตบดบัง (`budget_hero_card.dart`)**:
    - ย้ายตำแหน่งตัวเลขเปอร์เซ็นต์ `$percentUsed%` จากขวาสุดมาอยู่ด้านซ้ายข้างข้อความ "ความคืบหน้าการใช้เงิน" ในรูปแบบ Badge Pill เด่นชัด
    - วางหลอด Progress Bar เต็มความกว้างด้านล่าง ทำให้ตัวเลขไม่ถูกมาสคอตตัวใหญ่ที่อยู่ครึ่งขวาของการ์ดทับบดบังอีกต่อไปบนทุกขนาดหน้าจอ
  - **2. แก้ไขปัญหาระบบ Recurring สร้างรายการซ้ำ (`recurring_transactions_dao.dart`, `sync_service.dart`)**:
    - **สาเหตุรากเหง้า (Root Cause)**: ใน `SyncService._syncRecurring`: การ Push ไปยังคลาวด์ไม่ได้ส่ง `next_run_date` และ `last_posted_date` ขึ้นไป ทำให้เมื่อ Pull กลับมา ค่าคลาวด์เป็นค่าว่าง (null) ส่งผลให้โค้ดเซ็ต `nextRunDate = DateTime.now()` และ `lastPostedDate = null` แล้วทำ `InsertMode.insertOrReplace` ทับข้อมูลในเครื่องทุกครั้งที่เปิดแอป ทำให้ `processDueRules()` คิดว่าเป็นรอบที่ต้องทำรายการใหม่เรื่อยๆ
    - **การแก้ไขใน `SyncService`**:
      - Push ข้อมูล `recurring_rules` ครบถ้วนทุกคอลัมน์ (`title`, `source_account_id`, `destination_account_id`, `next_run_date`, `last_posted_date`, `auto_post`, `interval_units` ฯลฯ)
      - ในขั้นตอน Pull: เปรียบเทียบ `updatedAt` หากข้อมูลในเครื่องใหม่กว่าหรือเท่ากันจะไม่เขียนทับ และไม่แทนที่ `nextRunDate` หรือ `lastPostedDate` ด้วยค่า null หรือวันนี้เด็ดขาด
    - **การรับประกันความปลอดภัยระดับฐานข้อมูล (Database Idempotency Check)**:
      - ใน `RecurringTransactionsDao.processDueRules()` และ `postSingleOccurrence()`: เพิ่มการตรวจสอบในตาราง `transactions` ก่อนเพิ่มรายการ หากในวันเดียวกันมีรายการของกฎนี้อยู่แล้ว (ตรงตามประเภท, จำนวนเงิน, บัญชี, และแท็ก/บันทึก) ระบบจะข้ามการสร้างรายการซ้ำและขยับ `lastPostedDate` พร้อมคำนวณ `nextRunDate` ในรอบถัดไปทันที
      - เรียก `TransactionsDao.deduplicateTransactions()` อัตโนมัติ เพื่อล้างรายการที่เคยสร้างซ้ำไว้ก่อนหน้านี้ให้เหลือเพียงรายการเดียว
  - **3. ปรับปรุง Typography และ Layout หน้า Recurring Rules (`recurring_rules_screen.dart`, `recurring_rule_dialog.dart`)**:
    - **ความคมชัดและสีตัวอักษรในโหมดกลางคืน (Dark Mode Contrast)**:
      - ปรับปรุง `_getTypeColor()`: เปลี่ยนสีตัวเลขรายจ่ายจากสีแดงมืด (`Colors.red.shade700`) เป็นสีชมพูคอรัลสว่างสดใส `Color(0xFFFF6E82)` ทำให้อ่านตัวเลขได้ชัดเจน 100% บนพื้นหลังสีเข้ม
      - รายรับใช้สีเขียวมิ้นต์ `Color(0xFF4ADE80)`, โอนเงินใช้สีฟ้าสว่าง `Color(0xFF60A5FA)`
      - ปรับสีข้อความกำกับใน Switch และ Dialog ให้อ่านง่าย สบายตา
    - **จัดโครงสร้างการ์ดใหม่ (No Text Truncation & Ample Space)**:
      - แถวที่ 1: ไอคอน + ชื่อกฎ + สวิตช์เปิดปิด + ปุ่มเมนู 3 จุด
      - แถวที่ 2: จำนวนเงินขนาด 16px คมชัด พร้อมปุ่ม "ทำรายการ" (หากถึงกำหนด)
      - แถวที่ 3: ป้าย Auto / รอยืนยัน + ข้อความความถี่, วันที่รอบถัดไป, และชื่อบัญชีเต็มความกว้าง ไม่ถูกบีบหรือตัดคำ ("รอบถัดไ...")
      - เพิ่มระยะเว้นว่างด้านล่าง `100px` ในหน้ารายการ เพื่อไม่ให้ปุ่มลอย FAB บดบังการ์ดสุดท้าย
    - **ปรับฟอร์มในไดอะล็อก (`RecurringRuleDialog`)**:
      - เรียงช่องกรอก ประเภทรายการ, จำนวนเงิน, ความถี่, ทุกๆ รอบ, บัญชี เป็นแบบเต็มความกว้าง (Full Width Stack) ป้องกันปัญหาชื่อหัวข้อโดนตัดคำบนหน้าจอมือถือ
  - **4. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่ม Unit Test ใหม่ใน `test/features/recurring_dao_idempotency_test.dart` ครอบคลุม:
      1. การรัน `processDueRules` ซ้ำในวันเดียวกันไม่สร้างรายการซ้ำ
      2. แม้ Sync จะรีเซ็ต `lastPostedDate = null` รายการธุรกรรมเดิมที่มีอยู่ก็ป้องกันการสร้างซ้ำและเลื่อนรอบไปเดือนถัดไปได้อย่างถูกต้อง
      3. `deduplicateTransactions` ล้างรายการซ้ำที่เคยเกิดขึ้นได้อย่างแม่นยำ
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)
    - `flutter test`: ผ่านทั้งหมด **216/216 tests passed** (100%)
    - คอมไพล์ Web Release อัปเดตโฟลเดอร์ `docs/` สำหรับ GitHub Pages เรียบร้อย
  - **1. ปรับปรุงความคมชัดของรางหลอดงบประมาณ (Track Contrast & Border)**:
    - ในโหมดกลางคืน (`isDark`):
      - เพิ่มเส้นขอบรางหลอดสีขาวละมุน `Border.all(color: Colors.white.withValues(alpha: 0.28), width: 1.0)` รอบหลอดงบประมาณ เพื่อให้เห็นขอบเขตทั้งหมดของหลอด 0% - 100% ได้อย่างชัดเจน
      - ปรับสีพื้นหลังรางหลอด (Unfilled track) เป็นสีม่วงเข้มโทนสว่าง `Color(0xFF382536)` เพื่อให้ตัดกับพื้นหลังการ์ดสีมืดอย่างพอดี
    - ในโหมดกลางวัน: คงสีขาวสะอาด `Colors.white.withValues(alpha: 0.9)` ตามเดิม
  - **2. ปรับขนาดหลอดและการเรืองแสง (Height & Luminous Glow)**:
    - เพิ่มความสูงของหลอดงบประมาณในโหมดกลางคืนเป็น `11` พิกเซล (จากเดิม 9) ให้อ่านง่ายและโดดเด่นสมส่วน
    - ปรับการไล่เฉดสีในโหมดกลางคืนให้สว่างขึ้น (`Color(0xFFFFC27A)` -> `Color(0xFFFF64A2)`)
    - เพิ่มเงาเรืองแสงละมุน (`BoxShadow`) สีชมพู Lumi `Color(0xFFFF5B9A).withValues(alpha: 0.45)` ให้แถบงบประมาณที่ใช้ไป
  - **3. ปรับสีตัวอักษรกำกับตามหลัก Contrast Ratio**:
    - ข้อความ "ความคืบหน้าการใช้เงิน": ในโหมดกลางคืนปรับเป็น `Color(0xFFD8C7D2)` ให้สว่าง คมชัด ไม่กลืนไปกับพื้นหลัง
    - ตัวเลขเปอร์เซ็นต์ `$percentUsed%`: ในโหมดกลางคืนปรับเป็น `Color(0xFFFF7DB0)` ให้สดใส อ่านง่าย
  - **4. ปรับปรุงใน `vault_home_screen.dart`**:
    - ปรับ `LinearProgressIndicator` ในหน้า Dashboard โหมดกลางคืนให้มีสีพื้นหลังรางและตัวเลขเปอร์เซ็นต์ที่คมชัดเช่นเดียวกัน
  - **5. การทดสอบและการรับรองคุณภาพ**:
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)
    - `flutter test`: ผ่านทั้งหมด **213/213 tests passed** (100%)

- [x] **Lumi Home Hero Mascot Dark Mode Support (9 ต.ค. 2026)**:
  - **1. นำเข้าไฟล์ภาพมาสคอต Lumi โหมดกลางคืน (Transparent PNG 500x500 พิกเซล)**:
    - คัดลอกจากโฟลเดอร์ `lumi_image/` เข้าสู่ `assets/images/`:
      - `lumi_mascot_smile_dark.png`: มาสคอตยิ้มสดใส กอดน้องแมว สำหรับโหมดกลางคืน (Twilight Bloom)
      - `lumi_mascot_warning_dark.png`: มาสคอตกังวล สงสัย ถือโทรศัพท์พร้อมเครื่องหมายเตือน สำหรับโหมดกลางคืน
      - `lumi_mascot_shock_dark.png`: มาสคอตตกใจสุดขีด ถือโทรศัพท์พร้อมเครื่องหมายตกใจ สำหรับโหมดกลางคืน
  - **2. แสดงผลรูปมาสคอตตัวใหญ่สลับตามโหมดกลางวัน/กลางคืนอัตโนมัติ (`budget_hero_card.dart`, `vault_home_screen.dart`, `settings_screen.dart`)**:
    - **`BudgetHeroCard`**: ตรวจจับ `isDark` (`Theme.of(context).brightness == Brightness.dark`) และสลับ asset path อัตโนมัติ:
      - เกินงบ: `lumi_mascot_shock_dark.png` (กลางคืน) / `lumi_mascot_shock.png` (กลางวัน)
      - เตือน (<=20%): `lumi_mascot_warning_dark.png` (กลางคืน) / `lumi_mascot_warning.png` (กลางวัน)
      - ปกติ (>20%): `lumi_mascot_smile_dark.png` (กลางคืน) / `lumi_mascot_smile.png` (กลางวัน)
    - **`vault_home_screen.dart`**: ฟังก์ชัน `_buildMasterBudgetCard` สลับ asset path ตาม `isDark` เช่นกัน
    - **`settings_screen.dart`**: ปรับรูปตัวอย่างมาสคอตใหญ่ (Default mascot preview thumbnail) และกรอบพื้นหลังให้รองรับโหมดกลางคืนอย่างสวยงาม
  - **3. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่ม Widget Tests ใน `lumi_home_dashboard_test.dart` ครอบคลุมการแสดงผลรูปภาพ Dark Mode ทั้ง 3 สถานะ (Smile, Warning, Shock)
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)
    - `flutter test`: ผ่านทั้งหมด **213/213 tests passed** (100%)

- [x] **Database Migration Idempotency & Duplicate Column Prevention (8 ต.ค. 2026)**:
  - **1. ป้องกันข้อผิดพลาด `duplicate column name: is_default` ใน SQLite (`app_database.dart`)**:
    - ปรับปรุงขั้นตอน `onUpgrade` (from < 13 และทุกเวอร์ชัน) ให้เรียกผ่าน `_safeAddColumn` และ `_safeCreateTable`
    - หากคอลัมน์หรือตารางมีอยู่แล้วในฐานข้อมูล (เช่น จากการ Sync คลาวด์, กู้คืนไฟล์สำรอง, หรือ snapshot ก่อนหน้า) จะไม่เกิดข้อผิดพลาด `SqliteException(1): duplicate column name` และระบบจะดำเนินการอัปเกรด Schema ต่อจนสำเร็จสมบูรณ์
  - **2. เพิ่ม Unit Test ตรวจสอบความปลอดภัยของการอัปเกรดฐานข้อมูล (`test/core/database_test.dart`)**:
    - เพิ่มการทดสอบกรณี `onUpgrade` จากเวอร์ชัน 12 ไป 13 ขณะที่มีคอลัมน์ `is_default` อยู่แล้วในตาราง `accounts` ยืนยันว่าทำงานสำเร็จและไม่โยน Exception
    - `flutter analyze`: **0 errors, 0 warnings**
    - `flutter test`: ผ่านทั้งหมด **210/210 tests passed** (100%)

- [x] **Lumi Home Hero Mascot Dynamic Emotion, Upsize & Behind-Bar Layering (8 ต.ค. 2026)**:
  - **1. นำเข้าไฟล์ภาพมาสคอต Lumi & น้องแมวแบบโปร่งใส (Transparent PNG)**:
    - คัดลอกจากโฟลเดอร์ `lumi_image/` เข้าสู่ `assets/images/`:
      - `lumi_mascot_smile.png`: มาสคอตยิ้มสดใส กอดน้องแมว
      - `lumi_mascot_warning.png`: มาสคอตกังวล สงสัย ถือโทรศัพท์พร้อมเครื่องหมายเตือน
      - `lumi_mascot_shock.png`: มาสคอตตกใจสุดขีด ถือโทรศัพท์พร้อมเครื่องหมายตกใจ
  - **2. แสดงผลอารมณ์มาสคอตตามสถานะงบประมาณคงเหลือเดือน (`BudgetHeroCard`, `vault_home_screen.dart`)**:
    - **Smile (`lumi_mascot_smile.png`)**: งบประมาณเดือนนั้นคงเหลือ > 20% (หรือยังไม่ได้ตั้งงบประมาณ)
    - **Warning (`lumi_mascot_warning.png`)**: งบประมาณเดือนนั้นคงเหลือ <= 20% และยังไม่เกินงบ
    - **Shock (`lumi_mascot_shock.png`)**: รายจ่ายเกินงบประมาณเดือนนั้น (ยอดคงเหลือติดลบ หรือค่าใช้จ่าย > งบที่ตั้งไว้)
    - รองรับ Custom Mascot จากเมนูตั้งค่า (Settings): หากผู้ใช้อัปโหลดรูปเอง จะแสดงรูปที่กำหนดเองก่อน
  - **3. จัดวางมาสคอตเลเยอร์หลัง Budget Progress Bar และตัดรายละเอียดที่ไม่จำเป็นออก**:
    - วางโครงสร้างเป็น `Stack`:
      - Layer หลัง: วางมาสคอตตัวใหญ่ขนาด 175×185 พิกเซล ชิดขวาล่าง ซ้อนอยู่หลังหลอด Budget Progress Bar
      - Layer หน้า: แสดงเฉพาะข้อมูลสำคัญ ได้แก่ ป้าย "✨ เงินที่ใช้ได้ในเดือนนี้", ยอดยกคงเหลือตัวใหญ่, ยอดจากงบรวม, หลอดความคืบหน้าการใช้เงินพร้อมตัวเลขเปอร์เซ็นต์แบบ Inline (เช่น 18%)
      - ตัดยอด "ใช้ไปแล้ว" ที่ซ้ำซ้อนออก และตัดปุ่มชิปเปอร์เซ็นต์เดิมออกเพื่อเปิดพื้นที่ให้มาสคอตตัวใหญ่โดดเด่นสมส่วน
  - **4. การทดสอบและการรับรองคุณภาพ**:
    - อัปเดตและเพิ่ม Widget Tests ใน `lumi_home_dashboard_test.dart` ครอบคลุมการแสดงผลรูปภาพทั้ง 3 สถานะ (Smile, Warning, Shock)
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)
    - `flutter test`: ผ่านทั้งหมด **209/209 tests passed** (100%)

- [x] **Financial Summary & Dashboard Investment Separation (8 ต.ค. 2026)**:
  - **1. แยกกิจกรรมและผลผลิตพอร์ตการลงทุนออกจากรายรับค่าครองชีพ (`monthly_summary_screen.dart`, `vault_home_screen.dart`)**:
    - **รายรับค่าครองชีพ (Living Income)**: กรองยอดเงินสดจากการขายสินทรัพย์ (`investment_sell:`) และเงินปันผล/ดอกเบี้ยรับ (`cat-inc-...0003` หรือ tag `dividend:`) ออกจากการ์ดรายรับหลัก ทำให้รายรับแสดงเฉพาะรายได้จากการทำงาน/ธุรกิจอย่างแท้จริง
    - **อัตราการออม (% Savings Rate)**: คำนวณจาก `(Living Income - Living Expense) / Living Income` สะท้อนวินัยการออมที่แท้จริง ไม่ถูกยอดขายสินทรัพย์หลักแสนหรือหลักล้านบิดเบือน
    - **การ์ดใหม่ "กิจกรรมและผลผลิตจากการลงทุน" (Investment Activities & Asset Yields Card)**:
      - **ผลผลิตจากสินทรัพย์**: แสดงยอดรวมเงินปันผลและดอกเบี้ยรับ (`assetYieldSatang`), แยกปันผลและดอกเบี้ยชัดเจน พร้อมแสดง **กำไร/ขาดทุนจากการขายที่รับรู้จริง (Realized Capital Gain/Loss)** ตามหลัก FIFO
      - **การเคลื่อนย้ายเงินทุนในพอร์ต (Capital Flow)**: แสดงเงินลงทุนเพิ่ม (ซื้อสินทรัพย์), เงินสดที่ได้คืน (ขายสินทรัพย์), และกระแสเงินสดสุทธิ (Net Capital Flow)
  - **2. เพิ่มฟังก์ชัน Query Realized Gain/Loss ตามช่วงเวลา (`investments_dao.dart`)**:
    - เพิ่ม `getRealizedGainLossForPeriod(start, end)` ดึงยอด Realized Gain/Loss, ยอดขายรวม, และต้นทุนรวมจากตาราง `investmentSales` ในช่วงเวลาใดๆ ได้อย่างแม่นยำ
  - **3. ปรับปรุงหน้า Home Dashboard (`vault_home_screen.dart`)**:
    - คำนวณ `totalLivingIncomeMonthSatang` แยกจากการขายสินทรัพย์และปันผล ส่งต่อให้การ์ด Cash Flow และกราฟ Lumi Desktop Layout อย่างถูกต้อง
  - **4. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่ม Unit Tests ใน `monthly_summary_investment_split_test.dart` ครอบคลุมการแยกรายรับ, การคำนวณ % การออม, และการ Query Realized Gain/Loss
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)
    - `flutter test`: ผ่านทั้งหมด **206/206 tests passed** (100%)

- [x] **4-Decimal Investment Price, Non-Investment Master Budget & Default Account System (8 ต.ค. 2026)**:
  - **1. ซื้อขายสินทรัพย์สามารถตั้งราคาได้ถึงทศนิยม 4 หลัก (`buy_sell_trade_dialog.dart`, `investments_dao.dart`, `portfolio_screen.dart`)**:
    - ฟอร์มซื้อขายสินทรัพย์รองรับการกรอกราคาทศนิยมสูงสุด 4 ตำแหน่ง (เช่น 35.1234 บาท/หน่วย หรือ $0.0055) พร้อมข้อความแนะนำ `helperText`
    - เพิ่มคอลัมน์และฟิลด์ `pricePerUnitOriginal` ในโครงสร้าง Lot และ `InvestmentTradeRecord` เพื่อรักษาความละเอียด 4-8 ตำแหน่งไว้ ไม่ถูกตัดทศนิยม
    - หน้า Trade History แสดงราคาต่อหน่วยตามทศนิยม 4 ตำแหน่งที่แท้จริง
  - **2. Master Budget & Expense Trend คิดเฉพาะรายจ่ายที่ไม่ใช่การลงทุน (`vault_home_screen.dart`, `lumi_desktop_layout.dart`)**:
    - แยกยอด `totalLivingExpense` (รายจ่ายเพื่อการดำรงชีพ) ออกจากยอดรวมรายจ่าย โดยกรองรายการที่มี tag `investment_buy:` หรือหมวดหมู่การลงทุน (`cat-exp-0000-4000-8000-000000000099`) ออก
    - งบประมาณคงเหลือ (`remainingBudget`) คำนวณจาก `totalBudget - totalLivingExpense` ป้องกันไม่ให้การลงทุนส่งผลให้งบประมาณติดลบหรือเตือนงบหมด
    - กราฟแนวโน้มรายจ่าย (`dailyExpenses` และ `ExpenseTrendProjectionCard`) แสดงเฉพาะรายจ่ายจริง ไม่นำเงินลงทุนมารวมในกราฟแท่งและแนวโน้ม
  - **3. ระบบตั้งบัญชีหลัก (Default Account) และแสดงเป็นชื่อแรก (`accounts_table.dart`, `accounts_dao.dart`, `accounts_screen.dart`, `quick_add_screen.dart`)**:
    - ปรับ Schema SQLite v13: เพิ่มคอลัมน์ `is_default` (boolean) ในตาราง `accounts` พร้อม Migration v12 -> v13 ปลอดภัย 100%
    - เพิ่มฟังก์ชัน `setDefaultAccount(accountId)` ใน `AccountsDao` รีเซ็ตบัญชีอื่นและตั้งบัญชีเป้าหมายเป็นบัญชีหลัก
    - ปรับ `getActiveAccounts()` และ `watchActiveAccounts()` ให้ ORDER BY `is_default DESC, created_at ASC` ทำให้บัญชีหลักปรากฏเป็นลำดับแรกเสมอใน Quick Add Account Picker
    - เพิ่มปุ่ม "ตั้งเป็นบัญชีหลัก" ใน Dialog แก้ไขบัญชี และป้าย Badge "บัญชีหลัก ⭐" ในหน้ารายการบัญชีและ Bottom Sheet
  - **4. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่ม Unit Tests ครอบคลุมทั้ง 3 ฟีเจอร์: `accounts_dao_test.dart`, `investments_dao_test.dart`, `master_budget_living_expense_test.dart`
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)
    - `flutter test`: ผ่านทั้งหมด **202/202 tests passed** (100%)

- [x] **Recurring Notification & Attention Insight Overhaul (5 ต.ค. 2026)**:
  - **1. แก้ไขปัญหารายการแจ้งเตือนเก่าไม่หายไปหลังกดติ๊กถูก / รับทราบทั้งหมด (`vault_home_screen.dart`)**:
    - ใน `_loadNotificationsData`: นำ `dismissed_recurring_notification_ids` จาก `SharedPreferences` มากรองรายการที่เคยกดรับทราบออกจากส่วน "รายการประจำที่บันทึกแล้วล่าสุด"
    - เมื่อผู้ใช้กดติ๊กถูกที่รายการเดี่ยว หรือกด "รับทราบทั้งหมด" รายการเหล่านั้นจะหายไปทันที ไม่ค้างแสดงผลอีกต่อไป
  - **2. นำปุ่ม "รับทราบแล้ว" (Mark read) มุมขวาบนออก (`vault_home_screen.dart`)**:
    - ตัดปุ่ม "รับทราบแล้ว" ที่ซ้ำซ้อนกับปุ่ม "รับทราบทั้งหมด" ออก และเปลี่ยนเป็นปุ่มปิดกากบาท (`Icons.close_rounded`) สะอาดตา
  - **3. แก้ไขแจ้งเตือนรายการที่ถึงกำหนดวันนี้ (Coway) ให้แสดงผลเตือนชัดเจน (`vault_home_screen.dart`)**:
    - ในตัวนับ badge กระดิ่งแจ้งเตือน (`unreadRecurringCount`): นำรายการ Recurring Rule ที่ถึงกำหนดวันนี้หรือเลยกำหนด (Due today / Overdue เช่น Coway) มารวมกับจำนวนรายการที่ยังไม่ได้รับทราบ ทำให้กระดิ่งแสดงตัวเลขสีแดงแจ้งเตือนอย่างถูกต้อง
    - ในกล่อง Attention Card หน้าหลัก Dashboard: เพิ่มการตรวจสอบรายการประจำที่ถึงกำหนดวันนี้ หากมีรายการที่ต้องยืนยันหรือถึงกำหนดชำระ ระบบจะแสดงข้อความแจ้งเตือนสีส้มเด่นชัด เช่น `มีรายการประจำถึงกำหนดวันนี้: Coway (฿...)` เพื่อเตือนให้ผู้ใช้ทราบและกดจัดการได้ทันที
  - **4. การทดสอบและการรับรองคุณภาพ**:
    - `flutter analyze`: **0 errors, 0 warnings** (No issues found)
    - `flutter test`: ผ่านทั้งหมด **191/191 tests passed** (100%)

- [x] **Accounts Screen Interface & Typography Overhaul (4 ต.ค. 2026)**:
  - **1. นำคำว่า "เปิดใช้งาน" และปุ่มดินสอออก (`accounts_screen.dart`)**:
    - บัญชีที่เปิดใช้งานปกติจะไม่แสดงคำว่า "เปิดใช้งาน" ช่วยลดความแออัด และนำปุ่มดินสอออกเพื่อให้มีพื้นที่แนวนอนเต็มที่ โดยยังคงกดค้าง (Long Press) เพื่อแก้ไขชื่อและไอคอนบัญชีได้เช่นเดิม
  - **2. แก้ไขปัญหาชื่อบัญชีและข้อความตัดบรรทัด / โดนบีบย่อ (Text Clipping & Layout Fix)**:
    - **การ์ดบัญชีเงินฝากและ FCD**: จัดวางชื่อบัญชีไว้ตรงกลางแนวตั้งขนานกับยอดเงินตามแบบเดิมที่คุ้นเคย ลบ `(เรต ...)` ออกเพื่อความกระชับสะอาดตา เหลือเฉพาะยอดเทียบเงินบาท เช่น `≈ ฿131,432.22` และชื่อบัญชีไม่ถูกบีบตัดคำ
    - **การ์ดพอร์ตการลงทุน**: ปรับชื่อหัวข้อเป็น **"การลงทุน"** พร้อมข้อความย่อย `พอร์ตหุ้น, กองทุน, คริปโต, ทองคำ` สวยงาม ไม่ล้นขอบ
    - **การ์ดบัตรเครดิต**: วางชื่อบัตรเต็มบรรทัดคู่กับยอดหนี้ และกระชับข้อความรอบบิลเป็น `ตัดรอบ 23 • ครบชำระ 10` ทำให้อ่านได้ครบทุกตัวอักษรโดยไม่โดนตัดทอนเป็น `...`
  - **3. ยกระดับ UX & ความเข้ากันได้กับธีม Quiet Luxury (Vault)**:
    - รองรับ Dark Mode และ Light Mode อย่างสมบูรณ์แบบ ทั้งบน OPPO Find X9, PC (Windows) และ Web
  - **4. การทดสอบและการรับรองคุณภาพ**:
    - `flutter analyze`: **0 errors, 0 warnings**
    - `flutter test`: ผ่านทั้งหมด **191/191 tests passed** (100%)

- [x] **Master Cloud Sync Account & Asset Icon Preservation (4 ต.ค. 2026)**:
  - **1. ป้องกัน Delta Sync เขียนทับไอคอนในเครื่องด้วย null (`sync_service.dart`)**:
    - ปรับปรุง `_syncAccounts`, `_syncAssets`, และ `_syncCategories` ในระหว่างการดึงข้อมูลจาก Cloud (Pull)
    - หากแถวข้อมูลจาก Cloud Supabase ส่งค่า `icon` มาเป็น null (เช่น กรณีตารางบน Supabase ยังไม่มีคอลัมน์ หรือถูกตัดออก) ระบบจะรักษาไอคอนในเครื่อง (`localIconMap`) ไว้ ไม่ถูกเขียนทับด้วย null เด็ดขาด
  - **2. แก้ไขการรีเฟรชหน้าจอเมื่อดึง Master Snapshot สำเร็จ (`backup_restore_screen.dart`)**:
    - เพิ่ม `transactionsVersionProvider.notifier.state++` ทันทีหลัง `pullMasterSnapshotFromCloud` ทำงานสำเร็จ เพื่อส่งสัญญาณให้หน้าจอบัญชี (`AccountsScreen`), บัตรเครดิต และหน้าหลัก รีโหลดข้อมูลใหม่จากฐานข้อมูล SQLite ทันทีโดยไม่ต้องสลับหน้าจอหรือรีสตาร์ตแอป
  - **3. ผลการทดสอบและการรับรองคุณภาพ**:
    - `flutter analyze`: **0 errors, 0 warnings**
    - `flutter test`: ผ่านทั้งหมด **191/191 tests passed** (100%)

- [x] **Image Cropper Overhaul, Cloud Route Fix, Auto Refresh & Portfolio Pie Chart Sync (4 ต.ค. 2026)**:
  - **1. ปรับปรุงระบบ Image Cropper ใหม่ทั้งหมด (`image_cropper_dialog.dart`)**:
    - เพิ่ม **ปุ่มหมุนรูปภาพทีละ 90° ตามเข็มนาฬิกา (Rotate 90°)** แก้ปัญหารูปถ่ายแนวนอน/แนวตั้งกลับด้าน
    - เพิ่ม **Slider ซูมภาพ พร้อมปุ่ม Zoom in (+) และ Zoom out (-)** ช่วยให้ปรับขนาดภาพได้ละเอียดและแม่นยำทั้งบนมือถือและการใช้เมาส์บน Desktop/Web
    - เพิ่ม **ปุ่มรีเซ็ต (Reset)** ดึงภาพกลับมากึ่งกลางขนาดพอดีกรอบ
    - ออกแบบหน้าต่างแสดงผลเป็น **Dimmed Cutout Overlay + Rule of Thirds Grid**: เห็นภาพส่วนเกินรอบนอกแบบสลัว ไม่ถูกตัดทึบหายไป ทำให้กะตำแหน่งจัดวางได้ง่ายและตรงจุด
    - ปรับการ Export ภาพลง Canvas ให้แม่นยำ 1:1 กับสิ่งที่ตาเห็นบนหน้าจอ (WYSIWYG)
  - **2. แก้ไขปุ่ม Cloud Backup หน้า Home (`main.dart`, `sync_status_widget.dart`)**:
    - ลงทะเบียน route `'/backup_restore'` ใน `MaterialApp`
    - เชื่อมโยงปุ่มในป๊อปอัปสถานะซิงค์ให้เปิดหน้า `BackupRestoreScreen` ได้อย่างปลอดภัยและทำงานได้จริงทุกจุด
  - **3. ปรับปรุง UI หน้าพอร์ตการลงทุน (`portfolio_screen.dart`, `lot_inspection_screen.dart`)**:
    - นำปุ่มข้อความ "ดูตามพอร์ต" ที่มุมบนขวาของการ์ดสัดส่วนสินทรัพย์ออก
    - ซิงค์แผนภูมิวงกลมและหัวข้อกราฟ (สัดส่วนตามประเภทสินทรัพย์ / สัดส่วนตามพอร์ตการลงทุน) ให้เปลี่ยนตามการสลับปุ่มโหมด (ประเภทสินทรัพย์ / พอร์ต) ด้านล่างโดยอัตโนมัติ
    - เปลี่ยนป้าย Chip สุดท้ายในโหมดพอร์ตจาก `+ จัดการพอร์ต` เป็น `จัดการพอร์ต` (และภาษาอังกฤษจาก `+ Manage` เป็น `Manage`) ป้องกันเครื่องหมายบวกซ้ำซ้อนกับไอคอน
    - เพิ่มระบบ **Auto-refresh** ในหน้าพอร์ตการลงทุน เมื่อมีการแก้ไขข้อมูล Lot ซื้อหรือรายการธุรกรรม หน้าพอร์ตหลักจะอัปเดตตัวเลขใหม่ทันทีโดยไม่ต้องสลับหน้าหรือลากรีเฟรชเอง
  - **4. การทดสอบและการรับรองคุณภาพ**:
    - `flutter analyze`: **0 errors, 0 warnings**
    - `flutter test`: ผ่านทั้งหมด **191/191 tests passed** (100%)

- [x] **UI Compactness, Master Cloud Sync Integrity, Icon Customization, Home Speed, Notification Dismiss, Modern Dropdown & Mascot Upload (4 ต.ค. 2026)**:
  - **1. ปรับอินเทอร์เฟซปุ่มซิงค์ให้กระชับและรองรับภาษาตามที่เลือก (`backup_restore_screen.dart`, `sync_status_widget.dart`)**:
    - ปรับปุ่ม Force Upload / Download ให้กระชับขึ้น: `เขียนทับข้อมูลคลาวด์ (Master Push)` และ `ดาวน์โหลดข้อมูล Master`
    - หน้า Home ป๊อปอัปสถานะซิงค์ปรับเหลือเฉพาะสถานะการซิงค์ล่าสุด + ปุ่ม **"ซิงค์ด่วน (Quick Sync)"** ส่วนการ Force Upload / Download Master ย้ายเข้าไปอยู่ในหน้า Settings (การสำรองและกู้คืนข้อมูล) เพื่อป้องกันการกดพลาด
    - เพิ่มการตั้งค่า **เปิด-ปิด Quick Startup Sync อัตโนมัติเมื่อเปิดแอป** ให้ผู้ใช้เลือกเปิดหรือปิดได้ตามต้องการ
  - **2. ตรวจสอบและแก้ไขระบบ Master Push / Download Master ให้ครอบคลุมทุกตาราง (`backup_restore_service.dart`, `app_database.dart`)**:
    - ยกระดับ Schema Version เป็น 11 และปรับกระบวนการ Import ข้อมูลของ Master Snapshot ให้ตรวจสอบคอลัมน์ของตารางจริงด้วย `PRAGMA table_info` อัตโนมัติ ป้องกันปัญหาการนำเข้าล้มเหลวหากมีคอลัมน์ใหม่เพิ่มขึ้นมา
    - รองรับการ Export / Import ข้อมูลครบทั้ง 25 ตารางอย่างสมบูรณ์แบบ
  - **3. ระบบปรับแต่งไอคอนสำหรับบัญชี บัตรเครดิต และสินทรัพย์ลงทุน (`app_icon_selector.dart`, `add_account_dialog.dart`, `edit_credit_card_dialog.dart`, `asset_form_dialog.dart`)**:
    - เพิ่มคอลัมน์ `icon` ในตาราง `accounts` และ `assets` พร้อม Migration ใน AppDatabase
    - สร้าง `AppIconSelector` bottom sheet สำหรับเลือกไอคอนสวยงาม แยกตามหมวดหมู่ (ธนาคาร, การเงิน, บัตร, สินทรัพย์/หุ้น, ไลฟ์สไตล์)
    - รองรับการเลือกและแสดงผลไอคอนที่ปรับแต่งเองในหน้า Accounts, บัตรเครดิต และพอร์ตการลงทุน (Portfolio / Holdings)
  - **4. ปรับปรุงความเร็วในการโหลดหน้า Home (`vault_home_screen.dart`, `transactions_dao.dart`)**:
    - รวมการคำนวณสรุปกระแสเงินสดรายได้-รายจ่ายเป็น Single SQL Query ด้วยฟังก์ชัน `getMonthlyCashFlowSummary` ใน TransactionsDao แทนการดึงข้อมูลทั้งเดือนมาคำนวณซ้ำใน Dart
    - รันคำค้นหาทั้ง 9 ฟังก์ชันใน `_loadHomeData` แบบขนาน (Parallel execution ผ่าน `Future.wait`) ทำให้หน้า Home โหลดเสร็จเร็วกว่าเดิมเกือบ 3 เท่า
  - **5. จัดการ Notification รายการที่บันทึกแล้วให้กดรับทราบเพื่อเอาออกจาก Noti ได้ (`vault_home_screen.dart`)**:
    - เพิ่มปุ่มไอคอนติ๊กถูก (รับทราบ) ในแต่ละรายการ Recurring ที่บันทึกแล้ว และปุ่ม **"รับทราบทั้งหมด"** ด้านบน
    - บันทึกประวัติรายการที่รับทราบแล้วลงใน SharedPreferences และตัดยอดออกจากตัวเลขนับการแจ้งเตือนที่ยังไม่ได้อ่าน
  - **6. ออกแบบ Dropdown บัญชีใหม่ให้สวยงามและขยายกรอบเลือกบัญชีใน Quick Add (`quick_add_screen.dart`, `edit_transaction_dialog.dart`)**:
    - แยกช่องบันทึกช่วยจำ (Note) และช่องเลือกบัญชีให้เต็มความกว้างแถว (Full width)
    - เปลี่ยน Dropdown แบบเดิมเป็น Modal Bottom Sheet ที่แสดงรายการบัญชีพร้อมไอคอน ยอดเงินคงเหลือ สกุลเงิน และประเภทบัญชีอย่างชัดเจน สวยงาม สัมผัสง่าย
  - **7. เพิ่ม Animation ตอนบันทึกรายการรายรับ-รายจ่ายตามธีม (`transaction_success_overlay.dart`, `quick_add_screen.dart`)**:
    - ออกแบบแอนิเมชันเฉลิมฉลองเมื่อบันทึกรายการสำเร็จ:
      - **ธีม Lumi**: เอฟเฟกต์ Confetti สีพาสเทลสดใสพร้อมไอคอนเฉลิมฉลอง
      - **ธีม VAULT**: เอฟเฟกต์ประกายสีทองแชมเปญ Quiet Luxury เรียบหรู
  - **8. อัปโหลดรูปภาพ Avatar สำหรับมาสคอต Lumi (`lumi_mascot_avatar.dart`, `lumi_tip_card.dart`, `vault_home_screen.dart`)**:
    - ผู้ใช้สามารถกดที่รูปน้องแมว Lumi เพื่ออัปโหลดรูปภาพของตัวเองได้ (รองรับทั้งไฟล์ภาพบนเครื่องและ Web Base64) พร้อมปุ่มรีเซ็ตกลับเป็นรูปมาสคอตตั้งต้น
  - **9. การทดสอบและการรับรองคุณภาพ**:
    - `flutter test`: ผ่านทั้งหมด **191/191 tests passed** (100%)
    - `flutter analyze --no-fatal-infos`: **0 errors, 0 warnings**


- [x] **Credit Card Closing Day & Payment Due Date Editing Feature (4 ต.ค. 2026)**:
  - **1. เพิ่มฟังก์ชันอัปเดตใน AccountsDao (`accounts_dao.dart`)**:
    - เพิ่มเมธอด `updateCreditCardDetails({id, name, closingDay, dueDay, creditLimitSatang})`
  - **2. สร้าง EditCreditCardDialog (`edit_credit_card_dialog.dart`)**:
    - รองรับการแก้ไขชื่อบัตร, วันตัดรอบบิล (1-31), วันครบกำหนดชำระ (1-31), และวงเงินบัตรเครดิต
    - มีระบบ Validate ป้องกันการกรอกตัวเลขผิดพลาด
    - กล่องพรีวิวสรุปรอบบิลแบบ Realtime แสดงคำอธิบายรอบบิลและวันชำระเงินของเดือนถัดไปอย่างชัดเจน
    - รองรับดีไซน์ทั้งธีม VAULT และ Lumi
  - **3. เชื่อมต่อใน CreditCardSummaryScreen & AccountsScreen**:
    - `CreditCardSummaryScreen`: เพิ่มปุ่มแก้ไขใน AppBar และปุ่มแก้ไขในแบนเนอร์รอบบิลปัจจุบัน แตะแล้วคำนวณรอบบิลและวันนับถอยหลังใหม่ทันที
    - `AccountsScreen`: อัปเดตซับไตเติลให้แสดงทั้งวันตัดรอบและวันครบกำหนดชำระ พร้อมเปิด Dialog แก้ไขบัตรเครดิตเต็มรูปแบบเมื่อกดแก้ไข
  - **4. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่ม Unit Test ใน `credit_card_engine_test.dart` ทดสอบการแก้ไขรอบบิลแล้วคำนวณใหม่ถูกต้อง 100%
    - `flutter analyze --no-fatal-infos`: **0 errors, 0 warnings**
    - `flutter test`: ผ่านทั้งหมด **191/191 tests passed** (100%)
    - `flutter build web`: คอมไพล์และอัปเดตไฟล์ใน `docs/` เรียบร้อย

- [x] **Safari iOS Bottom Navigation Coordinate Mapping & Full-Height Hitbox Fix (3 ต.ค. 2026)**:
  - **1. แก้ปัญหาพิกัดแตะเพี้ยน (Touch Offset) บน iOS Safari (`index.html`)**:
    - **สาเหตุรากฐาน**: บน Safari iOS เมื่อใช้ `viewport-fit=cover` และหน้าเว็บเกิดการเลื่อนหลุด (Rubber-band bounce หรือ Scroll) แม้เพียงเล็กน้อย `window.scrollY` หรือ `visualViewport.offsetTop` จะไม่เป็น 0 ทำให้พิกัดการแตะของ WebKit เลื่อนลงด้านล่าง ผู้ใช้จึงต้องกด "เหนือปุ่ม" จึงจะโดนปุ่ม
    - **การแก้ไข**:
      1. กำหนด `position: fixed; top: 0; left: 0; right: 0; bottom: 0; overscroll-behavior: none; -webkit-overflow-scrolling: auto;` ใน CSS เพื่อล็อกให้ Root Window ไม่เลื่อนหลุดเด็ดขาด
      2. เพิ่ม `interactive-widget=resizes-content` ใน Meta Viewport
      3. เพิ่ม JavaScript Listener ตรวจจับ `scroll` และ `visualViewport.scroll` ให้ดึง `window.scrollTo(0, 0)` ทันที พิกัดแตะจึงตรงกับตำแหน่งที่แสดงบนจอ 100%
  - **2. ขยาย Hitbox ครอบคลุมทั้งความสูงของแถบเมนู (`main_shell.dart`)**:
    - ปรับ `_buildNavItem` และปุ่มกลาง (+) ให้ `GestureDetector(behavior: HitTestBehavior.opaque)` ครอบคลุมพื้นที่เต็มความสูง (`height: 64 + safeBottom`, รวมพื้นที่ด้านล่าง ~86-98pt) และเต็มความกว้างของแต่ละคอลัมน์ (Expanded)
    - ใส่ `color: Colors.transparent` เพื่อสร้าง Render Target ที่สมบูรณ์ ไม่ว่าผู้ใช้จะแตะโดนตัวไอคอน, ตัวอักษร, หรือบริเวณด้านบน/ล่างของแถบเมนู ก็จะทำงานทันที 100% ไม่มี Dead Zone
  - **3. การทดสอบและการรับรองคุณภาพ**:
    - `flutter analyze --no-fatal-infos`: **0 errors, 0 warnings**
    - `flutter test`: ผ่านทั้งหมด **190/190 tests passed** (100%)
    - `flutter build web`: คอมไพล์และอัปเดตไฟล์ใน `docs/` เรียบร้อย

- [x] **Partner Gifting Edition (Pealpeal) & iPhone 14 Pro Onboarding Experience (3 ต.ค. 2026)**:
  - **1. ระบบ Smart Gift Link ตรวจจับพารามิเตอร์อัตโนมัติ (`main.dart`)**:
    - รองรับ URL พารามิเตอร์ เช่น `?to=Pealpeal&preset=lumi_en` หรือ `?to=Pealpeal`
    - เมื่อภรรยาแตะเปิดลิงก์ ระบบจะตั้งค่าเฉพาะเครื่อง iPhone ของเธออัตโนมัติทันที:
      - ภาษา: **English (EN)**
      - สไตล์ดีไซน์: **Lumi (Sunny Bloom Pastel)**
      - ธีมสี: **Follow System (สว่าง/มืดตามการตั้งค่าของ iOS)**
      - บันทึกชื่อ *"Pealpeal"* ลงใน SharedPreferences ประจำเครื่องของเธอ โดยไม่ส่งผลกระทบใดๆ ต่อเครื่อง PC หรือ Android ของคุณ 100%
  - **2. Interactive Welcome & Mini Tutorial Dialog (`partner_welcome_tutorial_dialog.dart`)**:
    - สร้างหน้าต่างต้อนรับสุดประทับใจสไตล์พาสเทล Lumi พร้อมลูกเล่น Carousel 4 สไลด์:
      - **Slide 1 — Welcome, Pealpeal 💕**: ข้อความต้อนรับสุดอบอุ่น สร้างขึ้นด้วยความรัก พร้อมการันตีความปลอดภัยของสมุดบัญชีส่วนตัว 100%
      - **Slide 2 — Gentle & Uplifting Design 🌸**: แนะนำดีไซน์ Sunny Bloom เน้นความสบายตา สดใส เรียบง่าย และสบายใจในทุกๆ วัน
      - **Slide 3 — Effortless Daily Moments ☕**: แนะนำปุ่ม (+) บันทึกค่ากาแฟ ช้อปปิ้ง หรือช่วงเวลาดีๆ ใน 3 วินาที
      - **Slide 4 — Add to Your Home Screen 📱**: แนะนำขั้นตอนกดปุ่ม Share (📤) และ "Add to Home Screen" (➕) ใน Safari เพื่อให้ใช้งานได้เสมือน Native iOS App เต็มหน้าจอ ไร้ URL Bar
    - รองรับการกด Skip เพื่อเข้าใช้งานทันที และปุ่มเปิดดูซ้ำได้จากหน้า Settings ("App Tour & Guide 🌸")
  - **3. ปกป้องความสมบูรณ์แบบบน iPhone 14 Pro & Dynamic Island**:
    - ตรวจสอบ Safe Area ด้านบน (54 pt) ไม่ให้ Dynamic Island บดบังเนื้อหาหรือปุ่ม
    - ตรวจสอบ Safe Area ด้านล่าง (34 pt) และเผื่อระยะห่าง 80 pt ในหน้าจอหลัก ป้องกันไม่ให้แถบ Home Indicator หรือปุ่มลอยทับซ้อนรายการ
    - ป้องกันปัญหาข้อความล้น (RenderFlex Overflow) ด้วย `Wrap` และ `Flexible` ในทุกองค์ประกอบ
  - **4. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่ม Unit & Widget Test: `test/features/partner_welcome_tutorial_test.dart`
    - `flutter test`: ผ่านทั้งหมด **190/190 tests passed** (100%)
    - `flutter analyze --no-fatal-infos`: **0 errors, 0 warnings**
    - `flutter build web`: คอมไพล์ผ่านสมบูรณ์ และคัดลอกไฟล์ขึ้น `docs/` สำหรับ GitHub Pages เรียบร้อย

- [x] **Master Cloud Sync Reliability & Accrued Income Date Preservation (3 ต.ค. 2026)**:
  - **1. แก้ไขปัญหาวันที่ของรายการ Accrued Income เลื่อนเพี้ยนเอง (`app_database.dart`)**:
    - **สาเหตุรากฐาน**: ฟังก์ชัน legacy `alignIncomeDatesWithWorkPeriod()` ใน `beforeOpen` ของฐานข้อมูล บังคับเขียนทับ `transactionDate` ให้ตรงกับเดือนของ `workPeriod` ทุกครั้งที่เปิดแอป ทำให้รายการที่สร้างวันที่ 3/10/2026 โดยระบุรอบผลงาน 2026-09 ถูกย้ายไปเป็น 3/9/2026 โดยอัตโนมัติ
    - **การแก้ไข**: ถอด `alignIncomeDatesWithWorkPeriod()` และ `cleanDistortedNotionNotes()` ออกจาก `beforeOpen` อย่างถาวร ส่งผลให้ `transactionDate` คงที่ตามที่ผู้ใช้บันทึกจริง 100% ไม่ถูกดัดแปลงอีกต่อไป
  - **2. แก้ไขระบบ Master Cloud Sync ซิงค์การจัดเรียง Category, Budget, สินทรัพย์ลงทุน และ Recurring Rules ไม่ติด (`sync_service.dart`)**:
    - **สาเหตุรากฐานของ Master Snapshot**: ใน `_pushMasterSnapshot()` มีการบันทึกสำรอง Master Snapshot (บีบอัด GZip 25 ตาราง) ลงในตาราง fallback `projects` โดยส่งคอลัมน์ `target_budget_satang`, `icon`, `color`, `is_active` ซึ่งไม่มีอยู่จริงใน Supabase ทำให้ Supabase ปฏิเสธด้วย error 400 ส่งผลให้ Master Snapshot ไม่เคยถูกบันทึกขึ้น Cloud สำเร็จ
    - **สาเหตุรากฐานของ Relational Fallback**: เมื่อไม่มี Master Snapshot มือถือจะสลับไปดึงข้อมูลรายตาราง แต่ก่อนดึงข้อมูล ฟังก์ชันซิงค์กลับทำการ Push ค่า Default จากมือถือขึ้นไปทับบน Supabase ก่อน และฟังก์ชัน `_syncBudgets`, `_syncAssets`, `_syncRecurring` ส่งคอลัมน์ที่ไม่ตรงกับสกีมาบน Supabase จนเกิด error 400
    - **การแก้ไข**:
      1. ปรับ `_pushMasterSnapshot()` ให้ส่งเฉพาะคอลัมน์ที่มีอยู่จริงบนตาราง `projects` ใน Supabase (`id`, `user_id`, `name`, `description`, `start_date`, `end_date`, `created_at`, `updated_at`) ทำให้ Master Snapshot ขนาด ~150-250 KB ถูกจัดเก็บและเรียกคืนทั้ง 25 ตารางได้อย่างสมบูรณ์แบบ 100%
      2. ปรับปรุง `getMasterSnapshotInfo()` ให้อ่านข้อมูลสรุป (ชื่อเครื่อง, เวลา, ขนาด, จำนวนรายการ) จากคอลัมน์จริงอย่างถูกต้อง
      3. เพิ่มกลไก `pullOnly: true` ให้กับ `pullMasterSnapshotFromCloud()` และฟังก์ชันย่อยทั้ง 10 ตาราง เพื่อรับประกันว่าการกดดาวน์โหลดข้อมูลจากคลาวด์จะไม่ส่งข้อมูลจากเครื่องปลายทางขึ้นไปทับคลาวด์เด็ดขาด
      4. ปรับ Payload ของ `_syncBudgets`, `_syncAssets`, `_syncRecurring`, `_syncProjects` ให้ตรงกับคอลัมน์จริงบน Supabase เพื่อให้ทั้ง Master Snapshot และ Relational Delta Sync ทำงานผ่านได้ราบรื่น 100%
  - **3. การทดสอบและการรับรองคุณภาพ**:
    - `flutter test`: ผ่านทั้งหมด **188/188 tests passed** (100%)
    - `flutter analyze --no-fatal-infos`: **0 errors, 0 warnings**
    - `flutter build web`: คอมไพล์ผ่านสมบูรณ์ และคัดลอกไฟล์ขึ้น `docs/` สำหรับ GitHub Pages เรียบร้อย

- [x] **Full Cloud Sync Engine, Debt Registry Auto-Pay & Reactive Refresh, Investment Trade Inspection, Cross-Currency Transfer & Accrued WorkPeriod Edit (3 ต.ค. 2026)**:
  - **1. แก้ไขและยกระดับระบบ Cloud Sync ให้แม่นยำ 100% (`sync_service.dart`)**:
    - **Timezone Delta Query Fix**: แก้ไข Query ดึงข้อมูล 10 ตารางใน Supabase ให้ส่งค่า `lastSync.toUtc().toIso8601String()` แทน Local Time ป้องกันการเปรียบเทียบผิดเพี้ยนจาก Timezone Offset +07:00 ที่ทำให้ Quick Sync มองข้ามรายการใหม่
    - **Master Pull Lock Guard Fix**: ปรับ `pullMasterSnapshotFromCloud` ให้สั่งรัน `_executeFullSync(userId, forceFullSync: true)` โดยตรง ไม่ถูกบล็อกค้างจากสถานะ `SyncStatus.syncing` ทำให้การดาวน์โหลด Master Snapshot ลงมือถือทำงานได้ทันที 100%
  - **2. คลีนหน้าจอสุขภาพการเงิน (`financial_health_screen.dart`)**:
    - นำปุ่มไอคอนรูปโล่ (ทะเบียนหนี้สินและประกัน) ที่มุมขวาบน และการ์ดเมนูด้านล่างสุดออกตามคำขอ
  - **3. ทะเบียนหนี้สิน: อัปเดตทันที, ปุ่มชำระค่างวด, และผูกตัดบัญชีอัตโนมัติ (`liabilities_insurance_screen.dart`, `liability_form_dialog.dart`)**:
    - แปลง `_LiabilitiesTab` ให้รองรับ Reactive Reload ทันทีเมื่อสร้าง/แก้ไข/ลบ โดยไม่ต้องออกจากหน้าจอแล้วเข้าใหม่
    - เพิ่มปุ่ม `[ 💳 บันทึกชำระค่างวด ]` ในการ์ดหนี้สินแต่ละรายการ พร้อม Dialog เลือกบัญชีที่ตัดเงิน, วันที่, และตัดยอดหนี้คงเหลืออัตโนมัติ
    - เพิ่มตัวเลือก "วันที่ครบกำหนดชำระรายเดือน (1-31)" และสวิตช์ "ตัดจ่ายอัตโนมัติรายเดือน (Auto-pay)" เชื่อมกับ Recurring Engine อัตโนมัติ
  - **4. รายการซื้อขายสินทรัพย์ลงทุนในหน้าการเงิน (`transaction_list_screen.dart`)**:
    - เปลี่ยนการกดที่รายการซื้อขายสินทรัพย์ในหน้ารายการการเงิน เป็นหน้าต่างตรวจสอบข้อมูล (Read-Only Trade Inspection Dialog) ป้องกันการแก้ตัวเลขต้นทุน/จำนวนหน่วย/ค่าธรรมเนียมจนกระทบ FIFO
    - เพิ่มปุ่มนำทางไปยัง "พอร์ตการลงทุน" และปุ่ม "ลบรายการ" ที่เชื่อมต่อกับ `handleInvestmentTransactionDeleted()` และคำนวณ FIFO ใหม่แบบสมบูรณ์
  - **5. การส่งออกรายงาน PDF รองรับทุกแพลตฟอร์ม (`export_pdf_service.dart`, `reports_screen.dart`)**:
    - เขียนฟังก์ชันสร้าง PDF Bytes และใช้ `Printing.layoutPdf` / `Printing.sharePdf` ทำงานได้ลื่นไหลทั้งบน Web, Windows Desktop และ Android โดยไม่มีปัญหา `dart:io File` crash
  - **6. แก้ไขข้อความหัวข้อในธีม VAULT (`vault_home_screen.dart`)**:
    - ปรับ Subtitle ให้กระชับเหลือเฉพาะ `เดือน ปี` (เช่น "ตุลาคม 2026") ป้องกันข้อความยาวจนโดนตัดทอนบนหน้าจอมือถือ
  - **7. ซ่อน System Tags และปกป้องไม่ให้ถูกลบ (`transaction_list_screen.dart`, `edit_transaction_dialog.dart`)**:
    - ซ่อน System Tags (เช่น `investment_buy:`, `investment_sell:`, `investment_income:`, `project:`, `policy:`, `debt_payment:`) จากป้าย Tag Badges และช่องกรอก Tag ในหน้าแก้ไข เพื่อให้ UI สะอาดตา และคงค่าเดิมไว้เสมอเมื่อบันทึก
  - **8. แก้ไขรายการ Accrued Income ในหน้า Transaction (`edit_transaction_dialog.dart`)**:
    - เพิ่มแถบเลือกรอบเดือนของผลงาน (Accrued Work Period) พร้อมป้ายชื่อเดือนภาษาไทย (เช่น `รายได้ ก.ย. 2026`) ที่อัปเดต Tag อัตโนมัติ
    - เพิ่มป้ายและปุ่ม `[ 💰 รับแล้ว ]` สำหรับรายการที่ยังค้างรับ เพื่อบันทึกว่าได้รับเงินเข้าบัญชีจริงแล้ว
  - **9. แก้ไขการโอนเงินข้ามสกุลเงิน (Dual-Amount Cross-Currency Transfer) (`edit_transaction_dialog.dart`)**:
    - รองรับการกรอกทั้งยอดเงินต้นทางและยอดเงินปลายทาง พร้อมแสดงอัตราแลกเปลี่ยนคำนวณสด (`1 USD ≈ xx.xxxx THB`) บันทึก `amountOriginalSatang`, `amountThbSatang` และ `fxRate` แม่นยำตามกฎการเงิน
  - **10. การทดสอบและการรับรองคุณภาพ**:
    - `flutter test`: ผ่านทั้งหมด **188/188 tests passed** (100%)
    - `flutter analyze`: **0 errors, 0 warnings**
    - `flutter build web`: คอมไพล์ผ่านสมบูรณ์ และคัดลอกไฟล์ไปยัง `docs/` สำหรับ GitHub Pages เรียบร้อย


- [x] **Budget Title Cleanup, Financial Position Clean Layout, Monthly Summary via Expense Trend & Accrued Income Month Tagging (3 ต.ค. 2026)**:
  - **1. ลบคำว่า "ไม่ Rollover" ในหน้า Budget (`budget_screen.dart`, `app_th.arb`, `app_en.arb`)**:
    - ปรับข้อความหัวข้อจาก `สรุปงบประมาณรวมเดือนนี้ 🌸 (ไม่ Rollover)` เป็น **`สรุปงบประมาณรวมเดือนนี้ 🌸`** ให้สะอาดตา ไม่รบกวนการอ่าน
  - **2. คลีนการ์ด Financial Position ในโหมด Lumi (`financial_overview_card.dart`)**:
    - ลบกรอบ Mini Metrics ย่อย 3 ช่องด้านล่าง (รายรับเดือนนี้, รายจ่ายเดือนนี้, กระแสเงินสด) ออกตามคำขอ ทำให้การ์ดกะทัดรัด โฟกัสเฉพาะความมั่งคั่งสุทธิและหมวดหมู่สินทรัพย์ 4 ด้าน
  - **3. ย้ายปุ่มดูรายงานสรุปรายเดือนไปยังหัวข้อกราฟรายจ่าย (`ExpenseTrendProjectionCard`)**:
    - ลบปุ่ม "ดูรายงานรายเดือน" และ "ดูทั้งหมด ›" ออกจาก Financial Position ทั้งธีม VAULT และ Lumi
    - ปรับหัวข้อกราฟให้กระชับขึ้นจาก "แนวโน้มและคาดการณ์รายจ่าย" เป็น **`แนวโน้มรายจ่าย`** แก้ปัญหาข้อความยาวจนโดนตัดคำบนมือถือ
    - หัวข้อการ์ดกราฟสามารถแตะ (Tappable) เพื่อเปิดหน้ารายงานสรุปรายเดือน (`MonthlySummaryScreen`) ได้ทันที
  - **4. ติด Tag รอบเดือนให้กับรายการรายรับ Accrued Income ย้อนหลังและอัตโนมัติ**:
    - เพิ่มฟังก์ชัน `formatPeriodToTag()` แปลงรอบเดือน เช่น `2026-09` เป็น Tag ที่อ่านเข้าใจง่าย เช่น **`รายได้ ก.ย. 2026`**
    - เมื่อบันทึกรับเงิน (`markIncomeAsReceived`) หรือสร้างรายการค้างรับใหม่ ระบบจะติด Tag รอบเดือนในคอลัมน์ `tag` ให้อัตโนมัติ
    - เพิ่มระบบ Backfill `autoTagExistingAccruedIncomes()` เติม Tag ให้กับรายการค้างรับเดิมทั้งหมดในฐานข้อมูล
    - ในหน้ารายการธุรกรรม (`TransactionListScreen`) แสดงป้ายกำกับสีม่วง **`รายได้รอบ ก.ย. 2026`** สำหรับรายการที่ได้รับเงินแล้ว และค้นหาด้วยรอบเดือนหรือ Tag ได้ทันที
  - **5. การทดสอบและการรับรองคุณภาพ**:
    - `flutter test`: ผ่านทั้งหมด **186/186 tests passed** (100%)
    - `flutter analyze`: **0 errors, 0 warnings** (ในโค้ดแอป)
    - `flutter build web`: คอมไพล์ผ่านสมบูรณ์

- [x] **Cloud Restore Dual-Engine, Compact Sync Icon, Recurring 2-Row Layout, Lumi Accrued Breakdown & Expense Trend Projection (3 ต.ค. 2026)**:
  - **1. แก้ปัญหาดึงข้อมูลคลาวด์ไม่พบข้อมูล (Cloud Pull / Dual-Engine Restore)**:
    - ปรับปรุง `pullMasterSnapshotFromCloud()` ใน `SyncService` ให้เป็น Dual-Engine Restore: หากไม่มี blob table `cloud_vault_backup` ให้สลับไปดึงข้อมูลรายตาราง (`transactions`, `accounts`, `categories`, `budgets`, `assets`, `recurring_rules`) ผ่าน Full Sync อัตโนมัติ ป้องกันปัญหา "ไม่มีข้อมูลบนคลาวด์"
    - ปรับปรุง `getMasterSnapshotInfo()` ให้ดึงสถานะจาก `sync_device_state` เมื่อไม่มี snapshot metadata เพื่อแสดงจำนวนรายการบนคลาวด์ได้แม่นยำ
  - **2. ปรับปุ่ม Sync ให้กะทัดรัด & แก้เลข 2 บนกระดิ่งแจ้งเตือนไม่หาย**:
    - ปรับปุ่มซิงค์บน AppBar ให้เหลือเฉพาะไอคอนรูปก้อนเมฆขนาด 36x36 พร้อมจุดสถานะสี (เขียว/น้ำเงินหมุน/ส้ม/แดง) ไม่เกะกะสายตา พร้อม Tooltip แสดงรายละเอียดเมื่อแตะค้าง
    - แก้ไขปุ่ม "รับทราบแล้ว" (Mark read) ในหน้าต่างแจ้งเตือน ให้บันทึกเวลา acknowledgment ล่วงหน้า ทำให้ตัวเลขแบดจ์ 2 หายไปเป็น 0 ทันที
  - **3. แก้ปัญหาตัวเลขและข้อความถูกตัดทอน (No Text Overflow)**:
    - **หน้า Home (Financial Position)**: ปรับการแสดงผล 4 หมวด (เงินสด/เงินฝาก, พอร์ตลงทุน, เงินค้างรับ, สะสมประกัน) เป็น Grid 2x2 พร้อมตัวเลขแบบ Tabular และ `FittedBox` เห็นตัวเลขเต็มจำนวน ไม่ถูกตัด `...`
    - **หน้า Recurring Rules**: ปรับ Card กฎรายการประจำจาก 1 แถวยาว เป็น **2 แถวชัดเจน**:
      - แถวบน: ไอคอนประเภท + ชื่อรายการเต็ม (รองรับสูงสุด 2 บรรทัด) + ยอดเงินตัวใหญ่
      - แถวล่าง: ป้ายสถานะ Auto/รอยืนยัน + ความถี่และรอบถัดไป + ปุ่มทำรายการ + สวิตช์เปิด/ปิด + เมนู 3 จุด
  - **4. เพิ่มรายละเอียดเงินค้างรับและลิงก์นำทางในโหมด Lumi (`FinancialOverviewCard`)**:
    - เพิ่มแผ่นการ์ดสัดส่วน 4 ด้าน (เงินสด/เงินฝาก, พอร์ตลงทุน, เงินค้างรับ พร้อมจำนวนรายการ, สะสมประกัน) ในโทนสีพาสเทล
    - รองรับการกดแตะเพื่อกระโดดไปยังหน้าจัดการของแต่ละส่วนได้ทันที (คลิกเงินค้างรับ $\rightarrow$ ไปหน้ารายรับค้างตกเบิก, คลิกสะสมประกัน $\rightarrow$ ไปหน้ากรมธรรม์ประกัน)
  - **5. กราฟแนวโน้มรายจ่ายและเส้นคาดการณ์สิ้นเดือนใต้ Master Budget (`ExpenseTrendProjectionCard`)**:
    - แสดงกราฟเส้น (Line Chart) แสดงยอดค่าใช้จ่ายสะสมจริงตั้งแต่วันที่ 1 จนถึงวันปัจจุบัน
    - คำนวณอัตราเผาผลาญเฉลี่ยต่อวัน (Burn Rate / Daily Average) แล้ววาดเส้นประคาดการณ์ (Projected Line) ต่อไปจนถึงสิ้นเดือน
    - แสดงเส้นเพดานงบประมาณ (Budget Limit Ceiling) พร้อมป้ายสถานะเตือนสีแดงหากมีแนวโน้มใช้จ่ายเกินงบ หรือสีเขียวหากอยู่ในเกณฑ์ปลอดภัย
  - **6. การทดสอบและการรับรองคุณภาพ**:
    - `flutter test`: ผ่านทั้งหมด **186/186 tests passed** (100%)
    - `flutter analyze`: **0 errors, 0 warnings** (ในโค้ดแอป)
    - คอมไพล์ Web Release อัปเดตโฟลเดอร์ `docs/` สำหรับ GitHub Pages เรียบร้อย

- [x] **Notification Order, Backup Date Clarification, Timezone Consistency & Quick Add Date Selector (3 ต.ค. 2026)**:
  - **1. สลับลำดับหน้าต่างแจ้งเตือน (Notification Sheet Reorder)**:
    - ปรับให้ **"รายการประจำที่บันทึกแล้วล่าสุด"** ขึ้นมาแสดงเป็นส่วนแรก เพื่อให้ผู้ใช้ตรวจเช็กรายการที่ระบบเพิ่งลงให้ได้ทันที
    - นำ **"รายการที่จะมาถึงใน 7 วันข้างหน้า"** มาแสดงเป็นส่วนที่สอง พร้อมปุ่มแก้ไขและลงบัญชีล่วงหน้า (Early Post)
  - **2. ปรับข้อความและแสดงเวลาของไฟล์สำรองในหน้าพรีวิว (`BackupRestoreScreen`)**:
    - สกัดวันเวลาที่สร้างไฟล์จริงจากชื่อไฟล์ (เช่น `myfinance_backup_20261003_1456.db` $\rightarrow$ 3 ต.ค. 2026, 14:56 น.) และแสดงเป็น **"เวลาที่สร้างไฟล์สำรอง"**
    - เปลี่ยนป้าย "บันทึกล่าสุด" เป็น **"รายการธุรกรรมล่าสุดในไฟล์"** พร้อมคำอธิบายย่อยชัดเจน ไม่ทำให้สับสนระหว่างเวลาไฟล์กับเวลาธุรกรรม
  - **3. แก้ปัญหา Timezone และการปัดเศษวันที่เลื่อน (Timezone Consistency & Grouping)**:
    - แก้ไข `sqlite_reader_web.dart` และ `sqlite_reader_native.dart` ให้แปลงเวลาจาก UTC epoch เป็น Local Time อย่างถูกต้อง
    - แก้ไข `sync_service.dart` ให้ส่งออกเวลาในรูปแบบ UTC ชัดเจน และแปลงกลับเป็น Local Time เมื่อดึงข้อมูลลงเครื่อง ป้องกันปัญหาเวลาเลื่อนไปข้างหน้า +7 ชม.
    - แก้ไข `TransactionListScreen` และ `AccountDetailScreen` ให้แปลงเป็น Local Time ก่อนจัดกลุ่มวัน ทำให้รายการไม่กระโดดข้ามวัน
  - **4. เพิ่มแถบเลือกวันที่ทำรายการในหน้า Quick Add (`QuickAddScreen`)**:
    - เพิ่มแถบชิปเลือกวันที่: `[ วันนี้ | เมื่อวาน | ระบุวันที่... ]` ใต้แถบเลือกประเภทรายการ
    - ผู้ใช้สามารถเห็นวันที่ที่จะบันทึกได้อย่างชัดเจน และเลือกย้อนหลังได้ทันที ไม่ต้องกลัวรายการถูกบันทึกผิดวัน
  - **5. การทดสอบและการรับรองคุณภาพ**:
    - `flutter test`: ผ่านทั้งหมด **186/186 tests passed** (100%)
    - `flutter analyze`: **0 errors, 0 warnings** (ในโค้ดแอป)
    - คอมไพล์ Web Release อัปเดตโฟลเดอร์ `docs/` เรียบร้อย

- [x] **UI/UX Refinements: Recurring Dark Mode Contrast, Bell Notifications & 7-Day Early Post, Cascade Category Filter, Credit Badge & Account Month Navigator (3 ต.ค. 2026)**:
  - **1. ปรับปรุงสีสถานะ "รอยืนยัน" ในหน้า Recurring Rules (`RecurringRulesScreen`)**:
    - แก้ไขปัญหาตัวอักษรสีน้ำตาลเข้มกลืนกับพื้นหลังในโหมดมืด (Dark Mode)
    - ปรับเป็นสีเหลืองอำพันสว่าง (`Colors.amber.shade300`) พร้อมพื้นหลังโปร่งแสงที่อ่านง่ายและชัดเจนในโหมดมืด และคงสีที่สบายตาในโหมดสว่าง
    - ปรับป้าย "Auto" ให้ใช้ `Colors.greenAccent` ในโหมดมืด และ `Colors.green.shade800` ในโหมดสว่าง
  - **2. ระบบเคลียร์ตัวเลข Notification บนกระดิ่งเมื่อกดรับทราบ (`VaultHomeScreen`)**:
    - ปรับปรุงการบันทึกเวลาที่กดรับทราบ (`last_read_recurring_notification_time`) โดยใช้เวลามาตรฐานสากล UTC ที่แม่นยำ
    - เมื่อผู้ใช้กด "รับทราบแล้ว" (Mark read) ระบบจะลบตัวเลขแจ้งเตือนสีแดงบนกระดิ่งออกทันทีแบบเรียลไทม์
  - **3. แสดงรายการ Recurring ใน 7 วันข้างหน้า + ฟังก์ชันแก้ไขและบันทึกล่วงหน้า**:
    - หน้าต่างแจ้งเตือน 🔔 แบ่งเป็น 2 ส่วนชัดเจน:
      1. 🕒 **"รายการที่จะมาถึงใน 7 วันข้างหน้า"**: แสดงรายการประจำที่จะถึงกำหนดตัดใน 7 วัน พร้อมบอกจำนวนวันนับถอยหลัง, บัญชี, และยอดเงิน
      2. ✅ **"รายการประจำที่บันทึกแล้วล่าสุด"**: แสดงประวัติรายการประจำที่ระบบบันทึกแล้ว
    - **Early Post & Customization**: ผู้ใช้สามารถแตะที่รายการใน 7 วันข้างหน้า เพื่อเปิดหน้าต่างแก้ไข (ปรับยอดเงินจริง, วันที่ทำรายการ, บันทึกย่อ) และกด **"บันทึกลงบัญชีทันที"**
    - ระบบจะบันทึก Transaction ลงบัญชีทันที และคำนวณเลื่อนรอบถัดไป (`nextRunDate`) ของกฎนั้นข้ามไปรอบหน้า ทำให้เมื่อถึงวันตามกำหนดเดิมในเดือนนั้น ระบบจะไม่บันทึกซ้ำ
  - **4. ตัวกรองหน้า Transaction คัดกรองประเภทก่อนเลือกหมวดหมู่ (`TransactionListScreen`)**:
    - ในหน้าต่างตัวกรอง (Filter) เพิ่มแถบเลือกประเภทรายการก่อน: `[ ทั้งหมด | รายจ่าย | รายรับ | โอนเงิน ]`
    - ช่องเลือกหมวดหมู่จะแสดงเฉพาะหมวดหมู่ที่ตรงกับประเภทที่เลือก (เช่น เลือก "รายจ่าย" จะมีเฉพาะหมวดหมู่รายจ่าย)
    - หากเลือก "โอนเงิน" ระบบจะแจ้งว่าการโอนเงินไม่มีหมวดหมู่ ป้องกันความสับสน
  - **5. ป้ายกำกับ 💳 Credit สำหรับรายการที่จ่ายด้วยบัตรเครดิต (`TransactionListScreen`)**:
    - ในรายการธุรกรรม หากรายการนั้นจ่ายผ่านบัญชีประเภทบัตรเครดิต (`credit_card`) จะมีป้ายสีฟ้าอ่อน `[💳 <ชื่อบัตร/บัตรเครดิต>]` ปรากฏอยู่ใต้ชื่อรายการอย่างชัดเจน
  - **6. หน้ารายละเอียดบัญชีแสดงเฉพาะเดือนปัจจุบัน + Month Navigator (`AccountDetailScreen`)**:
    - ตั้งค่าเริ่มต้นให้แสดงเฉพาะรายการธุรกรรมของ **เดือนปัจจุบัน**
    - เพิ่มแถบควบคุมช่วงเวลา (Month Navigator): ปุ่มเลื่อนเดือนก่อนหน้า ◀, ชื่อเดือน/ปี, ปุ่มเดือนถัดไป ▶, ปุ่มปฏิทินสำหรับเลือกช่วงวันที่เอง (Custom Date Range) และปุ่มย้อนกลับมาเดือนปัจจุบัน
    - แสดงสรุปยอดเงินเข้า (+฿) และเงินออก (-฿) ของบัญชีนั้นตามช่วงเวลาที่เลือก
  - **7. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่ม Unit Test ใน `test/features/recurring_engine_test.dart` เพื่อทดสอบว่า Early Posting เลื่อนรอบถัดไปและป้องกันการลงซ้ำในวันกำหนดการจริง
    - `flutter test`: ผ่านทั้งหมด **185/185 tests passed** (100%)
    - `flutter analyze`: **0 errors, 0 warnings** (ในโค้ดแอป)
    - คอมไพล์ Web Release อัปเดตโฟลเดอร์ `docs/` สำหรับ GitHub Pages เรียบร้อย

- [x] **Cloud Sync UI Streamlining, Settings Cleanup, Recurring Compact Redesign, Home Financial Position & Category/Budget Navigation (3 ต.ค. 2026)**:
  - **1. จัดระเบียบปุ่มคลาวด์และตำแหน่งสถานะ Sync**:
    - ลบปุ่ม "Sync All Data" ออกจากระบบอย่างสมบูรณ์
    - ปรับปุ่มจัดการคลาวด์ใน `BackupRestoreScreen` และ Bottom Sheet ของ `SyncStatusWidget` เหลือ 3 ปุ่มหลักที่ใช้งานง่าย:
      1. 🚀 Master push (upload) — อัปโหลด Master ขึ้นคลาวด์แทนที่ 100%
      2. 📥 Download master data — ดาวน์โหลด Master จากคลาวด์แทนที่เครื่องนี้ 100%
      3. 🚪 Log out — ออกจากระบบคลาวด์
    - ย้ายปุ่มสถานะ Sync ออกจากปุ่มลอยใน `MainShell` และแถบเมนูพอร์ตลงทุน มาวางเฉพาะในแถบส่วนหัวของหน้า Home (`VaultHomeScreen`) คู่กับกระดิ่งแจ้งเตือนแบบเป็นระเบียบ ไม่บังหรือซ้อนทับกระดิ่ง
  - **2. คลีนหน้า Settings & ประวัติ Import CSV**:
    - หน้า Settings: ลบปุ่ม "ตรวจสอบและฟื้นฟูพอร์ตลงทุน (Dime! USD)" และปุ่ม "ประวัติการนำเข้าและย้อนกลับ (Rollback)" ออกเพื่อความสะอาดตา (เข้าถึงได้จากเมนู Notion Import ตามปกติ)
    - หน้า ประวัติ Import CSV: ลบปุ่มไอคอนไม้กวาด "ล้างรายการลงทุนเดิมที่ตกค้าง" ออกจากแถบเมนูด้านบน
  - **3. ปรับปรุงหน้า Recurring Transactions (`RecurringRulesScreen`)**:
    - เพิ่มแถบ Filter Chips แยกประเภท [ ทั้งหมด | รายจ่าย | รายรับ | โอนเงิน ] พร้อมแสดงจำนวนรายการ
    - ปรับการ์ดรายการให้เล็กลง (Compact Card) ลดความสูงลงกว่า 60% สวยงาม กระชับ มีไอคอนระบุประเภท วันที่รอบถัดไป บัญชี ยอดเงิน สวิตช์เปิด/ปิด และเมนูแก้ไข/ลบ
  - **4. ปรับปรุงหน้า Home (Financial Position & Recent Activity)**:
    - Financial Position Dashboard: ออกแบบใหม่ให้มีไอคอนสวยงามนำหน้าทุกรายการ (เงินสด/เงินฝาก 💵, พอร์ตลงทุน 📈, เงินค้างรับ ⏳, เงินสะสมประกัน 🛡️), นำปุ่มข้อความลิงก์เดิมที่รกออก และฝังลิงก์การแตะลงบนหัวข้อรายการโดยตรง
    - Recent Activity: เพิ่มการแตะ (onTap) ที่รายการธุรกรรมล่าสุดเพื่อเปิดหน้าต่างแก้ไข (Edit Transaction) ได้ทันที ทั้งใน Vault Theme และ Lumi Layout
  - **5. ปรับปรุงหน้า Category & Budget Screen**:
    - หน้า Budget: เมื่อแตะที่ตัวการ์ดหมวดหมู่ จะเปิดหน้าต่างรายการธุรกรรม (`TransactionListScreen`) พร้อมตัวกรองหมวดหมู่และช่วงเวลาของเดือนนั้นทันที, ลบปุ่ม "ลบงบประมาณ" ที่มุมการ์ดออก, และสามารถแตะที่ไอคอนดินสอเพื่อแก้ไขหรือลบงบประมาณได้
    - หน้า หมวดหมู่ (Categories): ลบปุ่มดินสอด้านขวาออก เพื่อไม่ให้ซ้อนทับกับแถบสองขีด (Drag handle) ของ ReorderableListView บน Desktop โดยสามารถกดที่ตัวการ์ดเพื่อแก้ไขได้โดยตรง
  - **6. การทดสอบและการรับรองคุณภาพ**:
    - `flutter test`: ผ่านทั้งหมด **184/184 tests passed** (100%)
    - `flutter analyze`: **0 errors, 0 warnings**
    - คอมไพล์ Web Release อัปเดตโฟลเดอร์ `docs/` สำหรับ GitHub Pages เรียบร้อย

- [x] **Live Drift SQLite Dump Engine for Web & Multi-Device Sync (3 ต.ค. 2026)**:
  - **1. ตรวจสอบต้นตอของไฟล์สำรองค้าง (Stale Backup Root Cause Analysis)**:
    - ตรวจสอบไฟล์ `myfinance_backup_20261003_1024.db` ที่ส่งออกจาก Webapp พบว่าในไฟล์ยังมี GPF, หนี้บัตรเครดิตยังไม่ชำระ, วันที่ล่าสุดหยุดอยู่ที่ 2 ต.ค., `budgets` มี 0 แถว และหมวดหมู่มี `sort_order: 0` ทั้งหมด
    - **สาเหตุจริง**: กลไกเดิมของ Webapp ไปอ่านไฟล์ดิบจาก OPFS (`/drift_db/myfinance_vault/database`) ซึ่งเป็นไฟล์เก่าที่ค้างอยู่ในเบราว์เซอร์ตั้งแต่รอบก่อน ในขณะที่การแก้ไขจริงของผู้ใช้ (ลบ GPF, ชำระหนี้บัตร, เรียงหมวดหมู่, ตั้งงบประมาณ) เกิดขึ้นบนฐานข้อมูล Drift ที่ทำงานอยู่บน Web Worker / IndexedDB แบบเรียลไทม์ ทำให้ไฟล์ที่ดาวน์โหลดออกมาเป็นข้อมูลค้างเก่า
  - **2. พัฒนาระบบ Live Drift Dump to SQLite (`dumpDriftDatabaseToSqliteBytes`)**:
    - สร้างเอนจินสกัดและแปลงฐานข้อมูลสดจากอินสแตนซ์ Drift ที่กำลังทำงานอยู่โดยตรง Query ดึง Schema และข้อมูลทุกแถวจากทุกตาราง (25 ตาราง) รวมถึง Indexes และ Views ทั้งหมด
    - นำเข้าสู่ฐานข้อมูล SQLite Binary ใหม่ในหน่วยความจำ (In-Memory SQLite Wasm) แล้วแปลงเป็นไฟล์ `.db` ที่สมบูรณ์ 100% ภายในเวลาเพียง ~160 ms
    - อัปเดตทั้ง `exportAndShareBackup` และ `downloadBackupDirectly` ใน `BackupRestoreService` ให้ใช้ `dumpDriftDatabaseToSqliteBytes(db)` เป็นหลัก ทำให้ข้อมูลที่ส่งออกจาก Webapp ตรงกับหน้าจอและข้อมูลสดในเครื่องของผู้ใช้ 100% เสมอ
  - **3. การทดสอบและการรับรองคุณภาพ**:
    - `flutter test`: ผ่านทั้งหมด **182/182 tests passed** (100%)
    - `dart analyze lib test`: **0 errors, 0 warnings**
    - คอมไพล์ Web Release อัปเดตโฟลเดอร์ `docs/` เรียบร้อย

- [x] **Credit Transactions Architectural Realignment: Budget Deduction, Liquid Cash & Net Worth Protection (3 ต.ค. 2026)**:
  - **1. ปรับการคำนวณกระแสเงินสด (Liquid Cash) และสินทรัพย์สุทธิ (Net Worth)**:
    - ปรับปรุง `getTotalCashSatang()` ใน `AccountsDao` ให้รวมเฉพาะบัญชีเงินสด/เงินฝากจริงในมือและธนาคาร (SCB, Krungthai, Dime! Save, FCD, USD) โดยคัดกรองบัญชี `credit_card` ออก
    - ส่งผลให้ยอดหนี้บัตรเครดิตที่รอชำระจะไม่ไปลดทอนกระแสเงินสด (Liquid Cash) หรือสินทรัพย์สุทธิ (Net Worth) ของผู้ใช้ จนกว่าจะมีการกดบันทึกชำระหนี้จริง
    - การ์ด "กระแสเงินสด" ในหน้าบัญชีและหน้าแรกแสดงยอดเงินฝากจริงทั้งหมดเต็มจำนวน (**฿364,220.89**) ไม่ถูกหักลบด้วยหนี้บัตรเครดิตค้างจ่ายอีกต่อไป
  - **2. รักษาวินัยการเงินและการตัดงบประมาณ (Budgets)**:
    - รายการรูดบัตรเครดิตทุกรายการยังคงถูกนับเป็นรายจ่ายตามหมวดหมู่เพื่อไปตัดงบประมาณรายเดือน (Budget) และ Master Budget ตามปกติ ทำให้ผู้ใช้ควบคุมการใช้จ่ายได้ครบถ้วน
  - **3. รองรับการชำระหนี้ด้วยตนเองตามรอบบิล**:
    - หนี้บัตรเครดิตยังคงถูกจัดหมวดหมู่แยกตามรอบบิลใน `CreditCardSummaryScreen` ให้ผู้ใช้ตรวจสอบยอดและกด "บันทึกชำระหนี้บัตรเครดิต" ตัดเงินจากบัญชีจริงด้วยตนเองเมื่อพร้อม
  - **4. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่ม Unit Test ใน `test/features/credit_card_engine_test.dart` ทดสอบว่ารายการรูดบัตรตัดงบประมาณจริง, ไม่ลดทอนเงินใน SCB, ไม่ลดทอน Liquid Cash และ Net Worth, และเมื่อกดชำระเงินจริง เงินใน SCB และหนี้บัตรเครดิตถึงจะลดลง
    - `flutter test`: ผ่านทั้งหมด **182/182 tests passed** (100%)
    - `dart analyze lib test`: **0 errors, 0 warnings**
    - คอมไพล์ Web Release อัปเดตโฟลเดอร์ `docs/` สำหรับ GitHub Pages

- [x] **Complete SQLite .db 25-Table Integrity, Historical CC Debt Removal, Quick Startup Sync, UI Redesign & Recurring Notification Center (3 ต.ค. 2026)**:
  - **1. ปรับปรุงระบบสำรอง/กู้คืนไฟล์ SQLite .db ให้สมบูรณ์ 25 ตาราง**:
    - แก้ปัญหา WAL checkpoint บน Web SQLite Wasm ด้วยคำสั่ง `PRAGMA wal_checkpoint(TRUNCATE);` ก่อนส่งออกไฟล์ .db ทำให้ข้อมูลล่าสุดที่ค้างใน memory/WAL ถูกเขียนลงไฟล์ .db จริง 100%
    - ปรับปรุงตัวอ่านและฉีดข้อมูล Drift Table Injection (`sqlite_reader_native`, `sqlite_reader_web`, `backup_restore_service`) ให้อ่านและกู้คืนข้อมูลครบทั้ง 25 ตาราง รวมถึง `budgets`, `categories` (พร้อมลำดับ `sort_order` ทั้งหมด), `recurring_rules`, `projects`, `liabilities`, `credit_card_installments`, `investment_lots`, `investment_sales`, `investment_incomes`, `tax_deductions`
    - กรองตารางระบบ SQLite (`sqlite_sequence`, `sqlite_stat*`) ออก ไม่ให้เกิดข้อผิดพลาดในการกู้คืน
    - อัปเดตหน้าพรีวิวไฟล์สำรอง (`BackupInspectionResult`) ให้แสดงจำนวนกฎรายการประจำ (Recurring Rules) และโครงการพิเศษ (Projects)
  - **2. ลบระบบชำระหนี้ประวัติศาสตร์ของบัตรเครดิตออกอย่างถาวร (Eliminate Historical CC Settle)**:
    - ตัดฟังก์ชัน `settleHistoricalDebt`, `getHistoricalDebtSatang`, `cleanupDuplicateHistoricalSettlements` ออกจาก `CreditCardDao`
    - ตัดแบนเนอร์และปุ่มตัดยอดประวัติศาสตร์ออกจาก `CreditCardSummaryScreen`
    - ตัดการเรียก auto-settle ออกจากตัวนำเข้า Notion (`import_executor.dart`)
    - สร้าง `purgeHistoricalSettlements()` กวาดล้างธุรกรรมประดิษฐ์ `tag = 'historical_settle'` และบันทึกลงในรอบการซิงค์ เพื่อแก้ปัญหาข้อมูลชนกันระหว่าง PC กับมือถือได้อย่างหมดจด
  - **3. เร่งความเร็วการซิงค์ตอนเปิดแอป (Quick Startup Sync) & แก้การ์ด Master Device ล้นจอ**:
    - สร้าง `quickStartupSync()` ซิงค์เฉพาะ delta data ที่อัปเดตล่าสุดตอนเปิดแอปหรือกลับมาต่อเน็ต โดยไม่รันลูป deduplication หนัก ทำให้เปิดแอปได้เร็วทันใจ
    - สงวน `syncAll()` แบบ Full Sync พร้อมกวาดล้างข้อมูลซ้ำไว้สำหรับการกดด้วยตนเองของผู้ใช้
    - ซิงค์ตาราง `projects` และ `credit_card_installments` ขึ้น Supabase พร้อมอัปเดต `supabase_schema.sql` และ RLS policies
    - ซิงค์ `sort_order` ของหมวดหมู่ทั้งหมดทั้งหมวดหมู่ระบบและหมวดหมู่ที่ผู้ใช้สร้างเอง ทำให้ลำดับหมวดหมู่ตรงกันทุกอุปกรณ์
    - แก้ไข UI การ์ด Master Device สีส้มในหน้าสำรองข้อมูล (`backup_restore_screen.dart`) ด้วย `Expanded` และ `FittedBox` ไม่ให้ข้อความหลุดล้นกรอบ
  - **4. ปรับปรุง UI กรมธรรม์ประกัน & การ์ดสถานะทางการเงินหน้าแรก**:
    - ปรับปรุงการ์ดภาพรวมประกัน (`insurance_policies_screen.dart`): ออกแบบด้วย `LayoutBuilder` รองรับหน้าจอมือถือ (แยก 2 แถว จัดเบี้ยประกันและเงินสะสมอยู่แถวบน ทุนประกันรวมอยู่แถวล่างเต็มความกว้าง) พร้อม `FittedBox` ป้องกันปัญหาตัวเลขตัดบรรทัด `00.00`
    - ปรับปรุงการ์ดความมั่งคั่งสุทธิหน้าแรก (`vault_home_screen.dart`): เพิ่ม `Expanded` + `FittedBox(fit: BoxFit.scaleDown)` ป้องกันตัวเลขเงินสดและพอร์ตการลงทุนล้นกรอบการ์ด
    - เพิ่มแถบเข้าถึงด่วนใน 1 คลิก สำหรับ **"เงินค้างรับ / ตกเบิก"** พาไปยังหน้า `AccruedIncomeScreen` ได้ทันที
  - **5. ระบบแจ้งเตือนรายการธุรกรรมประจำอัตโนมัติ (Recurring Notification Center)**:
    - เพิ่มไอคอนกระดิ่งแจ้งเตือนพร้อมจุด Badge สีแดงที่ Header หน้า Home (`vault_home_screen.dart`)
    - กดกระดิ่งเพื่อเปิด Bottom Sheet ดูประวัติรายการธุรกรรมประจำที่ระบบบันทึกให้อัตโนมัติ พร้อมปุ่ม "รับทราบแล้ว"
    - แสดงข้อความ SnackBar แจ้งเตือนทันทีเมื่อเปิดแอปแล้วพบว่าระบบได้บันทึกรายการประจำใหม่
  - **6. การทดสอบและการรับรองคุณภาพ**:
    - สร้าง Unit Test ครอบคลุม: `test/core/backup_restore_integrity_test.dart`
    - `flutter test`: ผ่านทั้งหมด **181/181 tests passed** (100%)
    - `dart analyze lib test`: **0 errors, 0 warnings**

- [x] **Credit Card Auto-Settle Idempotency & Dime! USD Investment Reconciliation (2 ต.ค. 2026)**:
  - **1. แก้ไขปัญหาระบบตัดยอดบัตรเครดิตรอบก่อน 24/8/69 ทำงานซ้ำๆ**:
    - ปรับปรุง `settleHistoricalDebt` ใน `CreditCardDao` ให้เป็นระบบ Idempotent ตรวจจับรายการตัดยอดประวัติศาสตร์เดิม หากเคยตัดยอดแล้วจะไม่ออกรายการใหม่ซ้ำอีก และทำการ Update ยอดหนี้ให้ตรงตามจริงแทนการ Insert เพิ่ม
    - พัฒนาฟังก์ชัน `cleanupDuplicateHistoricalSettlements` กวาดล้างรายการตัดยอด Auto-settle ที่เคยถูกสร้างซ้ำซ้อนในฐานข้อมูลเดิมให้เหลือเพียงรายการเดียวที่ถูกต้อง
    - ปรับปรุงการแจ้งเตือนใน `CreditCardSummaryScreen` ให้แสดงผลถูกต้องและซ่อนแบนเนอร์ทันที
  - **2. แก้ไขและป้องกันรายการซื้อหุ้นใน Dime! USD หายไป**:
    - ปรับปรุง `deduplicateTransactions` ใน `TransactionsDao` ให้คุ้มครองรายการธุรกรรมที่ผูกอยู่กับ `InvestmentLots` ห้ามลบเด็ดขาด พร้อมปรับปรุง signature ของรายการลงทุนให้แยกตามสินทรัพย์, สกุลเงิน และจำนวนเงินต้น
    - ปรับปรุง `NotionInvestImportExecutor` ให้บันทึก Note แยกตามจำนวนหุ้นและราคาอย่างชัดเจน ป้องกันการชนกันของ Signature
    - พัฒนาฟังก์ชัน `auditAndReconcileInvestments()` ใน `InvestmentsDao` ค้นหา Orphan Lots ที่รายการธุรกรรมหายไป และฟื้นฟูกลับเข้าบัญชีแยกประเภทของ Dime! USD อัตโนมัติ
    - เพิ่มเมนู "ตรวจสอบและฟื้นฟูพอร์ตลงทุน (Dime! USD)" ในหน้าการตั้งค่า (`SettingsScreen`) เพื่อให้ผู้ใช้กดตรวจสอบและกู้คืนรายการได้ใน 1 คลิก
  - **3. การทดสอบและการรับรองคุณภาพ**:
    - เพิ่ม Unit Test ใน `credit_card_engine_test.dart` ทดสอบการล้างรายการตัดยอดซ้ำและการป้องกันการสร้างซ้ำ
    - เพิ่ม Unit Test ใน `investments_dao_test.dart` ทดสอบการตรวจจับ Orphan Lots, การฟื้นฟูรายการธุรกรรม และการป้องกัน Deduplication ลบรายการซื้อหุ้น

- [x] **Investment UI Overhaul, Dividend Tax Automation, Medical Income Tax Mapping & Foreign Dividend Excel Importer (1 ต.ค. 2026)**:
  - **1. ปรับปรุง UI หน้าการลงทุน (Portfolio Screen) & ซ่อนปุ่ม Sync ไม่ให้บังปุ่มควบคุม**:
    - ย้าย `SyncStatusWidget` ขึ้นไปวางบนแถบ AppBar Action ร่วมกับเมนูตัวเลือกอย่างเป็นระเบียบ ทำให้ไม่ซ้อนทับหรือบังปุ่ม "อัปเดตราคา" และ "เพิ่มเติม"
    - เพิ่มแถบ Quick Actions สำหรับการลงทุนโดยเฉพาะ วางคู่กันชัดเจน: **`[อัปเดตราคาตลาด]`** และ **`[บันทึกเงินปันผล]`**
    - ย้ายปุ่ม **`[+ เพิ่มสินทรัพย์ใหม่]`** ลงไปวางท้ายรายการสินทรัพย์ทั้งในหมวดสินทรัพย์ที่มีการถือครองและสินทรัพย์ที่ยังไม่ได้ลงทุน
  - **2. พัฒนาหน้าต่างบันทึกเงินปันผล (Dividend Income Dialog) & คำนวณภาษีหัก ณ ที่จ่ายอัตโนมัติ**:
    - หุ้นไทย: คำนวณหักภาษี ณ ที่จ่าย 10% อัตโนมัติทันทีที่กรอกยอดปันผล
    - หุ้นต่างประเทศ: คำนวณหักภาษี ณ ที่จ่าย 15% อัตโนมัติทันทีที่กรอกยอดปันผล
    - ดึงอัตราแลกเปลี่ยน (FX) ล่าสุดจากระบบมาเติมให้ทันทีสำหรับสินทรัพย์ต่างประเทศ
    - จับคู่บัญชีเริ่มต้นอัตโนมัติตามสกุลเงิน (USD $\rightarrow$ Dime! USD) และบันทึกลงบัญชีที่ผู้ใช้เลือกจริง
    - บันทึกลงหมวดหมู่เดิม **"ดอกเบี้ยและเงินปันผล"** (`cat-inc-0000-4000-8000-000000000003`) พร้อมประเภทภาษี `40_4_dividend_th` / `40_4_dividend_foreign`
    - เพิ่มการ์ดคำแนะนำภาษีเงินได้ต่างประเทศ (ป.161/2566) อธิบายชัดเจนว่าเงินปันผลที่พักอยู่ในพอร์ตต่างประเทศยังไม่เสียภาษีไทย จะคำนวณภาษีเมื่อโอนเงินกลับเข้าไทยเท่านั้น
  - **3. ปรับระบบเลือกหมวดหมู่รายรับ ให้ผูกประเภทภาษีอัตโนมัติ (Tax Categorization Mapping)**:
    - หมวด `รับจ้าง / ค่าอยู่เวร` $\rightarrow$ ผูกกับ **40(1) เงินเดือน**
    - หมวด `รายรับอื่นๆ` $\rightarrow$ ผูกกับ **ยกเว้นภาษี (non_taxable)**
    - หมวด `ดอกเบี้ยและเงินปันผล` $\rightarrow$ ผูกกับ **40(4) ดอกเบี้ยและเงินปันผล**
    - อัปเดตทั้งใน Seed Data, ฟังก์ชันแพตช์ฐานข้อมูลเดิมอัตโนมัติ, Quick Add Screen และ Edit Transaction Dialog
  - **4. พัฒนาระบบนำเข้าเงินปันผลหุ้นต่างประเทศจากไฟล์ Excel (`ปันผล.xlsx`)**:
    - พัฒนา `DividendExcelParser` รองรับการอ่านวันที่ทั้งแบบข้อความ (`15/7/2024`) และ Excel Date Cells แก้ปัญหา Excel สลับวันกับเดือนอัตโนมัติ (เช่น 12/6/2026 คือ 12 มิ.ย. ไม่ใช่ 6 ธ.ค., 10/9/2026 คือ 10 ก.ย. ไม่ใช่ 9 ต.ค.) ทำให้เรียงลำดับเวลาถูกต้องตามจริง 100%
    - พัฒนา `DividendExcelImportExecutor` บันทึกเข้าบัญชี **Dime! USD**, หมวดหมู่ **ดอกเบี้ยและเงินปันผล**, ประเภทภาษี **40(4) ต่างประเทศ**, บันทึกลงบัญชีแยกประเภท `investment_incomes` และอัปเดตอัตราแลกเปลี่ยนย้อนหลังเข้า `fx_rates` อัตโนมัติ
    - แก้ปัญหาช่องบัญชีว่างในหน้าต่างแก้ไขรายการ: ปรับให้บันทึกบัญชีลงทั้ง `sourceAccountId` และ `destinationAccountId`, ปรับ fallback และ Key ของ Dropdown ใน `EditTransactionDialog` ให้เลือกบัญชี `Dime! USD` อัตโนมัติ พร้อมสคริปต์แพตช์ฐานข้อมูลเดิมให้อัตโนมัติ
    - สร้างหน้าต่างพรีวิวเต็มจอ `DividendExcelPreviewDialog` แสดง Gross USD, Tax USD, Net USD, Net THB พร้อมระบบเลือกทั้งหมด และระบบ Rollback ยกเลิกการนำเข้าได้ใน 1 คลิก
    - ผูกระบบตรวจจับไฟล์อัตโนมัติใน `ImportWizardScreen` เมื่อเลือกไฟล์ชื่อ `ปันผล.xlsx` หรือมีคำว่า `dividend`
  - **5. การทดสอบและการรับรองคุณภาพ (Quality Assurance)**:
    - สร้าง Unit Test ครอบคลุม: `test/features/dividend_excel_import_test.dart` ทดสอบการแปลงไฟล์ `ปันผล.xlsx`, การบันทึกธุรกรรม, การจัดหมวดหมู่ภาษี, และระบบ Rollback 100%

  - **1. ปรับระบบส่งออกไฟล์สำรองเป็น SQLite ไบนารีมาตรฐาน (Portable SQLite)**:
    - เมื่อผู้ใช้เว้นว่างรหัสผ่าน ระบบจะส่งออกเป็นไฟล์ SQLite มาตรฐาน ไม่มีการแอบเข้ารหัสลับด้วยรหัสสุ่มเฉพาะเครื่อง ทำให้สามารถคัดลอกไฟล์ผ่านสาย USB, Google Drive, LINE หรืออีเมล ไปกู้คืนบนมือถือ Android หรือคอมเครื่องอื่นได้ทันที 100%
    - หากผู้ใช้กรอกรหัสผ่านเอง ระบบจึงจะทำการเข้ารหัส AES-256 (`MYFINANCE_ENC_V1`)
  - **2. ระบบ Live Drift Table Injection (กู้คืนข้อมูลสดทันทีไม่ต้องพึ่งรีโหลดเว็บ)**:
    - เพิ่ม `_applyBackupDataToDrift` ทำการปิด Foreign Keys ชั่วคราว ล้างตาราง และฉีดแถวข้อมูลทุกตาราง (Accounts, Categories, Assets, 3,881 Transactions, ฯลฯ) เข้า Drift Database ที่กำลังรันอยู่โดยตรง
    - เรียก `transactionsDao.onLedgerModified?.call()` เพื่อกระตุ้น Riverpod Streams อัปเดตหน้าจอทันที
  - **3. ปรับปรุงข้อความแจ้งเตือนและระบบตรวจไฟล์ (Friendly Prompts)**:
    - หน้าต่างส่งออกแนะนำชัดเจนว่าเว้นว่าง = ไฟล์มาตรฐานที่เปิดข้ามเครื่องได้
    - หน้าต่างกรอกรหัสผ่านแจ้งเตือนชัดเจนหากไฟล์ถูกล็อกรหัส และแสดง SnackBar แนะนำเมื่อยกเลิกแทนการปิดเงียบ
  - **4. แก้ไขปัญหาพรีวิวไฟล์สำรองแสดง 0 รายการ (Web SQLite Reader)**:
    - พัฒนา `sqlite_reader` ด้วย `WasmSqlite3` และ in-memory VFS สำหรับ WebAssembly ทำให้อ่านจำนวนบัญชี, ตัวอย่างชื่อบัญชี, จำนวนรายการจริง (3,881 รายการ) และวันที่ล่าสุดขึ้นหน้าต่าง Preview ได้ทันที
  - **5. ตัดปุ่มล้างข้อมูลซ้ำตามคำขอ & รวมเข้าไพป์ไลน์ Sync อัตโนมัติ**:
    - ระบบ Deduplication ทำงานอัตโนมัติ 100% ทั้งก่อน push ขึ้นคลาวด์และหลัง pull ลงเครื่อง โดยผู้ใช้ไม่ต้องกดเอง
  - **6. แก้ไขการนับงวดประกันจ่ายแล้ว (Insurance Paid Periods)**:
    - คำนวณงวดประกันที่จ่ายแล้วจากปีที่ชำระจริง (Distinct Years) และจำกัดไม่เกินจำนวนงวดทั้งหมด (`totalPeriods`) แก้บั๊กแสดงผล 21/15 งวด
  - **7. การทดสอบและการรับรองคุณภาพ (Quality Assurance)**:
    - แก้ไข UI Overflow และการดักจับ Supabase Uninitialized ใน Widget Test และ SyncStatusWidget / SettingsScreen
    - `flutter test`: ผ่านทั้งหมด **174/174 tests passed** (100% ครบทุกโมดูล)
    - บิลด์ Web Release พร้อมอัปเดตโฟลเดอร์ `docs/` เตรียม Deploy สู่ GitHub Pages ทันที

- [x] **Full Cross-Module Sync, Device-as-Source-of-Truth & Transaction Deduplication Tool**:
  - **1. โครงสร้างซิงค์ข้อมูลครอบคลุมทุกโมดูล (Complete Cross-Module Sync)**:
    - เชื่อมข้อมูลครบทุกหมวด: บัญชีและสกุลเงิน (Accounts), หมวดหมู่พร้อมลำดับการจัดเรียงและหมวดย่อย (Categories with sort_order and parent_id), พอร์ตลงทุน (Assets), ประกัน (Insurance), หนี้สิน (Liabilities), งบประมาณ (Budgets), รายการประจำ (Recurring Rules), และรายการธุรกรรม (Transactions)
    - บันทึกสถานะอุปกรณ์ล่าสุดที่ใช้งาน (`sync_device_state`) บน Supabase เพื่อใช้อุปกรณ์ล่าสุดเป็น Source of Truth
  - **2. ระบบ Deduplication อัตโนมัติ**:
    - เพิ่มฟังก์ชัน `deduplicateTransactions()` ใน `TransactionsDao` ตรวจหา signature ซ้ำ (วันเวลา, จำนวนเงิน, บัญชี, หมวดหมู่, ชนิดรายการ)
    - รวมเข้ากับ `syncAll()` อัตโนมัติ
  - **3. อัปเดตและเผยแพร่ (Build & Deploy)**:
    - คอมไพล์ Flutter Web Release และอัปเดตโฟลเดอร์ `docs/` สำหรับ GitHub Pages (`https://thanawit1995.github.io/myfinance/`)

- [x] **Money BIG PLAN (Excel 2020-2023) Importer, Endowment Insurance Asset, Cash Flow Card & Net Worth Breakdown**:
  - **1. หน้าต่างพรีวิวแบบเต็มจอ (Full-Screen Import Previews)**:
    - ปรับหน้าต่างพรีวิวการนำเข้าของ `NotionInvestPreviewDialog`, `NotionFundsPreviewDialog`, และ `NotionGoldPreviewDialog` เป็นแบบ Full-Screen (`Dialog.fullscreen`) กว้างเต็มจอ เห็นคอลัมน์ครบทุกแถว (เรต USD/THB, ต้นทุนบาท, บัญชีต้นทาง) พร้อม Scrollbar ทั้งแนวตั้งและแนวนอน และช่องเลือกทั้งหมด (Select All)
  - **2. รองรับไฟล์ประวัติเรตแลกเปลี่ยน Invest-Stocks (`Invest-Stocks_USDTHB_Historical_Rates.csv`)**:
    - ตรวจจับคอลัมน์ `USDTHB Rate` และ `Invested (USD)` โดยอัตโนมัติ
    - คำนวณจำนวนหุ้น (`Shares`) จากตารางอ้างอิงประวัติศาสตร์ให้อัตโนมัติ ผู้ใช้ไม่ต้องแก้คอลัมน์ใน CSV เอง
  - **3. ระบบ Rollback และปุ่มล้างข้อมูลที่ไม่มี Batch**:
    - รองรับการ Rollback ธุรกรรมหุ้น/กองทุน/ทองคำที่นำเข้าใหม่อย่างปลอดภัย
    - เพิ่มปุ่มคลิกเดียวในหน้าประวัติการนำเข้า (`ImportHistoryScreen`) เพื่อรีเซ็ต/ล้างข้อมูลการลงทุนที่เคยนำเข้ามาก่อนหน้านี้และไม่มี Batch ID ให้สะอาดเรียบร้อย
  - **4. ปรับหน้าบัญชี: บัตร "กระแสเงินสด" (Cash Flow / Liquid Cash)**:
    - เปลี่ยนชื่อการ์ดบนสุดของหน้าบัญชี (`AccountsScreen`) เป็น **"กระแสเงินสด"**
    - คำนวณเฉพาะผลรวมของเงินฝากธนาคาร/เงินสด (อนุญาตให้ติดลบได้) โดยไม่นำมูลค่าพอร์ตการลงทุนมารวม
  - **5. หน้าแรก (Home Screen): แยกแจกแจงสินทรัพย์สุทธิอย่างชัดเจน**:
    - ในส่วนความมั่งคั่งสุทธิ (Financial Position) แยกแถวด้านล่างให้เห็นชัดเจน: **`เงินสด/เงินฝาก`** และ **`พอร์ตลงทุน`** พร้อมแสดงยอดรวมสินทรัพย์สุทธิที่ถูกต้อง
  - **6. ผู้นำเข้าประวัติย้อนหลัง Money BIG PLAN (Excel 2020 - ส.ค. 2023)**:
    - พัฒนา `MoneyBigPlanParser` รองรับการอ่านไฟล์ `.xlsx` (แผ่นงาน 2020, 2021, 2022, 2023 โดยสิ้นสุดที่เดือนสิงหาคม 2023 ก่อนเริ่มใช้ Notion)
    - คำนวณผลบวกลบคูณหารในช่องข้อความอัตโนมัติ (เช่น `17442+3077` หรือ `24000+1312.5+6000`)
    - ลงบัญชี **SCB** ทุกรายการทั้งรายรับและรายจ่าย
    - ข้ามรายการลงทุนทั้งหมด (`กองทุน/หุ้น`, `Cryptocurrency`, `SSF`, `RMF`) เนื่องจากบันทึกใน Notion แล้ว
    - **การจัดการประกันชีวิตแบบออมทรัพย์ (Endowment Insurance)**: เบี้ยประกัน 45,000 บาท/ปี จะถูกบันทึกเป็นการโอน (Transfer) เข้าบัญชีสินทรัพย์ **`ประกันออมทรัพย์ (เมืองไทยประกันชีวิต)`** พร้อมติดแท็ก `deduction:life_insurance` ทำให้สินทรัพย์สุทธิไม่ลดลง และระบบรายงานภาษีคำนวณลดหย่อนภาษีได้ครบถ้วน
    - สร้างหน้าต่างพรีวิวเต็มจอ `MoneyBigPlanPreviewDialog` พร้อมแถบสรุปยอดและตัวกรองประเภท
  - **7. การทดสอบและการรับรองคุณภาพ**:
    - `flutter test`: ผ่านทั้งหมด **168/168 tests passed** (100%)
    - `flutter analyze`: **0 errors, 0 warnings**

  - **1. หน้าพอร์ตการลงทุน (Portfolio Screen)**:
    - ออกแบบแถบควบคุมเหลือเพียง 2 ปุ่มชัดเจน: **ปุ่มตัวกรอง (Filter)** และ **ปุ่มเรียงลำดับ (Sorting)**
    - ไม่มีการ์ดสรุปหลายหมวดมากองให้รกหน้าจอ การ์ดสรุปหลักคำนวณเงินต้น, มูลค่าตลาดรวม, และกำไร/ขาดทุนสุทธิ **แบบไดนามิก** ตามประเภทสินทรัพย์ที่ผู้ใช้เลือกกรองทันที
    - จัดเรียงตามมูลค่าสินทรัพย์จากมากไปน้อย (Market Value Descending) เป็นค่าเริ่มต้น
  - **2. หน้าภาพรวมทางการเงิน (Financial Summary Screen) & การเจาะลึกธุรกรรม (Transaction Drill-down)**:
    - แตะที่การ์ด **รายรับ (Income)** หรือ **รายจ่าย (Expense)** เพื่อเปิดหน้า `TransactionListScreen` ที่กรองเฉพาะช่วงเวลาและประเภทรายการนั้นทันที
    - แตะที่รายการหมวดหมู่รายรับ/รายจ่ายแต่ละอัน เพื่อเจาะลึกดูธุรกรรมย่อยในหมวดหมู่นั้นตามช่วงเวลา
    - เพิ่มแอนิเมชันเปลี่ยนเดือน/ช่วงเวลาด้วย `SlideTransition` + `AnimatedSwitcher` นุ่มนวล ไม่รีเฟรชหน้าจอทั้งหมด
  - **3. สินทรัพย์สุทธิ (Net Worth Single Source of Truth)**:
    - ปรับปรุง `AccountsDao.getTotalNetWorthSatang()` ให้ดึงมูลค่าพอร์ตการลงทุนปัจจุบันจาก `InvestmentsDao` รวมเข้ากับเงินฝากในบัญชีธนาคารทุกสกุลเงิน (THB + USD + FCD) โดยอัตโนมัติ
    - แสดงหมวดหมู่ "พอร์ตการลงทุน" พร้อมมูลค่ารวมและปุ่มแตะเพื่อไปหน้าพอร์ตในหน้าบัญชี (`AccountsScreen`)
  - **4. ประวัติการนำเข้าไฟล์ CSV & ระบบยกเลิกการนำเข้า (Rollback)**:
    - ปรับปรุง `NotionInvestImportExecutor`, `NotionFundsImportExecutor`, และ `NotionGoldImportExecutor` ให้บันทึก Batch ID ลงตาราง `import_batches` ทุกครั้งที่นำเข้า
    - ปรับปรุง `ImportBatchesDao.rollbackBatch()` ให้ลบ `InvestmentLots` ที่เชื่อมโยงกับธุรกรรมในชุดนั้นอย่างปลอดภัยก่อนลบธุรกรรม พร้อมคำนวณ FIFO ใหม่ให้อัตโนมัติ ป้องกัน Foreign Key Error
    - เพิ่มปุ่ม "ดูประวัติการนำเข้า (Rollback)" ในกล่องข้อความแจ้งเตือนสำเร็จของการนำเข้าหุ้น, กองทุน และทองคำ
    - เพิ่มเมนู "ประวัติการนำเข้าและย้อนกลับ (Import History & Rollback)" ในหน้าการตั้งค่า (`SettingsScreen`)
  - **5. ปรับปรุงอัตราแลกเปลี่ยนการนำเข้าหุ้น Notion (Notion Invest Stock FX Rate)**:
    - ถอดเรตคงที่ 33.65 ออก และรองรับการอ่านเรตจริงจากคอลัมน์ `USDTHB Rate` ในไฟล์ CSV
    - ใส่ตารางอ้างอิงอัตราแลกเปลี่ยนประวัติศาสตร์ครบทั้ง 21 รายการตามไฟล์ `Invest-Stocks_USDTHB_Historical_Rates.csv`
    - เพิ่มระบบคำนวณจำนวนหุ้น (Shares) อัตโนมัติหากนำเข้าไฟล์สรุปเรตแลกเปลี่ยนที่ไม่มีคอลัมน์ Shares
  - **6. การทดสอบและการรับรองคุณภาพ**:
    - `flutter test`: ผ่านทั้งหมด **166/166 tests passed** (100%)
    - `flutter analyze`: **0 errors, 0 warnings**

- [x] **Notion Import Enhancements (Notion_expense & Notion_invest with Fixed 33.65 FX Rate)**:
  - **1. ปรับปรุงการนำเข้า Notion_expense (รายจ่าย)**:
    - เพิ่มการแม็ปบัญชี: `'money'`, `'online banking'`, `'online_banking'`, `'onlinebanking'` $\rightarrow$ บัญชี **`SCB`** อัตโนมัติ (หากไม่มีให้สร้างบัญชี SCB)
    - เพิ่มการคลีนคอลัมน์บัญชี (Account/Wallet) ด้วย `cleanNotionRelation` ตัดลิงก์ URL และ Emoji ออกให้เป็นชื่อที่ถูกต้อง
    - เพิ่มการแม็ปหมวดหมู่: `'ทั่วไป'`, `'general'`, และแถวที่ไม่มีหมวดหมู่ $\rightarrow$ หมวดหมู่ **`ค่าใช้จ่ายอื่นๆ`** (`Other Expense`)
  - **2. ปรับปรุงการนำเข้า Notion_invest (การลงทุน)**:
    - **กำหนดอัตราแลกเปลี่ยนคงที่ (Fixed Rate)**: ใช้อัตราแลกเปลี่ยน **`33.650000`** บาท/USD สำหรับรายการลงทุนต่างประเทศ (หุ้น และ ทองคำ) ตามความต้องการของผู้ใช้
    - **กองทุนรวม (Mutual Funds)**: เงิน THB ตัดจากบัญชี **`SCB`**
    - **ทองคำ (Gold)**: เงิน USD อัตราแลกเปลี่ยน 33.65 ตัดจากบัญชี **`Dime! FCD`**
    - **หุ้นต่างประเทศ (Stocks)**: คัดแยกบัญชีตัดเงินตามช่อง Text ใน Notion:
      - `THB` $\rightarrow$ ตัดจากบัญชี **`Dime! Save`** (คำนวณหักเป็นเงินบาท THB ตามเรต 33.65)
      - `FCD` $\rightarrow$ ตัดจากบัญชี **`Dime! FCD`** (USD)
      - `USD` หรือ `ปันผล` $\rightarrow$ ตัดจากบัญชี **`Dime! USD`** (USD)
  - **3. การตรวจสอบ & ผลลัพธ์**:
    - เพิ่มและปรับปรุง Unit Tests: `test/import/notion_category_mapper_test.dart`, `test/import/notion_invest_parser_test.dart`, `test/features/notion_invest_funds_gold_test.dart`, `test/features/csv_import_executor_test.dart`
    - `flutter analyze`: **0 errors, 0 warnings**
    - `flutter test`: ผ่านทั้งหมด **165/165 tests passed** (100%)
    - บิลด์เวอร์ชัน Web Release สำเร็จสมบูรณ์ (`flutter build web --release`)

- [x] **Auto Credit Card Settle (Historical Debt < 24 ส.ค. 69) & Encrypted Backup Inspection Fix**:
  - **1. ตัดยอดหนี้ประวัติศาสตร์ของบัตรเครดิตอัตโนมัติ (Credit Card Historical Debt Settlement)**:
    - เพิ่มฟังก์ชัน `settleHistoricalDebt` และ `getHistoricalDebtSatang` ใน `CreditCardDao` สำหรับคำนวณยอดค้างชำระก่อน 24 ส.ค. 2569 (วันตัดรอบ 23 ส.ค. 2569 เวลา 23:59:59) และบันทึกรายการหักล้างยอดประวัติศาสตร์เป็นธุรกรรมโอนเงิน (Transfer) เข้าบัตรเครดิตโดยตรง (`sourceAccountId: null`)
    - รักษารายการธุรกรรมย้อนหลัง 595 รายการ (ตั้งแต่ปี 2023) และสถิติรายจ่าย/หมวดหมู่เดิมไว้ครบถ้วน 100%
    - เพิ่มแบนเนอร์แจ้งเตือนและปุ่มคลิกเดียว *"ตัดยอดประวัติศาสตร์ (ก่อน 24 ส.ค. 69)"* ในหน้าสรุปบัตรเครดิต (`CreditCardSummaryScreen`) สำหรับฐานข้อมูลที่มีอยู่แล้ว
    - เพิ่มระบบตัดยอดอัตโนมัติทันทีหลังนำเข้า Notion (`ImportExecutor`) พร้อม map บัญชี `'credit card'`, `'credit_card'`, `'บัตรเครดิต'` เข้าสู่บัญชีบัตรเครดิตที่ถูกต้อง
    - ผลลัพธ์: บัตรเครดิตแสดงเฉพาะ 2 รอบบิลล่าสุดตามที่ต้องการ คือรอบก่อนหน้า (24/8/69 - 23/9/69) และรอบปัจจุบัน (24/9/69 เป็นต้นไป)
  - **2. แก้ไขการตรวจสอบไฟล์สำรองข้อมูล (Backup Restore Inspection Web Fix)**:
    - แก้ไขปัญหาข้อผิดพลาด `ไฟล์ไม่ถูกต้อง: ไฟล์ที่เลือกไม่ใช่ฐานข้อมูล SQLite ของ MyFinance` บนเว็บ
    - ปรับปรุง `backup_inspector_stub.dart` ให้ตรวจจับ Header การเข้ารหัส AES-256 (`MYFINANCE_ENC_V1`) และถอดรหัสตรวจสอบข้อมูลก่อนยืนยันความถูกต้องของไฟล์ ทำให้การกู้คืนไฟล์สำรองข้อมูลบนเว็บเบราว์เซอร์ทำงานได้อย่างราบรื่น
  - **3. การตรวจสอบ & ทดสอบ**:
    - เพิ่ม Unit Tests ใน `test/features/credit_card_engine_test.dart` และ `test/core/backup_inspect_stub_test.dart`
    - `flutter analyze`: **0 errors, 0 warnings**
    - `flutter test`: ผ่านทั้งหมด **163/163 tests passed** (100%)
    - บิลด์เวอร์ชันเว็บสำเร็จสมบูรณ์ (`flutter build web --release`)

- [x] **Auto Investment Category for Buy Trades, Action Button Cleanup & Release Build**:
  - **1. หมวดหมู่ "การลงทุน" สำหรับการซื้อสินทรัพย์ (Auto Investment Expense Category)**:
    - เพิ่มฟังก์ชัน `getOrCreateInvestmentExpenseCategory()` ใน `CategoriesDao` เพื่อสร้าง/เรียกใช้หมวดหมู่รายจ่าย "การลงทุน" (Investment)
    - ปรับปรุง `InvestmentsDao.recordBuyTrade()` ให้กำหนด `categoryId` เป็นหมวดหมู่ "การลงทุน" ลงใน ledger transaction โดยอัตโนมัติ
    - เพิ่ม Unit Test ครอบคลุมการบันทึกหมวดหมู่นี้ใน `test/features/investments_dao_test.dart`
  - **2. ตัดปุ่มส่วนเกินออกตามรูปภาพที่ผู้ใช้แจ้ง (UI Cleanup)**:
    - หน้าพอร์ตการลงทุน (`portfolio_screen.dart`): ตัดปุ่มด่วน 3 ปุ่มในหน้าถือครองออก (`+ เพิ่มสินทรัพย์`, `อัปเดตราคาตลาด`, `บันทึกเงินปันผล`) เพื่อให้หน้าจอสะอาดตา ไม่ซ้ำซ้อนกับเมนูด้านบน
    - หน้าแรก (`vault_home_screen.dart`): ตัดปุ่มค้นหาและปุ่มตั้งค่าที่มุมขวาบนของ Header ออกตามภาพ
  - **3. การตรวจสอบ & ผลิตภัณฑ์**:
    - `flutter analyze`: **0 errors, 0 warnings**
    - `flutter test`: ผ่านทั้งหมด **158/158 tests passed** (100%)
    - อัปเดตขึ้น GitHub (`origin main`)
    - สร้างไฟล์ Android APK (`flutter build apk --release`)

- [x] **UI Overhaul: Portfolio/Investments, Category Management & Budget/Project Dialogs**:
  - **1. เมนูการลงทุน (Investments & Portfolio)**:
    - **ลบปุ่มลอย (FAB) "ซื้อ / ขาย"** ออกจากทุกหน้าและทุกแท็บของเมนูการลงทุน เพื่อไม่ให้บดบังข้อมูล
    - **ปรับหน้าต่าง "เพิ่มสินทรัพย์ใหม่" (`AssetFormDialog`)**: เปลี่ยนเป็นหน้าจอเต็ม (Full Screen `Scaffold`) กว้างขวาง มี AppBar และปุ่มบันทึกด้านล่าง
    - **ปรับหน้าต่าง "บันทึกเงินปันผล/ดอกเบี้ย" (`DividendIncomeDialog`)**: เปลี่ยนเป็นหน้าจอเต็ม (Full Screen `Scaffold`) ใช้งานสะดวกสบาย
    - **แก้ปัญหาข้อความตกขอบ/ล้นกรอบ**:
      - TabBar ด้านบน: เปิดใช้งาน `isScrollable: true` และ `tabAlignment: TabAlignment.center` ทำให้ชื่อแท็บไม่ถูกบีบหรือตัดขาด
      - Quick Action Buttons: ใช้ `Wrap` จัดวางปุ่ม "เพิ่มสินทรัพย์", "อัปเดตราคาตลาด", "บันทึกเงินปันผล" ทำให้ปุ่มไม่ตกขอบขวาของจอ
      - ลบข้อความ Subtitle `"แตะเพื่อจัดการ Lot หรือซื้อขาย"` ใต้หัวข้อ "รายการสินทรัพย์ที่ถืออยู่"
      - Badge กำไรที่รับรู้แล้ว (+฿150.00) ในแท็บ Realized P&L: ปรับให้ใช้ `Wrap` ให้อยู่ภายในการ์ด ไม่เลยกรอบขวา
      - ปุ่ม "เปลี่ยนเดือน" ในหน้า "อัปเดตราคาตลาดประจำเดือน" (`MonthlyValuationScreen`): ปรับใช้ `Wrap` ไม่หลุดล้นขอบการ์ด
  - **2. หน้าจัดการหมวดหมู่ (Categories Management)**:
    - ลบแถบคำแนะนำด้านบน ("กดค้างแล้วลากเพื่อจัดลำดับ...") ออก
    - ซ่อนไอคอนดวงตา, ถังขยะ และจุดลาก 6 จุดออกจากการ์ดหมวดหมู่ เหลือเฉพาะ **ปุ่มดินสอ** ปุ่มเดียว
    - รองรับการแตะค้างที่การ์ดเพื่อลากสลับตำแหน่งได้ตามปกติ
    - เมื่อแตะการ์ดหรือกดปุ่มดินสอ จะเปิดหน้าแก้ไขหมวดหมู่ (`CategoryFormDialog` แบบเต็มจอ) ซึ่งมีปุ่ม **"ซ่อนหมวดหมู่นี้"** และหากเป็นหมวดหมู่ที่ผู้ใช้สร้างเองจะมีปุ่ม **"ลบหมวดหมู่"** (รองรับทั้งรายรับและรายจ่าย)
  - **3. หน้าต่างสร้างโครงการและงบประมาณ (Budgets & Projects Dialogs)**:
    - ปรับขยายขนาดกรอบ Dialog ให้กว้างขึ้น (`insetPadding` สบายตา และความกว้าง 440px)
    - กล่องเลือกระยะเวลาโครงการ: ปรับเป็น 2 การ์ดคู่ซ้าย-ขวา แสดงป้าย "วันเริ่มต้น" / "วันสิ้นสุด" พร้อมวันที่เต็มชัดเจน (เช่น `26/09/2026`) ไม่ถูกตัดทอนหรือเป็นจุดไข่ปลา `...`
  - **การทดสอบความถูกต้อง**:
    - `flutter analyze`: **No issues found! (0 error, 0 warning)**
    - `flutter test`: ผ่านทั้งหมด **158/158 tests passed** (100%)

- [x] **Bug Fixes & Financial Reporting Enhancements (Web & Mobile)**:
  - **1. ป๊อปอัปแจ้งเตือนปิดอัตโนมัติใน 5 วินาที (Auto-dismiss SnackBar)**:
    - เพิ่มตัวจับเวลา `Future.delayed(Duration(seconds: 5))` เพื่อสั่งปิด `hideCurrentSnackBar()` โดยตรง ป้องกันปัญหา SnackBar ค้างบนเบราว์เซอร์
  - **2. แก้ไขหน้าต่างซื้อ-ขายสินทรัพย์ลงทุนไม่โหลด (Invest Trade Screen Fix)**:
    - แก้ไขสาเหตุ Error จากการจัดรูปแบบวันที่ด้วยภาษาไทยที่ยังไม่ได้โหลดข้อมูล Locale บน Flutter Web โดยเพิ่ม `initializeDateFormatting()` ใน `main.dart` และ fallback รายชื่อเดือนภาษาไทย
    - เพิ่ม Unit / Widget Test ครอบคลุมการแสดงผลฟอร์มซื้อขายสินทรัพย์ลงทุน (`test/features/buy_sell_trade_test.dart`)
  - **3. แก้ไขยอดบัตรเครดิตให้อัปเดตทันทีแบบเรียลไทม์ (Credit Card Realtime Balance)**:
    - เชื่อมต่อ `transactionsVersionProvider` เข้ากับ `VaultHomeScreen`, `AccountsScreen`, และ `CreditCardSummaryScreen` เพื่อให้หน้าจอรับรู้ทุกการบันทึกรายการใหม่ทันที
    - ปรับปรุงการคำนวณยอดหนี้บัตรเครดิตบนหน้าหลักให้รวมยอดค้างชำระทั้งหมด (`totalDebtSatang`) ไม่ตกหล่นแม้รายการจะอยู่ต่างรอบบิล
    - ปรับปรุงการตรวจจับธุรกรรมของบัตรเครดิตให้ครอบคลุมทั้งค่าใช้จ่าย, การโอน, และเงินคืน
  - **4. คำนวณสินทรัพย์สุทธิ (Net Worth) รวมมูลค่าพอร์ตการลงทุน (Unrealized Profit/Loss)**:
    - ปรับปรุง `getTotalNetWorthSatang` ใน `AccountsDao` ให้รองรับมูลค่าพอร์ตการลงทุน (`portfolioValueSatang`)
    - คำนวณความมั่งคั่งสุทธิ = เงินในบัญชีทั้งหมด + มูลค่าตลาดของพอร์ตลงทุน (ราคาปัจจุบัน x จำนวนหน่วยที่ถือครอง) ทำให้เมื่อซื้อหุ้น/กองทุน ยอดสินทรัพย์สุทธิจะไม่ลดลง แต่สะท้อนกำไรขาดทุนที่ยังไม่เกิดขึ้นจริง (Unrealized P/L)
    - แสดงข้อความรายละเอียดระบุมูลค่าพอร์ตลงทุนในการ์ดสินทรัพย์สุทธิของหน้ารวมบัญชีอย่างชัดเจน
  - **5. ยกเครื่องหน้ารายงานสรุปรายเดือน (Monthly Summary Screen Overhaul)**:
    - ลบข้อความและไอคอนคำแนะนำการปัดซ้ายขวา (`ปัดจอซ้าย-ขวา เพื่อเปลี่ยนช่วงเวลา`) ออก
    - รวมยอดสรุป รายรับ, รายจ่าย, เงินลงทุน, เงินออมสุทธิ และ อัตราการออม เข้าไว้ด้วยกันในการ์ดสรุปการเงินเดียว (`_buildUnifiedSummaryCard`)
    - แทนที่กราฟแท่งแนวตั้งเดิมด้วย กราฟแผนภูมิแท่งแนวนอน (Horizontal Bar Chart) ที่ประหยัดพื้นที่แนวตั้ง และแสดงสัดส่วนกระแสเงินสดชัดเจน
  - **6. นำกล่องคำแนะนำ Chrome ในหน้า Backup & Restore ออก**:
    - ลบกล่องคำแนะนำ `ทำไม Chrome ในมือถือถึงเปลี่ยนโฟลเดอร์ไม่ได้?...` ออกตามคำขอ ทำให้หน้าสำรองข้อมูลกระชับ สะอาดตา
  - **การทดสอบความถูกต้อง**:
    - `flutter analyze`: **No issues found! (0 error, 0 warning)**
    - `flutter test`: ผ่านทั้งหมด **157/157 tests passed** (100%)
    - `flutter build web --release --base-href /myfinance/`: ผ่านสมบูรณ์ 100%

- [x] **Comprehensive UI/UX Enhancements, Credit Card Statement Cycles, Account Renaming & Advanced Financial Reports**:
  - **1. ปิดหน้าบันทึกด่วนอัตโนมัติ (Quick Add Auto-Close) & ปรับเวลาแจ้งเตือน 5 วินาที**:
    - ปรับปรุง `QuickAddScreen` ให้ปิดหน้าจอลงทันทีหลังกดบันทึกสำเร็จ (Auto-dismiss / Pop) กลับไปยังหน้าที่ผู้ใช้เปิดค้างไว้
    - ตั้งเวลาการแสดงผลแถบแจ้งเตือน (SnackBar) ยืนยันการบันทึกสำเร็จให้คงอยู่พอดีที่ 5 วินาที (`Duration(seconds: 5)`)
  - **2. แก้ไขชื่อบัญชีได้ (Editable Account Name)**:
    - เพิ่มฟังก์ชัน `updateAccountName` ใน `AccountsDao` พร้อม unit test
    - เพิ่มปุ่มไอคอนดินสอแก้ไขชื่อบัญชีในหน้าต่างรายละเอียดบัญชี (`AccountDetailScreen`)
    - รองรับการกดค้าง (Long Press) ที่การ์ดบัญชีในหน้ารวมบัญชี (`AccountsScreen`) เพื่อเปลี่ยนชื่อบัญชีได้ทันทีอย่างสะดวกรวดเร็ว
  - **3. ปรับปรุงหน้าจอบัตรเครดิต & เพิ่มระบบรอบบิลย้อนหลัง & ปุ่มชำระหนี้ (Credit Card Overhaul)**:
    - แก้ไขสีพื้นหลังและการแสดงผลในธีมมืด (VAULT theme) ให้ตัวอักษรคมชัด ไม่จมหรือกลืนกับสีกรอบ
    - เพิ่มระบบคำนวณและแสดงผลรอบบิลย้อนหลังสูงสุด 6 รอบบิล พร้อมแถบเลือกดูรอบบิล (Cycle Chips: รอบปัจจุบัน, รอบก่อนหน้า, และรอบบิลย้อนหลังตามเดือน)
    - แก้ไขให้รายการรูดบัตรเครดิตล่าสุดแสดงผลในหน้ารวมรายการของรอบบิลอย่างถูกต้อง ครบถ้วน
    - เพิ่มปุ่ม "ชำระหนี้" (Pay Credit Card) พร้อมหน้าต่างบันทึกการชำระหนี้จากบัญชีเงินฝากไปยังบัตรเครดิต และอัปเดตยอดคงค้างทันที
  - **4. ปรับแต่ง Dialog งบประมาณรายเดือน & โครงการพิเศษ (Budget Dialog Polish)**:
    - แก้ไข Dropdown เลือกหมวดหมู่ในหน้าเพิ่มงบประมาณ ไม่ให้ข้อความหมวดหมู่ยื่นล้นออกนอกกรอบ Dialog (`isExpanded: true` และ `TextOverflow.ellipsis`)
    - แก้ไขหน้าต่างสร้างโครงการพิเศษ: ปรับกล่องเลือกช่วงเวลา (วันเริ่มต้น - วันสิ้นสุด) ให้สวยงาม ไม่มีการตัดคำตกบรรทัด
  - **5. ปรับปรุงระบบซื้อ-ขายสินทรัพย์ลงทุน (Invest Buy/Sell Dialog Fix)**:
    - โหลดรายการสินทรัพย์และบัญชีล่วงหน้าใน `initState` ป้องกันปัญหาหน้าต่างรีเซ็ตข้อมูลขณะพิมพ์ตัวเลข
    - แก้ไขการปิด context ของ modal sheet และเพิ่มปุ่มทางเลือกในการเพิ่มสินทรัพย์ใหม่ทันทีหากยังไม่มีสินทรัพย์ในพอร์ต
  - **6. ยกเครื่องหน้ารายงานการเงิน & สรุปรายเดือน (Financial Reports & Gestures Overhaul)**:
    - **การปัดหน้าจอแนวนอน (Horizontal Swipe Navigation)**: รองรับการปัดซ้าย-ขวาเพื่อเลื่อนดูข้อมูลเดือน/ช่วงเวลาถัดไปหรือก่อนหน้าได้อย่างเป็นธรรมชาติ
    - **ตัวเลือกมุมมองช่วงเวลา (Granularity Selector)**: เลือกระยะเวลาการสรุปได้ 7 รูปแบบ — รายวัน, สัปดาห์, เดือน, ไตรมาส, ปี, ทั้งหมด, และกำหนดช่วงวันที่เอง (Custom Date Range)
    - **กราฟเปรียบเทียบ รายรับ vs รายจ่าย (Income vs Expense Bar Chart)**: แสดงกราฟแท่งเปรียบเทียบยอดรวมรายรับและรายจ่ายในแต่ละช่วงเวลาด้วย `fl_chart`
    - **สัดส่วนรายรับ/รายจ่ายแยกตามหมวดหมู่ (Category Breakdown)**: แสดงรายการหมวดหมู่พร้อมเปอร์เซ็นต์ส่วนแบ่งและหลอด Progress bar สีสันสวยงาม สามารถสลับดูระหว่าง "รายจ่าย" หรือ "รายรับ" ได้
  - **การทดสอบความถูกต้อง**:
    - `flutter analyze` ผ่านฉลุย **No issues found! (0 error, 0 warning)**
    - `flutter test` ผ่านทั้งหมดครบถ้วน **156/156 tests passed** (100%)
    - `flutter build web --release --base-href /myfinance/` คอมไพล์ผ่านฉลุย 100%

- [x] **Major UI Overhaul, Navigation Bar Restructure, Direct Quick Add, Full-Page Invest & Category Drag-to-Reorder**:
  - **1. ปรับไอคอนแอปและภาพโลโก้ใหม่ทั้งหมด (New Visual Brand & App Icons)**:
    - ติดตั้งภาพการ์ตูนกราฟิกคู่รักกับน้องแมวและกราฟการเติบโตทางการเงินลงในไอคอนแอปของ Android ทุกขนาด (`mipmap-mdpi` ถึง `mipmap-xxxhdpi`), Favicon และ Web PWA Icons (`Icon-192`, `Icon-512`, maskable)
    - เพิ่มไอคอนโลโก้ในรูปแบบ Badge Avatar บริเวณมุมบนซ้ายของหน้าจอหลัก (`VaultHomeScreen`) ทั้งในธีม VAULT และธีม LUMI รวมถึงแถบเมนูหลักของเวอร์ชัน Desktop
  - **2. รื้อถอนปุ่มลอย (FAB) ออกจากทุกหน้า**:
    - ลบปุ่มลอยบันทึกรายการออกจากหน้า Home และหน้า Money
    - ลบปุ่มลอย "เพิ่มบัญชี" ออกจากหน้าบัญชี (`AccountsScreen`) โดยยังคงปุ่ม `+` ใน AppBar ให้ใช้งานได้อย่างสะดวก
    - ลบปุ่มลอย "ตั้งงบหมวดหมู่ / สร้างโครงการใหม่" ออกจากหน้าจอ Budget (`BudgetScreen`)
  - **3. ปรับโครงสร้างเมนูหลัก (Bottom Navigation Bar) & ปุ่ม Quick Add ตรงกลาง**:
    - ตัดเมนู `Plan` ออกจากแถบเมนูหลักด้านล่าง (เนื่องจากมีให้เข้าถึงได้ครบถ้วนในเมนู "เพิ่มเติม" / Settings อยู่แล้ว)
    - เพิ่มปุ่มกดด่วนทรงกลมเครื่องหมาย `+` เด่นชัดอยู่ตรงกึ่งกลางของแถบเมนูหลัก (หน้าแรก, การเงิน, [+], การลงทุน, เพิ่มเติม)
    - เมื่อแตะปุ่ม `+` ระบบจะเด้งเปิดหน้าบันทึกรายจ่าย (`QuickAddScreen` ในโหมด Expense) ทันทีอย่างรวดเร็ว
  - **4. ปรับหน้าจอ Budget ให้กะทัดรัดและประหยัดพื้นที่**:
    - ตัด AppBar ด้านบนใน `BudgetScreen` ที่ซ้อนกับแท็บของ Money ออกจนหมด
    - ปรับแถบสลับระหว่าง "งบประมาณรายเดือน" กับ "โครงการพิเศษ" ให้เป็นแถบสลับทรงแคปซูลขนาดเล็กกะทัดรัด (สูงเพียง 36px) ประหยัดพื้นที่หน้าจออย่างมาก
    - ย้ายปุ่มจัดการหมวดหมู่และปุ่ม `+` เพิ่มงบประมาณ/สร้างโครงการมาจัดวางเคียงข้างแถบสลับอย่างสวยงาม
  - **5. ปรับหน้าจอซื้อ-ขายสินทรัพย์ลงทุน (Add Invest) เป็นแบบเต็มหน้าจอ (Full Page)**:
    - ยกเลิกการแสดงผลแบบ AlertDialog กรอบลอยเดิมที่คับแคบและตกขอบ
    - พัฒนาเป็นหน้าจอใหม่เต็มหน้า (`BuySellTradeScreen`) ตามดีไซน์เดียวกับหน้า Quick Add
    - รองรับการคำนวณและสรุปยอดเงินสุทธิ การกรอกราคา/หน่วย ค่าธรรมเนียม เรต FX พร้อมปุ่มยืนยันขนาดใหญ่ด้านล่าง
  - **6. จัดลำดับหมวดหมู่แบบลากวาง (Drag-and-Drop Category Reordering) พร้อมอัปเดต Schema v10**:
    - เพิ่มคอลัมน์ `sort_order` ในตาราง `categories` พร้อม Database Migration สู่ Version 10
    - ในหน้า "จัดการหมวดหมู่" ผู้ใช้สามารถกดค้างแล้วลาก (Long-press & drag) เพื่อจัดลำดับหมวดหมู่ได้ตามใจชอบ โดยระบบจะบันทึกลง SQLite ทันที
    - หน้าบันทึกด่วน (`QuickAddScreen`) และหน้าต่างเลือกหมวดหมู่ (`CategoryPickerSheet`) จะเรียงลำดับหมวดหมู่ตามที่ผู้ใช้จัดไว้ 100%
  - **การทดสอบความถูกต้อง**:
    - `flutter analyze` ผ่านฉลุย **No issues found! (0 error, 0 warning)**
    - `flutter test` ผ่านทั้งหมดครบถ้วน **154/154 tests passed** (100%)
    - `flutter build web --release --base-href /myfinance/` คอมไพล์ผ่านฉลุย 100%


  - **1. แก้ไขระบบสแกนลายนิ้วมือบน Chrome บน Android (WebAuthn / Passkeys)**:
    - แก้ไข Dart JS Interop annotation จาก `@JS('window.MyFinanceWebAuthn')` เป็น `@JS('MyFinanceWebAuthn')` เพื่อให้ Dart เชื่อมต่อไปยัง global object บนเบราว์เซอร์ได้อย่างถูกต้อง
    - ปรับปรุงการแปลง ArrayBuffer ของ Credential ID ด้วย `bufferToBase64Url` และ `base64UrlToUint8Array` ป้องกันปัญหา Padding error ใน `atob()`
    - ปรับ `userVerification` เป็น `preferred` เพื่อรองรับระบบล็อกหน้าจอและสแกนนิ้วบนอุปกรณ์ Android ทุกยี่ห้อ พร้อมแจ้งเตือนเป็นภาษาไทยกรณีเข้าเว็บผ่าน HTTP (ต้องเป็น HTTPS หรือ localhost ตามมาตรฐานความปลอดภัยสากล)
  - **2. เพิ่มพื้นที่แสดง Transactions ในหน้า Money**:
    - ลบปุ่มรายงาน (Report) และปุ่มเงินตกเบิกที่ซ้ำซ้อนออกจาก AppBar ด้านบน
    - ย่อกล่องค้นหาข้อความเดิมที่กินพื้นที่แนวตั้ง ให้กลายเป็นปุ่มไอคอนรูปแว่นขยาย (`Icons.search`) วางอยู่ข้างปุ่มตัวกรอง (`Icons.filter_list`)
    - ซ่อน/แสดงแถบค้นหาด้วยแอนิเมชันเปิด-ปิด (`AnimatedSize`) ลื่นไหล ไม่กินพื้นที่หน้าจอเมื่อไม่ได้ใช้งาน ทำให้พื้นที่แสดงรายการธุรกรรมเพิ่มขึ้นเกือบ 50%
  - **3. ปรับปรุงการเลือกหมวดหมู่ (Category Selection UX)**:
    - สร้าง `CategoryPickerSheet` แบบ Modal BottomSheet รองรับการค้นหาชื่อหมวดหมู่แบบเรียลไทม์ พร้อมไอคอนสวยงามและปุ่มสร้างหมวดหมู่ใหม่
    - นำมาแทนที่ `DropdownButtonFormField` เดิมในหน้าบันทึกด่วน (`QuickAddScreen`) และหน้าแก้ไขรายการ (`EditTransactionDialog`)
  - **4. ป้องกันการเผลอปิดแอปด้วยการปัด/กดย้อนกลับ (Double Back / Swipe Exit Confirmation)**:
    - ติดตั้ง `PopScope` ใน `MainShell`: เมื่อผู้ใช้ปัดขอบจอหรือกดย้อนกลับที่หน้าหลัก ระบบจะแจ้งเตือนแถบข้อความ "ปัดหรือกดย้อนกลับอีกครั้งเพื่อออกจากแอป" หากทำซ้ำภายใน 2 วินาทีถึงจะปิดแอป
  - **5. แอนิเมชันและ Micro-interactions ที่รวดเร็ว**:
    - เพิ่มแอนิเมชันเปลี่ยนแท็บเมนูหลักด้วย `AnimatedSwitcher` (Fade Transition 200ms) นุ่มนวลและตอบสนองทันใจ
    - เพิ่มระบบ Haptic Feedback ในปุ่มบันทึกธุรกรรม
  - **6. ปรับแต่งส่วนหัวและหน้าจอการตั้งค่า (Settings & Related Screens UI)**:
    - หัวข้อหน้าจอการตั้งค่า: เปลี่ยนเป็น `การตั้งค่า` (TH) / `Setting` (EN)
    - หน้ารายการประจำ (Recurring): ปรับสีกรอบ "กระแสเงินสด 30 วัน" ให้ใช้ `VaultTheme.surface` และตัวอักษรสีชัดเจน ไม่กลืนกับพื้นหลังมืด พร้อมย่นความยาวข้อความให้กระชับ
    - หน้าวางแผนภาษี (Tax Planning): ย่นชื่อหัวข้อ AppBar ให้สั้นกระชับเป็น "วางแผนภาษี"
    - หน้าติดตามเงินได้ต่างประเทศ (Foreign Remittance): ย่นชื่อหัวข้อ AppBar และย้ายเมนูเลือก "ปีที่นำเข้า" กับปุ่ม "ระบุจำนวนวันในไทย" ลงมาจัดวางในการ์ดควบคุมด้านบนของเนื้อหา body อย่างลงตัว ไม่เบียดกับหัวข้อ
  - **การทดสอบความถูกต้อง**:
    - `flutter analyze` ผ่านฉลุย **No issues found! (0 error, 0 warning)**
    - `flutter test` ผ่านทั้งหมดครบถ้วน **154/154 tests passed** (100%)
    - `flutter build web --release --base-href /myfinance/` คอมไพล์ผ่านฉลุย 100%

- [x] **Notion Income Work Period Alignment (P4P / Medical Shifts) & Webapp Biometrics (WebAuthn / Passkeys)**:
  - **1. จัดงวดรายรับ Notion ตามคอลัมน์ Monthly Overview (P4P & Shift Arrears)**:
    - ปรับปรุง `CsvImportParser` ให้ตรวจจับคอลัมน์ `Monthly Overview` ของ Notion: หากรายการรายรับ (เช่น P4P, ค่าเวร) ได้รับเงินในเดือนหนึ่ง (เช่น 25 กันยายน 2026) แต่งวดผลงานคือเดือนก่อนหน้า (เช่น `August 26`) วันที่ของรายการจะถูกจัดให้อยู่ในเดือนของงวดงาน (`2026-08-25`) ทันที
    - มีการต่อท้ายหมายเหตุ `(รับเงินจริง: 25/09/2026)` ใน Note อัตโนมัติ เพื่อให้คงประวัติวันที่เงินโอนเข้าบัญชีจริง
    - ทำให้หน้า **Monthly Overview** ของเดือนสิงหาคมและกันยายนแสดงยอดรายรับตรงตามงวดผลงานจริง 100%
  - **2. ปรับปรุงข้อมูลรายรับเดิมในฐานข้อมูลอัตโนมัติ (Database Auto-Alignment on Startup)**:
    - เพิ่มฟังก์ชัน `alignIncomeDatesWithWorkPeriod()` ใน `TransactionsDao`
    - ผูกเข้ากับ `AppDatabase.beforeOpen`: เมื่อเปิดแอป ระบบจะตรวจสอบรายการรายได้เดิมที่เคยนำเข้าและมีงวดเดือนระบุไว้ หากวันที่ยังไม่ตรงงวด ระบบจะย้ายวันที่ให้ตรงงวดเดือนนั้นให้อัตโนมัติทันที
  - **3. รองรับการสแกนลายนิ้วมือ/ใบหน้าบน Webapp (WebAuthn / Passkeys)**:
    - สร้าง `WebBiometricService` รองรับมาตรฐานความปลอดภัยสากล WebAuthn (Passkeys) ผ่านเบราว์เซอร์
    - เมื่อเปิด Webapp บนมือถือ Android (ผ่าน Chrome), คอมพิวเตอร์ Windows (ผ่าน Windows Hello) หรือ iPhone/Mac (ผ่าน Safari/Touch ID/Face ID) ระบบจะสามารถเรียกตัวสแกนนิ้วของเครื่องเพื่อปลดล็อกเข้าเว็บได้ทันที
    - มีระบบแยกแพลตฟอร์มแบบ Conditional Export ไม่กระทบ Native และ Unit Tests
  - **การทดสอบความถูกต้อง**:
    - เพิ่ม Unit Tests ใน `test/features/notion_income_import_test.dart` และ `test/core/web_biometric_test.dart`
    - `flutter analyze` ผ่านฉลุย **No issues found! (0 error, 0 warning)**
    - `flutter test` ผ่านทั้งหมดครบถ้วน **154/154 tests passed** (100%)
    - `flutter build web --release --base-href /myfinance/` คอมไพล์ผ่านฉลุย 100%

- [x] **Code & Package Cleanup, AES-256 Encrypted Backups, Biometrics/PIN Security, Year-End Run-Rate Fix & Real Cash Income**:
  - **1. ปรับปรุงสูตรพยากรณ์รายจ่ายสิ้นปี (Year-End Run-Rate Projection Formula)**:
    - ปรับปรุงการคำนวณใน `RunRateCalculator` ให้คิดยอดประมาณการช่วงที่เหลือของเดือนปัจจุบัน (`remainingCurrentMonthProjection`) ร่วมกับยอดสะสมจริง (`accumulatedMonthExpenseSatang`) ทำให้ตัวเลขพยากรณ์สิ้นปีแม่นยำและสมจริงตลอดทั้งเดือน
    - มี Unit Tests รองรับครบถ้วนใน `test/features/run_rate_test.dart`
  - **2. แสดงเฉพาะรายรับจริงใน Monthly Overview (Real Cash Income & Accrued Income Exclusion)**:
    - ปรับการคำนวณใน `MonthlySummaryScreen`, `FinancialHealthDao` และ `FinancialReportsService` ให้คำนวณเฉพาะรายรับที่ได้รับเงินเข้าบัญชีจริงแล้ว (`isCleared == true`)
    - ยอดตกเบิกหรือเงินค้างรับ (`isCleared == false`) จะถูกแยกแสดงเป็นป้ายสถานะ "ตกเบิกค้างรับ" อย่างโปร่งใส ไม่นำมาปะปนกับรายรับจริง
    - มี Unit Tests รองรับใน `test/features/quick_add_accrued_income_test.dart`
  - **3. ยกระดับความปลอดภัย PIN, สแกนลายนิ้วมือ และ Android (PIN & Biometric Security)**:
    - เพิ่ม `android:allowBackup="false"` ใน `AndroidManifest.xml` ป้องกันการดูดฐานข้อมูลผ่านคำสั่ง ADB หรือ Google Cloud Backup อัตโนมัติ
    - ย้ายการเก็บสถานะสวิตช์เปิด/ปิด PIN และสแกนลายนิ้วมือจาก SharedPreferences ไปยัง `FlutterSecureStorage` (เข้ารหัส Keystore บนฮาร์ดแวร์) พร้อม Migration อัตโนมัติ
    - เพิ่มระบบ Rate Limiting ป้องกันการสุ่มรหัส PIN (Brute-Force Lockout): หากใส่ผิดติดต่อกัน 5 ครั้ง ระบบจะระงับการลอง 30 วินาที
    - เพิ่มระบบปลดล็อกด้วย **สแกนลายนิ้วมือ (Biometrics)** อัตโนมัติทันทีที่เปิดแอป (Cold Start) และเมื่อสลับกลับมาจากเบื้องหลัง (Resume After Timeout) หากไม่ผ่านสามารถกดสลับไปใส่ PIN สำรองได้
  - **4. ระบบเข้ารหัสไฟล์สำรองข้อมูล AES-256 (Encrypted Backups with Backward Compatibility)**:
    - สร้าง `BackupCryptoHelper` รองรับการเข้ารหัสไบนารี SQLite ด้วย AES-256-CBC, PKCS7 Padding, Random Salt 16 ไบต์, Random IV 16 ไบต์ และ Magic Header `MYFINANCE_ENC_V1`
    - ไฟล์สำรองอัตโนมัติในเครื่อง (Rolling Backups) จะถูกเข้ารหัสด้วย Master Key ประจำเครื่องเสมอ ป้องกันการนำไฟล์ไปเปิดดูด้วย DB Browser หรือโปรแกรมภายนอก
    - การส่งออกไฟล์สำรอง (Export) มีกล่องให้ผู้ใช้เลือกตั้งรหัสผ่านเพิ่มเติมสำหรับนำไปเปิดที่เครื่องอื่นได้ หรือเว้นว่างเพื่อใช้คีย์ของเครื่องเดิม
    - หน้ากู้คืนข้อมูล (Restore) จะตรวจจับไฟล์เข้ารหัสอัตโนมัติและแสดงกล่องถามรหัสผ่าน (Password Prompt) พร้อมรองรับไฟล์แบ็กอัป SQLite รุ่นเก่าที่ไม่เข้ารหัสได้แบบ 100% ย้อนหลัง (Backward Compatible)
  - **5. ทำความสะอาดโค้ด/แพ็กเกจที่ไม่ใช้งาน เพื่อให้แอปเบาลง (Clean up unused code, packages, and assets)**:
    - ลบไฟล์ระบบ Google Drive Sync เก่า และ Hybrid Backup ที่ไม่ได้ใช้งาน 10 ไฟล์
    - ถอดแพ็กเกจที่ไม่จำเป็นออกจาก `pubspec.yaml` (อาทิ `go_router`, `googleapis`, `google_sign_in`, `connectivity_plus`, `archive` รวม 15 แพ็กเกจที่เกี่ยวข้อง)
    - ลบไฟล์ภาพ PNG ที่ไม่ได้ใช้งานออกจาก `assets/images/`
  - **การทดสอบความถูกต้อง**:
    - `flutter analyze` ผ่านฉลุย **No issues found! (0 error, 0 warning, 0 info)**
    - `flutter test` ผ่านทั้งหมดครบถ้วน **151/151 tests passed** (100%)

- [x] **Notion Invest Import (Funds, Gold, Stocks) & 4-Decimal Trade Precision & Medical Tax 40(1) Update**:
  - **1. จัดหมวดหมู่ภาษีรายได้การแพทย์เป็น 40(1) ทั้งหมด**:
    - ปรับปรุงการจัดหมวดหมู่ภาษีในตัวนำเข้า CSV Notion: ค่าเวรโรงพยาบาลที่สังกัด (เวรเหมา/รายชั่วโมง), ค่า DF ที่ตรวจในโรงพยาบาลสังกัด, เงินส่งเสริมพิเศษ (เบี้ยกันดาร), ค่าตรวจสุขภาพ, และเงินหมื่นไม่ทำเวชฯ ให้นับเป็น **มาตรา 40(1)** ตามประมวลรัษฎากรว่าด้วยสัญญาจ้างแรงงานของสถานพยาบาลต้นสังกัด
    - คงเหลือเฉพาะคลินิก/โรงพยาบาลภายนอก (TTCM) ที่ยังคงเป็น **มาตรา 40(2)** และรายการ Top-up ที่ไม่คิดภาษี
  - **2. ปรับปรุง UI หน้ารายการธุรกรรม & แก้ไขชื่อเพี้ยนจาก Notion Relation**:
    - ซ่อนเวลา (เช่น `00:00`) ใน ListTile ของหน้ารายการธุรกรรมเพื่อความกระชับสะอาดตา โดยยังคงแสดงวันที่และเวลาครบถ้วนเมื่อกดเข้าไปดู/แก้ไขรายละเอียด
    - ปรับปรุง `ImportExecutor` ให้ตัดข้อความ Notion relation link (เช่น `(https://app.notion.com/...)`) และชื่อซ้ำในวงเล็บออกอัตโนมัติ
    - เพิ่มฟังก์ชัน `cleanDistortedNotionNotes()` ใน `TransactionsDao` ที่รันตอนเปิดแอปอัตโนมัติ (`beforeOpen`) เพื่อชำระข้อมูลเดิมที่เคย import เข้าไปแล้วให้สะอาดสวยงามทันที
  - **3. รองรับราคาซื้อขายและ NAV ทศนิยมละเอียด 4 หลัก (Decimal 4-Precision)**:
    - เพิ่มคอลัมน์ `price_per_unit_original` และ `price_per_unit_thb` ในตาราง `InvestmentLots`
    - เพิ่มคอลัมน์ `market_price_original` และ `market_price_thb` ในตาราง `AssetPrices`
    - เพิ่ม Database Migration Version 9 รองรับการอัปเกรดฐานข้อมูลอย่างปลอดภัย
    - ปรับปรุง `InvestmentsDao`, `FifoEngine`, ไดอะล็อกซื้อขาย (`buy_sell_trade_dialog.dart`) และหน้าประเมินมูลค่า (`monthly_valuation_screen.dart`) ให้คำนวณและแสดงราคาต่อหน่วยด้วยทศนิยมละเอียด 4 ตำแหน่ง (เช่น NAV `31.9043`) โดยยอดเงินรวมยังคงเก็บเป็น integer สตางค์ตามกฎ Rule 4 อย่างเคร่งครัด
  - **4. ระบบนำเข้าพอร์ตการลงทุนจาก Notion (Notion_invest Import Wizard)**:
    - สร้าง `NotionFundsParser` และ `NotionFundsImportExecutor` รองรับการนำเข้ากองทุนรวม (Mutual Funds: K-SET50, SCBFP-SSF, กบข. ฯลฯ) พร้อมบันทึก NAV ปัจจุบันและคำนวณต้นทุนต่อหน่วยแบบ Decimal
    - สร้าง `NotionGoldParser` และ `NotionGoldImportExecutor` รองรับการนำเข้าทองคำดิจิทัล (MST-GOLD 99.99%) คำนวณ USD, FX Rate และ THB Satang พร้อมบันทึกราคาตลาด
    - เพิ่มหน้าต่างพรีวิว `NotionFundsPreviewDialog` และ `NotionGoldPreviewDialog` ให้ผู้ใช้ตรวจสอบ/เลือกรายการก่อนกดยืนยัน
    - ปรับปรุง `ImportWizardScreen` ให้มีตัวเลือกแทมเพลต "Notion กองทุนรวม" และ "Notion ทองคำ" พร้อมระบบ Auto-detect คอลัมน์อัตโนมัติเมื่อเลือกไฟล์ CSV
  - **การทดสอบความถูกต้อง**:
    - เพิ่ม Unit Test ใหม่ใน `test/features/notion_invest_funds_gold_test.dart` และ `test/features/investments_dao_test.dart`
    - อัปเดตและรัน `flutter test` ผ่านทั้งหมด **158/158 tests passed** (100%)
    - `flutter analyze` ผ่านฉลุย **0 error, 0 warning**


- [x] **Project Files Cleanup & Android APK Build**:
  - **1. คอมไพล์ไฟล์ติดตั้ง Android APK (Release)**:
    - รันคำสั่ง `flutter build apk --release` พร้อมตั้งค่า Android SDK 36, minSdk 26
    - สร้างไฟล์ติดตั้ง [MyFinance.apk](file:///c:/Projects/myfinance/MyFinance.apk) (40.6 MB) วางไว้ที่รากของโปรเจกต์สำหรับนำไปติดตั้งบนโทรศัพท์และแท็บเล็ต Android
  - **2. ทำความสะอาดไฟล์และโฟลเดอร์ที่ไม่ใช้งาน (Clean Up Project Files)**:
    - ลบโฟลเดอร์ `windows/` ออกตามความประสงค์ของผู้ใช้ที่เน้นใช้งานเฉพาะ Webapp และ Android App
    - ลบโฟลเดอร์ CSV ของ Notion ที่ซ้ำซ้อน (`Notion_expense/`, `Notion_income/`, `Notion_invest/`) โดยยังคงรักษาโฟลเดอร์ต้นฉบับ `Notion data/` ไว้ตามที่ผู้ใช้เลือก
    - ลบไฟล์ APK เวอร์ชั่นเก่า (`OURS.apk`)
    - ล้างโฟลเดอร์แคช `build/` ได้พื้นที่หน่วยความจำในเครื่องคืนมากว่า **2.12 GB**
    - ลบไฟล์สคริปต์เก่า (`implementation_plan.md`, `upload_github.ps1`)
  - **การทดสอบความถูกต้อง**:
    - `flutter analyze` ผ่านฉลุย `No issues found!` (0 error, 0 warning)
    - `flutter test` ผ่านทั้งหมด `151/151 tests passed` (100%)

- [x] **Designated Backup Folder Auto-Sync & 3-Version Rolling Backup**:
  - **1. ระบบกำหนดและจดจำโฟลเดอร์สำหรับสำรองข้อมูล (Designated Backup Folder)**:
    - เมื่อเข้าหน้าสำรองข้อมูล ระบบจะให้ผู้ใช้เลือกโฟลเดอร์ปลายทางที่ต้องการ (เช่น Google Drive for Desktop, OneDrive หรือ Documents)
    - ระบบจะสร้างโฟลเดอร์ `MyFinance_Backup` ให้อัตโนมัติและจดจำตำแหน่งไว้ใน SharedPreferences
    - แสดงที่อยู่โฟลเดอร์บนหน้าจอ พร้อมปุ่ม "เปลี่ยนโฟลเดอร์" และปุ่ม "สำรองเวอร์ชั่นใหม่ตอนนี้"
  - **2. สำรองข้อมูลอัตโนมัติทุกครั้งที่มีการบันทึก/แก้ไข/ลบ (Continuous Rolling Backup)**:
    - เชื่อมต่อตัวตรวจจับการเปลี่ยนแปลงธุรกรรมผ่าน `TransactionsDao.onLedgerModified` และ Drift stream listener
    - ทำงานอัตโนมัติเมื่อมีการ เพิ่ม (`insert`), แก้ไข (`update`), ลบ (`softDelete`) หรือเคลียร์รายการธุรกรรม
    - มีระบบ Debounce 1.5 วินาที เพื่อประสิทธิภาพ ไม่เขียนไฟล์ซ้ำซ้อน
    - บันทึกไฟล์ในรูปแบบ `myfinance_backup_YYYYMMDD_HHmmss.db` พร้อมตัดทิ้งอัตโนมัติให้คงเหลือ **3 เวอร์ชั่นล่าสุด** เสมอ
  - **3. กู้คืนข้อมูลแบบค้นหาจากโฟลเดอร์หลักเป็นหลัก (Smart Restore from 3 Rolling Versions)**:
    - แสดงการ์ด 3 เวอร์ชั่นล่าสุดในโฟลเดอร์ พร้อมเวลา ขนาดไฟล์ และป้ายกำกับ `[ล่าสุด]`, `[ก่อนหน้า]`, `[เก่ากว่า]`
    - เมื่อผู้ใช้กด "กู้คืน" ในเวอร์ชั่นใด ระบบจะเปิดกล่องพรีวิวสรุปข้อมูล (จำนวนบัญชี, ธุรกรรม, วันที่ล่าสุด) ให้ตรวจสอบความถูกต้องก่อนกดยืนยันเสมอ
    - มีปุ่มทางเลือก "เลือกไฟล์สำรองอื่นจากเครื่อง..." และ "ส่งออกแชร์ไฟล์สำรอง (.db)"
  - **การทดสอบความถูกต้อง**:
    - เพิ่ม Unit Tests ใน `backup_restore_service_test.dart` ครอบคลุมการตั้งค่าโฟลเดอร์, การจำกัด 3 เวอร์ชั่นล่าสุด (ลบไฟล์เก่าทิ้ง), และ callback การแจ้งเตือนธุรกรรม
    - ผ่านการทดสอบทั้งหมด `151/151 tests passed` (100%)
    - `flutter analyze` ผ่านฉลุย `No issues found!` (0 error, 0 warning)


- [x] **Fix GitHub Actions Web Deployment & Conditional SQLite FFI**:
  - **1. แก้ไขข้อผิดพลาด Flutter Web Build บน GitHub Actions (Runs #42 and #43)**:
    - สาเหตุ: ไฟล์ `backup_restore_service.dart` มีการ import `package:sqlite3/sqlite3.dart` โดยตรง ซึ่งดึง `dart:ffi` เข้ามา ทำให้ Flutter Web คอมไพล์ไม่ผ่าน (`Error: Only JS interop members may be 'external'`)
    - แก้ไข: แยกการทำงานของ SQLite Inspector ออกมาเป็นระบบ Conditional Export ในโฟลเดอร์ `lib/core/services/backup_inspect/`
      - `backup_inspector_native.dart`: สำหรับ Windows / Android (ทำงานผ่าน SQLite FFI ตรวจดูตารางและสรุปข้อมูลในไฟล์ `.db`)
      - `backup_inspector_stub.dart`: สำหรับ Web (Web-safe stub ปลอดภัยจาก FFI)
      - `backup_inspector.dart`: ทำการเลือก export ไฟล์ตามแพลตฟอร์มอัตโนมัติ (`if (dart.library.io)`)
  - **การทดสอบความถูกต้อง**:
    - ทดสอบคอมไพล์ `flutter build web --release --base-href /myfinance/` สำเร็จเรียบร้อย 100%
    - ทดสอบ `flutter analyze` ผ่านฉลุย `No issues found!` (0 error, 0 warning)
    - ทดสอบ `flutter test` ผ่านทั้งหมด `148/148 tests passed`
    - Push ขึ้น GitHub repository สำเร็จเรียบร้อย


- [x] **Local File Backup & Restore System with Pre-Restore Inspection**:
  - **1. ยกเครื่องระบบสำรองข้อมูลเป็นแบบไฟล์ในเครื่อง (Local File Backup / Share)**:
    - ตัดการพึ่งพา Google Drive API และ OAuth ที่ซับซ้อนออก เพื่อให้คุณและแฟนใช้งานแยกข้อมูลกันได้อย่างอิสระ 100% ปราศจากปัญหาล็อกอินหลุดหรือ People API error
    - สร้าง `BackupRestoreService` รองรับการสำรองและกู้คืนฐานข้อมูล SQLite โดยตรง
  - **2. ฟังก์ชันส่งออกและแชร์ไฟล์สำรอง (Export & Share)**:
    - มีปุ่ม "ส่งออกและแชร์ไฟล์สำรอง (.db)" ที่ทำการ flush checkpoint ของฐานข้อมูล แล้วเปิดหน้าต่างแชร์ของมือถือ (Share Sheet) ให้ผู้ใช้เลือกบันทึกลง Google Drive ของตัวเอง, ส่งเข้า LINE หรือเซฟลงโฟลเดอร์ในเครื่อง
    - บน Windows Desktop เปิดหน้าต่างเลือกตำแหน่งบันทึกไฟล์ลงคอมพิวเตอร์
  - **3. กล่องพรีวิวสรุปข้อมูลก่อนกดยืนยันกู้คืน (Pre-Restore Preview Summary)**:
    - เมื่อผู้ใช้เลือกไฟล์ `.db` ระบบจะเข้าไปอ่านข้อมูลภายในไฟล์แบบ Read-Only ทันที
    - แสดงกล่องพรีวิวสรุป: ชื่อและขนาดไฟล์, จำนวนบัญชีและรายชื่อบัญชีตัวอย่าง, จำนวนรายการธุรกรรม และวันที่บันทึกธุรกรรมล่าสุด เพื่อให้ผู้ใช้ตรวจสอบความถูกต้องก่อนกดยืนยัน
  - **4. ระบบสำรองข้อมูลฉุกเฉิน (Safety Backups)**:
    - สร้างสำเนาฉุกเฉินของฐานข้อมูลเดิมในเครื่องอัตโนมัติก่อนเขียนทับข้อมูลเสมอ พร้อมระบบประวัติให้กดย้อนกลับ (Rollback) ได้ทุกเมื่อ
  - **5. ปรับหน้า Settings (การตั้งค่า)**:
    - เปลี่ยนเมนูจาก "Google Drive Sync" เป็น "สำรองและกู้คืนข้อมูล (Backup & Restore)"
  - **การทดสอบความถูกต้อง**:
    - เพิ่ม Unit Tests ใน `backup_restore_service_test.dart` ครอบคลุมการ inspect ไฟล์ฐานข้อมูลและการอ่านประวัติ Safety Backup
    - ผ่านการทดสอบทั้งหมด `148/148 tests passed` (100%)
    - `flutter analyze` ผ่านฉลุย `0 error, 0 warning`

- [x] **Google Drive Sync Streamlining & Auto-Connect Prevention**:
  - **1. ป้องกันการแอบเชื่อมต่อ Google อัตโนมัติเมื่อเปิดหน้าตั้งค่า (Prevent Auto Silent Sign-In)**:
    - เพิ่มฟังก์ชัน `getCachedUser()` ใน `GoogleAuthService` เพื่ออ่านข้อมูลผู้ใช้จาก secure storage ในเครื่องโดยตรง โดยไม่กระตุ้นการล็อกอินเงียบ (Silent Sign-In) ไปยัง Google
    - แก้ไข `SettingsScreen` และ `CloudSyncScreen` ให้เรียกใช้ `getCachedUser()` ในช่วงโหลดหน้าจอ ทำให้เวลาผู้ใช้กดเข้าหน้า More / Settings แอปจะไม่แอบเชื่อมต่อ Google เองโดยไม่ได้รับอนุญาต
  - **2. รวบปุ่มล็อกอิน ขอสิทธิ์ และซิงค์เหลือขั้นตอนเดียว (One-Click Google Sign-In & Sync)**:
    - ตัดปุ่ม "Authorize" และขั้นตอนขอสิทธิ์หลายชั้นออกไป
    - เมื่อผู้ใช้กดปุ่ม **"เข้าสู่ระบบ (Sign In)"** ระบบจะทำขั้นตอนล็อกอิน ขอสิทธิ์ Google Drive และตรวจซิงค์ข้อมูลให้เสร็จสิ้นในคลิกเดียว
  - **3. หน้าจอซิงค์เรียบง่าย ปรับเป็นปุ่มเดียว "ซิงค์ข้อมูลตอนนี้ (Sync Now)"**:
    - ตัดปุ่ม "ส่งขึ้น Drive" และ "ดึงจาก Drive" ที่ซ้ำซ้อนออก
    - รวมเป็นปุ่มเดียว **"ซิงค์ข้อมูลตอนนี้ (Sync Now)"** ซึ่งทำงานแบบสองทิศทางอัจฉริยะ (ถ้า Drive มีข้อมูลใหม่กว่าจะดึงมา / ถ้าเครื่องมีข้อมูลใหม่กว่าจะส่งขึ้น)
    - ปรับหน้าจอให้เหลือเฉพาะส่วนจำเป็น: การ์ดบัญชี Google (มีปุ่มออกจากระบบ), สถานะการเชื่อมต่อ และปุ่ม Sync Now
  - **การทดสอบความถูกต้อง**:
    - ผ่านการทดสอบทั้งหมด `145/145 tests passed` (100%)
    - `flutter analyze` ผ่านฉลุย `0 error, 0 warning`

- [x] **UI & Theme Refinement (เอาช่องค่าธรรมเนียมออก, ปรับแต่งหน้าต่างเงินปันผล, ปรับโทน Lumi Dark Mode)**:
  - **1. เอาช่องค่าธรรมเนียมออกจากบันทึกรายรับและรายจ่าย (Fee Removal)**:
    - ตัดช่อง "ค่าธรรมเนียม" ออกจากหน้าต่างบันทึก/แก้ไขธุรกรรมประเภทรายรับ (`income`) และรายจ่าย (`expense`) เพื่อความกระชับและตรงกับการใช้งานจริง
    - คงช่อง "ค่าธรรมเนียม" ไว้เฉพาะรายการโอนเงินระหว่างบัญชี (`transfer`) เท่านั้น
    - ป้องกันการบันทึกค่าธรรมเนียมตกค้างในรายรับ-รายจ่าย โดยระบบจะรีเซ็ตค่าธรรมเนียมเป็น 0 สตางค์อัตโนมัติหากไม่ใช่รายการโอนเงิน
  - **2. ปรับปรุงหน้าต่างบันทึกเงินปันผล (Dividend Dialog Contrast & Renaming)**:
    - แก้ไขชื่อหัวข้อ Dialog และปุ่มกดให้เป็น **"บันทึกเงินปันผล" (Record Dividend)** ให้ตรงกับปุ่มเปิด
    - แก้ไขคอนทราสต์การมองเห็นของกล่องเครดิตภาษีเงินปันผล (Thai Dividend Tax Credit) และกล่องสรุปเงินปันผลสุทธิ (Net Preview) โดยเปลี่ยนจากการใช้สีพื้นหลังคงที่ (`shade50`) มาใช้สีที่ปรับเปลี่ยนตามธีม (`isDark ? surfaceContainerHighest : Colors.blue/green.shade50`) ทำให้ตัวอักษรและตัวเลขอ่านได้ชัดเจน 100% ไม่กลืนกับพื้นหลังในโหมดมืด
  - **3. ปรับโหมดมืดของธีม Lumi ให้สบายตาและไม่สว่างจ้า (Lumi Dark Mode Enhancement)**:
    - ปรับโทนสีพื้นหลังหลักของ Lumi Theme Dark Mode ใน `lumi_theme.dart` ให้อยู่ในโทน Midnight Plum เข้มลึก (`0xFF120E18` และ surface `0xFF1B1522`)
    - ปรับสีแท็บเมนูข้างซ้าย (Desktop NavigationRail) ไม่ให้กลืนและสบายตา
    - ปรับปรุงการ์ดหน้าแรกของธีม Lumi ทั้ง 6 การ์ดให้รองรับโหมดมืดอย่างสมบูรณ์:
      - `BudgetHeroCard`: ไล่เฉดสีพื้นหลังเข้มสบายตา ปรับสีกรอบ แถบหลอดงบประมาณ และป้ายหัวข้อ
      - `FinancialOverviewCard`: ปรับพื้นหลังการ์ด และปรับเฉดสีป้ายกล่องรายรับ-รายจ่าย-กระแสเงินสดให้มีคอนทราสต์นุ่มนวล
      - `CreditCardCard`: ปรับเฉดสีฟ้าเข้ม Midnight Blue สำหรับโหมดมืด
      - `PortfolioCard`: ปรับเฉดสีเขียวเข้ม Deep Forest Green สำหรับโหมดมืด
      - `RecentActivityCard`: ปรับสีพื้นหลัง เส้นคั่นรายการ ป้ายไอคอน และข้อความ
      - `LumiTipCard`: ปรับกล่องคำแนะนำและกล่องแจ้งเตือน ให้มีสีพื้นหลังเข้มสบายตา ตัวการ์ตูนน้องแมว Momo มีกรอบคอนทราสต์ชัดเจน
  - **การทดสอบความถูกต้อง**:
    - ผ่านการทดสอบทั้งหมด `145/145 tests passed` (100%)
    - `flutter analyze` ผ่านฉลุย `0 error, 0 warning`


  - **1. ปรับปรุงหัวข้อ AppBar ด้านบนไม่ให้ตัดคำ (No Truncation / 2-Line Wrap)**:
    - ปรับ AppBar ในหน้าที่มีขนาดยาว (`Financial Health & Forecast`, `Liabilities & Insurance Registry`, `Accrued Income & Arrears Tracker`, `Foreign Remittance Tracking`, `Credit Card Summary`, `Monthly Valuation`, `Recurring Rules`) ให้รองรับ 2 บรรทัด (`maxLines: 2, softWrap: true`), ขนาดฟอนต์ 15-16px อ่านสบายตา ไม่ถูกตัดคำเป็น `...` บนมือถือ
  - **2. & 3. ปรับปรุงหน้าต่างแก้ไขรายการธุรกรรม (Edit Transaction Dialog)**:
    - **ล็อกประเภทธุรกรรม (Lock Transaction Type)**: นำปุ่มเปลี่ยนประเภท (SegmentedButton) ออก ป้องกันความผิดพลาดของบัญชี โดยแสดงเป็น Type Badge สีระบุสถานะชัดเจน (`[รายจ่าย]`, `[รายรับ]`, `[โอนเงิน]`)
    - **จัดเรียงลำดับใหม่สำหรับ รายจ่าย และ โอนเงิน**: 1. ชื่อ transaction / บันทึก -> 2. จำนวนเงิน -> 3. หมวดหมู่ (หรือบัญชีปลายทาง) -> 4. บัญชี -> 5. วันที่และเวลา -> 6. ป้ายกำกับ (Tag) และค่าธรรมเนียม
    - **จัดเรียงลำดับใหม่สำหรับ รายรับ**: 1. ชื่อ transaction / บันทึก -> 2. จำนวนเงิน -> 3. หมวดหมู่ -> 4. บัญชี -> 5. วันที่และเวลา -> 6. ประเภทภาษีเงินได้บุคคลธรรมดา -> 7. ภาษีหัก ณ ที่จ่าย และ ค่าธรรมเนียม -> 8. ป้ายกำกับ (Tag)
  - **4. กระชับหน้าต่างแก้ไขรายการ (Compact One-Screen Layout)**:
    - ปรับระยะห่างเป็น 8px, กำหนด `isDense: true` และ `contentPadding` ทุกช่องกรอก
    - วางช่อง "ภาษีหัก ณ ที่จ่าย" และ "ค่าธรรมเนียม" คู่กันในแถวเดียวแบบ 2 คอลัมน์
    - ปรับตัวเลือกวันที่เป็น InputDecorator กะทัดรัด ทำให้ฟิลด์ทั้งหมดแสดงได้ครบในหน้าจอเดียวไม่ต้องเลื่อนเยอะ
  - **5. แก้ไขรายจ่ายไม่ให้มีสถานะตกเบิก/ค้างรับ (Clear Arrears for Expenses)**:
    - อัปเดต `CsvImportParser` ให้บิลและรายการที่ไม่ใช่รายรับมี `isCleared = true` เสมอ ไม่ติดสถานะตกเบิก
    - อัปเดต `transaction_list_screen.dart` และ `import_preview_dialog.dart` ให้แสดงป้าย `[ค้างรับ/ตกเบิก]` เฉพาะเมื่อเป็นรายรับ (`income`) เท่านั้น
    - เพิ่มคำสั่งอัตโนมัติ `cleanupUnclearedExpenses` ใน `beforeOpen` ของฐานข้อมูล เพื่อเคลียร์รายการรายจ่ายเดิมที่เคยติดป้ายตกเบิกออกทั้งหมดอัตโนมัติเมื่อเปิดแอป
  - **6. แก้ไขปุ่มซื้อสินทรัพย์ทับกับ THB บนมือถือ (Portfolio Uninvested Assets)**:
    - ปรับปรุงการ์ดสินทรัพย์ที่ยังไม่ได้ลงทุนใหม่ ให้ชื่อหุ้น ป้ายสกุลเงิน `THB` และป้ายตลาด จัดวางแบบ `Wrap` ภายใน `Expanded`
    - รวมปุ่มแก้ไขและปุ่มลบไว้ในเมนู 3 จุด (`PopupMenuButton`) เพื่อประหยัดพื้นที่
    - ปุ่ม **"ซื้อ"** วางอยู่ฝั่งขวาสุดอย่างเป็นระเบียบ ไม่มีทางทับซ้อนกับป้าย `THB`
  - **การทดสอบความถูกต้อง**:
    - เพิ่ม Unit Tests ใน `notion_bill_import_test.dart` ครอบคลุมการ parse บิลที่มี `Property: No` ให้เป็น `isCleared = true` และการรัน `cleanupUnclearedExpenses`
    - ผ่านการทดสอบทั้งหมด `145/145 tests passed` (100%) และ `flutter analyze 0 error, 0 warning`


- [x] **Webapp Google Drive Sync & Database File Restore/Export Fix**:
  - **ปลดล็อก Deadlock การเชื่อมต่อ Google Drive บน Webapp**:
    - แก้ไขปัญหาปุ่ม "ส่งขึ้น Drive" และ "ดึงจาก Drive" เป็นสีเทากดไม่ได้เมื่อเข้าสู่ระบบด้วย Gmail
    - เพิ่มแบนเนอร์แจ้งเตือนสถานะรอสิทธิ์ Drive พร้อมปุ่ม **"เชื่อมต่อสิทธิ์ (Authorize)"** ให้ผู้ใช้กดขอสิทธิ์ Drive ได้ใน 1 คลิก
    - เมื่อผู้ใช้กดปุ่ม "ดึงจาก Drive" หรือ "ส่งขึ้น Drive" ระบบจะขอสิทธิ์ OAuth และเปิดหน้าต่างยืนยันอัตโนมัติ
  - **ปรับปรุงการค้นหาไฟล์ฐานข้อมูลข้ามโฟลเดอร์ใน Google Drive Cloud (`GoogleDriveApiClient`)**:
    - รองรับการค้นหาไฟล์ฐานข้อมูล `myfinance_vault.db` และ metadata จากทั้งโฟลเดอร์ `MyFinance_Backup`, โฟลเดอร์ `VAULT` (ที่ Google Drive for Desktop ซิงค์มาจาก Windows) รวมถึงค้นหาทั่วทั้ง Drive
  - **ขยายขอบเขตสิทธิ์ Google Drive OAuth**:
    - รองรับทั้ง `https://www.googleapis.com/auth/drive` และ `https://www.googleapis.com/auth/drive.file` เพื่อให้อ่านไฟล์ที่ซิงค์จากคอมพิวเตอร์ได้
  - **เพิ่มตัวเลือกนำเข้าไฟล์ฐานข้อมูลตรง (Direct Database File Options)**:
    - เพิ่มตัวเลือก **"กู้คืนจากไฟล์ฐานข้อมูลในเครื่อง (.db / .sqlite)"** ในหน้า Sync ให้ผู้ใช้นำเข้าไฟล์ฐานข้อมูลเข้าเบราว์เซอร์หรือเครื่องได้ทันที
    - เพิ่มปุ่ม **"ดาวน์โหลดไฟล์สำรอง (.db) ลงเครื่อง"** บน Webapp ให้ดาวน์โหลดสำเนา SQLite ออกมาเป็นไฟล์ได้โดยตรง
  - **การทดสอบความถูกต้อง**:
    - เพิ่มชุดทดสอบ Unit Tests สำหรับ `restoreFromDatabaseBytes` และ `restoreFromDatabasePath`
    - ผ่านการทดสอบทั้งหมด `143/143 tests passed` (100%) และ `flutter analyze 0 error, 0 warning`

- [x] **Notion Bill CSV Import & Automatic Tax Deduction Engine (กบข. และประกันออมทรัพย์)**:
  - **นำเข้า Notion Bills ลง Expense โดยตรง**:
    - รองรับการ Export ไฟล์ Bill Tracker จาก Notion เข้าสู่ระบบรายจ่าย (Expense) ของแอปโดยตรง
    - ระบบจำแนกหมวดหมู่อัตโนมัติจากชื่อบิล (เช่น คอนโด/หอพัก -> ที่อยู่อาศัย, ค่าน้ำ/ค่าไฟ/Coway/Wifi/มือถือ -> สาธารณูปโภค, Netflix/Spotify/Xbox -> บันเทิง, ค่าพ่อแม่ -> ของขวัญ, ตรอ./พรบ. -> การเดินทาง)
    - **ไม่สร้าง Recurring Rules อัตโนมัติ** (ตามคำสั่ง เพื่อให้ผู้ใช้จัดการตั้งค่าใหม่ด้วยตัวเอง)
  - **แยกหมวดหมู่เงินสะสม กบข. ชัดเจน**:
    - บันทึกชื่อหมวดหมู่ `"เงินสะสม กบข."` พร้อมไอคอนสถาบันการเงินและสีเขียวเฉพาะตัว
    - ติดแท็กพิเศษ `deduction:gpf` ในรายการธุรกรรมอัตโนมัติ
  - **แท็กลดหย่อนภาษีประกันออมทรัพย์**:
    - บันทึกรายการ "ประกันออมทรัพย์" เข้าหมวดประกัน/สุขภาพ (`Healthcare`) พร้อมติดแท็ก `deduction:life_insurance`
  - **เชื่อมโยงเครื่องมือคำนวณภาษี (Tax Calculation Engine & Financial Reports Service)**:
    - เชื่อมข้อมูลรายจ่ายที่ติดแท็ก `deduction:gpf` และ `deduction:life_insurance` เข้าสู่การคำนวณลดหย่อนภาษี ภ.ง.ด. ประจำปีโดยอัตโนมัติ
    - เงินสะสม กบข. คำนวณเพดานตามกฎหมายสรรพากร (สูงสุดไม่เกิน 30% ของเงินได้พึงประเมิน และไม่เกิน 500,000 บาทในกลุ่มเกษียณ RMF/SSF/PVD/กบข.)
    - เบี้ยประกันชีวิต/ประกันออมทรัพย์ คำนวณหักลดหย่อนได้ตามจ่ายจริง สูงสุด 100,000 บาท
    - รายงานภาษี (PDF/Excel และหน้า Tax Audit Trail) แสดงยอดลดหย่อนและสูตรการคำนวณที่ถูกต้องครบถ้วน
  - **การทดสอบความถูกต้อง**:
    - เพิ่ม Unit Test ครอบคลุม 100% ทั้งการนำเข้า CSV, การแยกหมวดหมู่, การแท็ก, และการคำนวณภาษี
    - ผ่านการทดสอบทั้งหมด `141/141 tests passed` และ `flutter analyze 0 error, 0 warning`

---

## 1. สิ่งที่ทำไปแล้วใน Phase 0 & Phase 1 (Done)

### Phase 0: รากฐานระบบ (Foundation)
- [x] **โครงสร้างโปรเจกต์ Flutter**: สถาปัตยกรรมแบบ Feature-First พร้อม Riverpod + Drift SQLite
- [x] **โครงสร้างฐานข้อมูล SQLite/Drift 17 ตาราง**: Currencies, FX Rates, Accounts, Categories, Transactions, Audit Logs, Credit Card Installments, Assets, Investment Lots, Investment Sales, Asset Prices, Budgets, Recurring Rules, Tax Deductions, Foreign Remittances, Financial Health Settings, Balance Snapshots
- [x] **ระบบคำนวณเงินและ FX (Unit Tested 100%)**:
  - `Money`: เก็บเงินหน่วยสตางค์ (`int`) ปลอดภัยจากปัญหาเศษทศนิยมคลาดเคลื่อน
  - `FxRate`: คำนวณอัตราแลกเปลี่ยนด้วย `Decimal` 6 ตำแหน่ง
- [x] **ระบบภาษาและการแสดงผล**:
  - `flutter_localizations` พร้อมไฟล์ `app_th.arb` และ `app_en.arb`
  - Noto Sans Thai Font Family

### Phase 1: บัญชีและรายรับรายจ่าย (Accounts, Transactions & Core MVP)
- [x] **Schema Migration v1 -> v2**:
  - เพิ่ม `fee_thb_satang` และ `tag` ในตาราง `transactions`
  - รองรับการอัปเกรดฐานข้อมูลแบบไร้รอยต่อพร้อม Rollback strategy
- [x] **Accounts Engine & Real-time Balance**:
  - คำนวณยอดเงินคงเหลือแบบ Real-time จาก Ledger (หักลบรายจ่าย, โอนออก, และค่าธรรมเนียม)
  - รองรับการปิดการใช้งานบัญชี (`is_active = false`) โดยคงยอดในประวัติบัญชี แต่ไม่นับรวมใน Net Worth ของ Dashboard รวม
- [x] **Credit Card Engine**:
  - ตัดรอบบิลทุกวันที่ 23 ของเดือน (ยึดตามวันจริงไม่เลื่อนวันหยุด)
  - แบ่งยอดใช้จ่ายเป็น "รอบปัจจุบัน (รอตัดรอบ)" และ "ยอดเรียกเก็บแล้ว (รอบที่แล้ว)"
  - คำนวณจำนวนวันที่เหลือก่อนถึงวันตัดรอบ
  - การจ่ายชำระหนี้บัตรเครดิตทำผ่านการโอนเงิน (Transfer) ไม่เกิดรายจ่ายซ้ำซ้อน
- [x] **3-Tap Quick Entry & Transactions Engine**:
  - บันทึกรายการด่วน รายรับ / รายจ่าย / โอนเงิน (THB -> USD พร้อมคำนวณและล็อกเรต FX)
  - ปุ่มลอกรายการล่าสุด (Duplicate Last) กดครั้งเดียวดึงข้อมูลล่าสุดมาให้
  - แป้นตัวเลข Numeric Keypad สวยงาม ใช้ง่ายบนมือถือ
  - Append-only Audit Log บันทึกทุกครั้งที่มีการแก้ไขหรือลบรายการ (Soft Delete)
- [x] **Budgeting Engine (งบประมาณรายเดือน)**:
  - เพดานงบประมาณรายหมวดหมู่แบบ Strict Non-Rollover (ไม่ยกยอดไปเดือนถัดไป)
  - แจ้งเตือนสถานะเมื่อใช้เกิน 80% (สีส้ม) และเกิน 100% (สีแดง)
- [x] **Dashboard ภาพรวมการเงิน**:
  - การ์ดด้านบนแสดง "เงินที่ใช้ได้เหลือเดือนนี้" ตัวใหญ่ชัดเจน
  - สรุปรายรับ, รายจ่าย, เงินออม
  - กราฟวงกลม (Donut Chart) แสดงสัดส่วนรายจ่ายตามหมวดหมู่
  - กราฟแท่ง (Bar Chart) แสดงแนวโน้มรายรับ-รายจ่ายย้อนหลัง 6 เดือน
- [x] **Android Home Widgets (2x2 และ 4x2)**:
  - วิดเจ็ตขนาด 2x2 แสดงเงินคงเหลือและยอดใช้ไป พร้อมปุ่มกด "+ บันทึกไว"
  - วิดเจ็ตขนาด 4x2 แสดงแถบความคืบหน้างบประมาณรายเดือนและยอดรวม
  - อัปเดตข้อมูลในวิดเจ็ตทันทีเมื่อบันทึกรายการ
- [x] **ระบบความปลอดภัย PIN 6 หลัก และ สแกนลายนิ้วมือ**:
  - แฮชรหัสผ่านด้วย SHA-256 พร้อม Salt ผ่าน `flutter_secure_storage`
  - ปลดล็อกด้วยลายนิ้วมือ (`local_auth`)
  - หน้าเปิดแอปและหน้าบันทึกด่วน (Quick Add) เข้าได้ทันทีโดยไม่ต้องใส่ PIN
  - ป้องกันหน้าบัญชี, ประวัติรายการ, งบประมาณ, และตั้งค่า ด้วย PIN/ลายนิ้วมือ
  - จำสถานะการล็อกอินได้ 15 นาทีหลังจากยืนยันตัวตนสำเร็จ
- [x] **Settings & Local-First Database Backup**:
  - สลับภาษาไทย / อังกฤษ
  - สลับโหมดสว่าง / โหมดมืด (Light / Dark Theme)
  - ส่งออกสำเนาไฟล์ฐานข้อมูล SQLite (.db) ผ่านระบบแชร์ของเครื่อง พร้อมแจ้งเตือนความปลอดภัย
- [x] **การจัดการบัญชี และ ถังขยะกู้คืนข้อมูล 30 วัน (Account Trash Bin & Cascade Soft Delete)**:
  - เพิ่มปุ่มลบบัญชีในหน้าหน้ารายละเอียดบัญชี โดยเมื่อลบ บัญชีจะหายไปจากหน้ารวมบัญชีทันที พร้อมซ่อนรายการธุรกรรมทั้งหมดของบัญชีนั้น
  - ข้อมูลที่ถูกลบจะย้ายไปอยู่ใน "ถังขยะ (Trash Bin)" ในเมนูตั้งค่า แสดงเวลานับถอยหลัง 30 วัน
  - สามารถกด "กู้คืน" (Restore) กลับคืนมาได้ทั้งบัญชีและรายการธุรกรรม หรือกด "ลบถาวร"
  - ระบบล้างข้อมูลบัญชีที่อยู่ในถังขยะเกิน 30 วันให้อัตโนมัติ (`cleanupExpiredDeletedAccounts`)
  - เพิ่มฟังก์ชันสร้างบัญชีใหม่ (Create Custom Account) พร้อมกำหนดยอดเริ่มต้นและประเภทบัญชี
- [x] **การแก้ไขรายการธุรกรรม (Transaction Edit & Audit Log)**:
  - แต่ละรายการในประวัติธุรกรรม (ทั้งหน้ารวมและหน้ารายละเอียดบัญชี) สามารถแตะเพื่อเปิดหน้าต่างแก้ไข (Edit Dialog)
  - รองรับการแก้ไขประเภท, จำนวนเงิน, หมวดหมู่, บัญชีต้นทาง/ปลายทาง, วันและเวลา, ค่าธรรมเนียม, หมายเหตุ และแท็ก
  - ทุกการแก้ไขหรือลบรายการจะถูกบันทึกประวัติการเปลี่ยนแปลงลงตาราง `audit_logs` อย่างเคร่งครัดตามกฎ Append-only Ledger
  - อัปเดตข้อมูลบน Android Home Widget อัตโนมัติทันทีที่มีการแก้ไข
- [x] **คู่มือการติดตั้ง (Build Guide)**:
  - เอกสาร `docs/BUILD_GUIDE_TH.md` ภาษาไทยอย่างละเอียดสำหรับผู้ใช้งานทั่วไปที่ไม่เคยเขียนโค้ด

---

### Phase 2: ระบบพอร์ตการลงทุนและการคำนวณต้นทุน FIFO (Investments & Portfolio Engine)
- [x] **Schema Migration v2 -> v3**:
  - เพิ่มคอลัมน์ `market`, `note`, `extra_details_json` ในตาราง `assets`
  - เพิ่มคอลัมน์ `total_cost_thb_satang`, `remaining_cost_thb_satang` ในตาราง `investment_lots`
  - เพิ่มคอลัมน์ `price_gain_loss_thb_satang`, `fx_gain_loss_thb_satang`, `sell_fx_rate`, `buy_fx_rate` ในตาราง `investment_sales`
  - เพิ่มตารางใหม่ `investment_incomes` เพื่อจัดเก็บประวัติเงินปันผล/ดอกเบี้ย พร้อมการหักภาษี ณ ที่จ่าย และเครดิตภาษีเงินปันผล
- [x] **Pure FIFO Domain Engine**:
  - ตัดต้นทุนแบบ FIFO แบบ Deterministic (`buyDate ASC, createdAt ASC, id ASC`)
  - ปันส่วนค่าธรรมเนียมการขายตามสัดส่วนหน่วยสินทรัพย์ โดย Lot สุดท้ายจะดูดซับเศษสตางค์ทำให้ผลรวมตรง 100% เสมอ
  - นโยบาย Residual Balance on Lot Close คุ้มครองไม่ให้มีเศษสตางค์ตกค้างเมื่อปิด Lot
  - แยกกำไร/ขาดทุนจากราคา (Price P&L) และจากอัตราแลกเปลี่ยน (FX P&L) ชัดเจนทุก Lot
  - ทดสอบ Unit Test 100% ครอบคลุมทั้งกรณีซื้อหลายรอบขายข้าม Lot, คริปโตทศนิยม 8 ตำแหน่ง, การซื้อขายสกุล USD, และข้อผิดพลาดเมื่อขายเกินจำนวนที่มี
- [x] **Investments DAO (Database Access Object)**:
  - ระบบบันทึกการซื้อ (`recordBuyTrade`): สร้าง Lot และบันทึกรายจ่ายลงใน Ledger พร้อมล็อกเรต FX
  - ระบบบันทึกการขาย (`recordSellTrade`): ตัดขายแบบ FIFO, บันทึกลงตาราง `investment_sales`, และบันทึกรายรับสุทธิลง Ledger
  - ระบบคำนวณ FIFO ย้อนหลังอัตโนมัติ (`recalculateFifoForAsset`): เมื่อมีการแก้ไขหรือลบรายการซื้อขายในอดีต ระบบจะล้างประวัติการตัดขายและ replay FIFO ใหม่ให้อย่างถูกต้อง
  - ระบบบันทึกรายได้จากการลงทุน (`recordInvestmentIncome`): จัดเก็บเงินปันผล/ดอกเบี้ย คำนวณภาษีหัก ณ ที่จ่าย 10% และเครดิตภาษีปันผลไทย 20/80
  - สรุปภาพรวมพอร์ต (`getPortfolioSummary`) และสรุป Realized P&L แยกตามปีภาษี (`getRealizedGainLossByYear`)
- [x] **ส่วนติดต่อผู้ใช้ (UI Screens & Dialogs)**:
  - เมนู "พอร์ตลงทุน" ในแถบนำทางหลัก (MainShell Navigation Rail / Navigation Bar) พร้อมระบบ PIN Lock ป้องกันข้อมูล
  - หน้าจอพอร์ตการลงทุน (`PortfolioScreen`): แสดงมูลค่าพอร์ตปัจจุบัน, ต้นทุนรวม, กำไร/ขาดทุนรวม, กราฟสัดส่วนสินทรัพย์ (fl_chart Donut Chart), รายการหลักทรัพย์ที่ถือครอง, และแท็บ Realized P&L แยกรายปี
  - Dialog เพิ่ม/แก้ไขข้อมูลสินทรัพย์ (`AssetFormDialog`)
  - Dialog บันทึกซื้อ/ขาย (`BuySellTradeDialog`): แสดงตัวอย่างยอดเงิน THB แบบ Real-time, ล็อกอัตราแลกเปลี่ยน, และแสดงกล่องข้อความเตือนเมื่อทำรายการย้อนหลังข้ามปีภาษี
  - หน้าจออัปเดตราคาตลาดสิ้นเดือน (`MonthlyValuationScreen`): บันทึกราคาปิดสิ้นเดือนและเรต FX คำนวณ Mark-to-Market
  - Dialog บันทึกเงินปันผล/ดอกเบี้ย (`DividendIncomeDialog`): ซ่อนเครดิตภาษีอัตโนมัติหากเป็นเงินได้ต่างประเทศ
  - หน้าจอตรวจสอบ Lot (`LotInspectionScreen`): ตรวจสอบที่มาของแต่ละ Lot และประวัติการตัดขาย

- [x] **การปรับปรุงความสมบูรณ์และประสบการณ์ผู้ใช้ (Phase 2.1 UX & Engine Enhancements)**:
  - **บัญชีสกุลต่างประเทศ (USD Account)**: หน้าบัญชีและหน้ารายละเอียดบัญชีแสดงยอดเงินคงเหลือสกุล USD ($) ควบคู่กับมูลค่าเทียบเท่าเงินบาท (≈ ฿) โดยแปลงด้วยอัตราแลกเปลี่ยนล่าสุดอัตโนมัติ และคำนวณเข้าความมั่งคั่งสุทธิ (Net Worth) อย่างถูกต้อง
  - **การอัปเดตอัตราแลกเปลี่ยนและ FX P&L ทันที**: ปรับปรุงหน้าอัปเดตราคาตลาดสิ้นเดือน (`MonthlyValuationScreen`) ให้โหลดเรต USD ล่าสุด และเมื่อบันทึกจะซิงค์เรตลงตาราง `fx_rates` อัตโนมัติ พร้อมอัปเดตราคาและเรตของทุกสินทรัพย์ในพอร์ต ทำให้ค่ากำไร/ขาดทุนจากอัตราแลกเปลี่ยน (FX P&L) อัปเดตแบบ Real-time ทันที
  - **รายการสินทรัพย์ที่ยังไม่มีการซื้อขาย (Watchlist / 0 หน่วย)**: แสดงหมวดสินทรัพย์ที่รอเข้าซื้อแยกต่างหากในหน้าพอร์ตลงทุน พร้อมปุ่ม "ซื้อ", "แก้ไขข้อมูลสินทรัพย์", และปุ่ม "ลบ" พร้อม Dialog ยืนยันความปลอดภัย
  - **การมองเห็นและความคมชัดของเมนู (Contrast & Visibility)**: เพิ่มปุ่ม Quick Action ที่ชัดเจนใต้การ์ดสรุปพอร์ต (`+ เพิ่มสินทรัพย์`, `อัปเดตราคาตลาด`, `บันทึกเงินปันผล`), ปรับสีตัวอักษรและ Subtitle ให้คมชัดตาม ColorScheme, ปรับ Bottom Navigation Bar ให้แสดงป้ายชื่อเมนูตลอดเวลา (`alwaysShow`) และย่อชื่อเป็น "พอร์ต" ป้องกันการล้นจอ
  - **การบันทึกรายการขายสินทรัพย์เข้าหมวดหมู่ "ขายสินทรัพย์" (Asset Sale)**: เมื่อทำการขายสินทรัพย์ ระบบจะสร้างธุรกรรมรายรับเงินสดเข้าบัญชีโดยผูกกับหมวดหมู่ระบบ "ขายสินทรัพย์" อัตโนมัติ พร้อมกำหนดประเภทภาษีเป็น `non_taxable` (ยกเว้นภาษี) เพื่อป้องกันไม่ให้เงินค่าขายรวมต้นทุนถูกนำไปคำนวณเป็นรายได้เสียภาษีซ้ำซ้อน โดยกำไรที่แท้จริง (Capital Gain) จะถูกคำนวณผ่าน FIFO Engine และระบบโอนเงินกลับประเทศ (Foreign Remittance) อย่างถูกต้องตามเกณฑ์กรมสรรพากร

---

### Phase 3: ระบบสุขภาพการเงิน พยากรณ์การใช้เงิน ทะเบียนหนี้สิน/ประกัน และรายการอัตโนมัติ (Financial Health, Liabilities, Insurance & Recurring Engine)
- [x] **Schema Migration v3 -> v4**:
  - สร้างตารางใหม่ `liabilities`: ทะเบียนหนี้สิน พร้อมฟิลด์ `remaining_principal_satang`, `monthly_payment_satang`, `interest_rate_percent`, `is_short_term`, `linked_account_id` รองรับการเชื่อมต่อยอดหนี้บัตรเครดิตสดอัตโนมัติ
  - สร้างตารางใหม่ `insurance_policies`: ทะเบียนกรมธรรม์ประกันภัย พร้อมฟิลด์ `sum_insured_satang` (ทุนประกันชีวิต), `medical_coverage_satang` (วงเงินคุ้มครองค่ารักษา/โรคร้ายแรง), `annual_premium_satang` (เบี้ยประกันต่อปี), และ `due_date`
  - ปรับปรุงตาราง `recurring_rules`: เพิ่มฟิลด์ `interval_units`, `auto_post`, `last_posted_date`, และ `note`
  - ปรับปรุงตาราง `financial_health_settings`: เพิ่มฟิลด์ `warning_value` รองรับเกณฑ์เตือนเฝ้าระวังแบบละเอียด
- [x] **Pure Financial Health Domain Engine (ตัวชี้วัด 8 ด้าน & Weighted Scoring 100 คะแนน)**:
  - 1. อัตราส่วนสภาพคล่องพื้นฐาน (Basic Liquidity Ratio >= 1.0 เท่า) — น้ำหนัก 15 คะแนน
  - 2. เงินสำรองฉุกเฉิน (Emergency Fund Ratio >= 6.0 เดือน) — น้ำหนัก 15 คะแนน
  - 3. หนี้สินต่อสินทรัพย์ (Debt-to-Asset Ratio <= 50.0%) — น้ำหนัก 15 คะแนน
  - 4. ภาระหนี้ต่อรายได้ (Debt Service Ratio / DTI <= 40.0%) — น้ำหนัก 15 คะแนน
  - 5. อัตราการออมต่อเดือน (Savings Rate >= 10.0%) — น้ำหนัก 10 คะแนน
  - 6. สัดส่วนสินทรัพย์ลงทุน (Investment Asset Ratio >= 50.0%) — น้ำหนัก 10 คะแนน
  - 7. ความคุ้มครองชีวิตต่อภาระครอบครัว (Life Insurance Coverage >= หนี้ระยะยาว + เงินสำรองครอบครัว) — น้ำหนัก 10 คะแนน
  - 8. ความคุ้มครองค่ารักษาพยาบาล (Health / Critical Illness Coverage >= ประมาณการค่ารักษาโรคร้ายแรง) — น้ำหนัก 10 คะแนน
  - ระบบตัดเกรด 4 เสาหลัก (สภาพคล่อง 30, หนี้สิน 30, ออม/ลงทุน 20, ความคุ้มครอง 20) พร้อมระบบจัดลำดับคำแนะนำเป็นภาษาไทย (Prioritized Recommendations)
  - ระบบแสดงที่มาของตัวเลขแบบโปร่งใส (Source of Numbers Breakdown) ไม่มีการ Hardcode ตัวเลข
- [x] **Run-rate Forecasting Engine (ระบบพยากรณ์การใช้จ่าย)**:
  - คำนวณอัตราการเผาเงินจริงต่อวัน (Daily Run-rate) ณ วันปัจจุบันของเดือน
  - พยากรณ์ยอดใช้จ่ายสิ้นเดือน (Projected Month-end) เทียบกับเพดานงบประมาณรายเดือน พร้อมคำนวณส่วนต่างงบ (+/-)
  - คำนวณวงเงินที่แนะนำให้ใช้ต่อวัน (Recommended Daily Spend) สำหรับวันที่เหลือในเดือนเพื่อให้ยอดรวมไม่เกินงบ
  - พยากรณ์ยอดใช้จ่ายสิ้นปี (Projected Year-end) ตามแนวโน้มการใช้จ่ายสะสม
- [x] **Recurring Transactions Engine (ระบบรายการธุรกรรมอัตโนมัติ)**:
  - รองรับความถี่รอบ รายวัน (Daily), รายสัปดาห์ (Weekly), รายเดือน (Monthly), รายปี (Yearly) ทุกๆ N หน่วย
  - นโยบาย Month-End Clamping: วันที่ 31 ของเดือนที่ลงท้ายด้วย 30 หรือกุมภาพันธ์ (28/29) จะปัดลงเป็นวันสิ้นเดือนของเดือนนั้นอย่างถูกต้องเสมอ
  - นโยบาย Idempotency & Timezone Safety: ใช้เฉพาะ Date Component (`yyyy-MM-dd`) ในการตัดสิน ทำให้ไม่เกิดรายการซ้ำซ้อนแม้เปิดแอปข้ามโซนเวลา
  - Catch-up Posting: หากไม่ได้เปิดแอปมาหลายวัน/เดือน ระบบจะตรวจจับและลงบัญชีย้อนหลังให้อัตโนมัติทีละรอบอย่างครบถ้วน
  - รองรับทั้ง Auto-Post (บันทึกอัตโนมัติ) และ Manual Confirmation (รอยืนยัน)
  - พยากรณ์กระแสเงินสดล่วงหน้า 30 วัน (30-Day Projection) เรียงตามลำดับเวลา
- [x] **Database Access Objects (DAOs)**:
  - `LiabilitiesDao`: จัดการหนี้สิน พร้อมฟังก์ชัน `getTotalLiabilitiesSatang()` ดึงยอดหนี้บัตรเครดิตสดอัตโนมัติ ป้องกันการนับหนี้ซ้อน 100%
  - `InsuranceDao`: จัดการกรมธรรม์ประกัน สรุปทุนชีวิต วงเงินค่ารักษา และเบี้ยต่อปี
  - `RecurringTransactionsDao`: ประมวลผลกฎอัตโนมัติ บันทึกรายการลง Ledger พร้อม Audit Log
  - `FinancialHealthDao`: กรองรายจ่ายแท้จริงย้อนหลัง 6 เดือน (ตัดรายการโอนเงินและรายการซื้อหุ้น/คริปโตออก), รวมสินทรัพย์สภาพคล่อง และประเมินสุขภาพการเงินรวม
- [x] **ส่วนติดต่อผู้ใช้ (UI Presentation Layer)**:
  - หน้าจอสุขภาพการเงิน (`FinancialHealthScreen`): การ์ดคะแนนรวม 100 คะแนนและเกรด, การ์ด Run-rate พยากรณ์สิ้นเดือนและวงเงินรายวัน, การ์ดตัวชี้วัด 8 ด้านพร้อมสถานะสี เขียว/เหลือง/แดง, และกล่องข้อแนะนำ
  - หน้าต่างที่มาของตัวเลข (`MetricDetailSheet`): แสดงสูตรการคำนวณและรายการแยกย่อยของตัวเลขทุกตัวชี้วัดอย่างโปร่งใส
  - หน้าต่างตั้งค่าเกณฑ์ (`HealthSettingsDialog`): ปรับแต่งเป้าหมายทางการเงินและค่ารักษาพยาบาลส่วนบุคคลได้เอง
  - หน้าจอหนี้สินและประกัน (`LiabilitiesInsuranceScreen`): แท็บภาระหนี้สินและแท็บกรมธรรม์ประกันภัย พร้อม Dialog เพิ่ม/แก้ไข
  - หน้าจอรายการอัตโนมัติ (`RecurringRulesScreen`): แท็บรายการกฎ และแท็บพยากรณ์กระแสเงินสด 30 วันข้างหน้า
  - การ์ดสรุปสุขภาพการเงินบนแดชบอร์ด (`DashboardScreen`): สรุปคะแนนและ Run-rate พร้อมทางลัดเข้าหน้ารายงาน
  - เมนูใหม่ในหน้าตั้งค่า (`SettingsScreen`): เข้าถึงสุขภาพการเงิน หนี้สิน/ประกัน และรายการอัตโนมัติได้สะดวกรวดเร็ว
  - ประมวลผลรอบรายการอัตโนมัติเบื้องหลังทันทีที่เปิดแอป (`MainShell.initState`)
- [x] **การทดสอบความถูกต้อง (Test Coverage 100%)**:
  - ชุดทดสอบ Unit Test และ Integration Test ทั้งหมด 63 รายการ ผ่าน 100% (63/63 passing)
  - `flutter analyze` 0 errors, 0 warnings

---

### Phase 3.1: การยกระดับฟังก์ชันตามคำขอผู้ใช้ (User-Requested Enhancements)
- [x] **Schema Migration v4 -> v5**:
  - เพิ่มตารางใหม่ `projects` รองรับการกำหนดงบประมาณโครงการพิเศษ (Special Projects) มีฟิลด์ `id`, `name`, `description`, `target_budget_satang`, `start_date`, `end_date`, `icon`, `color`, `is_active`
  - เชื่อมโยงรายการใช้จ่ายเข้าโครงการผ่านแท็ก `project:<projectId>` อย่างยืดหยุ่น
- [x] **1. การสร้างรายการประจำ (Recurring Rule) จากหน้าบันทึกด่วน (Quick Add)**:
  - เพิ่มตัวเลือกในหน้า "บันทึกด่วน" ให้ผู้ใช้สามารถติ๊กตั้งค่าเป็นรายการประจำได้ทันที พร้อมเลือกความถี่ (รายวัน, รายสัปดาห์, รายเดือน), วันที่ตัดรอบ, และตัวเลือกลงบัญชีอัตโนมัติ (Auto-post)
  - แยกหมวดหมู่อย่างเคร่งครัดตามประเภทธุรกรรม (รายรับ vs รายจ่าย) ป้องกันการนำหมวดหมู่มาปนกัน
- [x] **2. การแก้ไขและลบงบประมาณรายเดือน (Editable Monthly Budgets)**:
  - ในหน้างบประมาณ ผู้ใช้สามารถแตะที่การ์ดงบประมาณของแต่ละหมวดหมู่เพื่อเปิดหน้าต่างแก้ไขเพดานงบประมาณใหม่ หรือกดยืนยันลบงบประมาณได้ทันที
- [x] **3. ระบบจัดการหมวดหมู่รายรับ-รายจ่ายที่กำหนดเอง (Custom Category Management)**:
  - เพิ่มหน้าจอ "จัดการหมวดหมู่รายรับ-รายจ่าย (Categories)" ในเมนูการตั้งค่า
  - เพิ่มปุ่ม `+ เพิ่มหมวดหมู่` ทั้งในหน้ารวมหมวดหมู่และในแถบชิปเลือกหมวดหมู่ของหน้าบันทึกด่วน
  - รองรับการสร้างหมวดหมู่ใหม่ กำหนดชื่อภาษาไทย ชื่อภาษาอังกฤษ ประเภท (รายรับ/รายจ่าย) และเลือกไอคอน
  - สามารถแก้ไขชื่อหรือสั่งปิดการใช้งานหมวดหมู่ที่ไม่ได้ใช้งานแล้วได้
- [x] **4. ระบบโครงการพิเศษและงบประมาณตามช่วงเวลา (Special Project Budgeting)**:
  - เพิ่มแท็บ "โครงการพิเศษ" ในหน้างบประมาณและการวางแผน
  - สร้างโครงการ กำหนดเป้าหมายงบประมาณ และช่วงเวลาเริ่มต้น-สิ้นสุด (เช่น ไปเที่ยวต่างประเทศ, ซ่อมแซมบ้าน, จัดงานแต่งงาน)
  - คำนวณยอดเงินที่ใช้ไปจริงเทียบกับงบประมาณ พร้อมคำนวณจำนวนวันที่เหลือจนถึงวันสิ้นสุดโครงการ
  - แสดงรายการธุรกรรมย่อยทั้งหมดที่ผูกกับโครงการ สามารถแก้ไขข้อมูลโครงการหรือลบโครงการได้
- [x] **5. ปุ่มย้อนกลับและยกเลิกสำหรับหน้าจอใส่รหัส PIN (PIN Lock Cancel/Back Button)**:
  - เพิ่มปุ่มไอคอนกากบาท (ปิดหน้าต่าง) และปุ่ม "ยกเลิก / ย้อนกลับ" ที่ด้านล่างของหน้าจอใส่รหัส PIN
  - ผู้ใช้ที่ลืมรหัส PIN หรือเปลี่ยนใจ จะไม่ติดค้างอยู่ในหน้านั้น และสามารถกดย้อนกลับมาใช้งานหน้าแดชบอร์ดหรือหน้าบันทึกด่วนได้อย่างปลอดภัย
- [x] **6. ระบบเปลี่ยนรหัส PIN พร้อมยืนยันรหัสเดิม และปุ่มกดยกเลิก (Old PIN Verification & Cancel Support)**:
  - สร้าง `PinSetupDialog` แบบ Multi-step Keypad สวยงามตามมาตรฐานความปลอดภัย
  - เมื่อกด "เปลี่ยน PIN" ระบบจะให้ใส่รหัส PIN 6 หลักเดิมก่อน หากรหัสเดิมไม่ถูกต้องจะแจ้งเตือนและไม่อนุญาตให้เปลี่ยน
  - เมื่อยืนยันรหัสเดิมผ่าน จึงจะเข้าสู่ขั้นตอนตั้งรหัสใหม่และยืนยันรหัสใหม่อีกครั้ง
  - รองรับปุ่ม "ยกเลิก" และปุ่มกากบาท `X` ในทุกขั้นตอน ให้ผู้ใช้สามารถกดยกเลิกออกจากหน้าต่างได้ตลอดเวลา
- [x] **การทดสอบความถูกต้อง (Test Coverage 100%)**:
  - เพิ่มชุดทดสอบ `pin_setup_dialog_test.dart` รวมชุดทดสอบเป็น 68 รายการ ผ่าน 100% (68/68 passing)
  - `flutter analyze` 0 errors, 0 warnings

---

### Phase 4: ระบบคำนวณภาษีเงินได้, การนำเงินได้ต่างประเทศกลับไทย และรายงานการเงินรอบด้าน (Tax Engine, Foreign Remittance, Reports & Export)
- [x] **Schema Migration v5 -> v6**:
  - สร้างตารางใหม่ `tax_rules`: จัดเก็บอัตราภาษีก้าวหน้า ค่าลดหย่อน และเพดานหักค่าใช้จ่ายในรูปแบบ dynamic JSON แยกตามปีภาษี ปรับแก้ได้ผ่าน UI โดยไม่ต้องแก้โค้ด
  - สร้างตารางใหม่ `tax_residency`: จัดเก็บบันทึกจำนวนวันที่พำนักอยู่ในประเทศไทยในแต่ละปีภาษี (เกณฑ์ 180 วัน)
  - สร้างตารางใหม่ `foreign_remittances`: ทะเบียนบันทึกการนำเงินได้ต่างประเทศกลับเข้าไทย พร้อมฟิลด์ `remittance_transaction_id`, `source_account_id`, `destination_account_id`, `amount_original_satang`, `currency_code`, `fx_rate`, `amount_thb_satang`, `tax_year_earned`, `tax_year_remitted`, `income_source_type`, `is_principal`
  - ปรับปรุงตาราง `transactions`: เพิ่มฟิลด์ `tax_category` (เช่น 40_1, 40_2, 40_4_dividend, 40_6_medical, 40_8) และ `withholding_tax_satang` (ภาษีหัก ณ ที่จ่าย)
  - ข้อมูลตั้งต้น (Seed Data) กฎภาษีปี 2025 และ 2026 ตามโครงสร้างภาษีสรรพากรปัจจุบัน
- [x] **Pure Tax Calculator Domain Engine**:
  - คำนวณภาษีเงินได้บุคคลธรรมดา (ภ.ง.ด. 90/91) ตามขั้นบันไดภาษีอัตราก้าวหน้า 5% - 35%
  - รองรับเงินได้ ม.40(1) เงินเดือน, ม.40(2) รับจ้างทั่วไป (หักค่าใช้จ่ายรวมกัน 50% ไม่เกิน 100,000 บาท)
  - รองรับเงินได้ ม.40(6) วิชาชีพอิสระ (การประกอบโรคศิลปะ/แพทย์เวรคลินิก หักค่าใช้จ่ายเหมา 60%)
  - รองรับเงินได้ ม.40(4) เงินปันผลไทย, เงินปันผลต่างประเทศ, คริปโต, ดอกเบี้ย
  - รองรับเงินได้ ม.40(8) อื่นๆ และเงินได้ต่างประเทศที่ต้องนำมารวมคำนวณภาษี
  - ระบบเปรียบเทียบกลยุทธ์เงินปันผลหุ้นไทย (`compareDividendStrategy`): Final Tax 10% vs นำมารวมคำนวณพร้อมเครดิตภาษีเงินปันผล (Dividend Tax Credit) แนะนำทางเลือกที่ประหยัดภาษีที่สุดให้ผู้ใช้อัตโนมัติ
  - ระบบตรวจสอบความโปร่งใสแบบ Line-by-Line Audit Step Breakdown แสดงขั้นตอนการคำนวณและที่มาของตัวเลขทุกบรรทัด
- [x] **Pure Foreign Remittance Assessment Engine (คำสั่งกรมสรรพากรที่ ป.161/2566 & ป.162/2566)**:
  - ตรวจสอบสถานะการเป็นผู้มีถิ่นที่อยู่ในไทย (Tax Resident) จากจำนวนวันที่อยู่ในไทย (>= 180 วัน)
  - ยกเว้นภาษีสำหรับเงินต้นเดิมที่ส่งออกไปลงทุน (`isPrincipal = true`)
  - ยกเว้นภาษีสำหรับเงินได้ที่เกิดขึ้นก่อนวันที่ 1 มกราคม 2024 ตามคำสั่งกรมสรรพากรที่ ป.162/2566
  - ประเมินสถานะการเสียภาษีของรายการนำเงินเข้าไทยทุกรายการ (Taxable vs Tax-Exempt) พร้อมระบุเหตุผลทางกฎหมายชัดเจน
- [x] **Comprehensive Financial Reports Service (บริการสรุปรายงานการเงิน 7 ประเภท)**:
  - 1. สรุปรายรับรายจ่ายประจำเดือน (Monthly Summary) เทียบกับงบประมาณและเดือนก่อนหน้า
  - 2. สรุปรายรับรายจ่ายประจำปี (Annual Summary) แจกแจง 12 เดือนเคียงข้างกันและเทียบปีก่อนหน้า
  - 3. งบกระแสเงินสดส่วนบุคคล (Cash Flow Statement) แยกกิจกรรมดำเนินงาน, กิจกรรมลงทุน, และกิจกรรมจัดหาเงิน
  - 4. งบแสดงฐานะการเงินส่วนบุคคล (Personal Balance Sheet) สินทรัพย์, หนี้สิน, และความมั่งคั่งสุทธิ
  - 5. รายงานพอร์ตการลงทุน (Investment Portfolio Report) หุ้น/คริปโตที่ถือครอง, Realized P/L, Unrealized P/L, และเงินปันผล
  - 6. ชุดเตรียมยื่นภาษี (Tax Preparation Bundle) สรุปเงินได้แยกตาม 40(1)-(8), ภาษีหัก ณ ที่จ่าย, ภาษีที่ต้องชำระ/ขอคืน
  - 7. รายงานสุขภาพการเงิน (Financial Health Report) สรุปตัวชี้วัด 8 ด้าน คะแนน และคำแนะนำ
- [x] **Export Services (Excel & PDF)**:
  - **Excel Export (.xlsx)**: ส่งออกรายงานแบบหลายชีต (Multi-sheet) พร้อมจัดรูปแบบตัวเลข ตัวหนา และแชร์ผ่านระบบปฏิบัติการ
  - **PDF Export (A4)**: รายงาน A4 สวยงาม พร้อมฝังฟอนต์ภาษาไทย Noto Sans Thai (`notoSansThaiRegular` / `notoSansThaiBold`) ป้องกันปัญหาสระลอย/ตัวอักษรสี่เหลี่ยม พร้อมหัวกระดาษ เลขหน้า และข้อความปฏิเสธความรับผิดชอบทางกฎหมาย (Legal Disclaimer)
- [x] **ส่วนติดต่อผู้ใช้ (UI Presentation Layer)**:
  - หน้าจอภาษีเงินได้ (`TaxScreen`): สรุปภาษีที่ต้องจ่าย/ขอคืน, กล่องแนะนำกลยุทธ์เงินปันผล, ตารางแยกขั้นตอนการคำนวณ, ปุ่มส่งออก Excel/PDF, และปุ่มเปิดแก้ไขเกณฑ์ภาษี
  - หน้าต่างแก้ไขกฎภาษี (`TaxRulesEditDialog`): ปรับแต่งขั้นบันไดภาษีและค่าลดหย่อนแยกตามปีภาษีได้อย่างอิสระ
  - หน้าจอนำเงินเข้าไทย (`ForeignRemittanceScreen`): สรุปยอดเงินนำเข้า, สถานะผู้มีถิ่นที่อยู่ในไทย (180 วัน), ประวัติรายการพร้อมชิปสถานะทางภาษี, และ Dialog บันทึกการนำเงินเข้าไทย (ซิงค์ลง Ledger ธุรกรรมโอนเงินอัตโนมัติ)
  - หน้าจอรายงานทางการเงิน (`ReportsScreen`): รวมแท็บรายงานทั้ง 7 ประเภท กรองช่วงเวลาได้ตามใจ และส่งออกไฟล์ได้ทันที
  - อัปเดตหน้าตั้งค่า (`SettingsScreen`): เพิ่มหมวดภาษีและรายงานการเงิน
- [x] **ระบบตรวจจับและเชื่อมโยงการนำเงินเข้าไทยอัตโนมัติจากการโอนเงิน (Transfer Auto-Detection & Two-Way Sync)**:
  - เมื่อบันทึกรายการโอนเงิน (`transfer`) จากบัญชีต่างประเทศ (Offshore) มายังบัญชีในประเทศ (Domestic THB) ระบบจะตรวจจับและสร้างเรคคอร์ดใน `foreign_remittances` ให้อัตโนมัติทันที
  - หน้าบันทึกด่วน (`QuickAddScreen`) จะแสดงการ์ด "🇹🇭 การนำเงินต่างประเทศเข้าไทย" เมื่อเลือกคู่บัญชี Offshore -> Domestic เพื่อให้ผู้ใช้ติ๊กเลือกได้ทันทีว่าเงินก้อนนี้เป็นเงินต้นเดิมหรือไม่ (ยกเว้นภาษี) และเลือกปีที่เกิดเงินได้
  - เมื่อแก้ไขหรือลบรายการโอนเงิน ข้อมูลใน `foreign_remittances` จะอัปเดตยอดเงิน เรต FX หรือถูก Soft Delete ตามรายการหลักอย่างสมบูรณ์
  - ฟังก์ชัน `syncAllTransferTransactions()` ตรวจหาและกวาดรายการโอนเงินต่างประเทศในอดีตมาแสดงในหน้าติดตามเงินได้ต่างประเทศให้อัตโนมัติเมื่อเปิดหน้าจอ
  - ในหน้า `ForeignRemittanceScreen` สามารถแตะที่การ์ดเพื่อเปิด Dialog แก้ไขข้อมูลภาษี (สลับเงินต้นเดิม/กำไร, แก้ไขปีที่เกิดเงินได้) ได้ตลอดเวลา
- [x] **ระบบรองรับปีอนาคตอัตโนมัติแบบไร้รอยต่อ (Future-Proof Dynamic Years & Auto-Inherit)**:
  - เมนูเลือกปีในหน้าภาษีและหน้านำเงินเข้าต่างประเทศ จะสร้างรายการปีแบบ Dynamic อัตโนมัติตามปีปัจจุบันและอนาคต (เช่น 2570, 2571, 2572...)
  - `TaxDao.getTaxRuleForYear`: เมื่อก้าวเข้าสู่ปีภาษีใหม่ที่ยังไม่เคยมีในฐานข้อมูล ระบบจะคัดลอก (Auto-inherit) โครงสร้างภาษีและค่าลดหย่อนจากปีล่าสุดมาตั้งเป็นปีใหม่อัตโนมัติทันที
- [x] **การปรับปรุงระบบเงินได้ต่างประเทศและ UX ตามข้อกำหนดผู้ใช้ (Foreign Remittance FIFO & UX Refinements)**:
  - **1. ตรวจจับและคำนวณเงินต้นลงทุนต่างประเทศคงเหลืออัตโนมัติ (FIFO Principal Tracking)**: เพิ่มฟังก์ชัน `getRemainingForeignPrincipalSatang` คำนวณเงินต้นคงเหลือที่ส่งออกไปลงทุนต่างประเทศ (Inflow: Domestic -> Offshore หักลบ Outflow: Offshore -> Domestic) พร้อมแสดงกล่องข้อมูลยอดเงินต้นคงเหลือแบบ Real-time บนหน้าบันทึกด่วน โดยระบบจะตัดสินให้เป็นเงินต้น (`isPrincipal = true`) หรือกำไรตามเกณฑ์ FIFO ให้อัตโนมัติโดยผู้ใช้ไม่ต้องเลือกเอง
  - **2. กำหนดสถานะ Dime! FCD เป็นบัญชีในประเทศ (Domestic USD Account)**: ปรับแก้เงื่อนไขการตรวจจับใน `RemittancesDao` ให้ตรวจสอบ `!src.isDomestic && dst.isDomestic` อย่างเคร่งครัด โดยการโอนเงินระหว่าง SCB (Domestic THB) กับ Dime! FCD (Domestic USD) ถือเป็นการโอนเงินภายในประเทศ จะไม่ถูกนำไปบันทึกเป็นเงินได้ต่างประเทศนำเข้าไทยเด็ดขาด
  - **3. กรองบัญชีปลายทางไม่ให้ซ้ำกับบัญชีต้นทาง (Destination Account Dropdown Filtering)**: ทั้งในหน้าบันทึกด่วน (`QuickAddScreen`) และหน้าต่างแก้ไขธุรกรรม (`EditTransactionDialog`) บัญชีปลายทางจะถูกกรองเอาบัญชีต้นทางที่เลือกอยู่ออกโดยอัตโนมัติ ป้องกันการเลือกบัญชีเดียวกัน
  - **4. จำกัดการแสดงปีภาษีไม่ให้แสดงปีในอนาคตล่วงหน้า (Current Year Tax Range Capping)**: ปรับปรุงตัวเลือกปีในหน้าภาษี (`TaxScreen`), หน้านำเงินเข้าไทย (`ForeignRemittanceScreen`), และหน้าบันทึกด่วน ให้แสดงปีสูงสุดไม่เกินปีปัจจุบัน (`DateTime.now().year`) และจะค่อยๆ ปรากฏขึ้นเองเมื่อก้าวเข้าสู่ปีภาษีนั้นๆ
- [x] **การแยกธุรกรรมซื้อขายหุ้นไปยังเมนูพอร์ตลงทุน บันทึก-แสดงเงินต้น และแจกแจงสรุปการซื้อขายหุ้นในหมวดกำไรที่รับรู้แล้ว**:
  - **1. แยกธุรกรรมซื้อขายหุ้นออกจากเมนูรายการรวม (Transactions List Filtering)**: ปรับปรุง `TransactionsDao.searchTransactions` เพิ่มตัวกรอง `excludeInvestments: true` และกำหนดให้หน้า `TransactionListScreen` กรองรายการที่มีแท็ก `investment_` ออกทั้งหมด เพื่อให้หน้ารายการรวมมีเฉพาะรายรับ-รายจ่ายทั่วไปและการโอนเงิน ไม่ปะปนกับรายการซื้อขายหุ้น
  - **2. แท็บประวัติการซื้อ-ขายในหน้าพอร์ตลงทุน (Portfolio Trade History Tab)**: เพิ่มแท็บที่ 3 ในหน้าพอร์ตลงทุน (`_buildTradeHistoryTab`) แสดงประวัติรายการซื้อขายหุ้นทั้งหมดเรียงตามลำดับเวลา พร้อมข้อมูลครบถ้วน: ซื้อ/ขาย, สัญลักษณ์หุ้น/ชื่อหุ้น, วันที่, จำนวนหน่วย, ราคาต่อหน่วย, อัตราแลกเปลี่ยน, เงินต้น/ยอดรวม (THB), ค่าธรรมเนียม, บัญชีที่ตัดเงิน และปุ่มทางลัดตรวจสอบ Lot FIFO
  - **3. แสดงเงินต้นทั้งหมดและยอดขายรวมในหมวดกำไรที่รับรู้แล้ว (Cost Basis & Proceeds in Realized P&L)**: ปรับปรุง `RealizedGainLossYearSummary` และ `_buildRealizedGainLossTab` ให้แสดง **"เงินต้นทั้งหมดที่ขาย (Cost Basis)"**, **"ยอดขายรวมทั้งหมด (Proceeds)"**, และ **"เงินต้นที่ซื้อใหม่ในปีนี้"** ในการ์ดสรุปของแต่ละปีภาษี
  - **4. สรุปการซื้อขายหุ้นรายตัวใต้ข้อมูลสรุปของปีนั้น (Traded Stocks Breakdown per Tax Year)**: ใต้ข้อมูลสรุปของแต่ละปีภาษี เพิ่มการ์ดแสดงรายละเอียดหุ้นแต่ละตัวที่มีการซื้อขายในปีนั้น: ชื่อหุ้น/สัญลักษณ์, จำนวนหุ้นสุทธิ (ซื้อ/ขาย/สุทธิ), เงินต้นที่ขาย, ยอดขายรวม, กำไร-ขาดทุนสุทธิ (แจกแจงกำไรจากราคาและ FX) และเงินต้นที่เข้าซื้อใหม่ในปีนั้น
- [x] **ระบบกู้คืนหุ้นที่ลบ และถังขยะสินทรัพย์ 30 วัน (Asset Trash Bin & Recovery System)**:
  - **1. การลบแบบ Soft Delete**: เมื่อสั่งลบหุ้นจากหน้าพอร์ตลงทุน ข้อมูลจะไม่ถูกลบออกจากฐานข้อมูลทันที แต่จะประทับเวลา `deleted_at` ย้ายไปพักไว้ในถังขยะ
  - **2. ปุ่มกู้คืนทันที (Immediate Undo SnackBar)**: เมื่อกดลบหุ้น จะมี SnackBar เด้งขึ้นมาพร้อมปุ่ม "กู้คืน" นาน 4 วินาที สามารถกดดึงหุ้นกลับมาได้ทันที
  - **3. ถังขยะแยกแท็บในหน้าตั้งค่า (TrashBinScreen 2 Tabs)**: ปรับปรุงหน้าจอถังขยะให้แบ่งเป็น 2 แท็บ (แท็บ 1: บัญชี, แท็บ 2: หุ้น / สินทรัพย์) แสดงรายการหุ้นที่ถูกลบพร้อมการนับถอยหลังอายุ 30 วัน (`เหลือ X วัน`), ปุ่ม "กู้คืน", และปุ่ม "ลบถาวร"
  - **4. ทางลัดไปยังถังขยะหุ้นในหน้าพอร์ต (Portfolio AppBar Shortcut)**: เมนูเพิ่มเติม `...` ใน AppBar ของหน้าพอร์ตลงทุน มีตัวเลือก "ถังขยะหุ้น (กู้คืนหุ้นที่ลบ)" กดแล้วเปิดเข้าแท็บถังขยะหุ้นได้ทันที
  - **5. ระบบล้างข้อมูลที่หมดอายุ 30 วันอัตโนมัติ (`cleanupExpiredDeletedAssets`)**: ตรวจสอบและล้างหุ้นที่ค้างในถังขยะเกิน 30 วันทิ้งถาวรเมื่อเปิดหน้าจอถังขยะ
- [x] **การยกเครื่องดีไซน์ UI/UX, โหมดมืด (Dark Mode) และจัดระเบียบหมวดซื้อขายหุ้น (UI/UX Overhaul & Stock Clutter Elimination)**:
  - **1. โทนสีหลัก 3 สี (Tri-Color Theme)**:
    - **Primary (เขียวมินต์มรกต - Emerald Mint)**: โทน `0xFF059669` (โหมดสว่าง) / `0xFF34D399` (โหมดมืด) สื่อถึงการเติบโตทางการเงิน ความมั่งคั่ง และความสดใส
    - **Secondary (น้ำเงินคราม - Royal Indigo)**: โทน `0xFF4F46E5` (โหมดสว่าง) / `0xFF818CF8` (โหมดมืด) สื่อถึงความมั่นคง น่าเชื่อถือ ความปลอดภัย
    - **Accent/Tertiary (ทองอำพัน - Warm Amber Gold)**: โทน `0xFFD97706` (โหมดสว่าง) / `0xFFFBBF24` (โหมดมืด) ใช้เน้นจุดสำคัญ ตัวชี้วัด และการแจ้งเตือน
  - **2. ยกเครื่องโหมดกลางคืน (Midnight Slate Dark Mode)**:
    - แก้ไขสีมืดอมเขียวโคลนเดิมที่เกิดจาก Material seed generation โดยเปลี่ยนเป็นโทน Slate/Navy คมเข้มสไตล์ Premium Fintech (`0xFF0B0F19` พื้นหลัง, `0xFF1E293B` การ์ดพื้นผิว)
    - เส้นขอบการ์ดบางเบา ละมุนตา ไม่กลืนไปกับพื้นหลัง และตัวหนังสือสี Slate 50 (`0xFFF8FAFC`) คอนทราสต์สูง อ่านง่าย ไม่ปวดตา
  - **3. จัดระเบียบหน้าสรุปภาพรวม (Dashboard Cleanup)**:
    - ตัดยอด "รายจ่ายเดือนนี้" ที่แสดงซ้ำซ้อนออก
    - การ์ดหลัก (Hero Card) แสดงงบประมาณคงเหลือพร้อมแถบเปอร์เซ็นต์ไล่สีและยอดเปรียบเทียบชัดเจน
    - แถวสรุปข้อมูล 3 กล่อง ไม่ซ้ำซ้อน: สินทรัพย์สุทธิ (Net Worth), รายรับเดือนนี้, เงินออมสุทธิ พร้อมแถบเตือนยอดตัดรอบบิลบัตรเครดิตล่วงหน้า
    - กราฟวงกลมและกราฟแท่งปรับโทนสีสดใส เข้ากันได้ทั้งในโหมดสว่างและมืด
  - **4. จัดระเบียบหมวดซื้อขายหุ้นและกำไรที่รับรู้แล้ว (Portfolio Realized P&L & Trade History)**:
    - **แท็บกำไรที่รับรู้แล้ว (Realized P&L)**: แทนที่กล่องรายการเดิมที่ลายตาด้วยแถบสรุป 3 ตัวชี้วัดแนวนอน (`ยอดขายรวม | ต้นทุนที่ขาย | ซื้อเพิ่มปีนี้`) พร้อมบรรทัดแยกกำไรราคาและกำไร FX ที่กระชับ และปรับรายละเอียดหุ้นแต่ละตัวเป็นแบบ `ExpansionTile` แตะเพื่อขยายดูรายละเอียดได้ ไม่รกตา
    - **แท็บประวัติการซื้อ-ขาย (Trade History)**: ตัดข้อความ "เงินต้นที่ลงทุน" ที่พิมพ์ยอดรวมซ้ำกับหัวการ์ดออก จัดเป็นการ์ดดีไซน์โมเดิร์นพร้อมแท็ก BUY/SELL สีชัดเจน แสดงยอดสุทธิ ยูนิต ราคา และบัญชี แตะเพื่อดูรายละเอียดลึกได้
  - **5. จัดกลุ่มรายการธุรกรรมตามวัน (Daily Grouped Transactions)**:
    - แสดงหัวข้อแยกตามวัน ("วันนี้", "เมื่อวานนี้", หรือ วันที่ไทย) พร้อมยอดรวมรายรับ-รายจ่ายสุทธิประจำวัน
    - ไอคอนหมวดหมู่ทรงสี่เหลี่ยมขอบมน (Squircle) สวยงาม และซ่อน "ค่าธรรมเนียม: ฿0" เพื่อลดความรกรุงรังของหน้าจอ
- [x] **การสลับภาษาไทย / อังกฤษแบบถาวร (Persistent Language Switching)**:
  - เชื่อมโยงระบบ `AppLocalizations` เข้ากับแถบนำทาง (MainShell), หน้า Dashboard, หน้ารายการ, หน้าตั้งค่า และหน้าบันทึกด่วน
  - บันทึกการเลือกภาษาและโหมดธีมลงใน `SharedPreferences` ทำให้แอปจำภาษาที่ผู้ใช้เลือกไว้ได้อย่างถาวรแม้ปิดแล้วเปิดแอปใหม่
- [x] **ยกเครื่องช่องกรอก USD ในหน้าโอนเงิน และแก้ไขสีในโหมดมืด (USD Dedicated Card & Dark Theme Polish)**:
  - แยกช่องกรอกจำนวนเงิน USD ออกมาเป็นการ์ดต่างหากที่มีความโดดเด่น ไม่เบียดเสียดในช่อง THB เดิม
  - ลบพื้นหลังสีขาว/ฟ้าอ่อนที่กลืนกับตัวหนังสือในโหมดมืดออก แทนที่ด้วยการ์ดสี Slate คอนทราสต์สูง (`#1E293B`, `#0F172A`)
  - ตัวเลขขนาดใหญ่ 22px พร้อมสัญลักษณ์สกุลเงิน และตัวช่วยคำนวณเรตคร่าวๆ แบบ Real-time
  - ปรับปรุงการ์ดนำเงินเข้าไทย (Remittance) ให้เป็นมิตรกับโหมดมืด 100% ตัวหนังสือคมชัด อ่านง่าย ไม่ปวดตา
- [x] **แก้ไขระบบโอนเงินสกุล USD และการโอนเงินข้ามสกุล 2 ทิศทาง (USD Transfer & Foreign Currency Audit Fix)**:
  - **ช่องกรอกเงินหลักแบบไดนามิก**: แสดงสัญลักษณ์ `$ ` และหัวข้อ "จำนวนเงินที่โอนออก (USD)" ทันทีที่เลือกบัญชีต้นทางเป็น USD (ไม่ค้างเป็น `฿` อีกต่อไป)
  - **การ์ดโอนข้ามสกุลเงินแบบ 2 ทิศทาง**: รองรับทั้ง THB -> USD และ USD -> THB โดยกรณี USD -> THB การ์ดด้านล่างจะให้ระบุ "ยอดเงินบาทปลายทางที่ได้รับ (THB)" พร้อมสัญลักษณ์ `฿ ` และคำนวณอัตราแลกเปลี่ยนแบบ Real-time
  - **ความถูกต้องของสมุดบัญชีแยกประเภท**: เมื่อโอนจาก USD -> THB บันทึก `currency_code` เป็น `'USD'`, `amount_original_satang` เป็น USD (cents) และ `amount_thb_satang` เป็น THB (satang) พร้อมตัด/เพิ่มยอดในแต่ละบัญชีอย่างถูกต้อง
  - **ระบบซ่อมแซมข้อมูลเก่าอัตโนมัติ (`repairMisclassifiedRemittanceCurrencies`)**: ตรวจสอบและแก้ไขเรคคอร์ดในอดีตที่เคยถูกบันทึกผิดเป็น `THB` ให้กลับมาเป็น `'USD'` อัตโนมัติ ทำให้ตารางในหน้าภาษีและการส่งออก PDF เดิมที่เคยแสดง `333.00 THB` กลับมาแสดงเป็น `333.00 USD` อย่างถูกต้อง
- [x] **การรีแบรนด์และยกเครื่องสถาปัตยกรรม UI/UX สไตล์ "VAULT" (Quiet Luxury Redesign)**:
  - **Rebranding สู่ "VAULT"**: เปลี่ยนชื่อแอปและตราสัญลักษณ์เป็น **VAULT** (Private Local-First Personal Wealth) ทั่วทั้งระบบทั้งในภาษาไทยและภาษาอังกฤษ
  - **ระบบภาพ Quiet Luxury (Single Accent System)**: 
    * ตัด Gradient ฉูดฉาด และ Glassmorphism ออกทั้งหมด
    * ชุดสี **Midnight Slate** (`#111315`, `#1A1E21`, `#262A2E`) และ **Warm Ivory** (`#F7F4EE`, `#FFFFFF`, `#E5E0D6`)
    * สีเน้นเดี่ยว **Warm Amber** (`#C99A52` / `#A9782E`) สำหรับ Action สำคัญ และ Selected state
    * สีเขียว Sage (`#6CA68A`) และ สีแดง Rose (`#D27A72`) ใช้เฉพาะตัวเลขผลตอบแทนพร้อมเครื่องหมาย `+` และ `−`
    * บังคับใช้ **Tabular Figures** (`FontFeature.tabularFigures()`) สำหรับตัวเลขทางการเงินทุกจำนวน ทำให้หลักตัวเลขตรงกันเป๊ะ
  - **การนำทางหลัก 5 แท็บ และปุ่มลอย FAB `+ Add`**:
    * ล็อกจำนวนเมนูไม่เกิน 5 รายการ: `Home`, `Money`, `Invest`, `Plan`, `More`
    * ปุ่มลอยตรงกลางทรงมนกำกับว่า **`+ Add`** แตะแล้วเปิด Bottom Sheet 4 รายการ: `Expense`, `Income`, `Transfer`, `Trade`
    * ย้ายปุ่ม Duplicate Last ออกจากหน้าแรก ไปแสดงเป็นทางเลือกเสริม "บันทึกรายการเดิมอีกครั้ง" หลังบันทึกรายการสำเร็จ
  - **หน้าแรก (Home Screen) — "สถานะ + สิ่งที่ควรทำ"**:
    * **Header สงบนิ่ง**: ชื่อ `VAULT` และเดือนปัจจุบัน (เช่น March 2026) พร้อมไอคอนค้นหาและตั้งค่า
    * **Master Budget Hero Card**: การ์ดเด่นใบเดียวของหน้า แสดงตัวเลขใหญ่เงินที่เหลือใช้ได้, สัดส่วนงบประมาณคงเหลือ, แถบความคืบหน้าเส้นบาง
    * **Today / Attention**: กล่องแจ้งเตือนข้อมูลสำคัญ 1 เรื่อง (แจ้งเตือนบัตรเครดิตใกล้ตัดรอบ หรืออัตราการออม)
    * **Financial Position**: Net Worth ตัวเลขเด่นคู่แนวโน้มเทียบเดือนก่อนหน้า (`↑ 2.4% vs last month`)
    * **Snapshot**: แถวเดียว 2 ช่อง (`Portfolio` และ `Credit Card`) เป็นทางเข้าสู่หน้ารายละเอียด
    * **Recent Activity**: แสดง 3 รายการล่าสุด พร้อมปุ่ม `View all transactions` ไปยังแท็บ Money
  - **หน้าเงิน (Money Screen)**:
    * รวม `Transactions | Accounts | Budgets & Projects` ด้วยแถบเมนูด้านบน (Top Tab Bar)
    * จัดกลุ่มบัญชีเป็น Cash & Bank, Credit Cards, และ Foreign Currency (USD แสดงป้ายเรียบหรูพร้อมยอดเทียบเคียง THB)
  - **หน้าลงทุน (Invest Screen)**:
    * ดีไซน์แบบ Portfolio Statement สุขุม นิ่ง ไม่กระพริบตา
    * 3 หมวดหมู่: Holdings, Realized P&L แยกตามปีภาษี, History พร้อมตัวกรอง
  - **หน้าแผนการเงิน (Plan Screen)**:
    * 3 Entry Cards: `Tax Planning`, `Foreign Remittance`, `Financial Health`
    * สไตล์ Progressive Disclosure เห็นคำตอบสรุปก่อน แล้วค่อยแตะดูวิธีคำนวณและ Audit Trail
  - **ระบบความปลอดภัยและการตั้งค่า (Security & Privacy Toggles)**:
    * เพิ่มสวิตช์เปิด-ปิดการล็อกแอปด้วย PIN (`isPinLockEnabled`) สามารถเปิด/ปิดได้อย่างอิสระ
    * ต้องใส่รหัส PIN หรือสแกนลายนิ้วมือเพื่อยืนยันตัวตนก่อน จึงจะสามารถปิดระบบล็อกแอปได้
    * สวิตช์เปิด-ปิดการสแกนลายนิ้วมือ/ใบหน้า (`isBiometricsEnabled`) ควบคู่กับ PIN
  - **แก้ไขปัญหาสีและความคมชัดใน Dark Mode (Reports & Remittance Screens)**:
    * **หน้ารายงานทางการเงิน (Reports Screen)**: แก้ไขแถบเลือกเดือน/ปี (Filter Toolbar), การ์ดสรุปตัวเลขภาพรวม (Metric Cards), และการแสดงผลรายงานทั้ง 7 ชนิด ยกเลิกการใช้สีขาว/พาสเทลกระด้าง เปลี่ยนมาใช้สีพื้นผิว `VaultTheme.surface`, ขอบบาง `VaultTheme.border`, และตัวเลขแบบ Tabular Figures สีเขียว Muted Sage / แดง Muted Rose สบายตา คมชัดทุกรายละเอียด
    * **หน้าติดตามเงินได้ต่างประเทศ (Foreign Remittance Screen)**: ปรับปรุงการ์ดสถานะผู้มีถิ่นที่อยู่ในไทย 180 วัน, บัตรรายการนำเงินเข้าไทย (Remittance Cards), เส้นทางบัญชี, ยอดเงินบาท, กล่องเหตุผลทางภาษี, และป้ายกำกับสถานะภาษี (Assessment Badges) สไตล์ Minimal โปร่งแสง ไม่กลืนกับพื้นหลังมืด
  - **การทดสอบความถูกต้อง (Test Coverage 100%)**:
    * ชุดทดสอบทั้งหมด 91 รายการ ผ่าน 100% (91/91 passing)
    * `flutter analyze` 0 errors, 0 warnings

---

### Phase 5: ระบบคลาวด์ซิงค์ Google Drive, Notion CSV Import Wizard, กฎภาษีการแพทย์ และคู่มือผู้ใช้ฉบับสมบูรณ์ (Done)
- [x] **5.1 Cloud Sync ผ่าน Google Drive ส่วนตัว 100% (แทนที่ Supabase ทั้งหมด)**:
  - **Zero Third-Party Cloud**: ตัดการพึ่งพา Supabase และบริการคลาวด์ภายนอกออกทั้งหมด 100% เพื่อความเป็นส่วนตัวสูงสุด ข้อมูลทั้งหมดจัดเก็บใน Google Drive ส่วนตัวของผู้ใช้เท่านั้น
  - **รองรับ Google Drive for Desktop บน Windows 11**:
    * ระบบตรวจจับไดรฟ์ของ Google Drive อัตโนมัติ (`G:\My Drive\VAULT` หรือโฟลเดอร์ Google Drive ในเครื่อง)
    * รองรับการเลือกโฟลเดอร์ Google Drive เองได้อย่างอิสระผ่าน Folder Picker
  - **Atomic Snapshot & SHA-256 Checksum**:
    * ส่งออกฐานข้อมูล `myfinance_vault.db` พร้อมไฟล์ตรวจสอบ `vault_sync_meta.json` (ข้อมูล timestamp, จำนวนบัญชี, จำนวนธุรกรรม, แฮช SHA-256)
    * ตรวจสอบความถูกต้องของ Checksum ก่อนการกู้คืน ป้องกันไฟล์เสียหายระหว่างถ่ายโอน
  - **Zero Data Loss Guarantee (Safety Pre-Sync Backup)**:
    * ระบบจะสร้างไฟล์สำรองฉุกเฉิน `backup_before_sync_<timestamp>.db` ในเครื่องโดยอัตโนมัติทุกครั้งก่อนนำข้อมูลจาก Google Drive มาเขียนทับ
    * มีหน้าต่างตรวจสอบรายการไฟล์สำรองย้อนหลัง พร้อมปุ่มกู้คืนกลับมาได้ในคลิกเดียว
  - **Remote Update Detection**: แจ้งเตือนแถบสีส้มทันทีเมื่อตรวจพบว่าไฟล์บน Google Drive มีการบันทึกใหม่กว่าในเครื่อง
  - สวิตช์ **"ซิงค์อัตโนมัติ (Auto-Sync)"** และ **"ซิงค์ผ่าน Wi-Fi เท่านั้น"**
  - หน้าจอ **`CloudSyncScreen`** สไตล์ Quiet Luxury รองรับทั้งการอัปโหลด, ดาวน์โหลด, เลือกโฟลเดอร์, และการย้อนกลับฉุกเฉิน
- [x] **5.2 Notion CSV Import Wizard**:
  - ตัวแปลงข้อมูลอัจฉริยะ **`CsvImportParser`**:
    * ตัดข้อความ Relation ลิงก์ของ Notion อัตโนมัติ (เช่น `Eating_OCT23 (https://...)` -> `Eating`)
    * ตรวจจับและข้ามแถวสรุปยอดรวม (Total / Summary rows เช่น `รวมทั้งเดือน ก.ย.`) อัตโนมัติ
    * แปลงวันที่ได้หลากหลายรูปแบบ: `26-Sep-23`, `5-Oct-23`, `2024-03-15`, และปี พ.ศ. (แปลงเป็น ค.ศ. อัตโนมัติ)
    * แปลงยอดเงินสกุลบาท (`THB 22,830.00`, `-THB 500.00`, `(1,250.00)`) เป็นจำนวนเต็มสตางค์ (`int`) ปลอดภัย 100%
  - **ระบบตรวจจับรายการซ้ำ (Duplicate Detection)**: เปรียบเทียบวัน, ยอดเงิน, และชื่อรายการกับในฐานข้อมูล พร้อมตัวเลือกข้ามรายการซ้ำ
  - **ระบบสร้างหมวดหมู่และบัญชีใหม่อัตโนมัติ (Auto Provisioning)**: หากพบหมวดหมู่หรือชื่อบัญชีกระเป๋าเงินใหม่ในไฟล์ ระบบจะสร้างให้ทันที
  - หน้าต่างตรวจสอบตัวอย่าง 20 แถวแรก (**`ImportPreviewDialog`**) พร้อมป้ายสถานะ (ปกติ, ซ้ำ, ข้ามแถวสรุป, ผิดพลาด)
  - **ระบบยกเลิกการนำเข้า 1 คลิก (Batch Rollback)**: ตาราง `import_batches` จัดเก็บประวัติการนำเข้าทุกชุด ผู้ใช้สามารถกดปุ่ม Rollback ในหน้า `ImportHistoryScreen` เพื่อลบธุรกรรมทั้งชุดออกได้ในคลิกเดียวอย่างปลอดภัย
- [x] **ระบบภาษีรายได้บุคลากรสาธารณสุขและแพทย์ (Medical Healthcare Income Tax Rules)**:
  - **มาตรา 40(1)**: `เงินเดือนจาก สสจ.` (WHT 0), `เงินประจำตำแหน่ง` (WHT 0), `P4P (Pay for Performance)` (หัก 5% อัตโนมัติเมื่อวันที่ >= ก.ค. 2569 / 2569 BE), `พ.ต.ส.` (หัก 5% อัตโนมัติเมื่อวันที่ >= ก.ค. 2569 / 2569 BE)
  - **มาตรา 40(2)**: `เงินเวรเหมา` (WHT 0), `เงินรายชั่วโมง` (WHT 0), `เงิน DF` (WHT 0), `TTCM` (บันทึกภาษีหัก ณ ที่จ่ายตามเอกสาร)
  - **ยกเว้นภาษี (Non-taxable)**: `เงิน Top up` ได้รับการยกเว้นภาษี 100% ไม่นำมาคำนวณเป็นเงินได้พึงประเมิน
  - ยอดคงเหลือในบัญชีธนาคารคำนวณจากยอดสุทธิหลังหักภาษี ณ ที่จ่าย (`amount - withholdingTaxSatang`) เพื่อให้ตรงกับ Statement ธนาคารจริง
- [x] **5.3 Optimization & User Documentation**:
  - ลบแพ็กเกจ Supabase ที่ไม่ได้ใช้ออกทั้งหมด 21 แพ็กเกจ ลดขนาดแอปให้เบาและรวดเร็ว
  - จัดทำคู่มือการใช้งานภาษาไทยฉบับสมบูรณ์ **`docs/USER_MANUAL_TH.md`** ครอบคลุม 11 ระบบหลัก
  - **ปรับแต่งการแสดงผลปุ่มบันทึกรายรับ-รายจ่าย (+ เพิ่ม) ให้คงไว้เฉพาะ 2 หน้าที่จำเป็น**: ซ่อนปุ่มลอย (+ เพิ่ม) ออกจากแท็บอื่นทั้งหมด และให้แสดงเฉพาะในหน้า **"หน้าแรก (Home)"** และหน้า **"การเงิน -> รายการ (Money-Transactions)"** เท่านั้น โดยซ่อนออกจากหน้า บัญชี (Accounts ที่มีปุ่มเพิ่มบัญชีของตัวเอง), งบประมาณ (Budget), การลงทุน (Invest ที่มีปุ่มซื้อ/ขาย), แผนการเงิน (Plan), และการตั้งค่า (Settings) เพื่อความสะอาดและป้องกันปุ่มซ้อนทับกัน
  - **ระบบจัดการและลบประวัติการซื้อ-ขายการลงทุน (Investment Trade Deletion & FIFO Recalculation)**:
    * เพิ่มปุ่มลบรายการ (ไอคอนถังขยะสีแดง) ในทุกการ์ดของแท็บ **"ประวัติการซื้อ-ขาย"** ในหน้าพอร์ตการลงทุน พร้อมกล่องข้อความยืนยันลบรายการ และคำนวณคืน Lot/FIFO ให้อัตโนมัติ
    * เชื่อมโยงให้ `TransactionsDao.softDeleteTransaction` อัปเดตตาราง `investment_lots`, `investment_sales`, `investment_incomes` และสั่ง replay FIFO อัตโนมัติทุกครั้ง
    * ปรับหน้า **"การเงิน -> รายการ"** ให้ครอบคลุมธุรกรรมลงทุน (`excludeInvestments: false`) เพื่อให้ผู้ใช้มองเห็นและแก้ไขได้ครบถ้วนในที่เดียว
    * ล้างรายการธุรกรรมขาย JEPQ ที่ไม่มีบัญชีผูก (Orphaned trade) ออกจากฐานข้อมูลจริง และปรับสถานะพอร์ตลงทุนให้สะอาดเรียบร้อย 100%
- [x] **5.4 ปรับปรุง UX การลงทุนและการป้อนข้อมูลตัวเลข/PIN (Investment Watchlist & Strict Numeric Input)**:
  - **แสดงรายชื่อสินทรัพย์ที่รอเข้าซื้อในแท็บพอร์ตลงทุนทันที (Uninvested Assets Quick Buy)**:
    * เมื่อสร้างสินทรัพย์เข้าสู่ระบบแต่ยังไม่ได้ซื้อ (ถือครอง 0 หน่วย) ระบบจะไม่แสดงหน้าว่างเปล่า แต่จะนำรายชื่อสินทรัพย์ที่รอซื้อมาแสดงพร้อมปุ่ม **"+ ซื้อ"** ขนาดชัดเจน เพื่อให้กดเริ่มซื้อได้ทันที
  - **บังคับกรอกเฉพาะตัวเลขในทุกช่องราคาและรหัส PIN (Strict Numeric & PIN Input Enforced)**:
    * ติดตั้ง `FilteringTextInputFormatter` ในทุกช่องกรอกตัวเลขทั่วทั้งระบบ (ราคาหุ้น, จำนวนหน่วย, ค่าธรรมเนียม, เรต FX, เงินงบประมาณ, วงเงินสินเชื่อ, ดอกเบี้ย, เบี้ยประกัน, วันที่) ป้องกันการพิมพ์ตัวอักษรหรือสัญลักษณ์จากคีย์บอร์ดคอมพิวเตอร์ (Physical Keyboard) ได้ 100%
    * หน้าต่าง PIN 6 หลัก (`PinLockDialog` และ `PinSetupDialog`) รองรับการพิมพ์ผ่านแป้นพิมพ์จริง (Numpad / ตัวเลขแถวบน) และดักจับเฉพาะตัวเลข 0-9 และปุ่มลบ Backspace เท่านั้น
- [x] **5.5 การจัดการหมวดหมู่และงบประมาณ (Budget & Category Management)**:
  - เพิ่มปุ่มลัดไปยังหน้าจัดการหมวดหมู่บน AppBar ของหน้างบประมาณ
  - รองรับการสร้างหมวดหมู่ใหม่แบบ Inline ในหน้าต่างตั้งงบประมาณ พร้อมเลือกหมวดหมู่ที่สร้างใหม่อัตโนมัติ
  - เพิ่มปุ่มลบงบประมาณในแต่ละการ์ดของหน้างบประมาณรายเดือน
  - อนุญาตให้ซ่อน (Deactivate) หมวดหมู่ค่าเริ่มต้น (System Categories) ได้ และเพิ่มสวิตช์แสดง/กู้คืนหมวดหมู่ที่ถูกซ่อน
  - แก้ไข CSV Import Parser ให้ข้ามแถวว่างและแถวหัวตารางซ้ำอัตโนมัติ (ขจัดข้อผิดพลาดของ Notion CSV)
- [x] **5.6 ตัวกรองประเภทรายการในหน้าประวัติธุรกรรม (Transaction Type Filter Chips)**:
  - เพิ่มตัวกรองแบบ Chip ด่วนใต้ช่องค้นหาในแท็บประวัติรายการธุรกรรม: **"ทั้งหมด"**, **"รายรับ"** (เขียว), **"รายจ่าย"** (แดง), **"โอนเงิน"** (เทา)
  - ผู้ใช้แตะเลือกเพื่อกรองรายการได้ทันทีใน 1 สัมผัส โดยไม่ต้องเปิดหน้าต่างตัวกรอง
  - อัปเดต `TransactionsDao.searchTransactions` ให้รองรับพารามิเตอร์ `transactionType`
  - เชื่อมโยงปุ่มล้างตัวกรองให้รีเซ็ตค่าตัวกรองประเภทรายการกลับสู่ค่าเริ่มต้น ("ทั้งหมด")
- [x] **5.7 ระบบสลับธีมและธีมใหม่ Lumi (Sunny Bloom Theme & Multi-Theme Engine)**:
  - **สถาปัตยกรรม ThemeExtension และ AppThemeStyle**:
    * สร้าง `AppThemeStyle` (รองรับ `vault` และ `lumi`) บันทึกค่าลงใน `SharedPreferences` ถาวร
    * สร้าง `AppThemeColors` เพื่อส่งค่าสีเฉพาะทาง (Semantic Colors, Gradients, Radius) ผ่านระบบ Material 3
    * ปรับปรุง `VaultTheme` context helpers ให้ดึงสีผ่าน ThemeExtension อัตโนมัติ ทำให้ทุกหน้าจอปรับเปลี่ยนสีตามธีมที่เลือกทันที 100%
  - **ธีม Lumi — Sunny Bloom สไตล์น่ารักอบอุ่น**:
    * ชุดสีพาสเทลสดใส: ชมพูแคนดี้โรส (`#FF5C9D`), เหลืองนวล (`#FFF7D6`), ฟ้าสกาย (`#BFE9FF`), เขียวมิ้นต์ (`#D5F7C4`), พีช (`#FFD5A5`)
    * พื้นหลังสีครีมอุ่นนวลตา (`#FFFDF9`), ขอบการ์ดมน 22-24px, ปุ่มทรงแคปซูล Pill-shaped
    * รองรับทั้ง Light Mode (Sunny Bloom) และ Dark Mode (Twilight Bloom โทนพลัมอบอุ่น)
  - **ปรับแต่งหน้าหลัก (Home) ให้เข้ากับสไตล์ Lumi ครบถ้วนตามภาพตัวอย่าง**:
    * การ์ดทักทายสดใส: *"สวัสดีตอนเช้า ☀️"* พร้อมรูปอวาตาร์มาสคอตน้อง Lumi กอดน้องแมวส้มในกรอบวงกลมขอบชมพูหวาน
    * การ์ดงบประมาณ Master Budget ไล่เฉดสีพาสเทลชมพู-เหลืองนวล พร้อมหัวข้อ *"เงินที่ใช้ได้ในเดือนนี้ 🌸"* และ**รูปมาสคอต Lumi ขนาดใหญ่ (Big Mascot) กอดน้องแมวส้ม**ในกรอบมนนูนสวยงามอยู่เคียงข้างยอดเงิน
    * **นำ Quick Action Tiles ออกตามความต้องการของผู้ใช้**: ปรับหน้าจอให้โล่ง สบายตา และขับความโดดเด่นของมาสคอตและการ์ดงบประมาณอย่างเต็มที่
    * **กล่องข้อความให้กำลังใจ (Lumi Tips)**: กล่องการแจ้งเตือนพร้อมไอคอนรูปหน้าน้องแมวส้มคมชัดน่ารัก *"Lumi Tips: การเงินดีเริ่มต้นจากวันละนิด"* และเตือนวันตัดรอบบัตรเครดิต
    * **การ์ดภาพรวมการเงิน (Financial Position)**: แสดงมูลค่าทรัพย์สินสุทธิ พร้อมเปอร์เซ็นต์แนวโน้มรายเดือนและปุ่ม *"ดูทั้งหมด ›"*
    * **การ์ดสรุปย่อยคู่สีพาสเทล (Mini Snapshot Cards)**: การ์ด *"พอร์ตการลงทุน 📈"* (ขอบพาสเทลเขียวมิ้นต์ `#D5F7C4`) และการ์ด *"บัตรเครดิต 💳"* (ขอบพาสเทลฟ้าคราม `#BFE9FF`)
    * **รายการล่าสุด (Recent Activity)**: หัวข้อภาษาไทยพร้อมไอคอนนำหน้าแต่ละรายการในกรอบสี่เหลี่ยมโค้งมนสีพาสเทลสดใส (เขียว/ชมพู/ฟ้า)
  - **เมนูสลับสไตล์ในหน้าตั้งค่า (Settings)**:
    * เพิ่มเมนู *"สไตล์ดีไซน์ (Design Theme)"* ในหน้าตั้งค่า ให้เลือกสลับระหว่าง `VAULT (เรียบหรู คลาสสิก)` กับ `Lumi (สดใส อบอุ่น Sunny Bloom)` ได้ทันที
- [x] **5.8 ปรับปรุงภาษาไทยหน้างบประมาณ + หน้าสรุปภาพรวมรายเดือน (Monthly Summary) + การ์ตูน Lumi + ไอคอน Quick Add**:
  - **กู้คืนภาษาไทยในหน้างบประมาณและหมวดหมู่ 100%**:
    * แก้ไขข้อความเพี้ยน `à¸...` ใน `budget_screen.dart` และ `categories_screen.dart` ให้ถูกต้องสวยงามทุกจุด
    * ปรับแต่งทั้งสองหน้าให้คุมโทนตามธีมอย่างเคร่งครัด: โหมด **VAULT** คงความหรูหรา Quiet Luxury สี Slate/Ivory/Gold Accent และโหมด **Lumi** ใช้โทน Sunny Bloom สดใส
  - **การ์ดงบประมาณ Master Budget ธีม Lumi พร้อมภาพการ์ตูนน้อง Lumi ขยิบตา**:
    * ผสานภาพการ์ตูนน้อง Lumi กอดน้องแมวส้ม (`lumi_budget_character.png`) ลงบนการ์ดอย่างกลมกลืน ไร้กรอบสี่เหลี่ยมหนา
    * แสดงตัวเลขยอดเงินคงเหลือตัวใหญ่, ข้อความ *"จากงบ ฿..."*, และหลอดความคืบหน้าทรงมนสีชมพูพร้อมเปอร์เซ็นต์ (เช่น `62%`) ตรงตามภาพต้นแบบ 100%
  - **ชุดไอคอนหมวดหมู่ 40+ แบบ & แสดงไอคอนจิ๋วใน Quick Add**:
    * สร้าง `CategoryIconHelper` รวบรวมไอคอน Material Icons กว่า 40+ หมวดหมู่ยอดนิยม (อาหาร, คาเฟ่, ช้อปปิ้ง, เดินทาง, บิล, สุขภาพ, บันเทิง, สัตว์เลี้ยง, รายรับเงินเดือน/โบนัส/ปันผล ฯลฯ)
    * เพิ่มตารางเลือกไอคอนแบบแบ่งหมวดหมู่ในหน้าต่างสร้าง/แก้ไขหมวดหมู่ (`CategoryFormDialog`)
    * แสดงไอคอนขนาดเล็ก (Avatar Icon) หน้าชื่อหมวดหมู่ในแถบตัวเลือก (`ChoiceChip`) ของหน้า **บันทึกด่วน (Quick Add)**
  - **หน้าสรุปภาพรวมรายเดือน (Monthly Summary Overview Screen)**:
    * สร้างหน้าจอ `MonthlySummaryScreen` ถอดแบบจากดีไซน์ต้นแบบ 100%
    * มีปุ่ม `<` และ `>` ให้กดเปลี่ยนเดือนดูข้อมูลย้อนหลังหรือล่วงหน้าได้อย่างอิสระ
    * การ์ดสรุปคู่: รายรับ (เขียวพาสเทล) และรายจ่าย (ชมพูพาสเทล) คำนวณยอดเงินจริงจากฐานข้อมูล
    * การ์ดออมได้ (Net Savings): แสดงยอดออมสุทธิ พร้อมเปอร์เซ็นต์เปรียบเทียบกับเดือนที่แล้ว (`↑ % จากเดือนที่แล้ว`) และรูปภาพน้องแมวยิ้มนั่งข้างกองเหรียญทอง (`lumi_savings_cat.png`)
    * กราฟแนวโน้มรายจ่าย (Expense Trend Curve): กราฟเส้นโค้งสีชมพู Smooth Spline ด้วย `fl_chart` แสดงการสะสมของรายจ่ายตลอดเดือน (วันที่ 1, 8, 15, 22, สิ้นเดือน) พร้อมจุดกลมสีชมพู แถบป้ายยอดเงิน และสีไล่เฉดใต้กราฟ
- [x] **5.9 ปรับโฉมหน้าจอหลัก Home Dashboard เป็น Lumi (Desktop 2-Column Grid) สมบูรณ์แบบ**:
  - **โครงสร้าง Desktop 2-Column Grid (สัดส่วน 58% / 42%)**:
    * ออกแบบให้กว้างสูงสุด `1240px` จัดวางกลางจอสวยงาม พร้อมรองรับการย่อหน้าจอ Responsive สู่ 1 คอลัมน์บน Tablet และ Mobile โดยไม่เกิด RenderFlex Overflow
    * **คอลัมน์ซ้าย (58%)**:
      1. ส่วนหัวทักทายสดใส *"สวัสดีตอนเช้า ☀️"* พร้อม Avatar มาสคอต Lumi กรอบวงกลมและปุ่มเครื่องมือค้นหา
      2. `BudgetHeroCard`: การ์ดงบประมาณรายเดือนขนาดใหญ่ ไล่เฉดสีครีม-พีชพาสเทล พร้อมรูปมาสคอตน้อง Lumi กอดน้องแมวนั่งอยู่อย่างพอดี, ยอดคงเหลือตัวใหญ่เด่นชัด, ยอดใช้ไป/งบรวม, และหลอดแสดงเปอร์เซ็นต์
      3. `LumiTipCard`: การ์ดข้อความคำแนะนำสีส้มพีช (`#FFF4E3`) พร้อมรูปแมว Momo และคำแนะนำทางการเงิน
      4. `FinancialOverviewCard`: การ์ดภาพรวมสถานะการเงินสีขาว รัศมี 24px แสดง Net Worth, MoM %, และสรุปรายรับ vs รายจ่าย
      5. `RecentActivityCard`: การ์ดรายการธุรกรรมล่าสุดสไตล์สมุดบันทึก (Journal-style) พร้อมไอคอนพาสเทลและสถานะ Empty State
    * **คอลัมน์ขวา (42%)**:
      1. `GoalsCard`: การ์ดเป้าหมายเงินออม (เชื่อมข้อมูลจริงจากตาราง `projects`) แสดงหลอด Progress Bar พร้อมไอคอนแยกประเภท และสถานะแนะนำการเริ่มออม
      2. `PortfolioCard`: การ์ดพอร์ตลงทุนสีเขียวมิ้นต์อ่อน (`#F0FAF2`) แสดงยอดพอร์ตและ % กำไรสะสม
      3. `CreditCardCard`: การ์ดบัตรเครดิตสีฟ้าสกายบลู (`#EEF8FF`) แสดงยอดหนี้รอบบิลและวันตัดรอบ
  - **คุมธีมโหมด VAULT (Quiet Luxury) คงเดิม 100%**:
    * แยกการเรนเดอร์ผ่าน `isLumi` อย่างสมบูรณ์แบบ เมื่อสลับเป็นโหมด VAULT หน้าแรกจะแสดงผลในสไตล์ Quiet Luxury คลาสสิกโทนสีดำ/ทองเดิม ไม่มีการปนเปื้อนของสีชมพูหรือมาสคอตการ์ตูนเด็ดขาด
  - **แถบนำทางข้าง Desktop (NavigationRail) สไตล์ Lumi**:
    * กว้าง 92px พื้นหลังสีนวล `#FFF9F5` มี Avatar น้อง Lumi พร้อมชื่อ "Lumi" ตัวเลือกเป็นแคปซูลมนสีชมพู และปุ่มลอย FAB สีชมพู Bubblegum Rose (`#FF5B9A`)
- [x] **5.10 ขยายสู่แพลตฟอร์ม Web App (PWA) Offline-First และระบบ Multi-Platform**:
  - **เปิดใช้งานแพลตฟอร์ม Web (Flutter Web)**:
    * สร้างโฟลเดอร์ `web/` และคอนฟิก `manifest.json` สไตล์ Lumi (`#FFF9F5`)
    * กำหนดคุณสมบัติ PWA Standalone (เปิดเต็มจอเสมือนแอปจริงบน Safari iPhone/iPad และ Chrome)
    * เพิ่ม App Shortcuts สำหรับกดค้างที่ไอคอนแอปบนหน้าจอมือถือ (+ บันทึกรายจ่าย, + บันทึกรายรับ, สรุปเดือนนี้)
  - **สถาปัตยกรรมฐานข้อมูล Multi-Platform (Conditional Connection)**:
    * ผสาน `drift_flutter` จัดการการเชื่อมต่อฐานข้อมูลอัตโนมัติตามแพลตฟอร์ม
    * บน Windows Desktop และ Android: ใช้ Native SQLite ในเครื่องเดิม 100%
    * บน Web: ใช้ IndexedDB / OPFS จัดเก็บข้อมูลการเงินในเครื่องบราวเซอร์แบบ Offline-First (ใช้งานตอนไม่มีเน็ตได้ 100%)
  - **สคริปต์เปิดทดสอบเว็บในเครื่องทันที (`เปิดเว็บ_Lumi_Web.bat`)**:
    * ดับเบิลคลิกเปิดเซิร์ฟเวอร์จำลองและเปิดบราวเซอร์ที่ `http://localhost:8080` ได้ในคลิกเดียว
  - **การทดสอบความถูกต้องและคุณภาพโค้ด (Quality Assurance)**:
    * ชุดทดสอบทั้งหมด **116 รายการ ผ่าน 100% (116/116 passing)**
    * `flutter analyze` **0 errors, 0 warnings, 0 issues**
    * คอมไพล์ Web Release สำเร็จสมบูรณ์ (`√ Built build\web`)
    * คอมไพล์ Windows Debug สำเร็จสมบูรณ์ (`√ Built build\windows\x64\runner\Debug\myfinance.exe`)
- [x] **5.11 ระบบ Hybrid Personal Backup และเตรียมเผยแพร่ออนไลน์ผ่าน GitHub Pages**:
  - **ระบบสำรองข้อมูลส่วนบุคคล Multi-Platform (Hybrid Backup Engine)**:
    * สร้าง `HybridBackupService` สำหรับแปลงฐานข้อมูล (บัญชี, รายการธุรกรรม, หมวดหมู่, งบประมาณ, หนี้สิน, ประกันภัย) ออกมาเป็นโครงสร้างไฟล์ JSON มาตรฐานความปลอดภัยสูง
    * รองรับการส่งออกข้ามทุกระบบ (Web / Windows / Android) โดยบนเบราว์เซอร์จะสั่งดาวน์โหลดไฟล์ `myfinance_backup_YYYY-MM-DD.json` อัตโนมัติ ผู้ใช้สามารถนำไปบันทึกลงใน **Google Drive ส่วนตัว**, iCloud หรือแฟลชไดรฟ์ได้ทันที
    * รองรับการกู้คืนข้อมูล (Restore) จากไฟล์สำรองผ่าน File Picker โดยมีการยืนยันความถูกต้องของข้อมูลก่อนนำเข้าสู่ SQLite / IndexedDB
  - **ระบบเชื่อมต่อ GitHub Actions & 1-Click Deploy สู่ GitHub Pages**:
    * สร้าง Workflow `.github/workflows/deploy.yml` รองรับการคอมไพล์และอัปเดตเว็บแอปอัตโนมัติ 100% บนเซิร์ฟเวอร์ของ GitHub
    * สร้างสคริปต์คลิกเดียว [`อัปโหลดขึ้น_GitHub_Pages.bat`](file:///c:/Projects/myfinance/อัปโหลดขึ้น_GitHub_Pages.bat) ช่วยส่งโปรเจกต์ขึ้น GitHub อัตโนมัติ
  - **ความถูกต้องและการรับประกันคุณภาพ (Quality Assurance)**:
    * Unit Tests ทั้งหมดเพิ่มเป็น **116/116 รายการ ผ่านฉลุย 100%**
    * `flutter analyze` **0 errors, 0 warnings**
    * คอมไพล์ผ่านสมบูรณ์ทั้ง Web Release และ Windows Native Debug

- [x] **5.12 ปรับแบรนด์เป็น JP Money, แปลภาษาอังกฤษ 100%, ปรับคอนทราสต์ตัวอักษร และแก้ไขสคริปต์อัปโหลด**:
  - **รีแบรนด์ชื่อแอปพลิเคชันเป็น "JP Money" ทุกแพลตฟอร์ม**:
    * เปลี่ยนชื่อระบบทั้งหมดเป็น "JP Money" (Web `<title>`, `manifest.json`, Android `AndroidManifest.xml`, Windows `main.cpp`, Navigation Bar, Headers)
    * ปรับให้ "VAULT" และ "LUMI" เป็นเพียงโหมดธีมสไตล์ (Style Themes) ที่ผู้ใช้เลือกสลับได้ตามความชอบ
  - **ระบบรองรับภาษาอังกฤษสมบูรณ์ 100% (Full English Localization)**:
    * ขยายคลังข้อความใน `app_th.arb` และ `app_en.arb` รวมกว่า 80 ข้อความใหม่ ครอบคลุมทุกหน้าจอ ทุกเมนู ทุกไดอะล็อก และการแจ้งเตือน
    * แปลหน้า SettingsScreen, Navigation Bar, Home Greeting, และข้อความระบบทั้งหมดให้เป็นภาษาอังกฤษทั้งหมดเมื่อเลือกโหมด English
  - **ปรับปรุงคอนทราสต์ตัวอักษรให้อ่านง่ายขึ้นทุกธีม (Readability & Contrast Tuning)**:
    * ปรับสีข้อความรอง (Secondary Text) และข้อความกลืน (Muted Text) ใน `VaultTheme` และ `LumiTheme` ทั้ง Light และ Dark ให้มีค่า Contrast Ratio สูงขึ้น ผ่านมาตรฐาน WCAG AA (>4.5:1)
    * แก้ไขสีหัวข้อเมนูในหน้าการตั้งค่าไม่ให้กลืนกับพื้นหลังในโหมดมืด
  - **แก้ไขสคริปต์อัปโหลดขึ้น GitHub Pages**:
    * ย้ายกระบวนการจาก batch script เก่ามาเป็น PowerShell `upload_github.ps1` ร่วมกับ UTF-8 ทำให้ไม่ติดปัญหา syntax parentheses และไม่ติดปัญหาภาษาไทย
    * สร้าง git commit และตั้งค่าความพร้อมสำหรับ push สู่ GitHub ได้ทันที
  - **รับประกันคุณภาพ (Quality Assurance)**:
    * Unit Tests ทั้งหมด **116/116 ผ่านฉลุย 100%**
    * `flutter analyze`: **0 errors, 0 warnings**
    * `flutter build web --release`: คอมไพล์ผ่านสมบูรณ์ 100%

- [x] **5.13 ประกอบไฟล์ติดตั้ง Android APK สำเร็จสมบูรณ์ (Release APK Ready)**:
  - ติดตั้งคอมโพเนนต์ Android NDK (`ndk/28.2.13676358`) และ CMake เข้าสู่ Android SDK
  - แก้ไข `MyFinanceWidgetProvider.kt` ป้องกัน Null Safety issue ใน Kotlin
  - คอนฟิก `android/build.gradle.kts` ให้ปลั๊กอินภายนอก (เช่น `file_picker`) ขยับ `compileSdkVersion` เป็น 36 ตามข้อกำหนดของ Flutter Lifecycle
  - แก้ไขโครงสร้างไฟล์ [`สร้างไฟล์_Android_APK.bat`](file:///c:/Projects/myfinance/สร้างไฟล์_Android_APK.bat) ให้ใช้คำสั่ง `goto` แทนบล็อกวงเล็บ ทำให้รันได้ลื่นไหล 100%
  - สร้างไฟล์ติดตั้ง **`app-release.apk`** ขนาด **76.1 MB** สำเร็จสมบูรณ์ พร้อมติดตั้งลงมือถือ Android ได้ทันที

- [x] **5.14 ปรับปรุงดีไซน์ครั้งใหญ่ รีแบรนด์ OURS และประสานหน้า Home / Settings (Live Verified on Device)**:
  - **รีแบรนด์ชื่อแอปเป็น "OURS"**:
    * สโลแกนใหม่: *"Our money, our journey."*
    * อัปเดตชื่อแสดงในระบบแอนดรอยด์ `AndroidManifest.xml`, `web/index.html` และหน้าตั้งค่า
  - **ประสานหน้า Home ระหว่างโหมด Lumi และ Vault ให้มีโครงสร้างเหมือนกัน**:
    * ลบการ์ด Financial Health & Goals ออกจากหน้า Home ตามที่ผู้ใช้สั่ง เพื่อความเรียบง่าย ไม่รกรุงรัง
    * เรียงลำดับการ์ดมาตรฐาน 6 การ์ด: Greeting Header -> Master Budget -> Tip/Advice -> Financial Overview -> Snapshot (Portfolio + Credit Card) -> Recent Activity
  - **แก้ไขปัญหายอดงบประมาณหลอก 30,000 บาท**:
    * ปรับเป็นระบบดึงงบจริงจากฐานข้อมูล หากยังไม่ได้ตั้งงบจะแสดงกล่องแจ้งเตือนน่ารัก "ยังไม่ได้ตั้งงบประมาณเดือนนี้ / No budget set this month" พร้อมปุ่มกด `+ ตั้งงบประมาณ / + Set Budget`
  - **ยกเครื่องหน้าการตั้งค่า (Settings Overhaul)**:
    * เปลี่ยนจากการ์ดซ้อนกันแน่นขนัดมาเป็นดีไซน์ Section Card โค้งมนสวยงาม พร้อม Inset Divider
    * ไอคอนหัวข้อบรรจุใน Icon Badge ทรงโค้งมน (36x36dp) แยกสีสดใสตามหมวดหมู่ ไม่ล้นกรอบ
    * จัดวาง Dropdown และ Switch แบบ Compact ไม่เบียดบังตัวหนังสือ
    * ใส่ข้อมูลเวอร์ชันและสโลแกนใต้หน้าจออย่างลงตัว
  - **แก้ปัญหาคอนทราสต์ในหน้าสุขภาพการเงิน (Financial Health)**:
    * ปรับสีการ์ด Run-rate forecast และสรุปหนี้สิน/ประกัน ให้สว่าง คมชัด เข้ากับธีม ไม่มืดทะมึนกลืนตัวหนังสือ
  - **รองรับภาษาอังกฤษสมบูรณ์ 100% (Full Localization)**:
    * แปลและทดสอบทุกจุดสำคัญในหน้า Home, Money, Invest, Plan และ Settings
    * ปรับความยาวคำในช่องแสดงผลย่อย (Income, Expense, Cash Flow) ให้อ่านได้ครบถ้วนสวยงามบนหน้าจอมือถือทุกขนาด
  - **ทดสอบและยืนยันผลบนมือถือจริง Oppo Find X9 (ColorOS 16 / Android 16)**:
    * ติดตั้งผ่าน ADB Streamed Install และตรวจสอบภาพหน้าจอจริง แอปเปิดได้ลื่นไหล ไม่เด้ง หน้าตาตรงปก 100%
  - **การรับประกันคุณภาพ**:
    * `flutter analyze`: **0 errors, 0 warnings**
    * `flutter test`: **116/116 ผ่านฉลุย 100%**
    * `flutter build apk --release`: คอมไพล์ผ่านสมบูรณ์ ได้ไฟล์ `OURS.apk` (39.9 MB)

- [x] **5.16 ปรับปรุงแบรนด์ Web Desktop, ฝังฟอนต์ Noto Sans Thai บน Android, แปลภาษาอังกฤษครบทุกเมนู, ปุ่มลบหมวดหมู่ที่กำหนดเอง, และยกเครื่องระบบสำรองข้อมูล Google Drive Only ผ่าน Gmail**:
  - **ปรับปรุงแบรนด์ Web Desktop และขอบ Status Bar**:
    * อัปเดตแถบนำทางด้านซ้าย (`NavigationRail`) บน Desktop จาก "JP Money" เป็น **"OURS"** พร้อมแสดงโลโก้จริง `assets/images/app_logo.png`
    * แก้ไขสีขอบ Status Bar / ขอบบนของจอให้กลมกลืนเป็นสีเดียวกับตัวแอปด้วย `AnnotatedRegion<SystemUiOverlayStyle>` และ `web/index.html` theme-color
  - **ฝังฟอนต์แท้ Noto Sans Thai ลงในแอปพลิเคชัน Android**:
    * ดาวน์โหลดและติดตั้งไฟล์ฟอนต์ TTF แท้ (`NotoSansThai-Regular.ttf`, `NotoSansThai-Medium.ttf`, `NotoSansThai-SemiBold.ttf`, `NotoSansThai-Bold.ttf`) ลงใน `assets/fonts/`
    * ลงทะเบียนฟอนต์ใน `pubspec.yaml` ทำให้ตัวอักษรภาษาไทยบน Android แสดงผลสวยงาม ละมุนตา เหมือนกับบนเบราว์เซอร์ 100%
  - **แปลภาษาอังกฤษครบถ้วน 100% (Full English Localization)**:
    * **หน้าบัญชี (Money -> Accounts)**: แปลหน้ารายการบัญชี, หน้ารายละเอียดบัญชี (`AccountDetailScreen`), ไดอะล็อกสร้างบัญชี (`AddAccountDialog`), และหน้าสรุปบิลบัตรเครดิต (`CreditCardSummaryScreen`)
    * **หน้าโครงการพิเศษ (Budget -> Special Projects)**: แปลสถานะโครงการ, รายการธุรกรรมย่อยในโครงการ, และไดอะล็อกสร้างโครงการ
    * **หน้าพอร์ตการลงทุน (Invest)**: แปลครบทั้ง 3 แท็บ (Holdings, Realized P&L แยกรายปี, Trade History), กราฟสัดส่วนสินทรัพย์ Donut Chart, ป้ายประเภทสินทรัพย์, และไดอะล็อกยืนยันการลบ
    * **เมนูเพิ่ม (+ Vault Add Sheet)**: แปลคำอธิบายใต้ปุ่มบันทึกด่วน, โอนเงิน, ซื้อ/ขายสินทรัพย์, และโครงการพิเศษ
  - **เพิ่มปุ่มลบหมวดหมู่ที่ผู้ใช้สร้างเอง (Delete Custom Category)**:
    * เพิ่มปุ่มไอคอนถังขยะสีแดงสำหรับหมวดหมู่ที่ผู้ใช้สร้างเอง (`!isSystem`) ในหน้าจัดการหมวดหมู่ (`CategoriesScreen`) พร้อมกล่องข้อความยืนยันความปลอดภัย และบันทึก Soft Delete ลงฐานข้อมูล
  - **ยกเครื่องระบบสำรองข้อมูลเป็น Google Drive Only พร้อมปุ่ม Login ผ่าน Gmail**:
    * นำตัวเลือกสำรอง/กู้คืน JSON และนำเข้า Notion CSV ออกจากหน้าตั้งค่าตามคำขอผู้ใช้
    * รวมศูนย์เป็นส่วน "สำรองข้อมูลบนคลาวด์ (Google Drive)" พร้อมการ์ดสถานะบัญชี Gmail, ปุ่มเข้าสู่ระบบ Google (Gmail Login), ปุ่ม "สำรองข้อมูลเดี๋ยวนี้" และปุ่ม "ดึงข้อมูลจากไดรฟ์"
    * รักษาเมนูถังขยะกู้คืนข้อมูล 30 วัน (Trash Bin) ไว้ในหน้าตั้งค่าเพื่อให้ผู้ใช้กู้คืนข้อมูลที่เผลอลบได้ตลอดเวลา
  - **การรับประกันคุณภาพ (Quality Assurance)**:
    * `flutter analyze`: **0 errors, 0 warnings, 0 issues**
- [x] **5.17 ปรับปรุงความคมชัด Dark Mode, แปลภาษาอังกฤษครบทุกหน้าจอ (Foreign Remittance, Financial Health, Debts & Insurance, Quick Add, Trade Dialog), ฟอนต์แท้ Noto Sans Thai, และรวมศูนย์ Google Drive Sync**:
  - **แก้ไขฟอนต์ Noto Sans Thai แท้ 100% บน Android**:
    * ดาวน์โหลดไฟล์ฟอนต์ TrueType (`.ttf`) ตัวจริงจาก Google Fonts ทั้ง 4 น้ำหนัก (Regular, Medium, SemiBold, Bold) แทนที่ไฟล์เดิมที่มีปัญหา
    * ตัวอักษรแสดงผลสวยงาม คมชัด และสอดคล้องกับบน Web Desktop
  - **รวมศูนย์เมนู Google Drive Sync ในหน้าตั้งค่า**:
    * ยุบรวมการตั้งค่า Google Drive ให้เหลือเพียงเมนูเดียวในหน้าตั้งค่า เข้าถึงหน้า `CloudSyncScreen` โดยตรง
    * เพิ่มระบบสำรองด้วยการกรอก Gmail เมื่ออุปกรณ์ Android ไม่พบ Google Sign-In Client ID (หลีกเลี่ยงข้อผิดพลาด `ApiException 10`)
  - **ปรับปรุงคอนทราสต์และความคมชัดหน้า Debts & Insurance**:
    * ปรับสีการ์ดสรุปหนี้สินและกรมธรรม์ประกันภัยให้ใช้ `VaultTheme.surface(context)` และข้อความคมชัดสูง ไม่มืดกลืนใน Dark Mode
  - **แปลภาษาอังกฤษครบถ้วน 100% (Bilingual Support)**:
    * **ภาษีนำเงินเข้าประเทศ (Foreign Remittance)**: รองรับทั้งหน้าจอ การประเมินกฎหมาย ป.161/ป.162 และการคำนวณเงินได้
    * **สุขภาพการเงิน (Financial Health)**: แปลเกณฑ์ประเมินทั้ง 8 มิติ, การ์ดแนะนำ, Breakdown, แผ่นลากดูรายละเอียด (Metric Detail Sheet), และหน้าต่างตั้งค่าเกณฑ์ (Health Settings Dialog)
    * **หนี้สินและประกันภัย (Debts & Insurance)**: แปลรายการหนี้สิน, กรมธรรม์, ฟอร์มเพิ่ม/แก้ไขหนี้สิน, และฟอร์มเพิ่ม/แก้ไขกรมธรรม์
    * **บันทึกรายการด่วน (Quick Add)**: แปลชิปหมวดหมู่, ตัวเลือกเพิ่มเติม (บันทึกช่วยจำ, ผูกโครงการ, รายการประจำ), การ์ดโอนเงินข้ามสกุลเงิน, ส่วนแจ้งเตือนนำเงินเข้าประเทศ และข้อความบันทึกสำเร็จ
    * **บันทึกซื้อ/ขายสินทรัพย์ (Buy/Sell Trade Dialog)**: แปลกล่องสลับซื้อ/ขาย, ช่องกรอกจำนวน/ราคา/เรต FX/ค่าธรรมเนียม, การคำนวณยอดเงินสุทธิ, และกล่องเตือนทำรายการข้ามปีภาษี
  - **การรับประกันคุณภาพ (Quality Assurance)**:
    * `flutter analyze`: **0 errors, 0 warnings, 0 issues**
    * `flutter test`: **116/116 ผ่านฉลุย 100%**
    * คอมไพล์ APK รุ่นล่าสุด: `build\app\outputs\flutter-apk\app-release.apk` และคัดลอกมาไว้ที่ `c:\Projects\myfinance\app-release.apk` (40.2 MB)

---

### Phase 3.2: การปรับปรุง UI, การแปลภาษา และระบบคลาวด์ Google Drive (UI Polish, Localization & Cloud Streamlining)
- [x] **Google Drive Sync UI Streamlining**:
  - ปรับการแสดงผลชื่อโฟลเดอร์ Google Drive ให้สะอาดตา ไม่แสดงเส้นทางภายในเครื่อง (`/data/user/0/...`) โดยแสดงเป็น `Google Drive: /MyFinance_Backup` บนมือถือ หรือตำแหน่ง Drive บน Desktop
  - ลดทอนการ์ดที่ไม่จำเป็น ทำให้หน้าจอกระชับ คงไว้เฉพาะปุ่มหลัก: บัญชี Google, การตั้งค่าโฟลเดอร์, สวิตช์ Auto-Sync, สวิตช์ Sync over Wi-Fi only และปุ่ม Backup/Restore
  - ปรับระยะขอบและ padding ของปุ่ม "เข้าสู่ระบบ" เพื่อไม่ให้อักษรและสระภาษาไทยถูกตัดขอบ
  - ยุบส่วนประวัติ Safety Backups ให้เป็น ExpansionTile เพื่อไม่ให้เกะกะสายตา
- [x] **Trash Bin Localization (หน้าถังขยะรองรับสองภาษา 100%)**:
  - แปลข้อความทั้งหมดในหน้าถังขยะ (`trash_bin_screen.dart`) ทั้งชื่อหน้าจอ, แท็บบัญชี/สินทรัพย์, สถานะว่าง, จำนวนวันที่เหลือ, และกล่องยืนยันการกู้คืน/ลบถาวร
- [x] **Tax Planning Text Overflow Fix (แก้ไขตัวอักษรล้นกรอบ)**:
  - แก้ไข `_buildRemittanceStat`, การ์ดเปรียบเทียบกลยุทธ์เงินปันผล และแถบเลือกปีภาษี ให้ใช้ `Expanded` และกำหนดการตัดบรรทัดป้องกันข้อความล้นขอบจอ
- [x] **VAULT Mode Monthly Report (เพิ่มทางเข้ารายงานรายเดือน)**:
  - เพิ่มไอคอนรายงาน `Icons.assessment_outlined` บน AppBar ด้านบนของหน้าหลักในโหมด VAULT
  - เพิ่มแถบกดดูรายงานรายเดือน `ดูรายงานสรุปรายเดือน ›` ในการ์ด FINANCIAL POSITION สไตล์ Quiet Luxury
- [x] **Lumi Budget Mascot Layout Fix (แก้รูปทับซ้อนตัวอักษร)**:
  - จัดโครงสร้าง `budget_hero_card.dart` ใหม่เป็น `Row` ควบคู่กับ `Expanded` เพื่อแยกพื้นที่ข้อความตัวเลขงบประมาณกับรูปภาพน้อง Lumi อย่างชัดเจน หมดปัญหาการทับซ้อนกัน 100%
  - เพิ่ม `FittedBox` ป้องกันตัวเลขงบประมาณล้นในทุกขนาดหน้าจอ
- [x] **การรับประกันคุณภาพ (Quality Assurance)**:
  - `flutter analyze`: **0 errors, 0 warnings, 0 issues**
  - `flutter test`: **116/116 ผ่านฉลุย 100%**
  - คอมไพล์ APK รุ่นล่าสุด: `build\app\outputs\flutter-apk\app-release.apk` และคัดลอกมาไว้ที่ `c:\Projects\myfinance\app-release.apk` (40.2 MB)

---

### Phase 3.3: ระบบนำเข้าข้อมูล Notion เต็มรูปแบบ (Notion Data Import: Expense, Income & US Stocks)
- [x] **New Seed Categories**:
  - เพิ่ม 2 หมวดหมู่รายจ่ายเริ่มต้นใหม่: "ของขวัญ / ของฝาก" (`Gifts`) และ "ยูซุ" (`Yuzu` - แมว)
- [x] **Notion Category Mapper (`NotionCategoryMapper`)**:
  - แปลงหมวดหมู่จาก Notion มาเป็นหมวดหมู่มาตรฐานของแอปอัตโนมัติ:
    * `Eating` -> "อาหารและเครื่องดื่ม" (Food & Dining)
    * `Transportation` -> "การเดินทาง" (Transportation)
    * `Health & Fitness` -> "สุขภาพและรักษาพยาบาล" (Healthcare)
    * `Home` -> "ที่อยู่อาศัย" (Housing)
    * `Entertainment` -> "บันเทิงและการพักผ่อน" (Entertainment)
    * `Lover` -> "ของขวัญ / ของฝาก" (Gifts)
    * `Cat` -> "ยูซุ" (Yuzu)
    * `Salary` -> "เงินเดือน" (Salary)
    * `Top up` -> "รายรับอื่นๆ" (Other Income - non-taxable)
    * `On duty` -> "รับจ้าง / ค่าอยู่เวร" (Freelance / Shift)
- [x] **Notion Invest-Stocks Parser (`NotionInvestParser`)**:
  - อ่านและวิเคราะห์ไฟล์ `Invest-Stocks *.csv` ของ Notion:
    * แยก Ticker สัญลักษณ์หุ้น (เช่น O, JEPQ, NVDA, MSFT) โดยตัดลิงก์ URL อัตโนมัติ
    * คำนวณวันที่ซื้อ, จำนวนหน่วย (ความแม่นยำ Decimal), ต้นทุน USD, ต้นทุน THB และอัตราแลกเปลี่ยน FX Rate
    * แยกแยะวิธีการชำระเงินจากคอลัมน์ Text (`THB`, `USD`, `FCD`, `ปันผล`)
- [x] **Investment Import Executor (`NotionInvestImportExecutor`)**:
  - ตรวจสอบและสร้าง Asset ให้อัตโนมัติหากยังไม่มีในระบบ (ประเภท `foreign_stock`, สกุลเงิน `USD`)
  - บันทึกการซื้อหุ้นลงสมุดบัญชีแยกประเภท (`transactions`) และตารางล็อตการลงทุน (`investment_lots`) พร้อม Audit Log แบบ Atomic Transaction ผ่าน `InvestmentsDao.recordBuyTrade`
  - ตรวจจับและข้ามรายการซ้ำอัตโนมัติ (Duplicate Detection)
- [x] **Import Wizard UI & Preview Dialog**:
  - เพิ่มแท็บตัวเลือก "Notion ซื้อหุ้น US" ในหน้า Import Wizard
  - สร้างหน้าจอตรวจสอบ `NotionInvestPreviewDialog` ให้ผู้ใช้เลือกติ๊กรายการที่ต้องการนำเข้า พร้อมแสดงรายละเอียด Ticker, จำนวนหุ้น, ต้นทุน USD, ต้นทุน THB
- [x] **การรับประกันคุณภาพ (Quality Assurance)**:
  - `flutter analyze`: **0 errors, 0 warnings, 0 issues**
  - `flutter test`: **128/128 ผ่านฉลุย 100%**

---

### Phase 4.3: ระบบนำเข้า Notion Income & ระบบติดตามรายได้ค้างรับ/เงินตกเบิกแพทย์ (Medical Accrued Income & Arrears Tracker)
- [x] **Schema Migration v7 -> v8**:
  - เพิ่มคอลัมน์ในตาราง `transactions`:
    * `work_period` (TEXT nullable): บันทึกรอบเดือนของการทำงาน (เช่น `'2025-12'`, `'2026-07'`)
    * `expected_amount_satang` (INT nullable): ยอดเงินที่คาดว่าจะได้รับ (จากคอลัมน์ `Budget`)
    * `is_cleared` (BOOL default true): สถานะเงินเข้าบัญชีแล้ว (`true`) หรือเป็นรายได้ค้างรับ/เงินตกเบิก (`false`)
- [x] **Ledger Invariant Isolation**:
  - อัปเดต `AccountsDao.getAccountBalanceSatang()` และการคำนวณเงินสดในหน้าต่างต่าง ๆ ให้ **ไม่นำ** รายได้ที่ `is_cleared == false` มารวมในยอดเงินสดคงเหลือของบัญชีธนาคาร (ป้องกันยอดเงินในแอปไม่ตรงกับ Mobile Banking ของจริง)
- [x] **Notion Income CSV Parser**:
  - ตรวจจับคอลัมน์ `Date`, `Income`, `Category`, `Budget`, `Amount`, `Property`, `Monthly Overview`, `Type` อัตโนมัติ
  - แปลง `Monthly Overview` เช่น `"December 25 (url)"` -> `'2025-12'`, `"July 26"` -> `'2026-07'`
  - กำหนด `is_cleared = false` เมื่อ `Property == 'No'`
  - จัดหมวดภาษีเงินได้แพทย์ไทยอัตโนมัติ: เงินเดือน, พ.ต.ส., เงินประจำตำแหน่ง = 40(1); ค่าเวรเหมา, เงินรายชั่วโมง, DF, เงินหมื่นไม่ทำเวชฯ = 40(2); Top up = ยกเว้นภาษี
- [x] **Accrued Income & Arrears Screen (`AccruedIncomeScreen`)**:
  - แสดงการ์ดยอดรวมเงินค้างรับทั้งหมด, จำนวนรายการ, และจำนวนรอบเดือนที่ค้าง
  - จัดกลุ่มรายการตามรอบเดือนที่ทำงาน (`workPeriod`) เรียงจากเดือนล่าสุด
  - ปุ่มบันทึกรับเงินเข้าบัญชีจริง (**Mark Received**): ให้ผู้ใช้เลือกบัญชีปลายทาง (เช่น KTB, SCB) ระบุวันที่เงินเข้าจริง และปรับยอดเงินที่ได้รับจริง (หากมีการหักภาษี) พร้อมอัปเดตเป็น `is_cleared = true` ยอดเงินสดจะเข้าบัญชีทันที และบันทึก Audit Log
  - ปุ่มรับเงินทั้งรอบเดือน (**Receive All in Period**) ช่วยให้กดเคลียร์เงินเข้าทั้งงวดได้ในคลิกเดียว
  - ปุ่ม "+ บันทึกค้างรับใหม่" สำหรับลงรายการค่าเวรหรือเงินพิเศษที่ทำไปแล้วแต่ยังรอเงินออก
- [x] **การเชื่อมต่อ Navigation & UI Enhancements**:
  - เพิ่มไอคอนทางลัดติดตามเงินตกเบิก (`Icons.pending_actions_outlined`) บน AppBar ของหน้า Money และหน้าประวัติรายการ
  - หน้าประวัติรายการแสดงป้ายกำกับสีส้ม `[ค้างรับ (YYYY-MM)]` สำหรับรายการที่ยังไม่ได้รับเงิน
  - ปรับปรุง `ImportPreviewDialog` แสดงแถบสรุปและสถานะแถวค้างรับ/ตกเบิกอย่างชัดเจนก่อนกดยืนยันนำเข้า
- [x] **การปรับปรุงประสบการณ์ผู้ใช้งานและระบบติดตามรายได้ตกเบิก (UX & Accrued Income Enhancements)**:
  1. **ล็อคหน้า Web App บนมือถือให้เป็นแนวตั้งตลอด (Orientation Lock)**: ตั้งค่า manifest และ JavaScript Screen Orientation API บังคับแนวตั้ง (portrait) บนมือถือ
  2. **ปรับปรุงการ์ด Accrued Income**: ปุ่ม "รับเงินแล้ว (Mark Received)" เปลี่ยนเป็นชิปขนาดกะทัดรัด พร้อมซ่อน badge ประเภทภาษีออกจากการ์ดเพื่อความสบายตา
  3. **ตัวเลือก Accrued Income ในหน้าบันทึกด่วน (Quick Add)**: เมื่อเลือกรายรับ ผู้ใช้สามารถเปิดสวิตช์ "รายได้ค้างรับ / เงินตกเบิก" พร้อมเลือกรอบเดือนทำงาน (`workPeriod`) เพื่อบันทึกเป็นรายการรอรับเงิน
  4. **ตั้งรายการประจำ (Recurring) ในหน้า Add Accrued Income**: สามารถกำหนดวันเงินออกของทุกเดือน เพื่อสร้างรายการรอรับเงินอัตโนมัติ
  5. **ประเมินประเภทภาษีเงินได้อัตโนมัติ (Tax Inference with Manual Override)**: ระบบวิเคราะห์ชื่อรายการ/หมวดหมู่เพื่อเลือกประเภทภาษี 40(1), 40(2), 40(6), 40(8) หรือยกเว้นภาษีทันที พร้อมให้ผู้ใช้ปรับเปลี่ยนได้เอง
  6. **เปลี่ยนหมวดหมู่เป็น Dropdown & ดึงช่องบันทึกย่อขึ้นหน้าหลัก**: แก้ปัญหาเลือกหมวดหมู่ยากในหน้า Quick Add โดยเปลี่ยนเป็น Dropdown พร้อมปุ่มเพิ่มหมวดหมู่ใหม่ และดึงช่อง Note/ชื่อรายการ มาไว้บนฟอร์มหลักให้พิมพ์ง่าย
  7. **สลับไปหน้าประวัติรายการทันทีหลังบันทึก**: เมื่อกดบันทึกรายการ ระบบจะปิดฟอร์มและพาผู้ใช้ไปยังหน้ารายการธุรกรรม (Transactions) ทันที
  8. **ลบรายการแบบ Optimistic in-place**: ลบรายการธุรกรรมออกจากหน้าจอทันทีโดยไม่โหลดหน้าใหม่หรือรีเซ็ตตำแหน่ง Scroll Bar ทำให้ไม่เสียจังหวะในการเลื่อนดู
- [x] **การรับประกันคุณภาพ (Quality Assurance)**:
  - `flutter test`: **131/131 ผ่าน 100%** (เพิ่มชุดทดสอบ `quick_add_accrued_income_test.dart`)
  - `flutter analyze`: **0 errors, 0 warnings, 0 issues**

---

### Phase 4.4: ระบบ Cloud Master Vault (Full Snapshot Sync) & Clean Slate Master Restoration
- [x] **Core Snapshot Architecture (`CloudVaultSnapshotHelper`)**:
  - ใช้ `dumpDriftDatabaseToSqliteBytes()` ดึงข้อมูลสดครบถ้วนทั้ง 25 ตารางจาก Drift Database (ผ่าน WAL checkpointing) ทั้งบน Native (Windows/Android) และ Web
  - บีบอัด SQLite Binary ด้วย pure Dart GZip (`archive` package) และแปลงเป็น Base64
  - ระบบถอดรหัสและกู้คืน Clean Slate: ล้างและเขียนทับทุกตารางอย่างแม่นยำ รวมถึงตารางที่ถูกลบจนว่างเปล่าใน Master (เช่น GPF, หนี้บัตรที่จ่ายแล้ว)
- [x] **Cloud Master Integration (`SyncService`)**:
  - `_pushMasterSnapshot`: อัปโหลด Master Snapshot ขึ้นสู่ Supabase `cloud_vault_backup` (พร้อมระบบ Fallback ไปยัง `projects` อัตโนมัติแบบ seamless หากตารางยังไม่ได้ถูกสร้างบน Supabase)
  - `pullMasterSnapshotFromCloud`: ดึงข้อมูล Master Snapshot ล่าสุด แตกไฟล์ และกู้คืนเข้า SQLite พร้อม Live Table Injection ในเครื่องทันที
  - `getMasterSnapshotInfo`: ตรวจสอบและดึงข้อมูลสรุปของ Master Snapshot บนคลาวด์
  - แยก `__cloud_vault_master_backup__` ออกจากการซิงค์ Projects ปกติ
  - คงฟังก์ชัน `quickStartupSync()` ทำหน้าที่ซิงค์เฉพาะ Delta รายการเปลี่ยนแปลงตอนเปิดแอปตามเดิม
- [x] **UI & User Experience (`BackupRestoreScreen` & `SyncStatusWidget`)**:
  - เพิ่มปุ่มเด่นชัด:
    * **"เขียนทับข้อมูลบนคลาวด์ด้วยเครื่องนี้ 100% (Master Push)"** (สีส้ม) สำหรับส่งข้อมูลจากเครื่องหลัก
    * **"ดึงข้อมูล Master จากคลาวด์แทนที่เครื่องนี้ 100% (Master Pull)"** (สีน้ำเงิน) สำหรับเครื่องปลายทาง (มือถือ/แท็บเล็ต) ให้ตรงกับเครื่องหลักเป๊ะเหมือนไฟล์ `.db`
    * **"ซิงค์ข้อมูลเดี๋ยวนี้ (Sync All Data)"** (สีเขียว) สำหรับการซิงค์ปกติ
  - กล่องข้อความแจ้งเตือนและการยืนยันพร้อมระบบ Safety Backup กันเหนียวอัตโนมัติก่อนเขียนทับ
- [x] **การรับประกันคุณภาพ (Quality Assurance)**:
  - Unit tests: เพิ่ม `test/core/cloud_vault_snapshot_test.dart`
  - `flutter test`: **184/184 ผ่านฉลุย 100%**
  - `flutter analyze`: **0 errors, 0 warnings**

---

## 2. สิ่งที่ต้องทำในอนาคต (Future Enhancements)

- [ ] การสร้าง Release Installer สำหรับ Windows (.msi / .exe)
- [ ] วิดเจ็ตเพิ่มเติมตามความต้องการใช้งานเพิ่มเติมในอนาคต

---

## 3. ปัญหาที่พบและวิธีแก้ไข (Known Issues & Lessons Learned)

- **การซ้อนทับกันของ Floating Action Button (FAB) ระหว่าง MainShell และหน้าจอย่อย**: เมื่อหน้าจอหลักมี FAB รวมและหน้ารายละเอียดมี FAB เฉพาะทาง (เช่น หน้าบัญชี หรือ หน้าลงทุนที่มีปุ่ม "ซื้อ/ขาย") ได้แก้ไขโดยเชื่อมต่อสถานะ Sub-Tab ผ่าน callback `onTabChanged` ทำให้ปุ่มลอย (+ เพิ่ม) แสดงเฉพาะในหน้า Home และหน้าประวัติรายการธุรกรรม (Money-Transactions) เท่านั้น
- **การทำ Tabular Figures ใน Flutter Text**: ตัวเลขทางการเงินปกติจะมีความกว้างของตัวเลขแต่ละตัวไม่เท่ากัน ทำให้ตัวเลขในตารางหรือสรุปยอดแกว่ง แก้ไขโดยการกำหนด `fontFeatures: [FontFeature.tabularFigures()]` ใน `VaultTheme.tabular()` สไตล์ Quiet Luxury
- **ความปลอดภัยในการปิดระบบล็อกแอป**: ป้องกันการกดปิดสวิตช์ PIN โดยไม่ยืนยันตัวตน โดยบังคับให้ยืนยันตัวตนด้วย PIN เดิมหรือสแกนลายนิ้วมือก่อนเสมอ
- **Foreign Key Constraint ในการนำเข้า Batch**: ในการนำเข้าธุรกรรมที่ผูกกับ `import_batches(id)` ต้องบันทึกแถว Batch ลงในตาราง `import_batches` ก่อนเริ่มลูปเพิ่มธุรกรรม เพื่อไม่ให้ SQLite ละเมิดข้อกำหนด Foreign Key
- **ตัวแบ่งบรรทัดและเครื่องหมายจุลภาคในไฟล์ CSV**: ไฟล์ CSV ที่มีตัวเลขใส่เครื่องหมายจุลภาคคั่นหลักพัน เช่น `"THB 1,200.00"` ต้องครอบด้วยเครื่องหมายคำพูด (Quotes) และต้องปรับการแปลงตัวแบ่งบรรทัดทั้ง `\r\n` และ `\n` ให้เป็นมาตรฐานเดียวกัน เพื่อให้อ่านข้อมูลได้ถูกต้องบนทุกระบบปฏิบัติการ
- **วงเล็บในคำสั่ง Windows Batch (.bat)**: บรรทัดคำสั่ง `cmd.exe` แปลความหมายวงเล็บปิด `)` ภายในบล็อก `if (...) else (...)` ว่าเป็นการปิดบล็อกคำสั่งก่อนเวลาอันควร ทำให้เกิด error สคริปต์หยุดทำงาน จึงเปลี่ยนมาเรียกใช้ PowerShell Script (`.ps1`) หรือใช้โครงสร้าง `goto :LABEL` แทน
- **Android NDK & compileSdkVersion 36 Mismatch**: การคอมไพล์แอปพลิเคชัน Android ที่มีแพ็กเกจ C++ / JNI (เช่น SQLite / Biometrics) ต้องการ NDK และการบังคับ `compileSdkVersion 36` ให้กับปลั๊กอินทั้งหมดใน `afterEvaluate` ของ `build.gradle.kts` เพื่อไม่ให้เกิด AAR metadata version check failure
- **Android App เด้งปิดทันทีตอนเปิด (Crash on Launch)**:
  1. ปลั๊กอิน `local_auth` (ระบบความปลอดภัยสแกนลายนิ้วมือ) บน Android กำหนดให้ Activity หลักต้องสืบทอดจาก `FlutterFragmentActivity` และใช้ธีม `Theme.AppCompat`
  2. การตั้งค่า `?android:colorBackground` ใน `drawable/launch_background.xml` และ `styles.xml` ทำให้ระบบ Android เกิด `Resources$NotFoundException / InflateException` ก่อนที่ Flutter Engine จะเริ่มต้นทำงาน แก้ไขโดยเปลี่ยนเป็น `@android:color/white` และ `@android:color/black` โดยตรง
  3. ไลบรารี SQLite native C++ (`sqlite3_flutter_libs`) ต้องการการแตกไฟล์ `.so` แบบ uncompressed (`packaging { jniLibs { useLegacyPackaging = true } }`) และการเรียกใช้ `applyWorkaroundToOpenSqlite3OnOldAndroidVersions()` ใน `main.dart` เพื่อป้องกัน `UnsatisfiedLinkError` บนเครื่อง Android หลากหลายรุ่น
  4. เพิ่มการดักจับข้อผิดพลาดทั่วทั้งระบบด้วย `PlatformDispatcher.instance.onError` และ `try/catch` ในจุดอ่าน Secure Storage และ Recurring Rules เมื่อเปิดแอป เพื่อป้องกันการแครชแบบฉับพลัน
  5. ระบบย่อโค้ด R8 บดบังคลาส WorkDatabase (`androidx.work.impl.WorkDatabase`): ในโหมด Release ระบบ Gradle ทำการย่อโค้ดและเปลี่ยนชื่อคลาสของ Room/WorkManager ทำให้ `InitializationProvider` ตอนเริ่มแอปพลิเคชันพังทันทีก่อนหน้าต่างแรกจะแสดง แก้ไขโดยสร้างไฟล์ `proguard-rules.pro` เพื่อรักษากลุ่มคลาสของ WorkManager และ Room พร้อมปิด `isMinifyEnabled = false` ทดสอบบนเครื่องจริง Oppo Find X9 (ColorOS 16 / Android 16) เปิดใช้งานได้สำเร็จสมบูรณ์ 100%
- **GitHub Actions Build Web ล้มเหลวเนื่องจาก `dart:ffi` ใน `sqlite3_flutter_libs`**: บนเว็บไม่มีโมดูล `dart:ffi` การเรียกใช้แพ็กเกจ SQLite โดยตรงใน `main.dart` ทำให้การคอมไพล์ Web บน GitHub Actions พัง แก้ไขโดยสร้างชั้นสวิตช์แบบข้ามแพลตฟอร์ม (Conditional Export) ทำให้ระบบเว็บคอมไพล์ผ่านฉลุย 100% ส่วน Android/Windows ยังคงทำงานร่วมกับ SQLite ได้เต็มประสิทธิภาพ
- **Google Drive Sync บน WebApp ค้างหน้า Loading และกู้คืน (Restore) ไม่สำเร็จ**:
  1. *ปัญหาหน้าโหลดค้าง*: ใน WebApp เมื่อเปิดหน้า Sync ตัวแอปเรียก `getStatus()` ซึ่งพยายามเรียก `requestScopes` ใน `initState` โดยไม่ได้เกิดจากการคลิกของผู้ใช้ เบราว์เซอร์จึงบล็อกหน้าต่าง OAuth Popup ทำให้การทำงานค้าง แก้ไขโดยตั้งค่า `requestScopesIfNeeded: false` ในการตรวจสอบสถานะ และเพิ่ม Timeout 5 วินาที พร้อมขอสิทธิ์เฉพาะเมื่อผู้ใช้กดปุ่มสำรอง/กู้คืนข้อมูลโดยตรง
  2. *ปัญหากู้คืนข้อมูลไม่สำเร็จ*: เดิมฟังก์ชันกู้คืนเรียกใช้ `dart:io` `File` และโฟลเดอร์เครื่องซึ่งไม่มีอยู่บน Web (`UnsupportedError`) แก้ไขโดยเพิ่ม `web_db_helper_web.dart` เพื่อเขียนข้อมูลฐานข้อมูลสำรองลงสู่ IndexedDB (`IndexedDbFileSystem`) และ Origin Private File System (OPFS) ของเบราว์เซอร์โดยตรง พร้อมสั่งรีเฟรชหน้าเว็บอัตโนมัติเพื่อให้แอปโหลดฐานข้อมูลกู้คืนขึ้นมาใช้งานได้ทันที
- **การแสดงผลหน้าบันทึกซื้อขายสินทรัพย์ (`BuySellTradeScreen`) จอดำว่างเปล่าบน Web และ Desktop**: การใช้ `Center` ครอบปุ่มกดยืนยันใน `bottomNavigationBar` ของ `Scaffold` โดยไม่มีการจำกัดขอบเขตความสูง ทำให้ `Center` ขยายตัวจนกินพื้นที่แนวตั้งเต็มหน้าจอ ส่งผลให้ส่วน `body` (ฟอร์มกรอกสินทรัพย์, ราคา, บัญชี) ถูกบีบอัดจนความสูงกลายเป็น 0 แก้ไขโดยกำหนด `heightFactor: 1.0` และห่อหุ้มด้วย `Container` ที่มีขอบเขตความสูงแน่นอน พร้อมปรับ `body` ให้จัดชิดด้านบน (`Alignment.topCenter`) และเพิ่ม Error Boundary ดักจับข้อผิดพลาด ทำให้ฟอร์มแสดงผลเต็มหน้าจอและเลื่อนดูได้ลื่นไหล 100%





## 2026-12-10 — แก้ปัญหารายการค้างรับ/recurring ถูกสร้างซ้ำหลังอัปเดต
- **ทำแล้ว**: เพิ่มคอลัมน์ `recurring_rule_id` + `occurrence_key` ใน `transactions` (schema v15 + migration `supabase/migrations/phase_4_recurring_link.sql`); การเช็ค "โพสต์แล้ว" ใช้ rule+รอบ (รวมรายการที่ถูกย้ายวัน/แก้ยอด/soft-delete) ก่อนวิธีเดาแบบเดิม; Backfill ลิงก์รายการเก่าเฉพาะที่จับคู่ชัดเจน 1:1 (ไม่แตะ updated_at); Sync ดึง `transactions` ไม่เขียนทับแถวในเครื่องที่ใหม่กว่า; `processDueRules` สร้างย้อนหลังไม่เกิน 3 วัน (เก่ากว่านั้นข้ามและเลื่อนรอบ)
- **เหลือ**: ผู้ใช้ต้องรัน `phase_4_recurring_link.sql` ใน Supabase 1 ครั้ง และอัปเดตแอปทุกเครื่อง
- **ปัญหาที่รู้**: ถ้ายังไม่รัน SQL แอปจะ push โดยตัด 2 คอลัมน์ออกอัตโนมัติ (ลิงก์ไม่ซิงก์ข้ามเครื่องจนกว่าจะรัน)


## 2026-12-17 — ปรับปรุงมาสคอต Lumi โหมดมืด, แก้การแสดงผล iPhone Safari, ลบ/แก้ไขรายการ Recurring จากกระดิ่ง และแก้แคชไอคอน PWA
- **ทำแล้ว**:
  - แปลงภาพ `lumi_mascot_shock_dark` เป็นไฟล์ `.png` ขนาด 512×512 พื้นหลังโปร่งใสขอบเนียนพร้อมลบไฟล์ `.jpeg` ส่วนเกิน
  - แก้การแสดงผลบน Safari บน iPhone: ปรับ `web/index.html` และ `lib/core/utils/web_safe_area_web.dart` ให้แยกโหมด Safari ปกติกับโหมด Standalone PWA เพื่อตัดช่องว่างส่วนเกินด้านบน/ล่าง, อัปเดตสีพื้นหลัง `<html>` ใน `web_theme_helper_web.dart`, ตั้ง `SafeArea(bottom: false)` ในหน้าหลัก, และปรับแกนกราฟแนวโน้มรายจ่าย (`ExpenseTrendProjectionCard`) ไม่ให้แสดง `1k` ซ้ำหรือเลขแกนนอนทับเส้น
  - แยกหน้าต่างแจ้งเตือนกระดิ่งเป็น `RecurringNotificationsSheet` รองรับกดค้างเพื่อแก้ไข/ลบ และปัดซ้ายเพื่อลบ (แสดงเฉพาะไอคอนถังขยะพร้อมยืนยันก่อนลบแบบ soft-delete + audit log)
  - สร้าง `web/icons/apple-touch-icon.png` (180×180) และเติม query string `?v=20261217` ใน `web/index.html` และ `web/manifest.json` เพื่อล้างแคชไอคอน PWA บน Safari
  - เพิ่ม unit/widget test (`expense_trend_projection_chart_test.dart`, `recurring_notifications_sheet_test.dart`); `flutter analyze` 0 error/0 warning; `flutter test` ผ่าน 454 รายการทั้งหมด
- **เหลือ**: ผู้ใช้ลบไอคอนหน้าจอโฮมเก่าบน iPhone แล้วกดเพิ่มใหม่ 1 ครั้งหลัง GitHub Pages deploy เสร็จ (ข้อจำกัดของระบบ iOS)
- **ปัญหาที่รู้**: ไม่มี
