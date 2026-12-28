import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/app_config.dart';
import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../../map/map_tiles.dart';
import '../theme/winter_theme.dart';
import '../widgets/common.dart';

class DemoPanelSheet extends ConsumerWidget {
  const DemoPanelSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(demoRoleProvider);
    final tilesEnabled = ref.watch(tilesEnabledProvider);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.8;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SheetTitle(
              'Sunum Paneli (Demo)',
              leading: Icon(Icons.tune_rounded, color: WinterColors.primary),
            ),
            const SizedBox(height: 10),
            const NoticeBox(
              'Demo modu: Bu ayarlar yalnızca sunum ve test amaçlıdır. '
              'Harita ve yollar OpenStreetMap verisidir; puan, yorum '
              've menü örnektir.',
              tone: NoticeTone.warning,
            ),
            const SizedBox(height: 16),
            // Sunucu varsa rol, giriş yapılan hesaptan gelir.
            if (ref.watch(authServiceProvider) == null) ...[
              Text('Demo rolü', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  SelectionButton(
                    label: 'Öğrenci',
                    semanticLabel: 'Öğrenci rolü',
                    icon: Icons.school_rounded,
                    selected: role == UserRole.student,
                    onTap: () => ref.read(demoRoleProvider.notifier).state =
                        UserRole.student,
                  ),
                  SelectionButton(
                    label: 'Görevli',
                    semanticLabel: 'Görevli rolü',
                    icon: Icons.engineering_rounded,
                    selected: role == UserRole.staff,
                    onTap: () => ref.read(demoRoleProvider.notifier).state =
                        UserRole.staff,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Görevli rolü ihbarlarda "Tuzlandı / Çözüldü" düğmesini gösterir. '
                'Yetkiyi sunucu denetler.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
            ],
            Text('Konumum', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final point in [null, ...AppConfig.demoWaypoints])
                  ChoiceChip(
                    label: Text(point?.label ?? 'Gerçek GPS'),
                    selected: ref.watch(demoWaypointProvider)?.id == point?.id,
                    onSelected: (_) =>
                        ref.read(demoWaypointProvider.notifier).state = point,
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Bir nokta seçersen konumun sunum için orada sayılır.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            const _PhotoFilterTest(),
            const SizedBox(height: 16),
            const Divider(),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Harita karoları (OpenStreetMap)',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Kapalıyken çevrimdışı şematik harita çizilir.',
              ),
              value: tilesEnabled,
              onChanged: (value) =>
                  ref.read(tilesEnabledProvider.notifier).state = value,
            ),
          ],
        ),
      ),
    );
  }
}

/// Sahneden önce prova: fotoğraf çeker, filtrenin ne gördüğünü ve kararını
/// yazar. İhbar göndermez.
class _PhotoFilterTest extends ConsumerStatefulWidget {
  const _PhotoFilterTest();

  @override
  ConsumerState<_PhotoFilterTest> createState() => _PhotoFilterTestState();
}

class _PhotoFilterTestState extends ConsumerState<_PhotoFilterTest> {
  bool _busy = false;
  String? _result;

  Future<void> _run() async {
    setState(() => _busy = true);
    String? result;
    try {
      final photo = await ref.read(photoFilterProvider).captureAndCheck();
      final verdict = switch (photo.check) {
        PhotoCheck.accepted => 'KABUL',
        PhotoCheck.rejected => 'RET',
        PhotoCheck.cancelled => null,
      };
      if (verdict != null) {
        final seen = photo.seen.isEmpty ? 'hiçbir şey' : photo.seen.join(', ');
        result = '$verdict. Görülen: $seen';
      }
    } catch (_) {
      result = 'Kamera ya da filtre çalışmadı.';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _result = result;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Fotoğraf filtresi', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: _busy ? null : _run,
        icon: const Icon(Icons.camera_alt_rounded),
        label: Text(_busy ? 'Kontrol ediliyor...' : 'İhbar göndermeden dene'),
      ),
      if (_result case final result?) ...[
        const SizedBox(height: 8),
        Semantics(liveRegion: true, child: Text(result)),
      ],
    ],
  );
}
