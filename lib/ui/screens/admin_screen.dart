import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../theme/winter_theme.dart';
import '../widgets/community_widgets.dart';
import '../widgets/ui_labels.dart';

/// Yönetim paneli: özet ve duyuru, kişiler, içerik denetimi.
class AdminScreen extends ConsumerStatefulWidget {
  const AdminScreen({super.key});

  @override
  ConsumerState<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends ConsumerState<AdminScreen> {
  final _announcement = TextEditingController();
  Duration _duration = const Duration(days: 1);
  AdminContentKind? _kind;
  bool _busy = false;

  @override
  void dispose() {
    _announcement.dispose();
    super.dispose();
  }

  Future<bool> _run(
    Future<void> Function(AdminRepository) action,
    String done,
  ) async {
    if (_busy) return false;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _busy = true);
    var message = done;
    var ok = false;
    try {
      await action(ref.read(adminRepositoryProvider)!);
      ok = true;
    } on NotAllowedException catch (e) {
      message = e.message;
    } catch (_) {
      message = 'İşlem yapılamadı. İnternetini kontrol et.';
    }
    if (!mounted) return ok;
    ref.invalidate(adminOverviewProvider);
    setState(() => _busy = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
    return ok;
  }

  Future<bool> _confirm(String title, String text, String action) async =>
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

  Future<void> _remove(AdminContent item, String title) async {
    // null: vazgeçildi, true: ekleyeni de engelle.
    final block = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('İçerik kaldırılsın mı?'),
        content: Text(
          '"$title" herkesten silinir, geri alınamaz.\n\nEkleyeni engellersen '
          'uygulamaya bakabilir ama ihbar, yorum, etkinlik ve başvuru '
          'gönderemez.',
        ),
        actionsOverflowButtonSpacing: 4,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Vazgeç'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: WinterColors.hazard),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Kaldır ve engelle'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Kaldır'),
          ),
        ],
      ),
    );
    if (block == null || !mounted) return;
    await _run(
      (admin) => admin.removeContent(item, blockAuthor: block),
      block ? 'Kaldırıldı, ekleyen engellendi.' : 'İçerik kaldırıldı.',
    );
  }

  Future<void> _signOut() async {
    try {
      await ref.read(adminRepositoryProvider)!.signOut();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Çıkılamadı. İnternetini kontrol et.')),
        );
      }
      return;
    }
    if (!mounted) return;
    ref.invalidate(isAdminProvider);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final overview = ref.watch(adminOverviewProvider);
    final pending = overview.valueOrNull?.pendingStaff ?? 0;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Yönetim paneli'),
          actions: [
            IconButton(
              onPressed: _signOut,
              tooltip: 'Yöneticilikten çık',
              icon: const Icon(Icons.logout_rounded),
            ),
          ],
          bottom: TabBar(
            labelColor: WinterColors.primary,
            unselectedLabelColor: WinterColors.inkMuted,
            labelStyle: const TextStyle(fontWeight: FontWeight.w700),
            tabs: [
              const Tab(text: 'Özet'),
              Tab(text: pending == 0 ? 'Kişiler' : 'Kişiler ($pending)'),
              const Tab(text: 'İçerik'),
            ],
          ),
        ),
        body: overview.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => PageMessage(
            icon: Icons.lock_outline_rounded,
            title: 'Panel açılamadı',
            message: error is NotAllowedException
                ? error.message
                : 'İnternetini kontrol edip tekrar dene.',
            onRetry: () => ref.invalidate(adminOverviewProvider),
          ),
          data: (data) => TabBarView(
            children: [
              for (final children in [
                _summary(context, data),
                _people(context, data),
                _content(context, data),
              ])
                RefreshIndicator(
                  onRefresh: () => ref.refresh(adminOverviewProvider.future),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                    children: children,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget _empty(BuildContext context, String text) =>
      Text(text, style: Theme.of(context).textTheme.bodySmall);

  List<Widget> _summary(BuildContext context, AdminOverview data) {
    final now = DateTime.now().toUtc();
    final active = ref.watch(announcementProvider).valueOrNull;
    return [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (label, value, icon) in [
            ('Üye', data.members, Icons.people_rounded),
            ('Açık ihbar', data.activeReports, Icons.warning_rounded),
            ('Onay bekleyen', data.unverifiedReports, Icons.help_rounded),
            ('Son 7 gün ihbar', data.weekReports, Icons.date_range_rounded),
            ('Bekleyen başvuru', data.openRequests, Icons.forum_rounded),
            ('Etkinlik', data.events, Icons.event_rounded),
            ('Kayıp kart', data.lostCards, Icons.badge_rounded),
            ('Onaysız görevli', data.pendingStaff, Icons.engineering_rounded),
          ])
            _StatTile(label: label, value: value, icon: icon),
        ],
      ),
      _heading(context, 'Duyuru'),
      if (active != null) ...[
        Text('Yayında: ${active.text}'),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: _busy
                ? null
                : () => _run(
                    (admin) => admin.clearAnnouncement(),
                    'Duyuru kaldırıldı. Telefonlardan 20 saniyede düşer.',
                  ),
            child: const Text('Duyuruyu kaldır'),
          ),
        ),
      ],
      TextField(
        controller: _announcement,
        maxLength: Announcement.textMax,
        minLines: 1,
        maxLines: 3,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          labelText: 'Herkesin haritasında görünecek duyuru',
        ),
      ),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final (label, duration) in const [
            ('3 saat', Duration(hours: 3)),
            ('1 gün', Duration(days: 1)),
            ('7 gün', Duration(days: 7)),
          ])
            ChoiceChip(
              showCheckmark: false,
              label: Text(label),
              selected: _duration == duration,
              labelStyle: _duration == duration
                  ? Theme.of(context).chipTheme.secondaryLabelStyle
                  : null,
              onSelected: (_) => setState(() => _duration = duration),
            ),
        ],
      ),
      const SizedBox(height: 8),
      ValueListenableBuilder(
        valueListenable: _announcement,
        builder: (_, value, _) => FilledButton.icon(
          onPressed: _busy || value.text.trim().length < 3
              ? null
              : () async {
                  final ok = await _run(
                    (admin) =>
                        admin.announce(value.text.trim(), duration: _duration),
                    'Duyuru yayınlandı.',
                  );
                  if (ok && mounted) _announcement.clear();
                },
          icon: const Icon(Icons.campaign_rounded),
          label: const Text('Duyuruyu yayınla'),
        ),
      ),
      _heading(context, 'Son yönetici işlemleri'),
      if (data.log.isEmpty) _empty(context, 'Henüz işlem yok.'),
      for (final entry in data.log)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(entry.action),
              Text(
                '${entry.admin} · ${formatRelativeTime(entry.createdAt, now)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
    ];
  }

  List<Widget> _people(BuildContext context, AdminOverview data) => [
    Text('Görevli kayıtları', style: Theme.of(context).textTheme.titleMedium),
    const SizedBox(height: 4),
    _empty(
      context,
      'Onaylamadan önce kişiyi tanıdığından emin ol; adresin sahibi '
      'doğrulanmaz.',
    ),
    const SizedBox(height: 8),
    if (data.staff.isEmpty) _empty(context, 'Kayıtlı görevli yok.'),
    for (final staff in data.staff)
      _AdminCard(
        title: staff.email,
        detail: staff.approved ? 'Onaylı görevli' : 'Onay bekliyor',
        actions: [
          if (staff.approved)
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => _run(
                      (admin) => admin.revokeStaff(staff.email),
                      'Görevli yetkisi alındı.',
                    ),
              child: const Text('Yetkisini al'),
            )
          else ...[
            FilledButton(
              onPressed: _busy
                  ? null
                  : () => _run(
                      (admin) => admin.approveStaff(staff.email),
                      'Görevli onaylandı, artık giriş yapabilir.',
                    ),
              child: const Text('Onayla'),
            ),
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () async {
                      if (await _confirm(
                        'Kayıt silinsin mi?',
                        '${staff.email} yeniden kayıt olmak zorunda kalır.',
                        'Sil',
                      )) {
                        await _run(
                          (admin) => admin.deleteStaff(staff.email),
                          'Kayıt silindi.',
                        );
                      }
                    },
              child: const Text('Kaydı sil'),
            ),
          ],
        ],
      ),
    _heading(context, 'Engellenen kişiler'),
    if (data.blocked.isEmpty) _empty(context, 'Engellenen kişi yok.'),
    for (final person in data.blocked)
      _AdminCard(
        title: person.person,
        detail: 'Kaldırılan içerik: ${person.reason}',
        actions: [
          OutlinedButton(
            onPressed: _busy
                ? null
                : () => _run(
                    (admin) => admin.unblock(person.id),
                    'Engel kaldırıldı.',
                  ),
            child: const Text('Engeli kaldır'),
          ),
        ],
      ),
  ];

  List<Widget> _content(BuildContext context, AdminOverview data) {
    final now = DateTime.now().toUtc();
    final places = {
      for (final p in ref.watch(placesProvider).valueOrNull ?? const <Place>[])
        p.id: p.name,
    };
    final items = [
      for (final item in data.content)
        if (_kind == null || item.kind == _kind) item,
    ];
    return [
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final kind in [null, ...AdminContentKind.values])
            ChoiceChip(
              showCheckmark: false,
              label: Text(kind == null ? 'Hepsi' : adminContentLabel(kind)),
              selected: _kind == kind,
              labelStyle: _kind == kind
                  ? Theme.of(context).chipTheme.secondaryLabelStyle
                  : null,
              onSelected: (_) => setState(() => _kind = kind),
            ),
        ],
      ),
      const SizedBox(height: 12),
      if (items.isEmpty) _empty(context, 'Bu türde içerik yok.'),
      for (final item in items)
        () {
          final title = item.kind == AdminContentKind.report
              ? switch (ReportType.values.asNameMap()[item.title]) {
                  final type? => reportTypeLabel(type),
                  null => item.title,
                }
              : item.title;
          return _AdminCard(
            title: '${adminContentLabel(item.kind)}: $title',
            detail: [
              item.detail,
              ?places[item.placeId],
              formatRelativeTime(item.createdAt, now),
            ].join(' · '),
            imageUrl: item.imageUrl,
            actions: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: WinterColors.hazard,
                ),
                onPressed: _busy ? null : () => _remove(item, title),
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Kaldır'),
              ),
            ],
          );
        }(),
    ];
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final int value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, _) {
      // İki sütun: ekran kenarları 16, aradaki boşluk 8.
      final width = (MediaQuery.sizeOf(context).width - 40) / 2;
      return Container(
        width: width,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: WinterColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: WinterColors.border, width: 1.2),
        ),
        child: Row(
          children: [
            Icon(icon, color: WinterColors.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$value', style: Theme.of(context).textTheme.titleLarge),
                  Text(label, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _AdminCard extends StatelessWidget {
  const _AdminCard({
    required this.title,
    required this.detail,
    required this.actions,
    this.imageUrl,
  });

  final String title;
  final String detail;
  final List<Widget> actions;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 2),
            Text(detail),
            if (imageUrl case final url?) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.network(
                  url,
                  height: 140,
                  cacheHeight: 420,
                  semanticLabel: 'Ekli görsel',
                  errorBuilder: (_, _, _) => const Text('Görsel açılamadı.'),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: actions),
          ],
        ),
      ),
    ),
  );
}
