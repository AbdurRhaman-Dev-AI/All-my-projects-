import 'student_model.dart';

class GradeInfo {
  const GradeInfo({required this.letter, required this.gpa});
  final String letter;
  final double gpa;
}

class SubjectTermResult {
  const SubjectTermResult({
    required this.subjectId,
    required this.subjectNameBn,
    required this.subjectNameEn,
    this.monthlyObtained,
    required this.monthlyMax,
    required this.monthlyAbsent,
    this.termObtained,
    required this.termMax,
    required this.termAbsent,
    required this.combinedObtained,
    required this.combinedMax,
    required this.percentage,
    required this.gradeLetter,
    required this.gpa,
    required this.passed,
    required this.hasAnyEntry,
  });

  final int subjectId;
  final String subjectNameBn;
  final String subjectNameEn;
  final double? monthlyObtained;
  final double monthlyMax;
  final bool monthlyAbsent;
  final double? termObtained;
  final double termMax;
  final bool termAbsent;
  final double combinedObtained;
  final double combinedMax;
  final double percentage;
  final String gradeLetter;
  final double gpa;
  final bool passed;
  final bool hasAnyEntry;

  String displayName(bool isBn) {
    if (isBn) {
      return subjectNameBn.trim().isNotEmpty ? subjectNameBn : subjectNameEn;
    }
    return subjectNameEn.trim().isNotEmpty ? subjectNameEn : subjectNameBn;
  }
}

class SubjectFinalResult {
  const SubjectFinalResult({
    required this.subjectId,
    required this.subjectNameBn,
    required this.subjectNameEn,
    required this.term1Total,
    required this.term2Total,
    required this.term3Total,
    required this.term1Max,
    required this.term2Max,
    required this.term3Max,
    required this.grandTotal,
    required this.grandMax,
    required this.percentage,
    required this.gradeLetter,
    required this.gpa,
    required this.passed,
    required this.hasAnyEntry,
  });

  final int subjectId;
  final String subjectNameBn;
  final String subjectNameEn;
  final double? term1Total;
  final double? term2Total;
  final double? term3Total;
  final double term1Max;
  final double term2Max;
  final double term3Max;
  final double grandTotal;
  final double grandMax;
  final double percentage;
  final String gradeLetter;
  final double gpa;
  final bool passed;
  final bool hasAnyEntry;

  String displayName(bool isBn) {
    if (isBn) {
      return subjectNameBn.trim().isNotEmpty ? subjectNameBn : subjectNameEn;
    }
    return subjectNameEn.trim().isNotEmpty ? subjectNameEn : subjectNameBn;
  }
}

class StudentTermResult {
  const StudentTermResult({
    required this.student,
    required this.subjectResults,
    required this.totalObtained,
    required this.totalMax,
    required this.percentage,
    required this.gpa,
    required this.gradeLetter,
    required this.passed,
    required this.hasAnyEntry,
    this.meritPosition,
  });

  final StudentModel student;
  final List<SubjectTermResult> subjectResults;
  final double totalObtained;
  final double totalMax;
  final double percentage;
  final double gpa;
  final String gradeLetter;
  final bool passed;
  final bool hasAnyEntry;
  final int? meritPosition;

  StudentTermResult copyWithMerit(int? merit) => StudentTermResult(
        student: student,
        subjectResults: subjectResults,
        totalObtained: totalObtained,
        totalMax: totalMax,
        percentage: percentage,
        gpa: gpa,
        gradeLetter: gradeLetter,
        passed: passed,
        hasAnyEntry: hasAnyEntry,
        meritPosition: merit,
      );
}

class StudentFinalResult {
  const StudentFinalResult({
    required this.student,
    required this.subjectResults,
    required this.term1Total,
    required this.term2Total,
    required this.term3Total,
    required this.grandTotal,
    required this.grandMax,
    required this.percentage,
    required this.gpa,
    required this.gradeLetter,
    required this.passed,
    required this.hasAnyEntry,
    this.meritPosition,
  });

  final StudentModel student;
  final List<SubjectFinalResult> subjectResults;
  final double term1Total;
  final double term2Total;
  final double term3Total;
  final double grandTotal;
  final double grandMax;
  final double percentage;
  final double gpa;
  final String gradeLetter;
  final bool passed;
  final bool hasAnyEntry;
  final int? meritPosition;

  StudentFinalResult copyWithMerit(int? merit) => StudentFinalResult(
        student: student,
        subjectResults: subjectResults,
        term1Total: term1Total,
        term2Total: term2Total,
        term3Total: term3Total,
        grandTotal: grandTotal,
        grandMax: grandMax,
        percentage: percentage,
        gpa: gpa,
        gradeLetter: gradeLetter,
        passed: passed,
        hasAnyEntry: hasAnyEntry,
        meritPosition: merit,
      );
}
