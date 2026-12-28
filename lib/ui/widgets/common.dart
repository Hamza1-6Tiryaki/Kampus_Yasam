import 'package:flutter/material.dart';

import '../theme/winter_theme.dart';

/// Birden çok ekranın kullandığı küçük parçalar.

/// Alttan açılan pencere.
Future<T?> openSheet<T>(BuildContext context, Widget child) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => child,
    );

void showSnack(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));

/// "Vazgeç" ve [action] düğmeli soru; onaylanırsa true.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String text,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

/// Pencerenin başlığı ve kapatma düğmesi.
class SheetTitle extends StatelessWidget {
  const SheetTitle(this.title, {super.key, this.leading});

  final String title;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (leading case final leading?) ...[leading, const SizedBox(width: 8)],
      Expanded(
        child: Text(title, style: Theme.of(context).textTheme.titleLarge),
      ),
      IconButton(
        onPressed: () => Navigator.of(context).maybePop(),
        tooltip: 'Kapat',
        icon: const Icon(Icons.close_rounded),
      ),
    ],
  );
}

/// Başlığı ve klavyeye göre kayan içeriğiyle alttan açılan form.
class FormSheet extends StatelessWidget {
  const FormSheet({
    super.key,
    required this.title,
    required this.children,
    this.leading,
  });

  final String title;
  final Widget? leading;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      16,
      8,
      16,
      20 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTitle(title, leading: leading),
        const SizedBox(height: 8),
        ...children,
      ],
    ),
  );
}

class FormError extends StatelessWidget {
  const FormError(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Semantics(
      liveRegion: true,
      child: Text(
        message,
        style: const TextStyle(
          color: WinterColors.hazard,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

enum NoticeTone {
  hazard(WinterColors.hazardSoft, WinterColors.hazard),
  warning(WinterColors.pendingSoft, WinterColors.pending),
  info(WinterColors.primarySoft, WinterColors.primary);

  const NoticeTone(this.background, this.border);

  final Color background;
  final Color border;
}

/// Renkli çerçeveli açıklama kutusu; ekran okuyucu değişince okur.
class NoticeBox extends StatelessWidget {
  const NoticeBox(
    this.message, {
    super.key,
    this.detail,
    this.tone = NoticeTone.hazard,
    this.child,
  });

  final String message;
  final String? detail;
  final NoticeTone tone;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tone.border, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(message, style: const TextStyle(fontWeight: FontWeight.w700)),
          if (detail case final detail?) Text(detail),
          ?child,
        ],
      ),
    ),
  );
}

/// Yuvarlatılmış küçük etiket.
class InfoPill extends StatelessWidget {
  const InfoPill({
    super.key,
    required this.label,
    this.icon,
    this.background = WinterColors.snowSurface,
    this.border = WinterColors.borderSoft,
  });

  final String label;
  final IconData? icon;
  final Color background;
  final Color border;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: border, width: 1.2),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 16, color: WinterColors.ink),
          const SizedBox(width: 5),
        ],
        Flexible(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: WinterColors.ink,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Seçilince dolan düğme. Dar yerde yazısı küçülür, taşmaz.
class SelectionButton extends StatelessWidget {
  const SelectionButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.semanticLabel,
    this.elevation = 0,
  });

  final String label;
  final IconData? icon;
  final String? semanticLabel;
  final bool selected;
  final VoidCallback onTap;

  /// Haritanın üstündeki düğmeler gölgeli ve beyaz çerçevelidir.
  final double elevation;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? Colors.white : WinterColors.ink;
    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel ?? label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? WinterColors.primary : WinterColors.surface,
        elevation: elevation,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: !selected
                ? WinterColors.border
                : elevation > 0
                ? Colors.white
                : WinterColors.primary,
            width: 1.5,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 19, color: foreground),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      label,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: foreground,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tek seçimli etiket listesi.
class Choices<T> extends StatelessWidget {
  const Choices({
    super.key,
    required this.values,
    required this.selected,
    required this.label,
    required this.onChanged,
  });

  final Iterable<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final value in values)
        ChoiceChip(
          showCheckmark: false,
          label: Text(label(value)),
          selected: value == selected,
          labelStyle: value == selected
              ? Theme.of(context).chipTheme.secondaryLabelStyle
              : null,
          onSelected: (_) => onChanged(value),
        ),
    ],
  );
}

/// Liste boşken ya da yüklenemezken ortada görünen açıklama.
class PageMessage extends StatelessWidget {
  const PageMessage({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.onRetry,
  });

  final IconData icon;
  final String title;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(32, 24, 32, 96),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: WinterColors.inkMuted),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: onRetry,
              child: const Text('Tekrar dene'),
            ),
          ],
        ],
      ),
    ),
  );
}
