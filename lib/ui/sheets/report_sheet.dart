import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../theme/winter_theme.dart';
import '../widgets/ui_labels.dart';

class ReportSheet extends ConsumerStatefulWidget {
  const ReportSheet({super.key, required this.position});

  final LatLng position;

  @override
  ConsumerState<ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends ConsumerState<ReportSheet> {
  ReportType _type = ReportType.ice;
  int _severity = 3;
  bool _busy = false;
  Report? _duplicate;
  String? _message;
  bool _isError = false;

  Future<void> _continueFlow() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
      _isError = false;
    });

    try {
      final planner = await ref.read(routePlannerProvider.future);
      final reports = await ref.read(reportsProvider.future);
      final now = DateTime.now().toUtc();

      final duplicate = planner.findDuplicate(
        type: _type,
        position: widget.position,
        reports: reports,
        now: now,
      );

      if (duplicate != null) {
        if (mounted) {
          setState(() {
            _duplicate = duplicate;
            _busy = false;
          });
        }
        return;
      }

      final photo = await ref.read(photoCaptureProvider).captureAndCheck();
      if (!mounted) return;

      switch (photo.check) {
        case PhotoCheck.cancelled:
          setState(() {
            _message = 'Fotoğraf çekimi iptal edildi.';
            _isError = false;
            _busy = false;
          });
          return;
        case PhotoCheck.rejected:
          setState(() {
            _message =
                'Fotoğraf doğrulanamadı. Lütfen durumu net gösteren canlı bir fotoğraf çek.'
                '${photo.seen.isEmpty ? '' : '\nTelefonun gördüğü: ${photo.seen.take(4).join(', ')}'}';
            _isError = true;
            _busy = false;
          });
          return;
        case PhotoCheck.accepted:
          final edgeId = planner.nearestEdgeId(widget.position);
          await ref
              .read(reportRepositoryProvider)
              .submit(
                ReportDraft(
                  type: _type,
                  position: widget.position,
                  severity: _severity,
                  nearestEdgeId: edgeId,
                  photoPath: photo.path,
                ),
              );
          if (mounted) {
            Navigator.of(context).maybePop(
              !_type.affectsRoute
                  ? 'İhbar gönderildi.'
                  : edgeId == null
                  ? 'İhbar gönderildi. Kampüs yollarına uzak olduğu için rotayı etkilemez.'
                  : 'İhbar gönderildi. İkinci kişi doğrulayınca rotaya yansır.',
            );
          }
      }
    } on ReportQueuedException {
      if (mounted) {
        Navigator.of(context).maybePop(
          'İnternet yok. İhbarın telefonda bekliyor, bağlantı gelince '
          'gönderilecek.',
        );
      }
    } on NotAllowedException catch (e) {
      if (mounted) {
        setState(() {
          _message = e.message;
          _isError = true;
          _busy = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _message = 'İhbar şu an gönderilemiyor. Lütfen tekrar dene.';
          _isError = true;
          _busy = false;
        });
      }
    }
  }

  Future<void> _voteDuplicate({required bool stillThere}) async {
    final duplicate = _duplicate;
    if (duplicate == null || _busy) return;
    setState(() {
      _busy = true;
      _message = null;
      _isError = false;
    });
    try {
      await ref
          .read(reportRepositoryProvider)
          .vote(duplicate.id, stillThere: stillThere);
      if (mounted) {
        Navigator.of(context).maybePop('Oyun kaydedildi.');
      }
    } on NotAllowedException catch (e) {
      if (mounted) {
        setState(() {
          _message = e.message;
          _isError = true;
          _busy = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _message = 'Oyun kaydedilemedi. Lütfen tekrar dene.';
          _isError = true;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.85;
    final duplicate = _duplicate;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        child: duplicate != null
            ? _DuplicateConfirmView(
                report: duplicate,
                busy: _busy,
                message: _message,
                onStillThere: () => _voteDuplicate(stillThere: true),
                onCleared: () => _voteDuplicate(stillThere: false),
                onClose: () => Navigator.of(context).maybePop(),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Yeni ihbar',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      Semantics(
                        button: true,
                        label: 'İhbar penceresini kapat',
                        child: IconButton(
                          onPressed: () => Navigator.of(context).maybePop(),
                          tooltip: 'Kapat',
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Tür seç',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final type in ReportType.values)
                        _TypeButton(
                          type: type,
                          selected: _type == type,
                          onTap: () {
                            if (!_busy) setState(() => _type = type);
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Şiddet: $_severity/5 (${severityLabel(_severity)})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (var level = 1; level <= 5; level++)
                        Semantics(
                          button: true,
                          selected: _severity == level,
                          label: 'Şiddet $level, ${severityLabel(level)}',
                          child: Material(
                            color: _severity == level
                                ? WinterColors.primary
                                : WinterColors.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: _severity == level
                                    ? WinterColors.primary
                                    : WinterColors.border,
                                width: 1.5,
                              ),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () {
                                if (!_busy) setState(() => _severity = level);
                              },
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minWidth: 48,
                                  minHeight: 48,
                                ),
                                child: Center(
                                  widthFactor: 1,
                                  heightFactor: 1,
                                  child: Text(
                                    '$level',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: _severity == level
                                          ? Colors.white
                                          : WinterColors.ink,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (_message != null) ...[
                    const SizedBox(height: 14),
                    Semantics(
                      liveRegion: true,
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _isError
                              ? WinterColors.hazardSoft
                              : WinterColors.pendingSoft,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _isError
                                ? WinterColors.hazard
                                : WinterColors.pending,
                            width: 1.5,
                          ),
                        ),
                        child: Text(
                          _message!,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: WinterColors.ink,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _busy ? null : _continueFlow,
                    icon: const Icon(Icons.camera_alt_rounded),
                    label: Text(_busy ? 'Kontrol ediliyor...' : 'Devam et'),
                  ),
                ],
              ),
      ),
    );
  }
}

class _DuplicateConfirmView extends StatelessWidget {
  const _DuplicateConfirmView({
    required this.report,
    required this.busy,
    required this.message,
    required this.onStillThere,
    required this.onCleared,
    required this.onClose,
  });

  final Report report;
  final bool busy;
  final String? message;
  final VoidCallback onStillThere;
  final VoidCallback onCleared;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Icon(reportTypeIcon(report.type), color: WinterColors.hazard),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Hâlâ var mı?',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          Semantics(
            button: true,
            label: 'Kapat',
            child: IconButton(
              onPressed: onClose,
              tooltip: 'Kapat',
              icon: const Icon(Icons.close_rounded),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: WinterColors.pendingSoft,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: WinterColors.pending, width: 1.5),
        ),
        child: Text(
          'Yakında zaten bir ${reportTypeLabel(report.type).toLowerCase()} ihbarı var '
          '(Şiddet ${report.severity}/5 · ${report.confirmCount} doğrulama). '
          'Yeni fotoğraf çekmeden durumu onaylayabilirsin.',
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: WinterColors.ink,
          ),
        ),
      ),
      if (message != null) ...[
        const SizedBox(height: 10),
        Text(
          message!,
          style: const TextStyle(
            color: WinterColors.hazard,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
      const SizedBox(height: 14),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          FilledButton.icon(
            onPressed: busy ? null : onStillThere,
            icon: const Icon(Icons.check_rounded),
            label: const Text('Hâlâ var'),
          ),
          OutlinedButton.icon(
            onPressed: busy ? null : onCleared,
            icon: const Icon(Icons.cleaning_services_rounded),
            label: const Text('Temizlendi'),
          ),
        ],
      ),
    ],
  );
}

class _TypeButton extends StatelessWidget {
  const _TypeButton({
    required this.type,
    required this.selected,
    required this.onTap,
  });

  final ReportType type;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: reportTypeLabel(type),
    child: Material(
      color: selected ? WinterColors.primary : WinterColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? WinterColors.primary : WinterColors.border,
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
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  reportTypeIcon(type),
                  size: 20,
                  color: selected ? Colors.white : WinterColors.ink,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    reportTypeLabel(type),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : WinterColors.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
