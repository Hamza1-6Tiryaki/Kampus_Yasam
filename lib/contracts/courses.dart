/// Ders Bilgi Paketi: assets/data/dersler.json.gz (tool/dersler.py üretir).
class CourseCatalog {
  const CourseCatalog(this.programs);

  factory CourseCatalog.fromJson(Map<String, dynamic> json) {
    final courses = [
      for (final c in json['courses'] as List)
        Course.fromJson(c as Map<String, dynamic>),
    ];
    return CourseCatalog([
      for (final p in json['programs'] as List)
        StudyProgram.fromJson(p as Map<String, dynamic>, courses),
    ]);
  }

  final List<StudyProgram> programs;

  StudyProgram? byId(String? id) =>
      programs.where((p) => p.id == id).firstOrNull;
}

class StudyProgram {
  const StudyProgram({
    required this.id,
    required this.name,
    required this.faculty,
    required this.year,
    required this.courses,
  });

  factory StudyProgram.fromJson(
    Map<String, dynamic> json,
    List<Course> courses,
  ) => StudyProgram(
    id: json['id'] as String,
    name: json['name'] as String,
    faculty: json['faculty'] as String,
    year: json['year'] as String,
    courses: [
      for (final row in json['plan'] as List)
        PlannedCourse(
          course: courses[(row as List)[0] as int],
          term: row[1] as int,
          ects: row[2] as num,
          isRequired: row[3] == 1,
          code: row[4] as String,
        ),
    ],
  );

  final String id;
  final String name;
  final String faculty;

  /// Ders planının yılı: "2026-2027"
  final String year;
  final List<PlannedCourse> courses;

  String get url =>
      'https://obs.atauni.edu.tr/moduller/dbp/eobs/birimDetay/$id/program';
}

/// Bir bölümün planındaki ders. Kod, AKTS ve yarıyıl bölüme göre değişebilir.
class PlannedCourse {
  const PlannedCourse({
    required this.course,
    required this.term,
    required this.ects,
    required this.isRequired,
    required this.code,
  });

  final Course course;
  final String code;

  /// 1, 2, ...; planda yazmıyorsa 0.
  final int term;
  final num ects;
  final bool isRequired;
}

class Course {
  const Course({
    required this.name,
    this.weeks = const [],
    this.weeksYear,
    this.prerequisite,
    this.midtermPercent,
  });

  factory Course.fromJson(Map<String, dynamic> json) => Course(
    name: json['name'] as String,
    weeks: (json['weeks'] as List? ?? const []).cast<String>(),
    weeksYear: json['year'] as int?,
    prerequisite: json['pre'] as String?,
    midtermPercent: json['mid'] as num?,
  );

  final String name;

  /// Haftalık konular; bilgi paketinde yoksa boş.
  final List<String> weeks;

  /// Konuların alındığı akademik yılın başlangıcı.
  final int? weeksYear;
  final String? prerequisite;

  /// Ara sınavın nota etkisi, yüzde.
  final num? midtermPercent;
}
