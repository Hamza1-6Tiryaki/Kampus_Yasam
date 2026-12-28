import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../theme/winter_theme.dart';
import '../widgets/ui_labels.dart';
import '../widgets/common.dart';
import 'report_detail_sheet.dart';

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

  void _start() => setState(() {
    _busy = true;
    _message = null;
    _isError = false;
  });

  void _stop(String message, {bool isError = true}) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = message;
      _isError = isError;
    });
  }

  Future<void> _continueFlow() async {
    if (_busy) return;
    _start();
    final repository = ref.read(reportRepositoryProvider);
    final offline = ref.read(connectedProvider).valueOrNull == false;
    final camera = ref.read(
      offline ? photoFilterProvider : photoCaptureProvider,
    );
    try {
      final (planner, reports) = await (
        ref.read(routePlannerProvider.future),
        ref.read(reportsProvider.future),
      ).wait;
      if (!mounted) return;
      final duplicate = planner.findDuplicate(
        type: _type,
        position: widget.position,
        reports: reports,
        now: DateTime.now().toUtc(),
      );
      if (duplicate != null) {
        setState(() {
          _duplicate = duplicate;
          _busy = false;
        });
        return;
      }

      final photo = await camera.captureAndCheck();
      if (!mounted) return;
      if (photo.check == PhotoCheck.cancelled) {
        return _stop('Fotoğraf çekimi iptal edildi.', isError: false);
      }
      if (photo.check == PhotoCheck.rejected) {
        return _stop(
          'Fotoğraf doğrulanamadı. Lütfen durumu net gösteren canlı bir '
          'fotoğraf çek.'
          '${photo.seen.isEmpty ? '' : '\nTelefonun gördüğü: ${photo.seen.take(4).join(', ')}'}',
        );
      }
      final edgeId = planner.nearestEdgeId(widget.position);
      await repository.submit(
        ReportDraft(
          type: _type,
          position: widget.position,
          severity: _severity,
          nearestEdgeId: edgeId,
          photoPath: photo.path,
        ),
      );
      _close(
        !_type.affectsRoute
            ? 'İhbar gönderildi.'
            : edgeId == null
            ? 'İhbar gönderildi. Kampüs yollarına uzak olduğu için rotayı '
                  'etkilemez.'
            : 'İhbar gönderildi. İkinci kişi doğrulayınca rotaya yansır.',
      );
    } on ReportQueuedException {
      _close(
        'İnternet yok. İhbarın telefonda bekliyor, bağlantı gelince '
        'gönderilecek.',
      );
    } on NotAllowedException catch (e) {
      _stop(e.message);
    } catch (_) {
      _stop('İhbar şu an gönderilemiyor. Lütfen tekrar dene.');
    }
  }

  void _close(String message) {
    if (mounted) Navigator.of(context).maybePop(message);
  }

  Future<void> _voteDuplicate({required bool stillThere}) async {
    final duplicate = _duplicate;
    if (duplicate == null || _busy) return;
    _start();
    try {
      await ref
          .read(reportRepositoryProvider)
          .vote(duplicate.id, stillThere: stillThere);
      _close('Oyun kaydedildi.');
    } on NotAllowedException catch (e) {
      _stop(e.message);
    } catch (_) {
      _stop('Oyun kaydedilemedi. Lütfen tekrar dene.');
    }
  }

  @override
  Widget build(BuildContext context) {
    // Çevrimdışı durumda fotoğraf yükleme zaman aşımını atlamak için bağlantıyı canlı tut.
    ref.watch(connectedProvider);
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
                onVote: _voteDuplicate,
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SheetTitle('Yeni ihbar'),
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
                        SelectionButton(
                          label: reportTypeLabel(type),
                          icon: reportTypeIcon(type),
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
                        SelectionButton(
                          label: '$level',
                          semanticLabel:
                              'Şiddet $level, ${severityLabel(level)}',
                          selected: _severity == level,
                          onTap: () {
                            if (!_busy) setState(() => _severity = level);
                          },
                        ),
                    ],
                  ),
                  if (_message case final message?) ...[
                    const SizedBox(height: 14),
                    NoticeBox(
                      message,
                      tone: _isError ? NoticeTone.hazard : NoticeTone.warning,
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
    required this.onVote,
  });

  final Report report;
  final bool busy;
  final String? message;
  final void Function({required bool stillThere}) onVote;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetTitle(
        'Hâlâ var mı?',
        leading: Icon(reportTypeIcon(report.type), color: WinterColors.hazard),
      ),
      const SizedBox(height: 10),
      NoticeBox(
        'Yakında zaten bir ${reportTypeLabel(report.type).toLowerCase()} '
        'ihbarı var (Şiddet ${report.severity}/5 · ${report.confirmCount} '
        'doğrulama). Yeni fotoğraf çekmeden durumu onaylayabilirsin.',
        tone: NoticeTone.warning,
      ),
      const SizedBox(height: 14),
      if (message case final message?) FormError(message),
      ReportVoteButtons(onVote: busy ? null : onVote),
    ],
  );
}
