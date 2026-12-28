import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../sheets/request_sheets.dart';
import '../theme/winter_theme.dart';
import '../widgets/community_widgets.dart';
import '../widgets/member_gate.dart';
import '../widgets/ui_labels.dart';

/// Öğrencide kendi şikâyet ve talepleri, görevlide gelen bütün başvurular.
class RequestsScreen extends ConsumerWidget {
  const RequestsScreen({super.key});

  Future<void> _open(BuildContext context, Widget sheet) async {
    final messenger = ScaffoldMessenger.of(context);
    final message = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => sheet,
    );
    if (message != null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isStaff = ref.watch(userRoleProvider).valueOrNull == UserRole.staff;
    final places = {
      for (final p in ref.watch(placesProvider).valueOrNull ?? const <Place>[])
        p.id: p.name,
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(isStaff ? 'Gelen başvurular' : 'Şikâyet ve Talep'),
      ),
      floatingActionButton: isStaff
          ? null
          : FloatingActionButton.extended(
              onPressed: () async {
                if (!await ensureMember(context, ref) || !context.mounted) {
                  return;
                }
                await _open(context, const RequestFormSheet());
              },
              backgroundColor: WinterColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.edit_rounded),
              label: const Text('Yeni başvuru'),
            ),
      body: ref
          .watch(requestsProvider)
          .when(
            skipError: true,
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => PageMessage(
              icon: Icons.cloud_off_rounded,
              title: 'Başvurular yüklenemedi',
              message: 'Bağlantı gelince kendiliğinden yenilenir.',
              onRetry: () => ref.invalidate(requestRepositoryProvider),
            ),
            data: (requests) => requests.isEmpty
                ? PageMessage(
                    icon: Icons.forum_rounded,
                    title: isStaff ? 'Başvuru yok' : 'Henüz başvurun yok',
                    message: isStaff
                        ? 'Öğrencilerin şikâyet ve talepleri burada görünür.'
                        : 'Kampüsle ilgili bir sorunu ya da isteğini yaz, '
                              'görevlinin yanıtını buradan takip et.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    itemCount: requests.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, i) => _RequestCard(
                      request: requests[i],
                      placeName: places[requests[i].placeId],
                      onAnswer: isStaff
                          ? () => _open(
                              context,
                              AnswerSheet(request: requests[i]),
                            )
                          : null,
                    ),
                  ),
          ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    required this.request,
    required this.placeName,
    required this.onAnswer,
  });

  final CampusRequest request;
  final String? placeName;
  final VoidCallback? onAnswer;

  @override
  Widget build(BuildContext context) {
    final (background, border) = switch (request.status) {
      RequestStatus.received => (WinterColors.snowSurface, WinterColors.border),
      RequestStatus.inReview => (
        WinterColors.pendingSoft,
        WinterColors.pending,
      ),
      RequestStatus.done => (WinterColors.safeSoft, WinterColors.safe),
      RequestStatus.declined => (WinterColors.hazardSoft, WinterColors.hazard),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                InfoPill(
                  label: requestStatusLabel(request.status),
                  background: background,
                  border: border,
                ),
                InfoPill(
                  label:
                      '${requestKindLabel(request.kind)} · '
                      '${requestCategoryLabel(request.category)}',
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(request.text, style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 6),
            Text(
              [
                ?placeName,
                formatRelativeTime(request.createdAt, DateTime.now().toUtc()),
              ].join(' · '),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (request.reply.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: WinterColors.primarySoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text('Görevlinin yanıtı: ${request.reply}'),
              ),
            ],
            if (onAnswer != null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: onAnswer,
                icon: const Icon(Icons.reply_rounded),
                label: const Text('Yanıtla'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
