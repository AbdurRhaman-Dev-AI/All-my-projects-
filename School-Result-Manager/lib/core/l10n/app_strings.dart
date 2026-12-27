import '../constants/app_constants.dart';

class BengaliUtils {
  BengaliUtils._();

  static const List<String> _bnDigits = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];
  static const List<String> _enDigits = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];

  static String toBengaliDigits(String input) {
    var out = input;
    for (int i = 0; i < 10; i++) {
      out = out.replaceAll(_enDigits[i], _bnDigits[i]);
    }
    return out;
  }

  static String toEnglishDigits(String input) {
    var out = input;
    for (int i = 0; i < 10; i++) {
      out = out.replaceAll(_bnDigits[i], _enDigits[i]);
    }
    return out;
  }

  static String formatDigits(String input, bool isBn) {
    return isBn ? toBengaliDigits(input) : toEnglishDigits(input);
  }

  static String formatNumber(num value, bool isBn, {int decimals = 0}) {
    final bool isWhole = value % 1 == 0;
    final raw = isWhole && decimals == 0
        ? value.toInt().toString()
        : value.toStringAsFixed(isWhole && decimals == 0 ? 0 : decimals);
    return isBn ? toBengaliDigits(raw) : raw;
  }

  static String formatMark(num? value, bool isBn) {
    if (value == null) return '—';
    final isWhole = (value - value.roundToDouble()).abs() < 0.001;
    final raw = isWhole ? value.round().toString() : value.toStringAsFixed(1);
    return isBn ? toBengaliDigits(raw) : raw;
  }

  static String formatGpa(double value, bool isBn) {
    final raw = value.toStringAsFixed(2);
    return isBn ? toBengaliDigits(raw) : raw;
  }

  static String formatOrdinal(int position, bool isBn) {
    if (isBn) {
      final numStr = toBengaliDigits(position.toString());
      if (position == 1) return '$numStrম';
      if (position == 2 || position == 3) return '$numStrয়';
      if (position == 4) return '$numStrর্থ';
      if (position >= 5 && position <= 10) {
        const suffixes = {5: 'ম', 6: 'ষ্ঠ', 7: 'ম', 8: 'ম', 9: 'ম', 10: 'ম'};
        return '$numStr${suffixes[position] ?? 'তম'}';
      }
      return '$numStrতম';
    }
    final mod100 = position % 100;
    if (mod100 >= 11 && mod100 <= 13) return '${position}th';
    switch (position % 10) {
      case 1:
        return '${position}st';
      case 2:
        return '${position}nd';
      case 3:
        return '${position}rd';
      default:
        return '${position}th';
    }
  }

  static double? parseFlexibleDouble(String raw) {
    final normalized = toEnglishDigits(raw.trim()).replaceAll(',', '');
    if (normalized.isEmpty) return null;
    return double.tryParse(normalized);
  }

  static int? parseFlexibleInt(String raw) {
    final normalized = toEnglishDigits(raw.trim()).replaceAll(',', '');
    if (normalized.isEmpty) return null;
    return int.tryParse(normalized);
  }
}

class AppStrings {
  AppStrings._();

  static String termTitle(ExamTerm term, bool isBn) {
    switch (term) {
      case ExamTerm.first:
        return isBn ? '১ম পর্ব' : 'First Term';
      case ExamTerm.second:
        return isBn ? '২য় পর্ব' : 'Second Term';
      case ExamTerm.third:
        return isBn ? '৩য় পর্ব' : 'Third Term';
    }
  }

  static String termSubtitle(ExamTerm term, bool isBn) {
    return isBn ? termTitle(term, false) : termTitle(term, true);
  }

  static String examName(ExamTerm term, ExamType type, bool isBn) {
    if (isBn) {
      switch (term) {
        case ExamTerm.first:
          return type == ExamType.monthly ? 'প্রথম মাসিক পরীক্ষা' : 'প্রথম সাময়িক পরীক্ষা';
        case ExamTerm.second:
          return type == ExamType.monthly ? 'দ্বিতীয় মাসিক পরীক্ষা' : 'দ্বিতীয় সাময়িক পরীক্ষা';
        case ExamTerm.third:
          return type == ExamType.monthly ? 'তৃতীয় মাসিক পরীক্ষা' : 'তৃতীয় সাময়িক পরীক্ষা';
      }
    }
    switch (term) {
      case ExamTerm.first:
        return type == ExamType.monthly ? 'First Monthly Examination' : 'First Term Examination';
      case ExamTerm.second:
        return type == ExamType.monthly ? 'Second Monthly Examination' : 'Second Term Examination';
      case ExamTerm.third:
        return type == ExamType.monthly ? 'Third Monthly Examination' : 'Third Term Examination';
    }
  }

  static String examShortLabel(ExamType type, bool isBn) {
    if (type == ExamType.monthly) {
      return isBn ? 'মাসিক' : 'Monthly';
    }
    return isBn ? 'সাময়িক' : 'Term';
  }

