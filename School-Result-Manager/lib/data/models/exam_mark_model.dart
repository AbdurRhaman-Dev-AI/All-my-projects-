import '../../core/constants/app_constants.dart';

class ExamMarkModel {
  const ExamMarkModel({
    this.id,
    required this.studentId,
    required this.subjectId,
    required this.academicYear,
    required this.term,
    required this.examType,
    this.marksObtained,
    this.isAbsent = false,
    required this.maxMarksSnapshot,
    required this.subjectNameBnSnapshot,
    required this.subjectNameEnSnapshot,
    required this.passPercentageSnapshot,
    required this.updatedAt,
  });

  final int? id;
  final int studentId;
  final int subjectId;
  final int academicYear;
  final ExamTerm term;
  final ExamType examType;
  final double? marksObtained;
  final bool isAbsent;
  final double maxMarksSnapshot;
  final String subjectNameBnSnapshot;
  final String subjectNameEnSnapshot;
  final double passPercentageSnapshot;
  final String updatedAt;

  String subjectName(bool isBn) {
    if (isBn) {
      return subjectNameBnSnapshot.trim().isNotEmpty
          ? subjectNameBnSnapshot
          : subjectNameEnSnapshot;
    }
    return subjectNameEnSnapshot.trim().isNotEmpty
        ? subjectNameEnSnapshot
        : subjectNameBnSnapshot;
  }

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'student_id': studentId,
        'subject_id': subjectId,
        'academic_year': academicYear,
        'term': term.value,
        'exam_type': examType.value,
        'marks_obtained': isAbsent ? null : marksObtained,
        'is_absent': isAbsent ? 1 : 0,
        'max_marks_snapshot': maxMarksSnapshot,
        'subject_name_bn_snapshot': subjectNameBnSnapshot,
        'subject_name_en_snapshot': subjectNameEnSnapshot,
        'pass_percentage_snapshot': passPercentageSnapshot,
        'updated_at': updatedAt,
      };

  factory ExamMarkModel.fromMap(Map<String, Object?> map) => ExamMarkModel(
        id: map['id'] as int?,
        studentId: map['student_id'] as int,
        subjectId: map['subject_id'] as int,
        academicYear: map['academic_year'] as int,
        term: ExamTerm.fromValue((map['term'] as int?) ?? 1),
        examType: ExamType.fromValue((map['exam_type'] as String?) ?? 'monthly'),
        marksObtained: (map['marks_obtained'] as num?)?.toDouble(),
        isAbsent: ((map['is_absent'] as int?) ?? 0) == 1,
        maxMarksSnapshot: ((map['max_marks_snapshot'] as num?) ?? 20).toDouble(),
        subjectNameBnSnapshot: (map['subject_name_bn_snapshot'] as String?) ?? '',
        subjectNameEnSnapshot: (map['subject_name_en_snapshot'] as String?) ?? '',
        passPercentageSnapshot:
            ((map['pass_percentage_snapshot'] as num?) ?? 33).toDouble(),
        updatedAt:
            (map['updated_at'] as String?) ?? DateTime.now().toIso8601String(),
      );
}
