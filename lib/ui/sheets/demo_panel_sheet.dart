import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/app_config.dart';
import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../../map/map_tiles.dart';
import '../theme/winter_theme.dart';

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
            Row(
              children: [
                const Icon(Icons.tune_rounded, color: WinterColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Sunum Paneli (Demo)',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                Semantics(
                  button: true,
                  label: 'Sunum panelini kapat',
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
                color: WinterColors.pendingSoft,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: WinterColors.pending, width: 1.5),
              ),
              child: const Text(
                'Demo modu: Bu ayarlar yalnızca sunum ve test amaçlıdır. '
                'Harita ve yollar OpenStreetMap verisidir; puan, yorum, menü ve '
                'doluluk tahminleri örnektir.',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: WinterColors.ink,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text('Demo rolü', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _RoleChoiceButton(
                  label: 'Öğrenci',
                  icon: Icons.school_rounded,
                  selected: role == UserRole.student,
                  onTap: () => ref.read(demoRoleProvider.notifier).state =
                      UserRole.student,
                ),
                _RoleChoiceButton(
                  label: 'Görevli',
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
              'Gerçek yetki sunucuda denetlenmelidir.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            if (ref.watch(liveBackendProvider)?.userId case final id?) ...[
              SelectableText(
                'Sunucu kimliğin: $id\nGörevli yetkisi için Supabase panelindeki '
                'staff tablosuna eklenmeli.',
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

class _RoleChoiceButton extends StatelessWidget {
  const _RoleChoiceButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: '$label rolü',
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
          constraints: const BoxConstraints(minHeight: 48, minWidth: 112),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: selected ? Colors.white : WinterColors.ink,
                ),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : WinterColors.ink,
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