  static String finalResultTitle(bool isBn) => isBn ? 'চূড়ান্ত ফলাফল' : 'Final Result';
  static String finalResultSubtitle(bool isBn) => isBn ? 'Final Result' : 'চূড়ান্ত ফলাফল';

  static String t(String key, bool isBn) {
    final pair = _map[key];
    if (pair == null) return key;
    return isBn ? pair.$1 : pair.$2;
  }

  static const Map<String, (String, String)> _map = {
    'app_name': ('স্কুল ফলাফল ব্যবস্থাপক', 'School Result Manager'),
    'management': ('ব্যবস্থাপনা ও সেটিংস', 'Management & Settings'),
    'students': ('শিক্ষার্থী ব্যবস্থাপনা', 'Student Management'),
    'subjects': ('বিষয় ব্যবস্থাপনা', 'Subject Management'),
    'documents': ('স্ক্যানকৃত কাগজপত্র', 'Scanned Documents'),
    'school_profile': ('বিদ্যালয়ের তথ্য', 'School Profile'),
    'security': ('নিরাপত্তা ও লক', 'Security & Lock'),
    'backup': ('ব্যাকআপ ও পুনরুদ্ধার', 'Backup & Restore'),
    'language': ('ভাষা', 'Language'),
    'class': ('শ্রেণি', 'Class'),
    'section': ('শাখা', 'Section'),
    'year': ('শিক্ষাবর্ষ', 'Academic Year'),
    'roll': ('রোল', 'Roll'),
    'name': ('নাম', 'Name'),
    'subject': ('বিষয়', 'Subject'),
    'save': ('সংরক্ষণ করুন', 'Save'),
    'save_all': ('সব সংরক্ষণ করুন', 'Save All'),
    'cancel': ('বাতিল', 'Cancel'),
    'delete': ('মুছে ফেলুন', 'Delete'),
    'edit': ('সম্পাদনা', 'Edit'),
    'add': ('যোগ করুন', 'Add'),
    'search': ('অনুসন্ধান করুন...', 'Search...'),
    'absent': ('অনুপস্থিত', 'Absent'),
    'present': ('উপস্থিত', 'Present'),
    'total': ('মোট', 'Total'),
    'grand_total': ('সর্বমোট', 'Grand Total'),
    'gpa': ('জিপিএ', 'GPA'),
    'grade': ('গ্রেড', 'Grade'),
    'merit': ('মেধাক্রম', 'Merit Position'),
    'passed': ('উত্তীর্ণ', 'Passed'),
    'failed': ('অনুত্তীর্ণ', 'Failed'),
    'pass_rate': ('পাসের হার', 'Pass Rate'),
    'highest': ('সর্বোচ্চ নম্বর', 'Highest Marks'),
    'monthly_test': ('মাসিক পরীক্ষা', 'Monthly Test'),
    'term_exam': ('সাময়িক পরীক্ষা', 'Term Examination'),
    'max_marks': ('পূর্ণমান', 'Full Marks'),
    'combined_result': ('সমন্বিত ফলাফল', 'Combined Result'),
    'view_term_result': ('পর্বের সমন্বিত ফলাফল দেখুন', 'View Term Combined Result'),
    'report_card': ('প্রগতিপত্র', 'Report Card'),
    'tabulation_sheet': ('ফলাফল তালিকা (ট্যাবুলেশন)', 'Class Tabulation Sheet'),
    'export_pdf': ('পিডিএফ তৈরি ও দেখুন', 'Generate & Open PDF'),
    'share_pdf': ('পিডিএফ শেয়ার করুন', 'Share PDF'),
    'scan_doc': ('কাগজ স্ক্যান করুন', 'Scan Document'),
    'class_teacher': ('শ্রেণি শিক্ষক', 'Class Teacher'),
    'head_teacher': ('প্রধান শিক্ষক', 'Head Teacher'),
    'date': ('তারিখ', 'Date'),
    'no_students': ('কোনো শিক্ষার্থী পাওয়া যায়নি', 'No students found'),
    'add_students_hint': (
      'ব্যবস্থাপনা মেনু থেকে শিক্ষার্থী যোগ করুন অথবা Excel/CSV আমদানি করুন।',
      'Add students or import from Excel/CSV via Management menu.'
    ),
    'saved_success': ('সফলভাবে সংরক্ষিত হয়েছে', 'Saved successfully'),
    'confirm_delete': ('আপনি কি নিশ্চিত যে মুছে ফেলতে চান?', 'Are you sure you want to delete?'),
    'unlock': ('আনলক করুন', 'Unlock'),
    'enter_pin': ('আপনার ৪-সংখ্যার পিন লিখুন', 'Enter your 4-digit PIN'),
    'offline_badge': ('সম্পূর্ণ অফলাইন', '100% Offline'),
    'percentage': ('শতকরা হার', 'Percentage'),
  };
}
