import '../../core/constants/app_constants.dart';

class ScannedDocumentModel {
  const ScannedDocumentModel({
    this.id,
    this.studentId,
    this.subjectId,
    required this.academicYear,
    this.term,
    this.examType,
    required this.title,
    required this.filePath,
    required this.filterMode,
    required this.createdAt,
  });

  final int? id;
  final int? studentId;
  final int? subjectId;
  final int academicYear;
  final ExamTerm? term;
  final ExamType? examType;
  final String title;
  final String filePath;
  final String filterMode;
  final String createdAt;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'student_id': studentId,
        'subject_id': subjectId,
        'academic_year': academicYear,
        'term': term?.value,
        'exam_type': examType?.value,
        'title': title,
        'file_path': filePath,
        'filter_mode': filterMode,
        'created_at': createdAt,
      };

  factory ScannedDocumentModel.fromMap(Map<String, Object?> map) =>
      ScannedDocumentModel(
        id: map['id'] as int?,
        studentId: map['student_id'] as int?,
        subjectId: map['subject_id'] as int?,
        academicYear: (map['academic_year'] as int?) ?? DateTime.now().year,
        term: map['term'] == null ? null : ExamTerm.fromValue(map['term'] as int),
        examType: map['exam_type'] == null
            ? null
            : ExamType.fromValue(map['exam_type'] as String),
        title: (map['title'] as String?) ?? '',
        filePath: (map['file_path'] as String?) ?? '',
        filterMode: (map['filter_mode'] as String?) ?? 'original',
        createdAt:
            (map['created_at'] as String?) ?? DateTime.now().toIso8601String(),
      );
}
