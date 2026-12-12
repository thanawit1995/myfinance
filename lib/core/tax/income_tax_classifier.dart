class IncomeTaxClassification {
  final String taxCategory;
  final int withholdingTaxSatang;
  final String ruleReason;

  const IncomeTaxClassification({
    required this.taxCategory,
    required this.withholdingTaxSatang,
    required this.ruleReason,
  });
}

/// Medical/Healthcare Income Tax Rule Classifier
/// Maps income titles to 40(1), 40(2), non-taxable, and computes withholding tax.
class IncomeTaxClassifier {
  static IncomeTaxClassification classify({
    required String name,
    required DateTime date,
    required int amountSatang,
    int? explicitWhtSatang,
  }) {
    final cleanName = name.trim().toLowerCase();

    // 1. Top up = Non-taxable (ยกเว้นภาษี 100%)
    if (cleanName.contains('top up') ||
        cleanName.contains('topup') ||
        cleanName.contains('เงิน top up')) {
      return const IncomeTaxClassification(
        taxCategory: 'non_taxable',
        withholdingTaxSatang: 0,
        ruleReason: 'Top up ได้รับการยกเว้นภาษี (Non-taxable)',
      );
    }

    // Check July 2026 boundary (2569 BE = 2026 CE)
    final isJuly2026OrLater = date.year > 2026 || (date.year == 2026 && date.month >= 7);

    // 2. P4P = 40(1) (5% WHT starting July 2026)
    if (cleanName.contains('p4p') || cleanName.contains('pay for performance')) {
      final wht = explicitWhtSatang ?? (isJuly2026OrLater ? (amountSatang * 5 ~/ 100) : 0);
      return IncomeTaxClassification(
        taxCategory: '40_1',
        withholdingTaxSatang: wht,
        ruleReason: isJuly2026OrLater
            ? 'P4P มาตรา 40(1) หัก ณ ที่จ่าย 5% (เริ่ม ก.ค. 2569)'
            : 'P4P มาตรา 40(1) ไม่หัก ณ ที่จ่าย (ก่อน ก.ค. 2569)',
      );
    }

    // 3. พ.ต.ส. = 40(1) (5% WHT starting July 2026)
    if (cleanName.contains('พ.ต.ส.') ||
        cleanName.contains('พตส') ||
        cleanName.contains('พ.ต.ส')) {
      final wht = explicitWhtSatang ?? (isJuly2026OrLater ? (amountSatang * 5 ~/ 100) : 0);
      return IncomeTaxClassification(
        taxCategory: '40_1',
        withholdingTaxSatang: wht,
        ruleReason: isJuly2026OrLater
            ? 'พ.ต.ส. มาตรา 40(1) หัก ณ ที่จ่าย 5% (เริ่ม ก.ค. 2569)'
            : 'พ.ต.ส. มาตรา 40(1) ไม่หัก ณ ที่จ่าย (ก่อน ก.ค. 2569)',
      );
    }

    // 4. เงินประจำตำแหน่ง = 40(1) (WHT 0)
    if (cleanName.contains('ประจำตำแหน่ง') || cleanName.contains('เงินประจำตำแหน่ง')) {
      return IncomeTaxClassification(
        taxCategory: '40_1',
        withholdingTaxSatang: explicitWhtSatang ?? 0,
        ruleReason: 'เงินประจำตำแหน่ง มาตรา 40(1) ไม่หักภาษี ณ ที่จ่าย',
      );
    }

    // 5. เงินเดือนจาก สสจ. = 40(1) (WHT 0)
    if (cleanName.contains('สสจ') || cleanName.contains('เงินเดือน')) {
      return IncomeTaxClassification(
        taxCategory: '40_1',
        withholdingTaxSatang: explicitWhtSatang ?? 0,
        ruleReason: 'เงินเดือนจาก สสจ. มาตรา 40(1) ไม่หักภาษี ณ ที่จ่าย',
      );
    }

    // 6. TTCM = 40(2) (withholding already recorded)
    if (cleanName.contains('ttcm')) {
      return IncomeTaxClassification(
        taxCategory: '40_2',
        withholdingTaxSatang: explicitWhtSatang ?? 0,
        ruleReason: 'TTCM มาตรา 40(2) มีหักภาษี ณ ที่จ่าย',
      );
    }

    // 7. เงินเวรเหมา = 40(1) (รพ.ต้นสังกัด)
    if (cleanName.contains('เวรเหมา') || cleanName.contains('เงินเวรเหมา')) {
      return IncomeTaxClassification(
        taxCategory: '40_1',
        withholdingTaxSatang: explicitWhtSatang ?? 0,
        ruleReason: 'เงินเวรเหมา (รพ.ต้นสังกัด) มาตรา 40(1) ไม่หักภาษี ณ ที่จ่าย',
      );
    }

    // 8. เงินรายชั่วโมง = 40(1) (รพ.ต้นสังกัด)
    if (cleanName.contains('รายชั่วโมง') || cleanName.contains('ชั่วโมง')) {
      return IncomeTaxClassification(
        taxCategory: '40_1',
        withholdingTaxSatang: explicitWhtSatang ?? 0,
        ruleReason: 'เงินรายชั่วโมง (รพ.ต้นสังกัด) มาตรา 40(1) ไม่หักภาษี ณ ที่จ่าย',
      );
    }

    // 9. เงิน DF (Doctor Fee) ใน รพ.สังกัด = 40(1)
    if (cleanName.contains('df') || cleanName.contains('doctor fee')) {
      return IncomeTaxClassification(
        taxCategory: '40_1',
        withholdingTaxSatang: explicitWhtSatang ?? 0,
        ruleReason: 'เงิน DF (รพ.ต้นสังกัด) มาตรา 40(1) ไม่หักภาษี ณ ที่จ่าย',
      );
    }

    // 10. เงินหมื่น ไม่ทำเวชฯ = 40(1)
    if (cleanName.contains('ไม่ทำเวช') || cleanName.contains('เงินหมื่น')) {
      return IncomeTaxClassification(
        taxCategory: '40_1',
        withholdingTaxSatang: explicitWhtSatang ?? 0,
        ruleReason: 'เงินหมื่นไม่ทำเวชปฏิบัติส่วนตัว มาตรา 40(1) ไม่หักภาษี ณ ที่จ่าย',
      );
    }

    // 11. เงินส่งเสริมพิเศษ / เบี้ยกันดาร = 40(1)
    if (cleanName.contains('ส่งเสริมพิเศษ') || cleanName.contains('เบี้ยกันดาร')) {
      return IncomeTaxClassification(
        taxCategory: '40_1',
        withholdingTaxSatang: explicitWhtSatang ?? 0,
        ruleReason: 'เงินส่งเสริมพิเศษ/เบี้ยกันดาร มาตรา 40(1) ไม่หักภาษี ณ ที่จ่าย',
      );
    }

    // 12. สมุดตรวจสุขภาพ = 40(1) (รพ.ต้นสังกัด)
    if (cleanName.contains('สมุดตรวจสุขภาพ') || cleanName.contains('ตรวจสุขภาพ')) {
      return IncomeTaxClassification(
        taxCategory: '40_1',
        withholdingTaxSatang: explicitWhtSatang ?? 0,
        ruleReason: 'ค่าตรวจสุขภาพ (รพ.ต้นสังกัด) มาตรา 40(1) ไม่หักภาษี ณ ที่จ่าย',
      );
    }

    // 13. ค่าเวร / on duty = 40(1)
    if (cleanName.contains('เวร') || cleanName.contains('on duty')) {
      return IncomeTaxClassification(
        taxCategory: '40_1',
        withholdingTaxSatang: explicitWhtSatang ?? 0,
        ruleReason: 'ค่าเวรปฏิบัติการ (รพ.ต้นสังกัด) มาตรา 40(1) ไม่หักภาษี ณ ที่จ่าย',
      );
    }

    // 15. Credit เงินคืน / Cashback = Non-taxable
    if (cleanName.contains('เงินคืน') ||
        cleanName.contains('cashback') ||
        cleanName.contains('credit')) {
      return const IncomeTaxClassification(
        taxCategory: 'non_taxable',
        withholdingTaxSatang: 0,
        ruleReason: 'เงินคืน/Cashback ไม่อยู่ในเกณฑ์ประเมินภาษี',
      );
    }

    // Default fallback
    return IncomeTaxClassification(
      taxCategory: '40_2',
      withholdingTaxSatang: explicitWhtSatang ?? 0,
      ruleReason: 'รายได้ค่าตอบแทน มาตรา 40(2)',
    );
  }
}
