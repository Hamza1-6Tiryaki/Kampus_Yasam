import 'package:flutter/material.dart';

import '../../contracts/contracts.dart';
import '../../services/assistant_model.dart';
import '../widgets/common.dart';

/// Bölüm seçme penceresi; seçilenin kimliğini döndürür.
class ProgramSheet extends StatefulWidget {
  const ProgramSheet(this.programs, {super.key});

  final List<StudyProgram> programs;

  @override
  State<ProgramSheet> createState() => _ProgramSheetState();
}

class _ProgramSheetState extends State<ProgramSheet> {
  late final _sorted = [...widget.programs]
    ..sort((a, b) => _key(a).compareTo(_key(b)));
  String _query = '';

  static String _key(StudyProgram p) => AssistantModel.simplify(p.name);

  @override
  Widget build(BuildContext context) {
    final words = AssistantModel.simplify(_query).split(' ');
    final found = [
      for (final p in _sorted)
        if (words.every(
          AssistantModel.simplify('${p.name} ${p.faculty}').contains,
        ))
          p,
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetTitle('Bölümünü seç'),
          const SizedBox(height: 8),
          TextField(
            onChanged: (text) => setState(() => _query = text),
            decoration: const InputDecoration(
              hintText: 'Bölüm ya da fakülte ara',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              itemCount: found.length + 1,
              itemBuilder: (context, i) => i == found.length
                  ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'Bölümün yoksa ders planı Ders Bilgi Paketi\'nde '
                        'yayımlanmamış demektir.',
                      ),
                    )
                  : ListTile(
                      title: Text(found[i].name),
                      subtitle: Text(found[i].faculty),
                      onTap: () => Navigator.of(context).pop(found[i].id),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
