import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../../services/assistant.dart';
import '../sheets/program_sheet.dart';
import '../sheets/request_sheets.dart';
import '../sheets/student_status_sheet.dart';
import '../theme/winter_theme.dart';
import '../widgets/common.dart';
import '../widgets/community_widgets.dart';
import '../widgets/member_gate.dart';

/// AtaAsistan sohbeti. Mesajlar kaydedilmez; sayfa kapanınca silinir.
class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  static const _examples = [
    'Raporluydum, vizeye giremedim',
    'Finaller ne zaman?',
    'Veri Yapıları\'nda bu hafta ne işleniyor?',
    'Agnom 1.87, ders alabilir miyim?',
    'ÇAP yapabilir miyim?',
    'Öğrenci belgesini nereden alırım?',
  ];

  final _input = TextEditingController();
  final _scroll = ScrollController();

  /// Soru ve cevabı, eskiden yeniye.
  final _messages = <(String, AssistantReply)>[];
  final _keys = <GlobalKey>[];

  /// Bir kez seçilince sonraki cevaplarda da kullanılır.
  CampusUnit? _faculty;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Yeni cevabı ekler ve ekrana sığmasa bile başından gösterir.
  void _add(String question, AssistantReply reply) {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    final key = GlobalKey();
    setState(() {
      _messages.add((question, reply));
      _keys.add(key);
      if (reply.unit case final unit? when unit.isFaculty) _faculty = unit;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (key.currentContext case final item?) {
        Scrollable.ensureVisible(
          item,
          alignment: 1,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _ask(Assistant assistant, String text) {
    final question = text.trim();
    if (question.isEmpty) return;
    _input.clear();
    _add(
      question,
      assistant.reply(
        question,
        now: DateTime.now(),
        programId: ref.read(studyProgramProvider),
      ),
    );
  }

  /// Bölüm seçilince aynı soru yeniden cevaplanır.
  Future<void> _pickProgram(Assistant assistant, String question) async {
    final id = await openSheet<String>(
      context,
      ProgramSheet(assistant.courses!.catalog.programs),
    );
    if (id == null || !mounted) return;
    ref.read(studyProgramProvider.notifier).state = id;
    _ask(assistant, question);
  }

  Future<void> _askStaff(String question) async {
    if (!await ensureMember(context) || !mounted) return;
    final message = await openSheet<String>(
      context,
      RequestFormSheet(
        initialText: question,
        initialKind: RequestKind.request,
        initialCategory: RequestCategory.other,
      ),
    );
    if (message != null && mounted) showSnack(context, message);
  }

  void _navigate(Place place) {
    ref.read(shownEventProvider.notifier).state = null;
    ref.read(selectedBusLineProvider.notifier).state = null;
    ref.read(homeTabProvider.notifier).state = 0;
    ref.read(destinationProvider.notifier).state = place;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final assistant = ref.watch(assistantProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('AtaAsistan')),
      body: assistant.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => PageMessage(
          icon: Icons.error_outline_rounded,
          title: 'AtaAsistan açılamadı',
          message: 'Uygulamayı kapatıp yeniden aç.',
          onRetry: () => ref.invalidate(assistantProvider),
        ),
        data: (assistant) => SafeArea(
          child: Column(
            children: [
              Expanded(
                child: _messages.isEmpty
                    ? _buildWelcome(assistant)
                    : ListView.builder(
                        controller: _scroll,
                        reverse: true,
                        padding: const EdgeInsets.all(16),
                        itemCount: _messages.length,
                        itemBuilder: (_, i) {
                          final index = _messages.length - 1 - i;
                          final (question, reply) = _messages[index];
                          // Açılan ayrıntı, yeni mesaj gelince ona geçmesin.
                          return KeyedSubtree(
                            key: _keys[index],
                            child: _buildExchange(assistant, question, reply),
                          );
                        },
                      ),
              ),
              _buildInput(assistant),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWelcome(Assistant assistant) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const Icon(
        Icons.support_agent_rounded,
        size: 56,
        color: WinterColors.primary,
      ),
      const SizedBox(height: 12),
      Text(
        'Derdini kendi cümlelerinle yaz',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 6),
      Text(
        'Cevaplar yönetmeliklerden, akademik takvimden ve Ders Bilgi '
        'Paketi\'nden gelir. Soruların telefonundan çıkmaz.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 20),
      for (final example in _examples)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft),
            onPressed: () => _ask(assistant, example),
            child: Text(example),
          ),
        ),
    ],
  );

  Widget _buildInput(Assistant assistant) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            controller: _input,
            maxLength: 300,
            minLines: 1,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.send,
            onSubmitted: (text) => _ask(assistant, text),
            decoration: const InputDecoration(
              hintText: 'Sorunu yaz...',
              counterText: '',
            ),
          ),
        ),
        IconButton(
          onPressed: () => _ask(assistant, _input.text),
          tooltip: 'Gönder',
          color: WinterColors.primary,
          icon: const Icon(Icons.send_rounded),
        ),
      ],
    ),
  );

  Widget _buildExchange(
    Assistant assistant,
    String question,
    AssistantReply reply,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final unit = reply.unit ?? (reply.asksFaculty ? _faculty : null);
    // Tarih sorulunca önce tarih, kural sorulunca önce yorum gelir.
    final commentFirst = reply.comment != null && reply.source?.article != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Container(
            margin: const EdgeInsets.only(left: 48, bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: WinterColors.primary,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(question, style: const TextStyle(color: Colors.white)),
          ),
        ),
        Semantics(
          liveRegion: true,
          child: Card(
            margin: const EdgeInsets.only(right: 16, bottom: 20),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (reply.title case final title?) ...[
                    Text(title, style: textTheme.titleMedium),
                    const SizedBox(height: 6),
                  ],
                  if (commentFirst) ...[
                    _CommentBox(reply.comment!),
                    const SizedBox(height: 10),
                  ],
                  Text(reply.text, style: textTheme.bodyLarge),
                  for (final topic in reply.choices)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: OutlinedButton(
                        onPressed: () => _add(
                          topic.title,
                          assistant.answer(
                            topic,
                            now: DateTime.now(),
                            question: question,
                          ),
                        ),
                        child: Text(topic.title),
                      ),
                    ),
                  for (final suggestion in reply.suggestions)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: OutlinedButton(
                        onPressed: () => _ask(assistant, suggestion),
                        child: Text(suggestion),
                      ),
                    ),
                  if (reply.asksProgram)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: FilledButton.icon(
                        onPressed: () => _pickProgram(assistant, question),
                        icon: const Icon(Icons.school_rounded),
                        label: const Text('Bölümünü seç'),
                      ),
                    ),
                  if (reply.comment != null && !commentFirst) ...[
                    const SizedBox(height: 10),
                    _CommentBox(reply.comment!),
                  ],
                  if (reply.source case final source?) ...[
                    const SizedBox(height: 10),
                    _SourceBox(source, detail: reply.detail),
                  ],
                  if (reply.programId != null)
                    TextButton.icon(
                      onPressed: () => _pickProgram(assistant, question),
                      icon: const Icon(Icons.school_rounded),
                      label: const Text('Başka bölüm seç'),
                    ),
                  if (reply.hasCheck)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: FilledButton.icon(
                        onPressed: () => openSheet<void>(
                          context,
                          StudentStatusSheet(gpa: reply.gpa),
                        ),
                        icon: const Icon(Icons.fact_check_rounded),
                        label: const Text('Durumumu kontrol et'),
                      ),
                    ),
                  if (unit != null)
                    _UnitBox(
                      unit,
                      place: ref.watch(placesByIdProvider)[unit.placeId],
                      onNavigate: _navigate,
                    ),
                  if (reply.asksFaculty) ...[
                    const SizedBox(height: 12),
                    Text(
                      unit == null
                          ? 'Kime gideceğini göstereyim. Fakülten hangisi?'
                          : 'Başka fakülte:',
                      style: textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final faculty in assistant.faculties)
                          if (faculty.id != unit?.id)
                            ActionChip(
                              label: Text(faculty.name.split(' (').first),
                              onPressed: () =>
                                  setState(() => _faculty = faculty),
                            ),
                      ],
                    ),
                    Text(
                      'Listede yoksa iletişim bilgisi bende yok; Öğrenci '
                      'İşleri\'ne sorabilirsin.',
                      style: textTheme.bodySmall,
                    ),
                  ],
                  if (reply.canAskStaff)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: OutlinedButton.icon(
                        onPressed: () => _askStaff(question),
                        icon: const Icon(Icons.forward_to_inbox_rounded),
                        label: const Text('Görevliye sor'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CommentBox extends StatelessWidget {
  const _CommentBox(this.comment);

  final String comment;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      border: Border.all(color: WinterColors.primary),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.lightbulb_outline_rounded,
          size: 20,
          color: WinterColors.primary,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Yorumum (resmî bilgi değil)',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              const SizedBox(height: 2),
              Text(comment),
            ],
          ),
        ),
      ],
    ),
  );
}

