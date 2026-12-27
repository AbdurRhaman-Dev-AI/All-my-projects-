import '../../data/models/exam_mark_model.dart';
import '../../data/models/result_models.dart';
import '../../data/models/student_model.dart';
import '../../data/models/subject_model.dart';
import '../constants/app_constants.dart';

/// Standard Bangladesh NCTB 5.0 GPA Grading Engine.
/// Uses mark snapshots so modifying subject defaults never mutates historical results.
class GradingEngine {
  GradingEngine._();

  static GradeInfo gradeFromPercentage(double percentage, {double passPercentage = 33}) {
    if (percentage < passPercentage) {
      return const GradeInfo(letter: 'F', gpa: 0.0);
    }
    if (percentage >= 80) return const GradeInfo(letter: 'A+', gpa: 5.0);
    if (percentage >= 70) return const GradeInfo(letter: 'A', gpa: 4.0);
    if (percentage >= 60) return const GradeInfo(letter: 'A-', gpa: 3.5);
    if (percentage >= 50) return const GradeInfo(letter: 'B', gpa: 3.0);
    if (percentage >= 40) return const GradeInfo(letter: 'C', gpa: 2.0);
    return const GradeInfo(letter: 'D', gpa: 1.0);
  }

  static String gradeLetterFromGpa(double gpa, {bool passed = true}) {
    if (!passed || gpa <= 0) return 'F';
    if (gpa >= 5.0) return 'A+';
    if (gpa >= 4.0) return 'A';
    if (gpa >= 3.5) return 'A-';
    if (gpa >= 3.0) return 'B';
    if (gpa >= 2.0) return 'C';
    if (gpa >= 1.0) return 'D';
    return 'F';
  }

  static String scaleLegend(bool isBn) {
    if (isBn) {
      return '৮০-১০০ = A+ (৫.০০)  |  ৭০-৭৯ = A (৪.০০)  |  ৬০-৬৯ = A- (৩.৫০)  |  ৫০-৫৯ = B (৩.০০)\n'
          '৪০-৪৯ = C (২.০০)  |  ৩৩-৩৯ = D (১.০০)  |  ০-৩২ = F (০.০০)';
    }
    return '80-100 = A+ (5.00)  |  70-79 = A (4.00)  |  60-69 = A- (3.50)  |  50-59 = B (3.00)\n'
        '40-49 = C (2.00)  |  33-39 = D (1.00)  |  0-32 = F (0.00)';
  }

  static SubjectTermResult computeSubjectTermResult({
    required SubjectModel subject,
    ExamMarkModel? monthlyMark,
    ExamMarkModel? termMark,
  }) {
    final monthlyMax = monthlyMark?.maxMarksSnapshot ?? subject.monthlyMax;
    final termMax = termMark?.maxMarksSnapshot ?? subject.termMax;
    final combinedMax = monthlyMax + termMax;
    final passPct = termMark?.passPercentageSnapshot ??
        monthlyMark?.passPercentageSnapshot ??
        subject.passPercentage;

    final nameBn = termMark?.subjectNameBnSnapshot.isNotEmpty == true
        ? termMark!.subjectNameBnSnapshot
        : (monthlyMark?.subjectNameBnSnapshot.isNotEmpty == true
            ? monthlyMark!.subjectNameBnSnapshot
            : subject.nameBn);
    final nameEn = termMark?.subjectNameEnSnapshot.isNotEmpty == true
        ? termMark!.subjectNameEnSnapshot
        : (monthlyMark?.subjectNameEnSnapshot.isNotEmpty == true
            ? monthlyMark!.subjectNameEnSnapshot
            : subject.nameEn);

    final monthlyAbsent = monthlyMark?.isAbsent ?? false;
    final termAbsent = termMark?.isAbsent ?? false;
    final hasAnyEntry = monthlyMark != null || termMark != null;

    final monthlyVal = monthlyAbsent ? 0.0 : (monthlyMark?.marksObtained ?? 0.0);
    final termVal = termAbsent ? 0.0 : (termMark?.marksObtained ?? 0.0);
    final combinedObtained = monthlyVal + termVal;
    final pct = combinedMax > 0 ? (combinedObtained / combinedMax) * 100.0 : 0.0;

    final bool anyAbsent = monthlyAbsent || termAbsent;
    final grade = (!hasAnyEntry)
        ? const GradeInfo(letter: 'F', gpa: 0.0)
        : (anyAbsent && combinedObtained == 0)
            ? const GradeInfo(letter: 'F', gpa: 0.0)
            : gradeFromPercentage(pct, passPercentage: passPct);

    final bool passed = hasAnyEntry && !termAbsent && grade.letter != 'F';

    return SubjectTermResult(
      subjectId: subject.id ?? 0,
      subjectNameBn: nameBn,
      subjectNameEn: nameEn,
      monthlyObtained: monthlyMark?.marksObtained,
      monthlyMax: monthlyMax,
      monthlyAbsent: monthlyAbsent,
      termObtained: termMark?.marksObtained,
      termMax: termMax,
      termAbsent: termAbsent,
      combinedObtained: combinedObtained,
      combinedMax: combinedMax,
      percentage: pct,
      gradeLetter: hasAnyEntry ? (passed ? grade.letter : 'F') : '—',
      gpa: hasAnyEntry ? (passed ? grade.gpa : 0.0) : 0.0,
      passed: passed,
      hasAnyEntry: hasAnyEntry,
    );
  }

