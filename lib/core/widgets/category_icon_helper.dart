import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../catalog/bank_catalog.dart';
import '../services/local_custom_icon_store.dart';

class CategoryIconHelper {
  static const Map<String, IconData> iconMap = {
    // อาหารและเครื่องดื่ม (Food & Drinks)
    'fastfood': Icons.fastfood,
    'restaurant': Icons.restaurant,
    'local_cafe': Icons.local_cafe,
    'bakery_dining': Icons.bakery_dining,
    'ramen_dining': Icons.ramen_dining,
    'local_bar': Icons.local_bar,
    'icecream': Icons.icecream,

    // ช้อปปิ้งและของใช้ (Shopping & Goods)
    'shopping_bag': Icons.shopping_bag,
    'shopping_cart': Icons.shopping_cart,
    'checkroom': Icons.checkroom,
    'devices': Icons.devices,
    'storefront': Icons.storefront,
    'face': Icons.face,
    'spa': Icons.spa,

    // การเดินทาง (Transport & Travel)
    'directions_car': Icons.directions_car,
    'local_gas_station': Icons.local_gas_station,
    'directions_bus': Icons.directions_bus,
    'train': Icons.train,
    'two_wheeler': Icons.two_wheeler,
    'flight': Icons.flight,
    'local_taxi': Icons.local_taxi,

    // ที่อยู่อาศัยและบิล (Home & Utilities)
    'home': Icons.home,
    'water_drop': Icons.water_drop,
    'electric_bolt': Icons.electric_bolt,
    'wifi': Icons.wifi,
    'phone_android': Icons.phone_android,
    'receipt_long': Icons.receipt_long,
    'receipt': Icons.receipt,

    // สุขภาพและการศึกษา (Health & Education)
    'local_hospital': Icons.local_hospital,
    'medication': Icons.medication,
    'school': Icons.school,
    'menu_book': Icons.menu_book,
    'fitness_center': Icons.fitness_center,
    'sports_soccer': Icons.sports_soccer,

    // บันเทิงและไลฟ์สไตล์ (Entertainment & Pets)
    'movie': Icons.movie,
    'sports_esports': Icons.sports_esports,
    'pets': Icons.pets,
    'card_giftcard': Icons.card_giftcard,
    'volunteer_activism': Icons.volunteer_activism,
    'music_note': Icons.music_note,
    'camera_alt': Icons.camera_alt,

    // รายรับและการเงิน (Income & Savings)
    'payments': Icons.payments,
    'savings': Icons.savings,
    'trending_up': Icons.trending_up,
    'account_balance': Icons.account_balance,
    'work': Icons.work,
    'business_center': Icons.business_center,
    'redeem': Icons.redeem,
    'monetization_on': Icons.monetization_on,
    'currency_exchange': Icons.currency_exchange,

    // ทั่วไป (General)
    'category': Icons.category,
    'star': Icons.star,
    'favorite': Icons.favorite,
    'attach_money': Icons.attach_money,
  };

  static const Map<String, List<String>> categorizedIcons = {
    'อาหาร & เครื่องดื่ม': [
      'fastfood',
      'restaurant',
      'local_cafe',
      'bakery_dining',
      'ramen_dining',
      'local_bar',
      'icecream',
    ],
    'ช้อปปิ้ง & ไลฟ์สไตล์': [
      'shopping_bag',
      'shopping_cart',
      'checkroom',
      'devices',
      'storefront',
      'face',
      'spa',
    ],
    'การเดินทาง': [
      'directions_car',
      'local_gas_station',
      'directions_bus',
      'train',
      'two_wheeler',
      'flight',
      'local_taxi',
    ],
    'บ้าน & บิลสาธารณูปโภค': [
      'home',
      'water_drop',
      'electric_bolt',
      'wifi',
      'phone_android',
      'receipt_long',
      'receipt',
    ],
    'สุขภาพ & กีฬา & การเรียน': [
      'local_hospital',
      'medication',
      'school',
      'menu_book',
      'fitness_center',
      'sports_soccer',
    ],
    'บันเทิง & สัตว์เลี้ยง & ให้': [
      'movie',
      'sports_esports',
      'pets',
      'card_giftcard',
      'volunteer_activism',
      'music_note',
      'camera_alt',
    ],
    'รายรับ & การลงทุน': [
      'payments',
      'savings',
      'trending_up',
      'account_balance',
      'work',
      'business_center',
      'redeem',
      'monetization_on',
      'currency_exchange',
    ],
    'ทั่วไป': [
      'category',
      'star',
      'favorite',
      'attach_money',
    ],
  };

