import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/services/widget_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('WidgetConfig & WidgetConfigStore', () {
    test('defaults to theme mode, 100% opacity, auto text tone', () async {
      SharedPreferences.setMockInitialValues({});
      final loaded = await WidgetConfigStore.load();

      expect(loaded.bgMode, WidgetBgMode.theme);
      expect(loaded.customColorHex, '#FFEBF3');
      expect(loaded.opacity, 100);
      expect(loaded.textTone, WidgetTextTone.auto);
    });

    test('saves and loads custom color, opacity, and text tone', () async {
      SharedPreferences.setMockInitialValues({});
      const cfg = WidgetConfig(
        bgMode: WidgetBgMode.custom,
        customColorHex: '#1a1e21',
        opacity: 40,
        textTone: WidgetTextTone.light,
      );

      await WidgetConfigStore.save(cfg);
      final reloaded = await WidgetConfigStore.load();

      expect(reloaded.bgMode, WidgetBgMode.custom);
      expect(reloaded.customColorHex, '#1A1E21');
      expect(reloaded.opacity, 40);
      expect(reloaded.textTone, WidgetTextTone.light);
    });

    test('clamps opacity to 0..100 and normalizes hex variants', () {
      const base = WidgetConfig();
      final clampedHigh = base.copyWith(opacity: 150, customColorHex: 'abc');
      final clampedLow = base.copyWith(opacity: -20, customColorHex: 'invalid');

      expect(clampedHigh.opacity, 100);
      expect(clampedHigh.customColorHex, '#AABBCC');
      expect(clampedLow.opacity, 0);
      expect(clampedLow.customColorHex, '#FFEBF3');
    });

    test('resolveUseLightText respects explicit tones and auto luminance', () {
      const darkCustom = WidgetConfig(
        bgMode: WidgetBgMode.custom,
        customColorHex: '#1A1E21',
        opacity: 90,
        textTone: WidgetTextTone.auto,
      );
      const lightCustom = WidgetConfig(
        bgMode: WidgetBgMode.custom,
        customColorHex: '#FFEBF3',
        opacity: 90,
        textTone: WidgetTextTone.auto,
      );
      const transparentAuto = WidgetConfig(
        bgMode: WidgetBgMode.transparent,
        opacity: 0,
        textTone: WidgetTextTone.auto,
      );

      expect(darkCustom.resolveUseLightText(systemOrThemeIsDark: false), isTrue);
      expect(lightCustom.resolveUseLightText(systemOrThemeIsDark: true), isFalse);
      expect(
        transparentAuto.resolveUseLightText(systemOrThemeIsDark: true),
        isTrue,
      );
      expect(
        transparentAuto.resolveUseLightText(systemOrThemeIsDark: false),
        isFalse,
      );

      final forcedDark = darkCustom.copyWith(textTone: WidgetTextTone.dark);
      final forcedLight = lightCustom.copyWith(textTone: WidgetTextTone.light);
      expect(forcedDark.resolveUseLightText(systemOrThemeIsDark: true), isFalse);
      expect(forcedLight.resolveUseLightText(systemOrThemeIsDark: false), isTrue);
    });

    test('parseColor and colorToHex round-trip cleanly', () {
      final parsed = WidgetConfig.parseColor('#DCF1FF');
      expect(parsed, const Color(0xFFDCF1FF));
      expect(WidgetConfig.colorToHex(parsed), '#DCF1FF');
      expect(WidgetConfig.isDarkHex('#1A1E21'), isTrue);
      expect(WidgetConfig.isDarkHex('#FFFFFF'), isFalse);
    });
  });
}