  static StudentTermResult computeStudentTermResult({
    required StudentModel student,
    required List<SubjectModel> subjects,
    required List<ExamMarkModel> studentMarks,
    required ExamTerm term,
  }) {
    final subjectResults = <SubjectTermResult>[];
    final termMarks = studentMarks.where((m) => m.term == term).toList();

    for (final subject in subjects) {
      final sid = subject.id;
      if (sid == null) continue;
      ExamMarkModel? monthly;
      ExamMarkModel? termExam;
      for (final m in termMarks) {
        if (m.subjectId == sid) {
          if (m.examType == ExamType.monthly) monthly = m;
          if (m.examType == ExamType.term) termExam = m;
        }
      }
      if (subject.isArchived && monthly == null && termExam == null) {
        continue;
      }
      subjectResults.add(
        computeSubjectTermResult(
          subject: subject,
          monthlyMark: monthly,
          termMark: termExam,
        ),
      );
    }

    final totalObtained = subjectResults.fold<double>(0, (s, r) => s + r.combinedObtained);
    final totalMax = subjectResults.fold<double>(0, (s, r) => s + r.combinedMax);
    final hasAnyEntry = subjectResults.any((r) => r.hasAnyEntry);
    final allEntered = subjectResults.isNotEmpty && subjectResults.every((r) => r.hasAnyEntry);
    final passed = allEntered && subjectResults.every((r) => r.passed);
    final pct = totalMax > 0 ? (totalObtained / totalMax) * 100.0 : 0.0;
    final avgGpa = (!passed || subjectResults.isEmpty)
        ? 0.0
        : double.parse(
            (subjectResults.fold<double>(0, (s, r) => s + r.gpa) / subjectResults.length)
                .toStringAsFixed(2),
          );

    return StudentTermResult(
      student: student,
      subjectResults: subjectResults,
      totalObtained: totalObtained,
      totalMax: totalMax,
      percentage: pct,
      gpa: avgGpa,
      gradeLetter: hasAnyEntry ? gradeLetterFromGpa(avgGpa, passed: passed) : '—',
      passed: passed,
      hasAnyEntry: hasAnyEntry,
    );
  }

