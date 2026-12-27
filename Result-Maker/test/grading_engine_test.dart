import 'package:flutter_test/flutter_test.dart';
import 'package:school_result_manager/core/constants/app_constants.dart';
import 'package:school_result_manager/core/services/grading_engine.dart';
import 'package:school_result_manager/data/models/exam_mark_model.dart';
import 'package:school_result_manager/data/models/student_model.dart';
import 'package:school_result_manager/data/models/subject_model.dart';

void main() {
  final bangla = SubjectModel(id: 1, nameBn: 'বাংলা', nameEn: 'Bangla');
  final english = SubjectModel(id: 2, nameBn: 'ইংরেজি', nameEn: 'English');
  final studentA = StudentModel(
    id: 1,
    name: 'Rahim',
    rollNumber: 1,
    className: 'Class 5',
    section: 'A',
    academicYear: 2026,
    createdAt: '2026-01-01',
  );
  final studentB = StudentModel(
    id: 2,
    name: 'Karim',
    rollNumber: 2,
    className: 'Class 5',
    section: 'A',
    academicYear: 2026,
    createdAt: '2026-01-01',
  );

  ExamMarkModel mk({
    required int studentId,
    required int subjectId,
    required ExamTerm term,
    required ExamType type,
    double? marks,
    bool absent = false,
    double maxSnapshot = 20,
    String bn = 'বাংলা',
    String en = 'Bangla',
  }) {
    return ExamMarkModel(
      studentId: studentId,
      subjectId: subjectId,
      academicYear: 2026,
      term: term,
      examType: type,
      marksObtained: marks,
      isAbsent: absent,
      maxMarksSnapshot: maxSnapshot,
      subjectNameBnSnapshot: bn,
      subjectNameEnSnapshot: en,
      passPercentageSnapshot: 33,
      updatedAt: '2026-01-01',
    );
  }

  group('NCTB Grading scale boundaries', () {
    test('maps percentages accurately', () {
      expect(GradingEngine.gradeFromPercentage(100).letter, 'A+');
      expect(GradingEngine.gradeFromPercentage(80).gpa, 5.0);
      expect(GradingEngine.gradeFromPercentage(79.9).letter, 'A');
      expect(GradingEngine.gradeFromPercentage(70).gpa, 4.0);
      expect(GradingEngine.gradeFromPercentage(60).letter, 'A-');
      expect(GradingEngine.gradeFromPercentage(50).letter, 'B');
      expect(GradingEngine.gradeFromPercentage(40).letter, 'C');
      expect(GradingEngine.gradeFromPercentage(33).letter, 'D');
      expect(GradingEngine.gradeFromPercentage(32.9).letter, 'F');
      expect(GradingEngine.gradeFromPercentage(0).gpa, 0.0);
    });
  });

  group('Snapshot immutability', () {
    test('preserves saved max marks even when subject settings change', () {
      final modifiedSubject = bangla.copyWith(
        monthlyMax: 50,
        termMax: 150,
        nameEn: 'Bengali Literature',
      );
      final monthly = mk(
        studentId: 1,
        subjectId: 1,
        term: ExamTerm.first,
        type: ExamType.monthly,
        marks: 18,
        maxSnapshot: 20,
      );
      final termExam = mk(
        studentId: 1,
        subjectId: 1,
        term: ExamTerm.first,
        type: ExamType.term,
        marks: 62,
        maxSnapshot: 80,
      );

      final result = GradingEngine.computeSubjectTermResult(
        subject: modifiedSubject,
        monthlyMark: monthly,
        termMark: termExam,
      );
      expect(result.combinedMax, 100);
      expect(result.combinedObtained, 80);
      expect(result.gradeLetter, 'A+');
      expect(result.subjectNameEn, 'Bangla');
    });
  });

  group('Absent handling & fail rules', () {
    test('term absent marks student as failed even with monthly score', () {
      final monthly = mk(
        studentId: 1,
        subjectId: 1,
        term: ExamTerm.first,
        type: ExamType.monthly,
        marks: 20,
        maxSnapshot: 20,
      );
      final termExam = mk(
        studentId: 1,
        subjectId: 1,
        term: ExamTerm.first,
        type: ExamType.term,
        marks: null,
        absent: true,
        maxSnapshot: 80,
      );
      final result = GradingEngine.computeSubjectTermResult(
        subject: bangla,
        monthlyMark: monthly,
        termMark: termExam,
      );
      expect(result.passed, isFalse);
      expect(result.gradeLetter, 'F');
      expect(result.gpa, 0.0);
    });
  });

  group('3-term final result & merit ranking', () {
    test('combines 3 terms out of 300 per subject and ranks passed students', () {
      final marksA = [
        mk(studentId: 1, subjectId: 1, term: ExamTerm.first, type: ExamType.monthly, marks: 15, maxSnapshot: 20),
        mk(studentId: 1, subjectId: 1, term: ExamTerm.first, type: ExamType.term, marks: 60, maxSnapshot: 80),
        mk(studentId: 1, subjectId: 1, term: ExamTerm.second, type: ExamType.monthly, marks: 16, maxSnapshot: 20),
        mk(studentId: 1, subjectId: 1, term: ExamTerm.second, type: ExamType.term, marks: 64, maxSnapshot: 80),
        mk(studentId: 1, subjectId: 1, term: ExamTerm.third, type: ExamType.monthly, marks: 18, maxSnapshot: 20),
        mk(studentId: 1, subjectId: 1, term: ExamTerm.third, type: ExamType.term, marks: 67, maxSnapshot: 80),
        mk(studentId: 1, subjectId: 2, term: ExamTerm.first, type: ExamType.monthly, marks: 10, maxSnapshot: 20, bn: 'ইংরেজি', en: 'English'),
        mk(studentId: 1, subjectId: 2, term: ExamTerm.first, type: ExamType.term, marks: 50, maxSnapshot: 80, bn: 'ইংরেজি', en: 'English'),
      ];
      final marksB = [
        mk(studentId: 2, subjectId: 1, term: ExamTerm.first, type: ExamType.monthly, marks: 19, maxSnapshot: 20),
        mk(studentId: 2, subjectId: 1, term: ExamTerm.first, type: ExamType.term, marks: 75, maxSnapshot: 80),
        mk(studentId: 2, subjectId: 1, term: ExamTerm.second, type: ExamType.monthly, marks: 18, maxSnapshot: 20),
        mk(studentId: 2, subjectId: 1, term: ExamTerm.second, type: ExamType.term, marks: 72, maxSnapshot: 80),
        mk(studentId: 2, subjectId: 1, term: ExamTerm.third, type: ExamType.monthly, marks: 20, maxSnapshot: 20),
        mk(studentId: 2, subjectId: 1, term: ExamTerm.third, type: ExamType.term, marks: 76, maxSnapshot: 80),
        mk(studentId: 2, subjectId: 2, term: ExamTerm.first, type: ExamType.monthly, marks: 18, maxSnapshot: 20, bn: 'ইংরেজি', en: 'English'),
        mk(studentId: 2, subjectId: 2, term: ExamTerm.first, type: ExamType.term, marks: 70, maxSnapshot: 80, bn: 'ইংরেজি', en: 'English'),
        mk(studentId: 2, subjectId: 2, term: ExamTerm.second, type: ExamType.monthly, marks: 18, maxSnapshot: 20, bn: 'ইংরেজি', en: 'English'),
        mk(studentId: 2, subjectId: 2, term: ExamTerm.second, type: ExamType.term, marks: 70, maxSnapshot: 80, bn: 'ইংরেজি', en: 'English'),
        mk(studentId: 2, subjectId: 2, term: ExamTerm.third, type: ExamType.monthly, marks: 18, maxSnapshot: 20, bn: 'ইংরেজি', en: 'English'),
        mk(studentId: 2, subjectId: 2, term: ExamTerm.third, type: ExamType.term, marks: 70, maxSnapshot: 80, bn: 'ইংরেজি', en: 'English'),
      ];

      final resA = GradingEngine.computeStudentFinalResult(
        student: studentA,
        subjects: [bangla, english],
        studentMarks: marksA,
      );
      final resB = GradingEngine.computeStudentFinalResult(
        student: studentB,
        subjects: [bangla, english],
        studentMarks: marksB,
      );

      expect(resA.grandMax, 600);
      expect(resB.grandMax, 600);
      expect(resA.passed, isFalse); // English only has 60/300 = 20%
      expect(resB.passed, isTrue);

      final ranked = GradingEngine.assignFinalMeritPositions([resA, resB]);
      expect(ranked[0].meritPosition, isNull); // failed gets no merit rank
      expect(ranked[1].meritPosition, 1);
    });
  });
}
