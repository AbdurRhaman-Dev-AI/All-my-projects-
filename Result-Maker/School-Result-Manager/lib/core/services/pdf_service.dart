import 'dart:io';

import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/models/result_models.dart';
import '../../data/models/school_profile.dart';
import '../constants/app_constants.dart';
import '../l10n/app_strings.dart';
import 'grading_engine.dart';

class PdfService {
  PdfService._();
  static const MethodChannel _channel = MethodChannel(AppConstants.pdfChannel);

  static Future<Directory> _pdfDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'pdfs'));
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  static String _safeName(String input) {
    return input.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  }

  static Future<File> generateTermReportCardPdf({
    required SchoolProfile school,
    required StudentTermResult result,
    required ExamTerm term,
    required bool isBn,
  }) async {
    final dir = await _pdfDir();
    final fileName =
        'report_${_safeName(result.student.className)}_${result.student.section}_r${result.student.rollNumber}_t${term.value}_${result.student.academicYear}.pdf';
    final outPath = p.join(dir.path, fileName);

    final columns = isBn
        ? ['বিষয়', 'মাসিক', 'সাময়িক', 'মোট', 'পূর্ণমান', 'গ্রেড', 'জিপিএ']
        : ['Subject', 'Monthly', 'Term', 'Total', 'Full', 'Grade', 'GPA'];
    final weights = [2.6, 1.0, 1.0, 1.0, 1.0, 0.9, 0.9];

    final rows = result.subjectResults.map((s) {
      final mStr = s.monthlyAbsent
          ? AppStrings.t('absent', isBn)
          : BengaliUtils.formatMark(s.monthlyObtained, isBn);
      final tStr = s.termAbsent
          ? AppStrings.t('absent', isBn)
          : BengaliUtils.formatMark(s.termObtained, isBn);
      return [
        s.displayName(isBn),
        mStr,
        tStr,
        BengaliUtils.formatMark(s.combinedObtained, isBn),
        BengaliUtils.formatMark(s.combinedMax, isBn),
        s.gradeLetter,
        BengaliUtils.formatGpa(s.gpa, isBn),
      ];
    }).toList();

    final meritStr = result.meritPosition != null
        ? BengaliUtils.formatOrdinal(result.meritPosition!, isBn)
        : '—';

    final now = DateTime.now();
    final dateFormatted =
        '${BengaliUtils.formatNumber(now.day, isBn)}/${BengaliUtils.formatNumber(now.month, isBn)}/${BengaliUtils.formatNumber(now.year, isBn)}';

    final args = <String, Object?>{
      'outputPath': outPath,
      'schoolName': school.displayName(isBn),
      'schoolAddress': school.address,
      'schoolEiin': school.eiin.isNotEmpty
          ? 'EIIN: ${BengaliUtils.formatDigits(school.eiin, isBn)}'
          : '',
      'logoPath': school.logoPath,
      'studentPhotoPath': result.student.photoPath,
      'title': '${AppStrings.termTitle(term, isBn)} — ${AppStrings.t('report_card', isBn)}',
      'subtitle':
          '${AppStrings.t('year', isBn)}: ${BengaliUtils.formatNumber(result.student.academicYear, isBn)}',
      'studentInfo': [
        {'label': AppStrings.t('name', isBn), 'value': result.student.name},
        {
          'label': AppStrings.t('roll', isBn),
          'value': BengaliUtils.formatNumber(result.student.rollNumber, isBn),
        },
        {
          'label': AppStrings.t('class', isBn),
          'value': AppConstants.classLabel(result.student.className, isBn),
        },
        {
          'label': AppStrings.t('section', isBn),
          'value': AppConstants.sectionLabel(result.student.section, isBn),
        },
        if ((result.student.studentIdCode ?? '').isNotEmpty)
          {'label': 'ID', 'value': result.student.studentIdCode!},
        {'label': AppStrings.t('merit', isBn), 'value': meritStr},
      ],
      'columns': columns,
      'columnWeights': weights,
      'rows': rows,
      'summaryItems': [
        {
          'label': AppStrings.t('grand_total', isBn),
          'value':
              '${BengaliUtils.formatMark(result.totalObtained, isBn)} / ${BengaliUtils.formatMark(result.totalMax, isBn)}',
        },
        {
          'label': AppStrings.t('percentage', isBn),
          'value': '${BengaliUtils.formatNumber(result.percentage, isBn, decimals: 1)}%',
        },
        {'label': AppStrings.t('gpa', isBn), 'value': BengaliUtils.formatGpa(result.gpa, isBn)},
        {'label': AppStrings.t('grade', isBn), 'value': result.gradeLetter},
      ],
      'passed': result.passed,
      'statusLabel': result.passed
          ? (isBn ? 'ফলাফল: উত্তীর্ণ (Passed)' : 'Result: Passed')
          : (isBn ? 'ফলাফল: অনুত্তীর্ণ (Failed)' : 'Result: Failed'),
      'gradingScaleTitle': isBn ? 'গ্রেডিং পদ্ধতি (NCTB ৫.০ স্কেল)' : 'Grading Scale (NCTB 5.0 Scale)',
      'gradingScaleLines': GradingEngine.scaleLegend(isBn),
      'classTeacherLabel': school.classTeacherLabel(isBn),
      'headTeacherLabel': school.headTeacherLabel(isBn),
      'dateLabel': '${AppStrings.t('date', isBn)}: $dateFormatted',
    };

    final String path = await _channel.invokeMethod('generateReportCardPdf', args);
    return File(path);
  }

  static Future<File> generateFinalReportCardPdf({
    required SchoolProfile school,
    required StudentFinalResult result,
    required bool isBn,
  }) async {
    final dir = await _pdfDir();
    final fileName =
        'final_report_${_safeName(result.student.className)}_${result.student.section}_r${result.student.rollNumber}_${result.student.academicYear}.pdf';
    final outPath = p.join(dir.path, fileName);

    final columns = isBn
        ? ['বিষয়', '১ম পর্ব', '২য় পর্ব', '৩য় পর্ব', 'মোট', 'পূর্ণমান', 'গ্রেড', 'জিপিএ']
        : ['Subject', 'Term 1', 'Term 2', 'Term 3', 'Total', 'Full', 'Grade', 'GPA'];
    final weights = [2.4, 0.9, 0.9, 0.9, 1.0, 1.0, 0.85, 0.85];

    final rows = result.subjectResults.map((s) {
      return [
        s.displayName(isBn),
        BengaliUtils.formatMark(s.term1Total, isBn),
        BengaliUtils.formatMark(s.term2Total, isBn),
        BengaliUtils.formatMark(s.term3Total, isBn),
        BengaliUtils.formatMark(s.grandTotal, isBn),
        BengaliUtils.formatMark(s.grandMax, isBn),
        s.gradeLetter,
        BengaliUtils.formatGpa(s.gpa, isBn),
      ];
    }).toList();

    final meritStr = result.meritPosition != null
        ? BengaliUtils.formatOrdinal(result.meritPosition!, isBn)
        : '—';
    final now = DateTime.now();
    final dateFormatted =
        '${BengaliUtils.formatNumber(now.day, isBn)}/${BengaliUtils.formatNumber(now.month, isBn)}/${BengaliUtils.formatNumber(now.year, isBn)}';

    final args = <String, Object?>{
      'outputPath': outPath,
      'schoolName': school.displayName(isBn),
      'schoolAddress': school.address,
      'schoolEiin': school.eiin.isNotEmpty
          ? 'EIIN: ${BengaliUtils.formatDigits(school.eiin, isBn)}'
          : '',
      'logoPath': school.logoPath,
      'studentPhotoPath': result.student.photoPath,
      'title': '${AppStrings.finalResultTitle(isBn)} — ${AppStrings.t('report_card', isBn)}',
      'subtitle':
          '${AppStrings.t('year', isBn)}: ${BengaliUtils.formatNumber(result.student.academicYear, isBn)}',
      'studentInfo': [
        {'label': AppStrings.t('name', isBn), 'value': result.student.name},
        {
          'label': AppStrings.t('roll', isBn),
          'value': BengaliUtils.formatNumber(result.student.rollNumber, isBn),
        },
        {
          'label': AppStrings.t('class', isBn),
          'value': AppConstants.classLabel(result.student.className, isBn),
        },
        {
          'label': AppStrings.t('section', isBn),
          'value': AppConstants.sectionLabel(result.student.section, isBn),
        },
        if ((result.student.studentIdCode ?? '').isNotEmpty)
          {'label': 'ID', 'value': result.student.studentIdCode!},
        {'label': AppStrings.t('merit', isBn), 'value': meritStr},
      ],
      'columns': columns,
      'columnWeights': weights,
      'rows': rows,
      'summaryItems': [
        {
          'label': AppStrings.t('grand_total', isBn),
          'value':
              '${BengaliUtils.formatMark(result.grandTotal, isBn)} / ${BengaliUtils.formatMark(result.grandMax, isBn)}',
        },
        {
          'label': AppStrings.t('percentage', isBn),
          'value': '${BengaliUtils.formatNumber(result.percentage, isBn, decimals: 1)}%',
        },
        {'label': AppStrings.t('gpa', isBn), 'value': BengaliUtils.formatGpa(result.gpa, isBn)},
        {'label': AppStrings.t('grade', isBn), 'value': result.gradeLetter},
      ],
      'passed': result.passed,
      'statusLabel': result.passed
          ? (isBn ? 'ফলাফল: উত্তীর্ণ (Passed)' : 'Result: Passed')
          : (isBn ? 'ফলাফল: অনুত্তীর্ণ (Failed)' : 'Result: Failed'),
      'gradingScaleTitle': isBn ? 'গ্রেডিং পদ্ধতি (NCTB ৫.০ স্কেল)' : 'Grading Scale (NCTB 5.0 Scale)',
      'gradingScaleLines': GradingEngine.scaleLegend(isBn),
      'classTeacherLabel': school.classTeacherLabel(isBn),
      'headTeacherLabel': school.headTeacherLabel(isBn),
      'dateLabel': '${AppStrings.t('date', isBn)}: $dateFormatted',
    };

    final String path = await _channel.invokeMethod('generateReportCardPdf', args);
    return File(path);
  }

  static Future<File> generateTabulationPdf({
    required SchoolProfile school,
    required String title,
    required String subtitle,
    required String summaryLine,
    required List<String> columns,
    required List<double> weights,
    required List<List<String>> rows,
    required String fileKey,
    required bool isBn,
  }) async {
    final dir = await _pdfDir();
    final outPath = p.join(dir.path, 'tabulation_${_safeName(fileKey)}.pdf');
    final args = <String, Object?>{
      'outputPath': outPath,
      'schoolName': school.displayName(isBn),
      'title': title,
      'subtitle': subtitle,
      'summaryLine': summaryLine,
      'columns': columns,
      'columnWeights': weights,
      'rows': rows,
      'pageLabel': isBn ? 'পৃষ্ঠা' : 'Page',
    };
    final String path = await _channel.invokeMethod('generateTabulationPdf', args);
    return File(path);
  }

  static Future<void> openPdf(File file) async {
    await OpenFilex.open(file.path);
  }

  static Future<void> sharePdf(File file, {String? subject}) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: subject ?? p.basename(file.path),
      ),
    );
  }
}