class _SourceBox extends StatefulWidget {
  const _SourceBox(this.source, {this.detail});

  final AssistantSource source;
  final String? detail;

  @override
  State<_SourceBox> createState() => _SourceBoxState();
}

class _SourceBoxState extends State<_SourceBox> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final source = widget.source;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 2),
      decoration: BoxDecoration(
        color: WinterColors.primarySoft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_open)
            if (widget.detail case final detail?) ...[
              Text(detail),
              const SizedBox(height: 10),
            ],
          Text(
            'Kaynak: ${[source.doc, ?source.article].join(' · ')}',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          if (_open)
            SelectableText(source.url, style: const TextStyle(fontSize: 12)),
          const Text(
            'Özet bilgidir; işlem yapmadan önce resmî metne ya da birime sor.',
            style: TextStyle(fontSize: 12),
          ),
          TextButton.icon(
            onPressed: () => setState(() => _open = !_open),
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            icon: Icon(
              _open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
            ),
            label: Text(
              _open
                  ? 'Gizle'
                  : widget.detail == null
                  ? 'Bağlantıyı göster'
                  : 'Ayrıntılar',
            ),
          ),
        ],
      ),
    );
  }
}

class _UnitBox extends StatelessWidget {
  const _UnitBox(this.unit, {required this.place, required this.onNavigate});

  final CampusUnit unit;
  final Place? place;
  final ValueChanged<Place> onNavigate;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 1),
        const SizedBox(height: 10),
        Text(unit.name, style: Theme.of(context).textTheme.titleMedium),
        for (final (icon, text) in [
          (Icons.schedule_rounded, unit.hours),
          (Icons.call_rounded, unit.phones.join('\n')),
          if (unit.email case final email?) (Icons.mail_rounded, email),
          (Icons.place_rounded, unit.address),
        ])
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 18, color: WinterColors.inkMuted),
                const SizedBox(width: 8),
                Expanded(child: SelectableText(text)),
              ],
            ),
          ),
        if (place case final place? when place.nodeId != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: FilledButton.icon(
              onPressed: () => onNavigate(place),
              icon: const Icon(Icons.directions_walk_rounded),
              label: const Text('Yol tarifi'),
            ),
          ),
      ],
    ),
  );
}
