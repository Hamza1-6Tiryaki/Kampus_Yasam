import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../widgets/community_widgets.dart';
import '../widgets/ui_labels.dart';

/// Öğrencinin etkinlik ekleme formu. Başarılıysa mesajla kapanır.
class EventFormSheet extends ConsumerStatefulWidget {
  const EventFormSheet({super.key});

  @override
  ConsumerState<EventFormSheet> createState() => _EventFormSheetState();
}

class _EventFormSheetState extends ConsumerState<EventFormSheet> {
  final _title = TextEditingController();
  final _organizer = TextEditingController();
  final _note = TextEditingController();
  final _description = TextEditingController();
  EventCategory _category = EventCategory.culture;
  Place? _place;
  String? _image;
  late DateTime _start;
  late DateTime _end;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Bir sonraki tam saat.
    final now = DateTime.now();
    _start = DateTime(now.year, now.month, now.day, now.hour + 1);
    _end = _start.add(const Duration(hours: 2));
  }

  @override
  void dispose() {
    _title.dispose();
    _organizer.dispose();
    _note.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickTime({required bool isStart}) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final old = isStart ? _start : _end;
    final today = DateUtils.dateOnly(DateTime.now());
    final day = await showDatePicker(
      context: context,
      initialDate: old.isBefore(today) ? today : old,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(old),
    );
    if (time == null || !mounted) return;
    final picked = DateTime(
      day.year,
      day.month,
      day.day,
      time.hour,
      time.minute,
    );
    setState(() {
      if (isStart) {
        // Süre aynı kalsın.
        _end = picked.add(_end.difference(_start));
        _start = picked;
      } else {
        _end = picked;
      }
    });
  }

  Future<void> _pickImage() async {
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      final path = await ref.read(eventImagePickerProvider)();
      if (path != null && mounted) setState(() => _image = path);
    } catch (_) {
      if (mounted) setState(() => _error = 'Görsel açılamadı.');
    }
  }

  String? _problem() {
    if (_title.text.trim().length < 3) return 'Etkinliğin adını yaz.';
    if (_organizer.text.trim().length < 2) return 'Düzenleyeni yaz.';
    if (_place == null) return 'Etkinliğin yerini seç.';
    if (!_end.isAfter(_start)) return 'Bitiş, başlangıçtan sonra olmalı.';
    if (!_end.isAfter(DateTime.now())) return 'Bitiş saati geçmiş.';
    if (_end.difference(_start) > CampusEvent.maxDuration) {
      return 'Bir etkinlik en fazla 14 gün sürebilir.';
    }
    return null;
  }

  Future<void> _submit() async {
    if (_busy) return;
    final problem = _problem();
    setState(() {
      _error = problem;
      _busy = problem == null;
    });
    if (problem != null) return;
    try {
      await ref
          .read(eventRepositoryProvider)
          .publish(
            CampusEvent(
              id: '',
              title: _title.text.trim(),
              description: _description.text.trim(),
              category: _category,
              placeId: _place!.id,
              locationNote: _note.text.trim(),
              organizer: _organizer.text.trim(),
              startsAt: _start.toUtc(),
              endsAt: _end.toUtc(),
              imageUrl: _image,
            ),
          );
      if (mounted) Navigator.of(context).pop('Etkinlik yayınlandı.');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is NotAllowedException
            ? e.message
            : 'Yayınlanamadı. İnternetini kontrol edip tekrar dene.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => FormSheet(
    title: 'Etkinlik ekle',
    children: [
      if (_image case final image?) ...[
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.file(
            File(image),
            height: 160,
            cacheWidth: 1080,
            fit: BoxFit.cover,
            semanticLabel: 'Seçilen görsel',
            errorBuilder: (_, _, _) => const SizedBox(
              height: 160,
              child: Center(child: Text('Görsel önizlenemiyor.')),
            ),
          ),
        ),
        Wrap(
          alignment: WrapAlignment.end,
          children: [
            TextButton(
              onPressed: _busy ? null : _pickImage,
              child: const Text('Değiştir'),
            ),
            TextButton(
              onPressed: _busy ? null : () => setState(() => _image = null),
              child: const Text('Görseli kaldır'),
            ),
          ],
        ),
      ] else
        OutlinedButton.icon(
          onPressed: _busy ? null : _pickImage,
          icon: const Icon(Icons.add_photo_alternate_rounded),
          label: const Text('Tanıtım görseli ekle (isteğe bağlı)'),
        ),
      const SizedBox(height: 12),
      TextField(
        controller: _title,
        maxLength: CampusEvent.titleMax,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Etkinliğin adı'),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _organizer,
        maxLength: 80,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          labelText: 'Düzenleyen',
          hintText: 'Topluluk, fakülte ya da birim',
        ),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final category in EventCategory.values)
            ChoiceChip(
              showCheckmark: false,
              label: Text(eventCategoryLabel(category)),
              selected: _category == category,
              labelStyle: _category == category
                  ? Theme.of(context).chipTheme.secondaryLabelStyle
                  : null,
              onSelected: (_) => setState(() => _category = category),
            ),
        ],
      ),
      const SizedBox(height: 12),
      PlaceField(
        label: 'Yer seç',
        value: _place,
        onChanged: (place) => setState(() => _place = place),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _note,
        maxLength: 80,
        decoration: const InputDecoration(
          labelText: 'Salon ya da kat (isteğe bağlı)',
        ),
      ),
      const SizedBox(height: 8),
      for (final (label, time, isStart) in [
        ('Başlangıç', _start, true),
        ('Bitiş', _end, false),
      ]) ...[
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft),
          onPressed: () => _pickTime(isStart: isStart),
          icon: const Icon(Icons.schedule_rounded),
          label: Text('$label: ${formatDay(time)} ${formatClock(time)}'),
        ),
        const SizedBox(height: 8),
      ],
      const SizedBox(height: 4),
      TextField(
        controller: _description,
        maxLength: CampusEvent.descriptionMax,
        minLines: 2,
        maxLines: 5,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Açıklama (isteğe bağlı)'),
      ),
      const SizedBox(height: 8),
      if (_error case final error?) FormError(error),
      FilledButton(
        onPressed: _busy ? null : _submit,
        child: Text(_busy ? 'Yayınlanıyor...' : 'Yayınla'),
      ),
    ],
  );
}
