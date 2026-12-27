import 'package:flutter/material.dart';

import '../../contracts/contracts.dart';

/// Erzurum kış koşullarına (kar yansıması + projektör sunumu + eldivenle kullanım)
/// uygun yüksek kontrastlı renk paleti.
class AppColors {
  AppColors._();

  // Zemin ve yüzey renkleri
  static const Color winterNavy = Color(0xFF0F172A);
  static const Color slateSurface = Color(0xFF1E293B);
  static const Color slateSurfaceElevated = Color(0xFF283548);
  static const Color snowWhite = Color(0xFFF8FAFC);
  static const Color pureWhite = Color(0xFFFFFFFF);
  static const Color iceBorder = Color(0xFFCBD5E1);
  static const Color darkIceBorder = Color(0xFF334155);

  // Yüksek kontrast metinler
  static const Color textPrimaryLight = Color(0xFF0F172A);
  static const Color textSecondaryLight = Color(0xFF334155);
  static const Color textPrimaryDark = Color(0xFFF8FAFC);
  static const Color textSecondaryDark = Color(0xFFCBD5E1);

  // Rota renkleri (En Kısa / Sıcak / Engelsiz)
  static const Color routeShortest = Color(0xFF0284C7);
  static const Color routeShortestDark = Color(0xFF38BDF8);
  static const Color routeWarm = Color(0xFFEA580C);
  static const Color routeWarmDark = Color(0xFFFB923C);
  static const Color routeAccessible = Color(0xFF7C3AED);
  static const Color routeAccessibleDark = Color(0xFFA78BFA);

  // Durum ve tehlike renkleri
  static const Color hazardRed = Color(0xFFDC2626);
  static const Color hazardRedDark = Color(0xFFF87171);
  static const Color warningAmber = Color(0xFFD97706);
  static const Color warningAmberDark = Color(0xFFFBBF24);
  static const Color safeGreen = Color(0xFF059669);
  static const Color safeGreenDark = Color(0xFF34D399);
  static const Color infoBlue = Color(0xFF0284C7);
  static const Color infoBlueDark = Color(0xFF38BDF8);
  static const Color icicleCyan = Color(0xFF0891B2);

  // Mod / Rol vurguları
  static const Color staffTeal = Color(0xFF0F766E);
  static const Color presentationIndigo = Color(0xFF4338CA);
  static const Color offlineBannerBg = Color(0xFF78350F);
  static const Color offlineBannerFg = Color(0xFFFEF3C7);
}

class AppSpacing {
  AppSpacing._();

  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;

  static const double radiusSm = 10;
  static const double radiusMd = 14;
  static const double radiusLg = 20;
  static const double radiusPill = 999;
}

/// Eldivenle kullanım için WCAG / Android erişilebilirlik dokunma hedefleri.
class AppTouchTargets {
  AppTouchTargets._();

  static const double minTouchTarget = 48.0;
  static const double primaryCtaHeight = 52.0;
  static const double chipMinHeight = 48.0;
  static const double iconButtonSize = 48.0;
  static const double mapFabSize = 56.0;
}

/// Renk + ikon + Türkçe etiket eşlemeleri (yalnızca renge dayanmayan erişilebilirlik).
class AppVisuals {
  AppVisuals._();

  static Color routeColor(
    RouteOptions options, {
    Brightness brightness = Brightness.light,
  }) {
    final isDark = brightness == Brightness.dark;
    if (options.accessible) {
      return isDark ? AppColors.routeAccessibleDark : AppColors.routeAccessible;
    }
    if (options.warm) {
      return isDark ? AppColors.routeWarmDark : AppColors.routeWarm;
    }
    return isDark ? AppColors.routeShortestDark : AppColors.routeShortest;
  }

  static IconData routeIcon(RouteOptions options) {
    if (options.accessible && options.warm) return Icons.accessible_forward;
    if (options.accessible) return Icons.accessible;
    if (options.warm) return Icons.local_fire_department_rounded;
    return Icons.alt_route_rounded;
  }

  static String routeLabel(RouteOptions options) {
    if (options.accessible && options.warm) return 'Sıcak + Engelsiz Rota';
    if (options.accessible) return 'Engelsiz + Sesli Rota';
    if (options.warm) return 'Sıcak / Kış Rotası';
    return 'En Kısa Rota';
  }

