/// Built-in catalog of Thai banks, credit cards, e-wallets, and investment brokers.
/// Storing short IDs (`bank:scb`) instead of base64 PNGs saves ~99.9% of DB & sync space
/// while rendering real official logos when online with crisp brand-badge fallbacks offline.
class BankPreset {
  final String id;
  final String shortCode;
  final String nameTh;
  final String nameEn;
  final int brandColorValue;
  final int textColorValue;
  final String defaultAccountType; // bank, fcd, offshore, credit_card, cash
  final String defaultCurrency; // THB, USD
  final bool isDomestic;
  final List<String> keywords;
  final String? logoUrl;

  const BankPreset({
    required this.id,
    required this.shortCode,
    required this.nameTh,
    required this.nameEn,
    required this.brandColorValue,
    this.textColorValue = 0xFFFFFFFF,
    this.defaultAccountType = 'bank',
    this.defaultCurrency = 'THB',
    this.isDomestic = true,
    this.keywords = const [],
    this.logoUrl,
  });
}

class BankCatalog {
  static const String iconPrefix = 'bank:';

  static String iconKey(String id) => '$iconPrefix$id';

  static const String _thaiBankIconBase =
      'https://raw.githubusercontent.com/casperstack/thai-banks-logo/master/icons/';

  static const List<BankPreset> all = [
    // ── Thai Commercial & State Banks ──
    BankPreset(
      id: 'kbank',
      shortCode: 'KBANK',
      nameTh: 'กสิกรไทย (KBank)',
      nameEn: 'Kasikornbank (KBank)',
      brandColorValue: 0xFF138F2D,
      keywords: ['kplus', 'k-plus', 'kasikorn', 'กสิกร', 'kbank', 'เขียว'],
      logoUrl: '${_thaiBankIconBase}KBANK.png',
    ),
    BankPreset(
      id: 'scb',
      shortCode: 'SCB',
      nameTh: 'ไทยพาณิชย์ (SCB)',
      nameEn: 'SCB (Siam Commercial Bank)',
      brandColorValue: 0xFF4E2A84,
      keywords: ['scb', 'easy', 'ไทยพาณิชย์', 'ม่วง'],
      logoUrl: '${_thaiBankIconBase}SCB.png',
    ),
    BankPreset(
      id: 'bbl',
      shortCode: 'BBL',
      nameTh: 'กรุงเทพ (BBL)',
      nameEn: 'Bangkok Bank (BBL)',
      brandColorValue: 0xFF1E4598,
      keywords: ['bbl', 'bualuang', 'กรุงเทพ', 'บัวหลวง'],
      logoUrl: '${_thaiBankIconBase}BBL.png',
    ),
    BankPreset(
      id: 'ktb',
      shortCode: 'KTB',
      nameTh: 'กรุงไทย (KTB)',
      nameEn: 'Krungthai Bank (KTB)',
      brandColorValue: 0xFF1BA5E1,
      keywords: ['ktb', 'next', 'กรุงไทย', 'เป๋าตัง'],
      logoUrl: '${_thaiBankIconBase}KTB.png',
    ),
    BankPreset(
      id: 'bay',
      shortCode: 'BAY',
      nameTh: 'กรุงศรี (Krungsri)',
      nameEn: 'Krungsri Bank (BAY)',
      brandColorValue: 0xFFFEC43B,
      textColorValue: 0xFF3A2800,
      keywords: ['bay', 'krungsri', 'kma', 'kept', 'กรุงศรี', 'เหลือง'],
      logoUrl: '${_thaiBankIconBase}BAY.png',
    ),
    BankPreset(
      id: 'ttb',
      shortCode: 'ttb',
      nameTh: 'ทีทีบี (ttb)',
      nameEn: 'ttb (TMBThanachart)',
      brandColorValue: 0xFF0050F0,
      keywords: ['ttb', 'tmb', 'thanachart', 'touch', 'ทีทีบี', 'ทหารไทย'],
      logoUrl: '${_thaiBankIconBase}TTB.png',
    ),
    BankPreset(
      id: 'gsb',
      shortCode: 'GSB',
      nameTh: 'ออมสิน (GSB)',
      nameEn: 'Government Savings Bank',
      brandColorValue: 0xFFEB198D,
      keywords: ['gsb', 'mymo', 'ออมสิน', 'ชมพู'],
      logoUrl: '${_thaiBankIconBase}GSB.png',
    ),
    BankPreset(
      id: 'baac',
      shortCode: 'BAAC',
      nameTh: 'ธ.ก.ส. (BAAC)',
      nameEn: 'BAAC',
      brandColorValue: 0xFF287D3C,
      keywords: ['baac', 'ธกส', 'ธ.ก.ส.', 'a-mobile'],
      logoUrl: '${_thaiBankIconBase}BAAC.png',
    ),
    BankPreset(
      id: 'ghb',
      shortCode: 'GHB',
      nameTh: 'ธอส. (GHB)',
      nameEn: 'GH Bank',
      brandColorValue: 0xFFF37021,
      keywords: ['ghb', 'ธอส', 'อาคารสงเคราะห์'],
      logoUrl: '${_thaiBankIconBase}GHB.png',
    ),
    BankPreset(
      id: 'kkp',
      shortCode: 'KKP',
      nameTh: 'เกียรตินาคินภัทร (KKP)',
      nameEn: 'Kiatnakin Phatra (KKP)',
      brandColorValue: 0xFF5D468A,
      keywords: ['kkp', 'เกียรตินาคิน', 'dime', 'edge'],
      logoUrl: '${_thaiBankIconBase}KKP.png',
    ),
    BankPreset(
      id: 'uob',
      shortCode: 'UOB',
      nameTh: 'ยูโอบี (UOB)',
      nameEn: 'UOB Thailand',
      brandColorValue: 0xFF0B3D91,
      keywords: ['uob', 'tmrw', 'ยูโอบี'],
      logoUrl: '${_thaiBankIconBase}UOB.png',
    ),
    BankPreset(
      id: 'cimb',
      shortCode: 'CIMB',
      nameTh: 'ซีไอเอ็มบี ไทย (CIMB)',
      nameEn: 'CIMB Thai',
      brandColorValue: 0xFF790008,
      keywords: ['cimb', 'chill', 'ซีไอเอ็มบี'],
      logoUrl: '${_thaiBankIconBase}CIMB.png',
    ),
    BankPreset(
      id: 'lhbank',
      shortCode: 'LH',
      nameTh: 'แอล เอช แบงก์ (LH Bank)',
      nameEn: 'LH Bank',
      brandColorValue: 0xFF007B85,
      keywords: ['lh', 'lhbank', 'แลนด์แอนด์เฮ้าส์', 'b-you'],
      logoUrl: '${_thaiBankIconBase}LHB.png',
    ),
    BankPreset(
      id: 'tisco',
      shortCode: 'TISCO',
      nameTh: 'ทิสโก้ (TISCO)',
      nameEn: 'TISCO Bank',
      brandColorValue: 0xFF1F4E8C,
      keywords: ['tisco', 'ทิสโก้'],
      logoUrl: '${_thaiBankIconBase}TISCO.png',
    ),

    // ── Wallets & Cash ──
    BankPreset(
      id: 'truemoney',
      shortCode: 'TMN',
      nameTh: 'ทรูมันนี่ (TrueMoney)',
      nameEn: 'TrueMoney Wallet',
      brandColorValue: 0xFFFF6600,
      keywords: ['truemoney', 'tmn', 'wallet', 'ทรูมันนี่', 'วอลเล็ต'],
      logoUrl: 'https://www.google.com/s2/favicons?domain=truemoney.com&sz=128',
    ),
    BankPreset(
      id: 'cash',
      shortCode: 'CASH',
      nameTh: 'เงินสด (Cash)',
      nameEn: 'Cash Wallet',
      brandColorValue: 0xFF2E7D32,
      defaultAccountType: 'cash',
      keywords: ['cash', 'เงินสด', 'กระเป๋าสตางค์'],
    ),

    // ── Credit Cards ──
    BankPreset(
      id: 'ktc',
      shortCode: 'KTC',
      nameTh: 'บัตรเครดิต KTC',
      nameEn: 'KTC Credit Card',
      brandColorValue: 0xFFC62828,
      defaultAccountType: 'credit_card',
      keywords: ['ktc', 'credit', 'บัตรเครดิต', 'เคทีซี'],
      logoUrl: 'https://www.google.com/s2/favicons?domain=ktc.co.th&sz=128',
    ),
    BankPreset(
      id: 'cardx',
      shortCode: 'CardX',
      nameTh: 'บัตรเครดิต CardX',
      nameEn: 'CardX Credit Card',
      brandColorValue: 0xFF6A1B9A,
      defaultAccountType: 'credit_card',
      keywords: ['cardx', 'scb', 'credit', 'บัตรเครดิต'],
      logoUrl: 'https://www.google.com/s2/favicons?domain=cardx.co.th&sz=128',
    ),
    BankPreset(
      id: 'kbank_cc',
      shortCode: 'K-CC',
      nameTh: 'บัตรเครดิตกสิกรไทย',
      nameEn: 'KBank Credit Card',
      brandColorValue: 0xFF0E6B21,
      defaultAccountType: 'credit_card',
      keywords: ['kbank', 'credit', 'card', 'บัตรเครดิตกสิกร'],
      logoUrl: '${_thaiBankIconBase}KBANK.png',
    ),
    BankPreset(
      id: 'krungsri_cc',
      shortCode: 'KCC',
      nameTh: 'บัตรเครดิตกรุงศรี',
      nameEn: 'Krungsri Credit Card',
      brandColorValue: 0xFFD49B00,
      textColorValue: 0xFF231700,
      defaultAccountType: 'credit_card',
      keywords: ['krungsri', 'first choice', 'credit', 'บัตรเครดิตกรุงศรี'],
      logoUrl: '${_thaiBankIconBase}BAY.png',
    ),

    // ── Investment Brokers & Crypto Exchanges ──
    BankPreset(
      id: 'dime',
      shortCode: 'Dime!',
      nameTh: 'Dime! FCD (USD)',
      nameEn: 'Dime! FCD (USD)',
      brandColorValue: 0xFF10B981,
      defaultAccountType: 'fcd',
      defaultCurrency: 'USD',
      isDomestic: true,
      keywords: ['dime', 'fcd', 'usd', 'หุ้นอเมริกา', 'kkp'],
      logoUrl: 'https://www.google.com/s2/favicons?domain=dime.co.th&sz=128',
    ),
    BankPreset(
      id: 'innovestx',
      shortCode: 'INVX',
      nameTh: 'InnovestX',
      nameEn: 'InnovestX',
      brandColorValue: 0xFF2563EB,
      keywords: ['innovestx', 'invx', 'scbs', 'หุ้น', 'พอร์ต'],
    ),
    BankPreset(
      id: 'finnomena',
      shortCode: 'FINN',
      nameTh: 'Finnomena',
      nameEn: 'Finnomena',
      brandColorValue: 0xFF00A8E8,
      keywords: ['finnomena', 'กองทุน', 'ฟินโนมีนา'],
      logoUrl: 'https://www.google.com/s2/favicons?domain=finnomena.com&sz=128',
    ),
    BankPreset(
      id: 'bitkub',
      shortCode: 'KUB',
      nameTh: 'Bitkub',
      nameEn: 'Bitkub',
      brandColorValue: 0xFF00C087,
      keywords: ['bitkub', 'crypto', 'บิทคับ', 'คริปโต'],
      logoUrl: 'https://www.google.com/s2/favicons?domain=bitkub.com&sz=128',
    ),
    BankPreset(
      id: 'binance',
      shortCode: 'BNB',
      nameTh: 'Binance',
      nameEn: 'Binance',
      brandColorValue: 0xFFF0B90B,
      textColorValue: 0xFF1E2026,
      defaultAccountType: 'offshore',
      defaultCurrency: 'USD',
      isDomestic: false,
      keywords: ['binance', 'crypto', 'ไบแนนซ์', 'usdt'],
      logoUrl: 'https://www.google.com/s2/favicons?domain=binance.com&sz=128',
    ),
    BankPreset(
      id: 'ibkr',
      shortCode: 'IBKR',
      nameTh: 'Interactive Brokers (IBKR)',
      nameEn: 'Interactive Brokers (IBKR)',
      brandColorValue: 0xFFB71C1C,
      defaultAccountType: 'offshore',
      defaultCurrency: 'USD',
      isDomestic: false,
      keywords: ['ibkr', 'interactive', 'offshore', 'หุ้นต่างประเทศ'],
      logoUrl: 'https://www.google.com/s2/favicons?domain=interactivebrokers.com&sz=128',
    ),
    BankPreset(
      id: 'webull',
      shortCode: 'WB',
      nameTh: 'Webull',
      nameEn: 'Webull',
      brandColorValue: 0xFF0066FF,
      defaultAccountType: 'fcd',
      defaultCurrency: 'USD',
      isDomestic: true,
      keywords: ['webull', 'วีบูล', 'หุ้นอเมริกา'],
      logoUrl: 'https://www.google.com/s2/favicons?domain=webull.com&sz=128',
    ),
  ];

  static BankPreset? findById(String id) {
    final clean = id.trim().toLowerCase();
    for (final b in all) {
      if (b.id == clean) return b;
    }
    return null;
  }

  static List<BankPreset> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return all;
    return all.where((b) {
      if (b.id.contains(q)) return true;
      if (b.shortCode.toLowerCase().contains(q)) return true;
      if (b.nameTh.toLowerCase().contains(q)) return true;
      if (b.nameEn.toLowerCase().contains(q)) return true;
      return b.keywords.any((k) => k.toLowerCase().contains(q));
    }).toList();
  }
}
