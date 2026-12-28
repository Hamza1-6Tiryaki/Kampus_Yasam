import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../widgets/ui_labels.dart';

abstract final class WinterColors {
  static const ink = Color(0xFF0E1B2A);
  static const inkMuted = Color(0xFF334155);
  static const surface = Color(0xFFFFFFFF);
  static const snowSurface = Color(0xFFF3F7FA);
  static const mapBackground = Color(0xFFE8F0F6);
  static const mapPath = Color(0xFF475569);
  static const border = Color(0xFF1E293B);
  static const borderSoft = Color(0xFF94A3B8);

  static const primary = Color(0xFF0B4F7A);
  static const primarySoft = Color(0xFFDCEEFB);
  static const warmAccent = Color(0xFF9A3412);
  static const hazard = Color(0xFFB91C1C);
  static const hazardSoft = Color(0xFFFEE2E2);
  static const pending = Color(0xFFB45309);
  static const pendingSoft = Color(0xFFFEF3C7);
  static const safe = Color(0xFF14532D);
  static const safeSoft = Color(0xFFDCFCE7);
  static const ring = Color(0xFF0F5156);
  static const placeDining = Color(0xFF7C2D12);
  static const placeDorm = Color(0xFF1E3A5F);
}

ThemeData winterTheme() {
  const colorScheme = ColorScheme(
    brightness: Brightness.light,
    primary: WinterColors.primary,
    onPrimary: Colors.white,
    primaryContainer: WinterColors.primarySoft,
    onPrimaryContainer: WinterColors.ink,
    secondary: WinterColors.ring,
    onSecondary: Colors.white,
    secondaryContainer: WinterColors.safeSoft,
    onSecondaryContainer: WinterColors.ink,
    error: WinterColors.hazard,
    onError: Colors.white,
    errorContainer: WinterColors.hazardSoft,
    onErrorContainer: WinterColors.ink,
    surface: WinterColors.surface,
    onSurface: WinterColors.ink,
    onSurfaceVariant: WinterColors.inkMuted,
    outline: WinterColors.border,
    outlineVariant: WinterColors.borderSoft,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: WinterColors.snowSurface,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
    textTheme: const TextTheme(
      titleLarge: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w800,
        color: WinterColors.ink,
        letterSpacing: -0.2,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: WinterColors.ink,
      ),
      titleSmall: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: WinterColors.ink,
      ),
      bodyLarge: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w500,
        color: WinterColors.ink,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: WinterColors.ink,
      ),
      bodySmall: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: WinterColors.inkMuted,
      ),
      labelLarge: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: WinterColors.ink,
      ),
    ),
    cardTheme: CardThemeData(
      color: WinterColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: WinterColors.border, width: 1.5),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: WinterColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: WinterColors.border, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: WinterColors.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: WinterColors.ink,
        backgroundColor: WinterColors.surface,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        side: const BorderSide(color: WinterColors.border, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: WinterColors.primary,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: WinterColors.ink,
        minimumSize: const Size(48, 48),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: WinterColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: WinterColors.border, width: 1.5),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: WinterColors.border, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: WinterColors.primary, width: 2.5),
      ),
      hintStyle: const TextStyle(
        color: WinterColors.inkMuted,
        fontWeight: FontWeight.w500,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: WinterColors.surface,
      selectedColor: WinterColors.primary,
      side: const BorderSide(color: WinterColors.border, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      labelStyle: const TextStyle(
        color: WinterColors.ink,
        fontWeight: FontWeight.w700,
      ),
      secondaryLabelStyle: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w700,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: WinterColors.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: WinterColors.primary,
      height: 68,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? Colors.white
              : WinterColors.ink,
        ),
      ),
      labelTextStyle: WidgetStateProperty.all(
        const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: WinterColors.ink,
        ),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? Colors.white
            : WinterColors.ink,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? WinterColors.primary
            : WinterColors.snowSurface,
      ),
      trackOutlineColor: WidgetStateProperty.all(WinterColors.border),
      trackOutlineWidth: WidgetStateProperty.all(1.5),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: WinterColors.ink,
      contentTextStyle: TextStyle(
        color: Colors.white,
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

MapStyle campusMapStyle(BuildContext context) => MapStyle(
  routeColor: WinterColors.primary,
  routeWidth: 6,
  previousRouteColor: WinterColors.ink,
  blockedColor: WinterColors.hazard,
  stairsMarker: (context) => const _StairsPin(),
  pathColor: WinterColors.mapPath,
  backgroundColor: WinterColors.mapBackground,
  placeMarker: (context, place) => _PlacePin(place: place),
  reportMarker: (context, report) => _ReportPin(report: report),
  userMarker: (context) => const _UserLocationPin(),
  eventMarker: (context, event) => _EventPin(event: event),
  markerSize: const Size.square(48),
);

Color _placeColor(PlaceCategory category) => switch (category) {
  PlaceCategory.library => WinterColors.primary,
  PlaceCategory.dining => WinterColors.placeDining,
  PlaceCategory.ringStop => WinterColors.ring,
  PlaceCategory.building => WinterColors.ink,
  PlaceCategory.dormitory => WinterColors.placeDorm,
};

Color _reportAccent(ReportType type) => switch (type) {
  ReportType.ice => WinterColors.hazard,
  ReportType.icicle => WinterColors.hazard,
  ReportType.fault => WinterColors.warmAccent,
  ReportType.ringSighting => WinterColors.ring,
};

class _PlacePin extends ConsumerWidget {
  const _PlacePin({required this.place});

  final Place place;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = _placeColor(place.category);
    // Çok sayıdaki bina, diğer mekânları örtmesin diye küçük çizilir.
    final isSmall =
        place.category == PlaceCategory.building &&
        ref.watch(destinationProvider)?.id != place.id;
    return Semantics(
      button: true,
      label: '${place.name}, ${placeCategoryLabel(place.category)}',
      child: Center(
        child: Container(
          width: isSmall ? 24 : 40,
          height: isSmall ? 24 : 40,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(isSmall ? 7 : 12),
            border: Border.all(color: Colors.white, width: isSmall ? 1.5 : 2.5),
            boxShadow: const [
              BoxShadow(
                color: Color(0x550E1B2A),
                blurRadius: 4,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Icon(
            placeCategoryIcon(place.category),
            color: Colors.white,
            size: isSmall ? 13 : 22,
          ),
        ),
      ),
    );
  }
}

class _ReportPin extends StatelessWidget {
  const _ReportPin({required this.report});

  final Report report;

  @override
  Widget build(BuildContext context) {
    final accent = _reportAccent(report.type);
    final verified = report.verified;
    final statusText = verified ? 'Onaylı ihbar' : 'Onay bekleyen ihbar';

    return Semantics(
      button: true,
      label:
          '${reportTypeLabel(report.type)}, $statusText, şiddet ${report.severity}/5',
      child: Center(
        child: SizedBox(
          width: 44,
          height: 44,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: verified ? accent : WinterColors.pendingSoft,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: verified ? Colors.white : WinterColors.pending,
                    width: verified ? 2.5 : 3,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x660E1B2A),
                      blurRadius: 4,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Icon(
                  reportTypeIcon(report.type),
                  color: verified ? Colors.white : WinterColors.ink,
                  size: 21,
                ),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: verified ? WinterColors.ink : WinterColors.surface,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: verified ? Colors.white : WinterColors.pending,
                      width: 1.5,
                    ),
                  ),
                  child: Icon(
                    verified
                        ? Icons.check_rounded
                        : Icons.question_mark_rounded,
                    size: 11,
                    color: verified ? Colors.white : WinterColors.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UserLocationPin extends StatelessWidget {
  const _UserLocationPin();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Mevcut konumun',
    child: Center(
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: WinterColors.primarySoft,
          shape: BoxShape.circle,
          border: Border.all(color: WinterColors.primary, width: 2),
        ),
        child: Center(
          child: Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: WinterColors.primary,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2.5),
            ),
          ),
        ),
      ),
    ),
  );
}

class _StairsPin extends StatelessWidget {
  const _StairsPin();

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: 'Merdiven, engelsiz geçiş yok',
    child: Center(
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: WinterColors.hazard, width: 3),
        ),
        child: const Icon(
          Icons.stairs_rounded,
          color: WinterColors.hazard,
          size: 24,
        ),
      ),
    ),
  );
}

class _EventPin extends StatelessWidget {
  const _EventPin({required this.event});

  final CampusEvent event;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Etkinlik: ${event.title}',
    child: Center(
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: WinterColors.pending,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [
            BoxShadow(
              color: Color(0x880E1B2A),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Icon(
          eventCategoryIcon(event.category),
          color: Colors.white,
          size: 24,
        ),
      ),
    ),
  );
}