  static StudentFinalResult computeStudentFinalResult({
    required StudentModel student,
    required List<SubjectModel> subjects,
    required List<ExamMarkModel> studentMarks,
  }) {
    final t1 = computeStudentTermResult(
      student: student,
      subjects: subjects,
      studentMarks: studentMarks,
      term: ExamTerm.first,
    );
    final t2 = computeStudentTermResult(
      student: student,
      subjects: subjects,
      studentMarks: studentMarks,
      term: ExamTerm.second,
    );
    final t3 = computeStudentTermResult(
      student: student,
      subjects: subjects,
      studentMarks: studentMarks,
      term: ExamTerm.third,
    );

    final subjectResults = <SubjectFinalResult>[];
    for (final subject in subjects) {
      final sid = subject.id;
      if (sid == null) continue;
      final r1 = t1.subjectResults.where((r) => r.subjectId == sid).firstOrNull;
      final r2 = t2.subjectResults.where((r) => r.subjectId == sid).firstOrNull;
      final r3 = t3.subjectResults.where((r) => r.subjectId == sid).firstOrNull;

      final hasAny = (r1?.hasAnyEntry ?? false) ||
          (r2?.hasAnyEntry ?? false) ||
          (r3?.hasAnyEntry ?? false);
      if (subject.isArchived && !hasAny) continue;

      final m1 = r1?.combinedMax ?? subject.combinedTermMax;
      final m2 = r2?.combinedMax ?? subject.combinedTermMax;
      final m3 = r3?.combinedMax ?? subject.combinedTermMax;
      final grandMax = m1 + m2 + m3;
      final v1 = (r1?.hasAnyEntry ?? false) ? r1!.combinedObtained : null;
      final v2 = (r2?.hasAnyEntry ?? false) ? r2!.combinedObtained : null;
      final v3 = (r3?.hasAnyEntry ?? false) ? r3!.combinedObtained : null;
      final grandTotal = (v1 ?? 0) + (v2 ?? 0) + (v3 ?? 0);
      final pct = grandMax > 0 ? (grandTotal / grandMax) * 100.0 : 0.0;
      final grade = hasAny
          ? gradeFromPercentage(pct, passPercentage: subject.passPercentage)
          : const GradeInfo(letter: '—', gpa: 0.0);
      final passed = hasAny && grade.letter != 'F';

      subjectResults.add(
        SubjectFinalResult(
          subjectId: sid,
          subjectNameBn: r3?.subjectNameBn ??
              r2?.subjectNameBn ??
              r1?.subjectNameBn ??
              subject.nameBn,
          subjectNameEn: r3?.subjectNameEn ??
              r2?.subjectNameEn ??
              r1?.subjectNameEn ??
              subject.nameEn,
          term1Total: v1,
          term2Total: v2,
          term3Total: v3,
          term1Max: m1,
          term2Max: m2,
          term3Max: m3,
          grandTotal: grandTotal,
          grandMax: grandMax,
          percentage: pct,
          gradeLetter: grade.letter,
          gpa: grade.gpa,
          passed: passed,
          hasAnyEntry: hasAny,
        ),
      );
    }

    final grandTotal = subjectResults.fold<double>(0, (s, r) => s + r.grandTotal);
    final grandMax = subjectResults.fold<double>(0, (s, r) => s + r.grandMax);
    final hasAnyEntry = subjectResults.any((r) => r.hasAnyEntry);
    final passed = hasAnyEntry &&
        subjectResults.isNotEmpty &&
        subjectResults.every((r) => r.passed);
    final pct = grandMax > 0 ? (grandTotal / grandMax) * 100.0 : 0.0;
    final avgGpa = (!passed || subjectResults.isEmpty)
        ? 0.0
        : double.parse(
            (subjectResults.fold<double>(0, (s, r) => s + r.gpa) / subjectResults.length)
                .toStringAsFixed(2),
          );

    return StudentFinalResult(
      student: student,
      subjectResults: subjectResults,
      term1Total: t1.totalObtained,
      term2Total: t2.totalObtained,
      term3Total: t3.totalObtained,
      grandTotal: grandTotal,
      grandMax: grandMax,
      percentage: pct,
      gpa: avgGpa,
      gradeLetter: hasAnyEntry ? gradeLetterFromGpa(avgGpa, passed: passed) : '—',
      passed: passed,
      hasAnyEntry: hasAnyEntry,
    );
  }

  static List<StudentTermResult> assignTermMeritPositions(List<StudentTermResult> results) {
    final passedList = results.where((r) => r.passed && r.hasAnyEntry).toList()
      ..sort((a, b) {
        final cmpTotal = b.totalObtained.compareTo(a.totalObtained);
        if (cmpTotal != 0) return cmpTotal;
        final cmpGpa = b.gpa.compareTo(a.gpa);
        if (cmpGpa != 0) return cmpGpa;
        return a.student.rollNumber.compareTo(b.student.rollNumber);
      });

    final meritByStudent = <int, int>{};
    for (int i = 0; i < passedList.length; i++) {
      final sid = passedList[i].student.id;
      if (sid != null) meritByStudent[sid] = i + 1;
    }

    return results
        .map((r) => r.copyWithMerit(
              r.student.id != null ? meritByStudent[r.student.id!] : null,
            ))
        .toList();
  }

  static List<StudentFinalResult> assignFinalMeritPositions(List<StudentFinalResult> results) {
    final passedList = results.where((r) => r.passed && r.hasAnyEntry).toList()
      ..sort((a, b) {
        final cmpTotal = b.grandTotal.compareTo(a.grandTotal);
        if (cmpTotal != 0) return cmpTotal;
        final cmpGpa = b.gpa.compareTo(a.gpa);
        if (cmpGpa != 0) return cmpGpa;
        return a.student.rollNumber.compareTo(b.student.rollNumber);
      });

    final meritByStudent = <int, int>{};
    for (int i = 0; i < passedList.length; i++) {
      final sid = passedList[i].student.id;
      if (sid != null) meritByStudent[sid] = i + 1;
    }

    return results
        .map((r) => r.copyWithMerit(
              r.student.id != null ? meritByStudent[r.student.id!] : null,
            ))
        .toList();
  }
}