  static List<String> get allIcons => iconMap.keys.toList();

  static const List<Color> _tickerPalette = [
    Color(0xFF2563EB),
    Color(0xFF059669),
    Color(0xFF7C3AED),
    Color(0xFFD97706),
    Color(0xFFDC2626),
    Color(0xFF0891B2),
    Color(0xFF4F46E5),
    Color(0xFFDB2777),
  ];

  static Widget buildIconWidget(
    String? iconName, {
    double size = 24,
    Color? color,
    BoxFit fit = BoxFit.cover,
  }) {
    if (iconName != null && iconName.isNotEmpty) {
      // 0. Local-only uploaded icon (`local_icon:<id>.png`) — never synced/backed up
      if (LocalCustomIconStore.isLocalIconKey(iconName)) {
        return _LocalCustomIconWidget(
          iconKey: iconName,
          size: size,
          fallbackColor: color,
        );
      }

      // 1. Bank/Wallet/Broker preset: "bank:<id>" (official CDN logo with brand badge fallback)
      if (iconName.startsWith(BankCatalog.iconPrefix)) {
        final bankId = iconName.substring(BankCatalog.iconPrefix.length);
        final preset = BankCatalog.findById(bankId);
        if (preset != null) {
          final badgeFallback = _buildMonogramBadge(
            label: preset.shortCode,
            size: size,
            backgroundColor: Color(preset.brandColorValue),
            foregroundColor: Color(preset.textColorValue),
          );
          final logoUrl = preset.logoUrl;
          if (logoUrl != null && logoUrl.startsWith('http')) {
            return Container(
              width: size,
              height: size,
              padding: EdgeInsets.all(size * 0.06),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(size * 0.28),
              ),
              clipBehavior: Clip.antiAlias,
              child: Image.network(
                logoUrl,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => badgeFallback,
              ),
            );
          }
          return badgeFallback;
        }
      }

      // 2. Network logo with optional offline ticker fallback: "logo:<SYMBOL>|<URL>" or "logo:<URL>"
      if (iconName.startsWith('logo:')) {
        final raw = iconName.substring('logo:'.length);
        final pipeIdx = raw.indexOf('|');
        final String? symbol = pipeIdx > 0 ? raw.substring(0, pipeIdx) : null;
        final String url = pipeIdx >= 0 ? raw.substring(pipeIdx + 1) : raw;
        final fallback = symbol != null && symbol.isNotEmpty
            ? _buildTickerBadge(symbol, size)
            : Icon(Icons.pie_chart_rounded, size: size, color: color);
        if (url.startsWith('http://') || url.startsWith('https://')) {
          return Container(
            width: size,
            height: size,
            padding: EdgeInsets.all(size * 0.08),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(size * 0.28),
            ),
            clipBehavior: Clip.antiAlias,
            child: Image.network(
              url,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => fallback,
            ),
          );
        }
        return fallback;
      }

      // 3. Auto Ticker monogram: "ticker:<SYMBOL>"
      if (iconName.startsWith('ticker:')) {
        final symbol = iconName.substring('ticker:'.length).trim();
        if (symbol.isNotEmpty) {
          return _buildTickerBadge(symbol, size);
        }
      }

