import 'package:material_ui/material_ui.dart';

enum ExamTerm {
  first(1),
  second(2),
  third(3);

  const ExamTerm(this.value);
  final int value;

  static ExamTerm fromValue(int value) {
    return ExamTerm.values.firstWhere(
      (e) => e.value == value,
      orElse: () => ExamTerm.first,
    );
  }
}

enum ExamType {
  monthly('monthly'),
  term('term');

  const ExamType(this.value);
  final String value;

  static ExamType fromValue(String value) {
    return ExamType.values.firstWhere(
      (e) => e.value == value,
      orElse: () => ExamType.monthly,
    );
  }
}

class DefaultSubjectSeed {
  const DefaultSubjectSeed({
    required this.nameBn,
    required this.nameEn,
    required this.monthlyMax,
    required this.termMax,
    required this.passPercentage,
    required this.sortOrder,
  });

  final String nameBn;
  final String nameEn;
  final double monthlyMax;
  final double termMax;
  final double passPercentage;
  final int sortOrder;
}

class ClassOption {
  const ClassOption({required this.value, required this.labelBn, required this.labelEn});
  final String value;
  final String labelBn;
  final String labelEn;

  String label(bool isBn) => isBn ? labelBn : labelEn;
}

class SectionOption {
  const SectionOption({required this.value, required this.labelBn, required this.labelEn});
  final String value;
  final String labelBn;
  final String labelEn;

  String label(bool isBn) => isBn ? labelBn : labelEn;
}

class AppConstants {
  AppConstants._();

  static const String appNameEn = 'School Result Manager';
  static const String appNameBn = 'স্কুল ফলাফল ব্যবস্থাপক';
  static const String fontFamily = 'NotoSansBengali';
  static const String pdfChannel = 'com.schoolresult.manager/pdf';

  static const double defaultMonthlyMax = 20;
  static const double defaultTermMax = 80;
  static const double defaultPassPercentage = 33;

  static const List<DefaultSubjectSeed> defaultSubjects = [
    DefaultSubjectSeed(
      nameBn: 'বাংলা',
      nameEn: 'Bangla',
      monthlyMax: 20,
      termMax: 80,
      passPercentage: 33,
      sortOrder: 1,
    ),
    DefaultSubjectSeed(
      nameBn: 'ইংরেজি',
      nameEn: 'English',
      monthlyMax: 20,
      termMax: 80,
      passPercentage: 33,
      sortOrder: 2,
    ),
    DefaultSubjectSeed(
      nameBn: 'গণিত',
      nameEn: 'Mathematics',
      monthlyMax: 20,
      termMax: 80,
      passPercentage: 33,
      sortOrder: 3,
    ),
    DefaultSubjectSeed(
      nameBn: 'ধর্ম',
      nameEn: 'Religion',
      monthlyMax: 20,
      termMax: 80,
      passPercentage: 33,
      sortOrder: 4,
    ),
    DefaultSubjectSeed(
      nameBn: 'চারু ও কারুকলা',
      nameEn: 'Art',
      monthlyMax: 20,
      termMax: 80,
      passPercentage: 33,
      sortOrder: 5,
    ),
    DefaultSubjectSeed(
      nameBn: 'বিজ্ঞান',
      nameEn: 'Science',
      monthlyMax: 20,
      termMax: 80,
      passPercentage: 33,
      sortOrder: 6,
    ),
  ];

  static const List<ClassOption> classes = [
    ClassOption(value: 'Class 1', labelBn: '১ম শ্রেণি', labelEn: 'Class 1'),
    ClassOption(value: 'Class 2', labelBn: '২য় শ্রেণি', labelEn: 'Class 2'),
    ClassOption(value: 'Class 3', labelBn: '৩য় শ্রেণি', labelEn: 'Class 3'),
    ClassOption(value: 'Class 4', labelBn: '৪র্থ শ্রেণি', labelEn: 'Class 4'),
    ClassOption(value: 'Class 5', labelBn: '৫ম শ্রেণি', labelEn: 'Class 5'),
    ClassOption(value: 'Class 6', labelBn: '৬ষ্ঠ শ্রেণি', labelEn: 'Class 6'),
    ClassOption(value: 'Class 7', labelBn: '৭ম শ্রেণি', labelEn: 'Class 7'),
    ClassOption(value: 'Class 8', labelBn: '৮ম শ্রেণি', labelEn: 'Class 8'),
    ClassOption(value: 'Class 9', labelBn: '৯ম শ্রেণি', labelEn: 'Class 9'),
    ClassOption(value: 'Class 10', labelBn: '১০ম শ্রেণি', labelEn: 'Class 10'),
  ];

  static const List<SectionOption> sections = [
    SectionOption(value: 'A', labelBn: 'ক', labelEn: 'A'),
    SectionOption(value: 'B', labelBn: 'খ', labelEn: 'B'),
    SectionOption(value: 'C', labelBn: 'গ', labelEn: 'C'),
    SectionOption(value: 'D', labelBn: 'ঘ', labelEn: 'D'),
  ];

  static String classLabel(String value, bool isBn) {
    final match = classes.where((c) => c.value == value);
    if (match.isNotEmpty) return match.first.label(isBn);
    return value;
  }

  static String sectionLabel(String value, bool isBn) {
    final match = sections.where((s) => s.value == value);
    if (match.isNotEmpty) return match.first.label(isBn);
    return value;
  }

  static List<int> academicYears() {
    final now = DateTime.now().year;
    return [for (int y = now - 2; y <= now + 2; y++) y];
  }

  static const Color primaryColor = Color(0xFF0D6E6E);
  static const Color primaryDark = Color(0xFF094F4F);
  static const Color accentColor = Color(0xFFD97706);
}