  static Color reportColor(
    ReportType type, {
    Brightness brightness = Brightness.light,
  }) {
    final isDark = brightness == Brightness.dark;
    switch (type) {
      case ReportType.ice:
        return isDark ? AppColors.hazardRedDark : AppColors.hazardRed;
      case ReportType.icicle:
        return AppColors.icicleCyan;
      case ReportType.fault:
        return isDark ? AppColors.warningAmberDark : AppColors.warningAmber;
      case ReportType.ringSighting:
        return isDark ? AppColors.infoBlueDark : AppColors.infoBlue;
    }
  }

  static IconData reportIcon(ReportType type) {
    switch (type) {
      case ReportType.ice:
        return Icons.ac_unit_rounded;
      case ReportType.icicle:
        return Icons.warning_amber_rounded;
      case ReportType.fault:
        return Icons.build_circle_rounded;
      case ReportType.ringSighting:
        return Icons.directions_bus_rounded;
    }
  }

  static String reportLabel(ReportType type) {
    switch (type) {
      case ReportType.ice:
        return 'Buzlanma / Kaygan Yol';
      case ReportType.icicle:
        return 'Buz Sarkıtı Tehlikesi';
      case ReportType.fault:
        return 'Arızalı Kampüs Donanımı';
      case ReportType.ringSighting:
        return 'Canlı Ring Bildirimi';
    }
  }

  static Color placeCategoryColor(
    PlaceCategory category, {
    Brightness brightness = Brightness.light,
  }) {
    final isDark = brightness == Brightness.dark;
    switch (category) {
      case PlaceCategory.library:
        return isDark
            ? AppColors.routeAccessibleDark
            : AppColors.routeAccessible;
      case PlaceCategory.dining:
        return isDark ? AppColors.routeWarmDark : AppColors.routeWarm;
      case PlaceCategory.ringStop:
        return isDark ? AppColors.infoBlueDark : AppColors.infoBlue;
      case PlaceCategory.building:
        return isDark ? AppColors.safeGreenDark : AppColors.safeGreen;
      case PlaceCategory.dormitory:
        return isDark ? AppColors.warningAmberDark : AppColors.warningAmber;
    }
  }

  static IconData placeCategoryIcon(PlaceCategory category) {
    switch (category) {
      case PlaceCategory.library:
        return Icons.local_library_rounded;
      case PlaceCategory.dining:
        return Icons.restaurant_rounded;
      case PlaceCategory.ringStop:
        return Icons.directions_bus_filled_rounded;
      case PlaceCategory.building:
        return Icons.school_rounded;
      case PlaceCategory.dormitory:
        return Icons.night_shelter_rounded;
    }
  }

  static String placeCategoryLabel(PlaceCategory category) {
    switch (category) {
      case PlaceCategory.library:
        return 'Kütüphane / Okuma Salonu';
      case PlaceCategory.dining:
        return 'Yemekhane';
      case PlaceCategory.ringStop:
        return 'Ring Durağı';
      case PlaceCategory.building:
        return 'Fakülte / Bina';
      case PlaceCategory.dormitory:
        return 'KYK / Yurt';
    }
  }

  /// Yüzde cinsinden doluluk rengi (0–40 yeşil, 41–75 amber, 76–100 kırmızı).
  static Color occupancyPercentColor(
    int percent, {
    Brightness brightness = Brightness.light,
  }) {
    final isDark = brightness == Brightness.dark;
    if (percent <= 40) {
      return isDark ? AppColors.safeGreenDark : AppColors.safeGreen;
    }
    if (percent <= 75) {
      return isDark ? AppColors.warningAmberDark : AppColors.warningAmber;
    }
    return isDark ? AppColors.hazardRedDark : AppColors.hazardRed;
  }

  static String occupancyPercentLabel(int percent) {
    if (percent <= 40) return 'Sakin (%$percent)';
    if (percent <= 75) return 'Orta (%$percent)';
    return 'Dolu (%$percent)';
  }
}

class AppTheme {
  AppTheme._();

  static ThemeData get highContrastLightTheme {
    const scheme = ColorScheme.light(
      primary: AppColors.winterNavy,
      onPrimary: AppColors.pureWhite,
      secondary: AppColors.routeShortest,
      onSecondary: AppColors.pureWhite,
      tertiary: AppColors.routeWarm,
      onTertiary: AppColors.pureWhite,
      error: AppColors.hazardRed,
      onError: AppColors.pureWhite,
      surface: AppColors.snowWhite,
      onSurface: AppColors.textPrimaryLight,
      surfaceContainerHighest: AppColors.pureWhite,
      outline: AppColors.iceBorder,
    );
    return _buildTheme(scheme);
  }