      // 4. Legacy base64 image uploaded earlier (backward-compatible)
      if (iconName.startsWith('data:image')) {
        try {
          final commaIdx = iconName.indexOf(',');
          final b64 = commaIdx != -1 ? iconName.substring(commaIdx + 1) : iconName;
          final bytes = base64Decode(b64);
          return ClipOval(
            child: Image.memory(
              bytes,
              width: size,
              height: size,
              fit: fit,
              errorBuilder: (_, _, _) => Icon(Icons.category, size: size, color: color),
            ),
          );
        } catch (_) {
          return Icon(Icons.category, size: size, color: color);
        }
      }
    }
    return Icon(getIcon(iconName), size: size, color: color);
  }

  static Widget _buildTickerBadge(String symbol, double size) {
    final clean = symbol.trim().toUpperCase().replaceAll('.BK', '');
    final shortLabel = clean.length <= 5 ? clean : clean.substring(0, 5);
    int hash = 0;
    for (final code in clean.codeUnits) {
      hash = (hash * 31 + code) & 0x7FFFFFFF;
    }
    final bg = _tickerPalette[hash % _tickerPalette.length];
    return _buildMonogramBadge(
      label: shortLabel,
      size: size,
      backgroundColor: bg,
      foregroundColor: Colors.white,
    );
  }

  static Widget _buildMonogramBadge({
    required String label,
    required double size,
    required Color backgroundColor,
    required Color foregroundColor,
  }) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.symmetric(horizontal: size * 0.12),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              color: foregroundColor,
              fontWeight: FontWeight.w800,
              fontSize: size * 0.38,
              letterSpacing: -0.3,
              height: 1.0,
            ),
          ),
        ),
      ),
    );
  }

  static IconData getIcon(String? iconName) {
    if (iconName == null ||
        iconName.isEmpty ||
        iconName.startsWith('data:image') ||
        LocalCustomIconStore.isLocalIconKey(iconName) ||
        iconName.startsWith(BankCatalog.iconPrefix) ||
        iconName.startsWith('ticker:') ||
        iconName.startsWith('logo:')) {
      return Icons.category;
    }
    return iconMap[iconName] ?? Icons.category;
  }
}

class _LocalCustomIconWidget extends StatefulWidget {
  final String iconKey;
  final double size;
  final Color? fallbackColor;

  const _LocalCustomIconWidget({
    required this.iconKey,
    required this.size,
    this.fallbackColor,
  });

  @override
  State<_LocalCustomIconWidget> createState() => _LocalCustomIconWidgetState();
}

class _LocalCustomIconWidgetState extends State<_LocalCustomIconWidget> {
  Future<Uint8List?>? _bytesFuture;

  @override
  void initState() {
    super.initState();
    _initFuture();
  }

  @override
  void didUpdateWidget(covariant _LocalCustomIconWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.iconKey != widget.iconKey) {
      _initFuture();
    }
  }

  void _initFuture() {
    if (LocalCustomIconStore.getCachedBytes(widget.iconKey) == null) {
      _bytesFuture = LocalCustomIconStore.loadBytes(widget.iconKey);
    } else {
      _bytesFuture = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cached = LocalCustomIconStore.getCachedBytes(widget.iconKey);
    if (cached != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(widget.size * 0.28),
        child: Image.memory(
          cached,
          width: widget.size,
          height: widget.size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Icon(
            Icons.image_outlined,
            size: widget.size * 0.85,
            color: widget.fallbackColor,
          ),
        ),
      );
    }

    return FutureBuilder<Uint8List?>(
      future: _bytesFuture,
      builder: (ctx, snap) {
        final bytes = snap.data;
        if (bytes != null) {
          return ClipRRect(
            borderRadius: BorderRadius.circular(widget.size * 0.28),
            child: Image.memory(
              bytes,
              width: widget.size,
              height: widget.size,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Icon(
                Icons.image_outlined,
                size: widget.size * 0.85,
                color: widget.fallbackColor,
              ),
            ),
          );
        }
        return Icon(
          Icons.image_outlined,
          size: widget.size * 0.85,
          color: widget.fallbackColor,
        );
      },
    );
  }
}
