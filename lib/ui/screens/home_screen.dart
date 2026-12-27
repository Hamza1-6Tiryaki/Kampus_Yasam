import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';

/// Geçici iskelet ekranı; harita ekranını Antigravity burada kuracak.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Kampüs Yaşam')),
    body: ref
        .watch(placesProvider)
        .when(
          data: (places) => ListView(
            children: [
              for (final place in places) ListTile(title: Text(place.name)),
            ],
          ),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => const Center(child: Text('Mekânlar yüklenemedi.')),
        ),
  );
}
