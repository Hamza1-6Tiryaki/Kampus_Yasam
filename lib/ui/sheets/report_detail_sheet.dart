import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../theme/winter_theme.dart';
import '../widgets/member_gate.dart';
import '../widgets/ui_labels.dart';

class ReportDetailSheet extends ConsumerStatefulWidget {
  const ReportDetailSheet({super.key, required this.report});

  final Report report;

  @override
  ConsumerState<ReportDetailSheet> createState() => _ReportDetailSheetState();
}

class _ReportDetailSheetState extends ConsumerState<ReportDetailSheet> {
  bool _busy = false;
  String? _message;

  Future<void> _vote(String reportId, {required bool stillThere}) async {
    if (_busy) return;
    if (!await ensureMember(context, ref) || !mounted) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await ref
          .read(reportRepositoryProvider)
          .vote(reportId, stillThere: stillThere);
      if (mounted) {
        setState(() {
          _message = stillThere
              ? 'Doğrulama oyun kaydedildi.'
              : 'Temizlendi oyun kaydedildi.';
          _busy = false;
        });
      }
    } on NotAllowedException catch (e) {
      if (mounted) {
        setState(() {
          _message = e.message;
          _busy = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _message = 'Oy kaydedilemedi.';
          _busy = false;
        });
      }
    }
  }

  Future<void> _resolve(String reportId) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await ref.read(reportRepositoryProvider).resolve(reportId);
      if (mounted) {
        Navigator.of(context).maybePop('İhbar çözüldü olarak kapatıldı.');
      }
    } on NotAllowedException catch (e) {
      if (mounted) {
        setState(() {
          _message = e.message;
          _busy = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _message = 'İhbar kapatılamadı.';
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeReports = ref.watch(reportsProvider).valueOrNull;
    final current = activeReports == null
        ? widget.report
        : activeReports.where((r) => r.id == widget.report.id).firstOrNull;
    final role = ref.watch(userRoleProvider).valueOrNull ?? UserRole.student;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.8;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        child: current == null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Bu ihbar kapandı.',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    child: const Text('Kapat'),
                  ),
                ],
              )
            : _buildDetails(context, current, role),
      ),
    );
  }

  Widget _buildDetails(BuildContext context, Report report, UserRole role) {
    final nowUtc = DateTime.now().toUtc();
    final verified = report.verified;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              reportTypeIcon(report.type),
              color: verified ? WinterColors.hazard : WinterColors.pending,
              size: 26,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                reportTypeLabel(report.type),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            Semantics(
              button: true,
              label: 'İhbar ayrıntısını kapat',
              child: IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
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
            color: verified
                ? WinterColors.hazardSoft
                : WinterColors.pendingSoft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: verified ? WinterColors.hazard : WinterColors.pending,
              width: 1.5,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    verified
                        ? Icons.verified_rounded
                        : Icons.hourglass_top_rounded,
                    size: 18,
                    color: WinterColors.ink,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      verified
                          ? 'Onaylı ihbar (${report.confirmCount} kişi)'
                          : 'Onay bekliyor (${report.confirmCount}/${Report.verifyThreshold} kişi)',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: WinterColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
              if (report.type.affectsRoute) ...[
                const SizedBox(height: 4),
                Text(
                  report.nearestEdgeId == null
                      ? 'Kampüs yollarına uzak olduğu için rotayı etkilemez.'
                      : verified
                      ? 'Sıcak ve Engelsiz rotalarda hesaba katılıyor.'
                      : 'Rotayı etkilemesi için 2 farklı kullanıcının doğrulaması gerekir.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (report.photoUrl case final photo? when photo.trim().isNotEmpty) ...[
          _ReportPhotoPreview(
            photoUrl: photo.trim(),
            semanticLabel: '${reportTypeLabel(report.type)} ihbar fotoğrafı',
          ),
          const SizedBox(height: 12),
        ],
        Wrap(
          spacing: 12,
          runSpacing: 6,
          children: [
            Text(
              'Şiddet: ${report.severity}/5 (${severityLabel(report.severity)})',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(
              formatRelativeTime(report.createdAt, nowUtc),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            Text(
              formatRemainingTime(report.expiresAt, nowUtc),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        if (report.dismissCount > 0) ...[
          const SizedBox(height: 6),
          Text(
            '${report.dismissCount} kişi temizlendi olarak işaretledi.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: 14),
        Text('Hâlâ var mı?', style: Theme.of(context).textTheme.titleMedium),
        if (report.type != ReportType.ringSighting) ...[
          const SizedBox(height: 4),
          Text(
            'Kimse doğrulamazsa süresi dolunca haritadan kalkar.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () => _vote(report.id, stillThere: true),
              icon: const Icon(Icons.check_rounded),
              label: const Text('Hâlâ var'),
            ),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => _vote(report.id, stillThere: false),
              icon: const Icon(Icons.cleaning_services_rounded),
              label: const Text('Temizlendi'),
            ),
          ],
        ),
        if (role == UserRole.staff) ...[
          const SizedBox(height: 14),
          const Divider(),
          const SizedBox(height: 10),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: WinterColors.safe,
              foregroundColor: Colors.white,
            ),
            onPressed: _busy ? null : () => _resolve(report.id),
            icon: const Icon(Icons.task_alt_rounded),
            label: const Text('Tuzlandı / Çözüldü'),
          ),
        ],
        if (_message != null) ...[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Text(
              _message!,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: WinterColors.primary,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _ReportPhotoPreview extends StatelessWidget {
  const _ReportPhotoPreview({
    required this.photoUrl,
    required this.semanticLabel,
  });

  final String photoUrl;
  final String semanticLabel;

  bool get _isNetwork =>
      photoUrl.startsWith('https://') || photoUrl.startsWith('http://');

  void _openFullScreen(BuildContext context, Widget image) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            InteractiveViewer(
              minScale: 1,
              maxScale: 4,
              child: Center(child: image),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton.filled(
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black.withValues(alpha: 0.7),
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.of(context).maybePop(),
                tooltip: 'Kapat',
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImage({required BoxFit fit}) {
    if (_isNetwork) {
      return Image.network(
        photoUrl,
        fit: fit,
        width: double.infinity,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return const SizedBox(
            height: 168,
            child: Center(child: CircularProgressIndicator()),
          );
        },
        errorBuilder: (_, _, _) => const _PhotoUnavailableBox(),
      );
    }
    final file = File(photoUrl);
    if (!file.existsSync()) return const _PhotoUnavailableBox();
    return Image.file(
      file,
      fit: fit,
      width: double.infinity,
      errorBuilder: (_, _, _) => const _PhotoUnavailableBox(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final preview = _buildImage(fit: BoxFit.cover);
    return Semantics(
      button: true,
      image: true,
      label: '$semanticLabel. Büyütmek için dokun.',
      child: Material(
        color: WinterColors.snowSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: WinterColors.border, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () =>
              _openFullScreen(context, _buildImage(fit: BoxFit.contain)),
          child: SizedBox(height: 168, width: double.infinity, child: preview),
        ),
      ),
    );
  }
}

class _PhotoUnavailableBox extends StatelessWidget {
  const _PhotoUnavailableBox();

  @override
  Widget build(BuildContext context) => Container(
    height: 112,
    padding: const EdgeInsets.all(12),
    color: WinterColors.snowSurface,
    child: const Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.broken_image_outlined, color: WinterColors.inkMuted),
        SizedBox(width: 8),
        Flexible(
          child: Text(
            'Fotoğraf şu an yüklenemedi.',
            style: TextStyle(
              color: WinterColors.inkMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}
