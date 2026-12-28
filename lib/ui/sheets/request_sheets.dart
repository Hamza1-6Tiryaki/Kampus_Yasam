import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../widgets/community_widgets.dart';
import '../widgets/ui_labels.dart';

class _Choices<T> extends StatelessWidget {
  const _Choices({
    required this.values,
    required this.selected,
    required this.label,
    required this.onChanged,
  });

  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final value in values)
        ChoiceChip(
          showCheckmark: false,
          label: Text(label(value)),
          selected: value == selected,
          labelStyle: value == selected
              ? Theme.of(context).chipTheme.secondaryLabelStyle
              : null,
          onSelected: (_) => onChanged(value),
        ),
    ],
  );
}

/// Öğrencinin şikâyet ve talep formu. Başarılıysa mesajla kapanır.
class RequestFormSheet extends ConsumerStatefulWidget {
  const RequestFormSheet({super.key});

  @override
  ConsumerState<RequestFormSheet> createState() => _RequestFormSheetState();
}

class _RequestFormSheetState extends ConsumerState<RequestFormSheet> {
  final _text = TextEditingController();
  RequestKind _kind = RequestKind.complaint;
  RequestCategory _category = RequestCategory.building;
  Place? _place;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final text = _text.text.trim();
    if (text.length < CampusRequest.textMin) {
      setState(() => _error = 'Biraz daha ayrıntı yaz (en az 10 karakter).');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(requestRepositoryProvider)
          .submit(
            RequestDraft(
              kind: _kind,
              category: _category,
              text: text,
              placeId: _place?.id,
            ),
          );
      if (mounted) {
        Navigator.of(
          context,
        ).pop('${requestKindLabel(_kind)} gönderildi. Durumunu buradan izle.');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is NotAllowedException
            ? e.message
            : 'Gönderilemedi. İnternetini kontrol edip tekrar dene.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => FormSheet(
    title: 'Yeni başvuru',
    children: [
      _Choices(
        values: RequestKind.values,
        selected: _kind,
        label: requestKindLabel,
        onChanged: (kind) => setState(() => _kind = kind),
      ),
      const SizedBox(height: 12),
      Text('Konu', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 4),
      _Choices(
        values: RequestCategory.values,
        selected: _category,
        label: requestCategoryLabel,
        onChanged: (category) => setState(() => _category = category),
      ),
      const SizedBox(height: 12),
      PlaceField(
        label: 'Yer seç (isteğe bağlı)',
        value: _place,
        optional: true,
        onChanged: (place) => setState(() => _place = place),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _text,
        maxLength: CampusRequest.textMax,
        minLines: 3,
        maxLines: 6,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          hintText: _kind == RequestKind.complaint
              ? 'Sorunu kısaca anlat'
              : 'İsteğini kısaca anlat',
        ),
      ),
      const SizedBox(height: 8),
      Text(
        'Başvurunu yalnızca sen ve görevliler görür. Uygulama, görevliye '
        'e-postanı göstermez.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 12),
      if (_error case final error?) FormError(error),
      FilledButton(
        onPressed: _busy ? null : _submit,
        child: Text(_busy ? 'Gönderiliyor...' : 'Gönder'),
      ),
    ],
  );
}

/// Görevlinin başvuruyu yanıtladığı form.
class AnswerSheet extends ConsumerStatefulWidget {
  const AnswerSheet({super.key, required this.request});

  final CampusRequest request;

  @override
  ConsumerState<AnswerSheet> createState() => _AnswerSheetState();
}

class _AnswerSheetState extends ConsumerState<AnswerSheet> {
  late final _reply = TextEditingController(text: widget.request.reply);
  late RequestStatus _status = widget.request.status == RequestStatus.received
      ? RequestStatus.inReview
      : widget.request.status;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final reply = _reply.text.trim();
    if (_status == RequestStatus.declined && reply.isEmpty) {
      setState(() => _error = 'Neden yapılamadığını yaz.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(requestRepositoryProvider)
          .answer(widget.request.id, status: _status, reply: reply);
      if (mounted) Navigator.of(context).pop('Yanıt kaydedildi.');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is NotAllowedException
            ? e.message
            : 'Kaydedilemedi. İnternetini kontrol edip tekrar dene.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => FormSheet(
    title: 'Başvuruyu yanıtla',
    children: [
      Text(widget.request.text, style: Theme.of(context).textTheme.bodyLarge),
      const SizedBox(height: 12),
      _Choices(
        values: const [
          RequestStatus.inReview,
          RequestStatus.done,
          RequestStatus.declined,
        ],
        selected: _status,
        label: requestStatusLabel,
        onChanged: (status) => setState(() => _status = status),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _reply,
        maxLength: CampusRequest.replyMax,
        minLines: 2,
        maxLines: 5,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Öğrenciye yanıt'),
      ),
      const SizedBox(height: 8),
      if (_error case final error?) FormError(error),
      FilledButton(
        onPressed: _busy ? null : _submit,
        child: Text(_busy ? 'Kaydediliyor...' : 'Kaydet'),
      ),
    ],
  );
}
