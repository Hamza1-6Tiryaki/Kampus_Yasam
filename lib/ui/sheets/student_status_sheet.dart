import 'package:flutter/material.dart';

import '../../services/assistant.dart';
import '../theme/winter_theme.dart';
import '../widgets/common.dart';

/// "Durumumu kontrol et": girilen bilgi telefondan çıkmaz, kaydedilmez.
class StudentStatusSheet extends StatefulWidget {
  const StudentStatusSheet({super.key, this.gpa});

  final double? gpa;

  @override
  State<StudentStatusSheet> createState() => _StudentStatusSheetState();
}

class _StudentStatusSheetState extends State<StudentStatusSheet> {
  late final _gpa = TextEditingController(
    text: widget.gpa?.toStringAsFixed(2) ?? '',
  );
  final _ects = TextEditingController();
  bool _isAssociate = false;
  bool _passedAll = false;
  bool _inTopFifth = false;
  bool _lowLastTerm = false;

  @override
  void dispose() {
    _gpa.dispose();
    _ects.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gpa = double.tryParse(_gpa.text.trim().replaceAll(',', '.'));
    final valid = gpa != null && gpa >= 0 && gpa <= 4;
    return FormSheet(
      title: 'Durumumu kontrol et',
      children: [
        Text(
          'Yazdıkların telefonundan çıkmaz ve kaydedilmez.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        Choices(
          values: const [false, true],
          selected: _isAssociate,
          label: (associate) => associate ? 'Ön lisans' : 'Lisans',
          onChanged: (value) => setState(() => _isAssociate = value),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _gpa,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: 'AGNO (4.00 üzerinden)',
            errorText: _gpa.text.isEmpty || valid
                ? null
                : '0 ile 4 arasında yaz',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _ects,
          keyboardType: TextInputType.number,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Tamamladığın AKTS (isteğe bağlı)',
          ),
        ),
        for (final (label, value, onChanged) in [
          (
            'Şimdiye kadarki bütün derslerimi geçtim',
            _passedAll,
            (bool v) => _passedAll = v,
          ),
          (
            'Sınıfımda ilk %20 içindeyim',
            _inTopFifth,
            (bool v) => _inTopFifth = v,
          ),
          if (valid && gpa < 2)
            (
              'Önceki dönem de 2.00 altındaydım',
              _lowLastTerm,
              (bool v) => _lowLastTerm = v,
            ),
        ])
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(label),
            value: value,
            onChanged: (v) => setState(() => onChanged(v)),
          ),
        const SizedBox(height: 8),
        if (!valid)
          const Text('Sonuç için AGNO\'nu yaz.')
        else
          for (final result in StudentStatus(
            gpa: gpa,
            ects: int.tryParse(_ects.text.trim()),
            isAssociate: _isAssociate,
            passedAll: _passedAll,
            inTopFifth: _inTopFifth,
            lowLastTerm: _lowLastTerm,
          ).check())
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    result.ok
                        ? Icons.check_circle_rounded
                        : Icons.cancel_rounded,
                    semanticLabel: result.ok ? 'Tutuyor' : 'Tutmuyor',
                    color: result.ok ? WinterColors.safe : WinterColors.hazard,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          result.title,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(result.detail),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        Text(
          'Özet bir kontroldür; kesin sonucu fakülten verir.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}
