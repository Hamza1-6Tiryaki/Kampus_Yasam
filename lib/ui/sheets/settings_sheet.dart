import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../map/map_tiles.dart';
import '../widgets/common.dart';

class SettingsSheet extends ConsumerWidget {
  const SettingsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.8,
    ),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetTitle('Ayarlar'),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Ayrıntılı harita'),
            subtitle: const Text(
              'Kapatırsan harita internet kullanmadan, sade çizilir.',
            ),
            value: ref.watch(tilesEnabledProvider),
            onChanged: (value) =>
                ref.read(tilesEnabledProvider.notifier).state = value,
          ),
          const Divider(),
          const SizedBox(height: 8),
          Text('Hakkında', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          const Text(
            'Kampüs Yaşam, Atatürk Üniversitesi öğrencileri için bir öğrenci '
            'projesidir; üniversitenin resmî uygulaması değildir.\n\n'
            'Harita ve yollar: © OpenStreetMap katkıcıları (ODbL).\n'
            'Ders planları: Atatürk Üniversitesi Ders Bilgi Paketi.\n'
            'Mekân puanları yalnızca öğrenci yorumlarından hesaplanır.',
          ),
        ],
      ),
    ),
  );
}