  static ThemeData get darkWinterTheme {
    const scheme = ColorScheme.dark(
      primary: AppColors.routeShortestDark,
      onPrimary: AppColors.winterNavy,
      secondary: AppColors.routeWarmDark,
      onSecondary: AppColors.winterNavy,
      tertiary: AppColors.routeAccessibleDark,
      onTertiary: AppColors.winterNavy,
      error: AppColors.hazardRedDark,
      onError: AppColors.winterNavy,
      surface: AppColors.winterNavy,
      onSurface: AppColors.textPrimaryDark,
      surfaceContainerHighest: AppColors.slateSurface,
      outline: AppColors.darkIceBorder,
    );
    return _buildTheme(scheme);
  }

  /// `CampusMap` için doğrudan kullanılabilecek Erzurum yüksek kontrastlı `MapStyle`.
  static MapStyle buildWinterMapStyle({
    required RouteOptions routeOptions,
    Brightness brightness = Brightness.light,
  }) {
    final isDark = brightness == Brightness.dark;
    return MapStyle(
      routeColor: AppVisuals.routeColor(routeOptions, brightness: brightness),
      routeWidth: 6.0,
      previousRouteColor:
          (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)
              .withValues(alpha: 0.55),
      blockedColor: isDark ? AppColors.hazardRedDark : AppColors.hazardRed,
      stairsMarker: (context) => Semantics(
        label: 'Merdivenli yol (engelsiz erişime kapalı)',
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: isDark ? AppColors.hazardRedDark : AppColors.hazardRed,
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.pureWhite, width: 2),
          ),
          child: const Icon(
            Icons.stairs_rounded,
            color: AppColors.pureWhite,
            size: 18,
          ),
        ),
      ),
      pathColor: isDark ? AppColors.darkIceBorder : AppColors.iceBorder,
      backgroundColor: isDark ? AppColors.winterNavy : AppColors.snowWhite,
      placeMarker: (context, place) {
        final color = AppVisuals.placeCategoryColor(
          place.category,
          brightness: brightness,
        );
        return Semantics(
          label: place.name,
          button: true,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: isDark ? AppColors.slateSurface : AppColors.pureWhite,
              shape: BoxShape.circle,
              border: Border.all(color: color, width: 2.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.25),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Icon(
              AppVisuals.placeCategoryIcon(place.category),
              color: color,
              size: 22,
            ),
          ),
        );
      },
      reportMarker: (context, report) {
        final color = AppVisuals.reportColor(
          report.type,
          brightness: brightness,
        );
        return Semantics(
          label: AppVisuals.reportLabel(report.type),
          button: true,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: report.verified
                    ? AppColors.pureWhite
                    : AppColors.warningAmber,
                width: 2.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.3),
                  blurRadius: 5,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Icon(
              AppVisuals.reportIcon(report.type),
              color: AppColors.pureWhite,
              size: 22,
            ),
          ),
        );
      },
      userMarker: (context) => Semantics(
        label: 'Mevcut konumunuz',
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: AppColors.infoBlue,
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.pureWhite, width: 3),
            boxShadow: [
              BoxShadow(
                color: AppColors.infoBlue.withValues(alpha: 0.45),
                blurRadius: 10,
                spreadRadius: 2,
              ),
            ],
          ),
        ),
      ),
    );
  }

  static ThemeData _buildTheme(ColorScheme scheme) {
    final isDark = scheme.brightness == Brightness.dark;
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? AppColors.slateSurface : AppColors.winterNavy,
        foregroundColor: AppColors.pureWhite,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: isDark ? AppColors.slateSurface : AppColors.pureWhite,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          side: BorderSide(color: scheme.outline, width: 1.5),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: isDark ? AppColors.slateSurface : AppColors.pureWhite,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppSpacing.radiusLg),
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(
            AppTouchTargets.minTouchTarget,
            AppTouchTargets.primaryCtaHeight,
          ),
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          ),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(
            AppTouchTargets.minTouchTarget,
            AppTouchTargets.minTouchTarget,
          ),
          side: BorderSide(color: scheme.outline, width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          ),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size.square(AppTouchTargets.iconButtonSize),
        ),
      ),
      chipTheme: ChipThemeData(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        side: BorderSide(color: scheme.outline, width: 1.5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark
            ? AppColors.slateSurfaceElevated
            : AppColors.pureWhite,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          borderSide: BorderSide(color: scheme.outline, width: 1.5),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          borderSide: BorderSide(color: scheme.outline, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
      ),
    );
  }
}
