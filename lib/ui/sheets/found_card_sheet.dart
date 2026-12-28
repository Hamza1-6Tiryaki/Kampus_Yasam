import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../contracts/contracts.dart';
import '../../core/providers.dart';
import '../theme/winter_theme.dart';
import '../widgets/community_widgets.dart';
import '../widgets/ui_labels.dart';

/// Kart bulan kişinin formu. Başarılıysa mesajla kapanır.
class FoundCardSheet extends ConsumerStatefulWidget {
  const FoundCardSheet({super.key});

  @override
  ConsumerState<FoundCardSheet> createState() => _FoundCardSheetState();
}

class _FoundCardSheetState extends ConsumerState<FoundCardSheet> {
  final _name = TextEditingController();
  final _note = TextEditingController();
  LostCardKind _kind = LostCardKind.student;
  Place? _foundAt;
  Place? _deliveredTo;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  String? _problem() {
    if (_name.text.contains(RegExp('[0-9]'))) {
      return 'Ada rakam yazma; kart numarası istemiyoruz.';
    }
    if (_name.text.trim().split(RegExp(r'\s+')).length < 2) {
      return 'Karttaki adı ve soyadı yaz.';
    }
    if (_foundAt == null) return 'Kartı nerede bulduğunu seç.';
    if (_deliveredTo == null) return 'Kartı hangi binaya bıraktığını seç.';
    if (_note.text.trim().length < 3) return 'Kartı kime bıraktığını yaz.';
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
          .read(lostCardRepositoryProvider)
          .reportFound(
            LostCardDraft(
              kind: _kind,
              nameOnCard: _name.text.trim(),
              foundPlaceId: _foundAt!.id,
              deliveredPlaceId: _deliveredTo!.id,
              deliveryNote: _note.text.trim(),
            ),
          );
      if (mounted) {
        Navigator.of(context).pop('Teşekkürler! Kartın sahibi arayınca görür.');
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
    title: 'Kart buldum',
    children: [
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: WinterColors.pendingSoft,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: WinterColors.pending, width: 1.5),
        ),
        child: const Text(
          'Önce kartı en yakın güvenliğe ya da danışmaya bırak, sonra burayı '
          'doldur. Kart numarasını ve T.C. kimlik numarasını hiçbir yere yazma.',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final kind in LostCardKind.values)
            ChoiceChip(
              showCheckmark: false,
              label: Text(lostCardKindLabel(kind)),
              selected: _kind == kind,
              labelStyle: _kind == kind
                  ? Theme.of(context).chipTheme.secondaryLabelStyle
                  : null,
              onSelected: (_) => setState(() => _kind = kind),
            ),
        ],
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _name,
        maxLength: LostCard.nameMax,
        textCapitalization: TextCapitalization.words,
        autocorrect: false,
        decoration: const InputDecoration(
          labelText: 'Karttaki ad soyad',
          helperText: 'Listede yalnızca baş harfleri görünür.',
        ),
      ),
      const SizedBox(height: 8),
      PlaceField(
        label: 'Nerede buldun?',
        value: _foundAt,
        onChanged: (place) => setState(() => _foundAt = place),
      ),
      const SizedBox(height: 8),
      PlaceField(
        label: 'Hangi binaya bıraktın?',
        value: _deliveredTo,
        onChanged: (place) => setState(() => _deliveredTo = place),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _note,
        maxLength: LostCard.noteMax,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          labelText: 'Kime bıraktın?',
          hintText: 'Giriş katı danışma, güvenlik kulübesi...',
        ),
      ),
      const SizedBox(height: 8),
      if (_error case final error?) FormError(error),
      FilledButton(
        onPressed: _busy ? null : _submit,
        child: Text(_busy ? 'Gönderiliyor...' : 'Bildir'),
      ),
    ],
  );
}
