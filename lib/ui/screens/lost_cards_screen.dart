import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../sheets/found_card_sheet.dart';
import '../theme/winter_theme.dart';
import '../widgets/community_widgets.dart';
import '../widgets/member_gate.dart';
import '../widgets/ui_labels.dart';

/// Bulunan kartlar. Kartın bırakıldığı yer, ancak adı eşleşene açılır.
class LostCardsScreen extends ConsumerStatefulWidget {
  const LostCardsScreen({super.key});

  @override
  ConsumerState<LostCardsScreen> createState() => _LostCardsScreenState();
}

class _LostCardsScreenState extends ConsumerState<LostCardsScreen> {
  final _name = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _snack(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _run(Future<void> Function(LostCardRepository) action) async {
    if (_busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (!await ensureMember(context, ref) || !mounted) return;
    setState(() => _busy = true);
    String? error;
    try {
      await action(ref.read(lostCardRepositoryProvider));
    } on NotAllowedException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'İşlem yapılamadı. İnternetini kontrol et.';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null) _snack(error);
  }

  Future<void> _reportFound() async {
    if (!await ensureMember(context, ref) || !mounted) return;
    final message = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const FoundCardSheet(),
    );
    if (message != null && mounted) _snack(message);
  }

  Future<void> _close(LostCard card) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Kart sahibine ulaştı mı?'),
        content: const Text('Kayıt ve karttaki ad kalıcı olarak silinir.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Evet, sil'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run((repository) => repository.closeCard(card.id));
  }

  void _navigate(Place place) {
    ref.read(shownEventProvider.notifier).state = null;
    ref.read(selectedBusLineProvider.notifier).state = null;
    ref.read(homeTabProvider.notifier).state = 0;
    ref.read(destinationProvider.notifier).state = place;
  }

  Widget _buildSearch(BuildContext context, String? searched, bool hasMatch) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: searched == null
              ? [
                  Text('Kartını mı kaybettin?', style: textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    'Kartta yazan adını gir. Kartın bulunduysa bırakıldığı '
                    'yeri görürsün.',
                    style: textTheme.bodySmall,
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _name,
                    maxLength: LostCard.nameMax,
                    textCapitalization: TextCapitalization.words,
                    autocorrect: false,
                    decoration: const InputDecoration(labelText: 'Ad soyad'),
                  ),
                  FilledButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _run((r) => r.searchByName(_name.text.trim())),
                    icon: const Icon(Icons.search_rounded),
                    label: const Text('Kartımı ara'),
                  ),
                ]
              : [
                  Text(
                    '$searched adına bakılıyor',
                    style: textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    hasMatch
                        ? 'Eşleşen kart aşağıda.'
                        : 'Henüz bulunmadı. 30 gün içinde bulunursa bu sayfada '
                              'çıkar ve alt menüde işaret görürsün.',
                    style: textTheme.bodySmall,
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _busy
                          ? null
                          : () => _run((r) => r.stopSearch()),
                      child: const Text('Aramayı durdur'),
                    ),
                  ),
                ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final searched = ref.watch(searchedCardNameProvider).valueOrNull;
    final places = {
      for (final p in ref.watch(placesProvider).valueOrNull ?? const <Place>[])
        p.id: p,
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Kayıp Kartlar')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _reportFound,
        backgroundColor: WinterColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_card_rounded),
        label: const Text('Kart buldum'),
      ),
      body: ref
          .watch(lostCardsProvider)
          .when(
            skipError: true,
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => PageMessage(
              icon: Icons.cloud_off_rounded,
              title: 'Kartlar yüklenemedi',
              message: 'Bağlantı gelince kendiliğinden yenilenir.',
              onRetry: () => ref.invalidate(lostCardRepositoryProvider),
            ),
            data: (cards) => ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                8,
                16,
                96 + MediaQuery.viewInsetsOf(context).bottom,
              ),
              children: [
                _buildSearch(context, searched, cards.any((c) => c.isMatch)),
                const SizedBox(height: 16),
                Text(
                  'Bulunan kartlar',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (cards.isEmpty)
                  Text(
                    'Şu an bildirilen kart yok.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                for (final card in cards) ...[
                  _LostCardTile(
                    card: card,
                    foundAt: places[card.foundPlaceId],
                    deliveredTo: places[card.deliveredPlaceId],
                    onNavigate: _navigate,
                    onClose: _busy ? null : () => _close(card),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ),
          ),
    );
  }
}

class _LostCardTile extends StatelessWidget {
  const _LostCardTile({
    required this.card,
    required this.foundAt,
    required this.deliveredTo,
    required this.onNavigate,
    required this.onClose,
  });

  final LostCard card;
  final Place? foundAt;
  final Place? deliveredTo;
  final ValueChanged<Place> onNavigate;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final deliveredTo = this.deliveredTo;
    return Card(
      color: card.isMatch ? WinterColors.safeSoft : null,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  lostCardKindIcon(card.kind),
                  size: 32,
                  color: WinterColors.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${lostCardKindLabel(card.kind)} · ${card.maskedName}',
                        style: textTheme.titleMedium,
                      ),
                      Text(
                        [
                          if (foundAt case final place?)
                            '${place.name} yakınında bulundu',
                          formatRelativeTime(
                            card.createdAt,
                            DateTime.now().toUtc(),
                          ),
                        ].join(' · '),
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (card.isMatch || card.mayBeMine || card.isMine) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: card.isMatch
                    ? const InfoPill(
                        icon: Icons.check_circle_rounded,
                        label: 'Aradığın adla eşleşti',
                        background: WinterColors.surface,
                        border: WinterColors.safe,
                      )
                    : card.mayBeMine
                    ? const InfoPill(
                        icon: Icons.help_rounded,
                        label: 'Senin olabilir: yukarıdan adını ara',
                        background: WinterColors.pendingSoft,
                        border: WinterColors.pending,
                      )
                    : const InfoPill(label: 'Sen bildirdin'),
              ),
            ],
            if (card.canClose) ...[
              const SizedBox(height: 8),
              Text(
                'Bırakıldığı yer: '
                '${deliveredTo?.name ?? 'Yeri haritada bulunamadı'} · '
                '${card.deliveryNote}',
                style: textTheme.bodyLarge,
              ),
              if (card.isMatch) ...[
                const SizedBox(height: 4),
                Text(
                  card.kind == LostCardKind.bank
                      ? 'Önce bankanı arayıp kartını kapattır. Teslim alırken '
                            'kimliğini göster.'
                      : 'Teslim alırken kimliğini ya da seni tanıtan başka '
                            'bir belgeyi göster.',
                  style: textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (card.isMatch &&
                      deliveredTo != null &&
                      deliveredTo.nodeId != null)
                    FilledButton.icon(
                      onPressed: () => onNavigate(deliveredTo),
                      icon: const Icon(Icons.directions_walk_rounded),
                      label: const Text('Yol tarifi'),
                    ),
                  OutlinedButton(
                    onPressed: onClose,
                    child: Text(
                      card.isMatch ? 'Kartımı aldım' : 'Sahibine ulaştı',
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
