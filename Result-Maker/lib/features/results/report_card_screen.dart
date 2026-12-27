import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/services/grading_engine.dart';
import '../../core/services/pdf_service.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/exam_mark_model.dart';
import '../../data/models/result_models.dart';
import '../../data/models/school_profile.dart';
import '../../data/models/student_model.dart';
import '../../data/repositories/document_repository.dart';
import '../../data/repositories/mark_repository.dart';
import '../../data/repositories/student_repository.dart';
import '../../data/repositories/subject_repository.dart';
import '../../providers/app_state_provider.dart';

class ReportCardScreen extends StatefulWidget {
  const ReportCardScreen({
    super.key,
    required this.student,
    this.term,
    this.termResult,
    this.finalResult,
    this.onOpenDocuments,
  });

  final StudentModel student;
  final ExamTerm? term; // null = Final Result
  final StudentTermResult? termResult;
  final StudentFinalResult? finalResult;
  final void Function(int studentId)? onOpenDocuments;

  @override
  State<ReportCardScreen> createState() => _ReportCardScreenState();
}

class _ReportCardScreenState extends State<ReportCardScreen> {
  StudentTermResult? _termResult;
  StudentFinalResult? _finalResult;
  bool _loading = true;
  bool _generatingPdf = false;
  bool _sharingPdf = false;
  String? _errorMessage;

  int _linkedDocCount = 0;
  File? _cachedPdfFile;
  bool? _cachedPdfIsBn;

  bool get _isTermMode => widget.term != null;

  @override
  void initState() {
    super.initState();
    _termResult = widget.termResult;
    _finalResult = widget.finalResult;
    _initData();
  }

  Future<void> _initData() async {
    final hasPrecomputed = (_isTermMode && _termResult != null) ||
        (!_isTermMode && _finalResult != null);

    if (hasPrecomputed) {
      setState(() => _loading = false);
      await _loadLinkedDocumentsCount();
      return;
    }

    await Future.wait([
      _computeResult(),
      _loadLinkedDocumentsCount(),
    ]);
  }

  Future<void> _computeResult() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      final subjects = await SubjectRepository.instance.getSubjects(includeArchived: true);
      final classmates = await StudentRepository.instance.getStudents(
        className: widget.student.className,
        section: widget.student.section,
        academicYear: widget.student.academicYear,
      );

      final studentsToEvaluate = classmates.isNotEmpty ? classmates : [widget.student];
      final classMarks = await MarkRepository.instance.getMarksForClassYear(
        className: widget.student.className,
        section: widget.student.section,
        academicYear: widget.student.academicYear,
      );

      final marksByStudent = <int, List<ExamMarkModel>>{};
      for (final m in classMarks) {
        marksByStudent.putIfAbsent(m.studentId, () => []).add(m);
      }

      // Ensure target student's marks are present even if classmates query excluded them.
      if (widget.student.id != null && !marksByStudent.containsKey(widget.student.id!)) {
        final directMarks = await MarkRepository.instance.getMarksForStudent(
          studentId: widget.student.id!,
          academicYear: widget.student.academicYear,
        );
        marksByStudent[widget.student.id!] = directMarks;
      }

      if (_isTermMode) {
        final raw = studentsToEvaluate.map((s) {
          final sm = s.id == null
              ? const <ExamMarkModel>[]
              : (marksByStudent[s.id!] ?? const <ExamMarkModel>[]);
          return GradingEngine.computeStudentTermResult(
            student: s,
            subjects: subjects,
            studentMarks: sm,
            term: widget.term!,
          );
        }).toList();
        final ranked = GradingEngine.assignTermMeritPositions(raw);
        final match = ranked.where((r) => r.student.id == widget.student.id).firstOrNull ??
            GradingEngine.computeStudentTermResult(
              student: widget.student,
              subjects: subjects,
              studentMarks: widget.student.id == null
                  ? const <ExamMarkModel>[]
                  : (marksByStudent[widget.student.id!] ?? const <ExamMarkModel>[]),
              term: widget.term!,
            );

        if (!mounted) return;
        setState(() {
          _termResult = match;
          _loading = false;
        });
      } else {
        final raw = studentsToEvaluate.map((s) {
          final sm = s.id == null
              ? const <ExamMarkModel>[]
              : (marksByStudent[s.id!] ?? const <ExamMarkModel>[]);
          return GradingEngine.computeStudentFinalResult(
            student: s,
            subjects: subjects,
            studentMarks: sm,
          );
        }).toList();
        final ranked = GradingEngine.assignFinalMeritPositions(raw);
        final match = ranked.where((r) => r.student.id == widget.student.id).firstOrNull ??
            GradingEngine.computeStudentFinalResult(
              student: widget.student,
              subjects: subjects,
              studentMarks: widget.student.id == null
                  ? const <ExamMarkModel>[]
                  : (marksByStudent[widget.student.id!] ?? const <ExamMarkModel>[]),
            );

        if (!mounted) return;
        setState(() {
          _finalResult = match;
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = e.toString();
      });
    }
  }

  Future<void> _loadLinkedDocumentsCount() async {
    final sid = widget.student.id;
    if (sid == null) return;
    try {
      final docs = await DocumentRepository.instance.getDocuments(studentId: sid);
      if (!mounted) return;
      setState(() => _linkedDocCount = docs.length);
    } catch (_) {
      // Silently ignore document count lookup errors so report card stays visible.
    }
  }

  Future<File> _ensurePdfGenerated(SchoolProfile school, bool isBn) async {
    if (_cachedPdfFile != null &&
        _cachedPdfIsBn == isBn &&
        _cachedPdfFile!.existsSync()) {
      return _cachedPdfFile!;
    }

    final File file;
    if (_isTermMode) {
      file = await PdfService.generateTermReportCardPdf(
        school: school,
        result: _termResult!,
        term: widget.term!,
        isBn: isBn,
      );
    } else {
      file = await PdfService.generateFinalReportCardPdf(
        school: school,
        result: _finalResult!,
        isBn: isBn,
      );
    }

    _cachedPdfFile = file;
    _cachedPdfIsBn = isBn;
    return file;
  }

  Future<void> _handleOpenPdf() async {
    if (_generatingPdf || _sharingPdf || _loading) return;
    if ((_isTermMode && _termResult == null) || (!_isTermMode && _finalResult == null)) {
      return;
    }

    final appState = context.read<AppStateProvider>();
    final isBn = appState.isBn;
    setState(() => _generatingPdf = true);

    try {
      final file = await _ensurePdfGenerated(appState.schoolProfile, isBn);
      await PdfService.openPdf(file);
    } catch (e) {
      if (!mounted) return;
      _showSnack(
        isBn ? 'পিডিএফ তৈরি বা খুলতে সমস্যা হয়েছে: $e' : 'Failed to generate/open PDF: $e',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _generatingPdf = false);
    }
  }

  Future<void> _handleSharePdf() async {
    if (_generatingPdf || _sharingPdf || _loading) return;
    if ((_isTermMode && _termResult == null) || (!_isTermMode && _finalResult == null)) {
      return;
    }

    final appState = context.read<AppStateProvider>();
    final isBn = appState.isBn;
    setState(() => _sharingPdf = true);

    try {
      final file = await _ensurePdfGenerated(appState.schoolProfile, isBn);
      final title = _isTermMode
          ? '${AppStrings.termTitle(widget.term!, isBn)} - ${widget.student.name}'
          : '${AppStrings.finalResultTitle(isBn)} - ${widget.student.name}';
      await PdfService.sharePdf(file, subject: title);
    } catch (e) {
      if (!mounted) return;
      _showSnack(
        isBn ? 'পিডিএফ শেয়ার করতে সমস্যা হয়েছে: $e' : 'Failed to share PDF: $e',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _sharingPdf = false);
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? AppTheme.danger : AppTheme.primaryDark,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppStateProvider>();
    final isBn = appState.isBn;
    final school = appState.schoolProfile;
    final modeTitle = _isTermMode
        ? '${AppStrings.termTitle(widget.term!, isBn)} — ${AppStrings.t('report_card', isBn)}'
        : '${AppStrings.finalResultTitle(isBn)} — ${AppStrings.t('report_card', isBn)}';

    final hasData = _isTermMode ? _termResult != null : _finalResult != null;
    final busy = _generatingPdf || _sharingPdf;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          AppStrings.t('report_card', isBn),
        ),
        actions: [
          if (widget.onOpenDocuments != null && widget.student.id != null)
            IconButton(
              tooltip: AppStrings.t('documents', isBn),
              onPressed: () => widget.onOpenDocuments!(widget.student.id!),
              icon: Badge(
                isLabelVisible: _linkedDocCount > 0,
                label: Text(BengaliUtils.formatNumber(_linkedDocCount, isBn)),
                child: const Icon(Icons.document_scanner_outlined),
              ),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? _ErrorView(
                  message: _errorMessage!,
                  isBn: isBn,
                  onRetry: _computeResult,
                )
              : !hasData
                  ? Center(
                      child: Text(
                        isBn ? 'ফলাফলের তথ্য পাওয়া যায়নি' : 'Report card data unavailable',
                        style: const TextStyle(color: AppTheme.textSecondary),
                      ),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (widget.onOpenDocuments != null && widget.student.id != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _LinkedDocumentsChip(
                                count: _linkedDocCount,
                                isBn: isBn,
                                onTap: () => widget.onOpenDocuments!(widget.student.id!),
                              ),
                            )
                          else if (_linkedDocCount > 0)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _LinkedDocumentsChip(
                                count: _linkedDocCount,
                                isBn: isBn,
                                onTap: null,
                              ),
                            ),
                          _OfficialReportCardSheet(
                            school: school,
                            student: widget.student,
                            title: modeTitle,
                            isTermMode: _isTermMode,
                            termResult: _termResult,
                            finalResult: _finalResult,
                            isBn: isBn,
                          ),
                        ],
                      ),
                    ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          border: const Border(top: BorderSide(color: AppTheme.border)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Row(
              children: [
                Expanded(
                  flex: 6,
                  child: ElevatedButton.icon(
                    onPressed: (_loading || !hasData || busy) ? null : _handleOpenPdf,
                    icon: _generatingPdf
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.picture_as_pdf_rounded, size: 19),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _generatingPdf
                            ? (isBn ? 'তৈরি হচ্ছে...' : 'Generating...')
                            : AppStrings.t('export_pdf', isBn),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 4,
                  child: OutlinedButton.icon(
                    onPressed: (_loading || !hasData || busy) ? null : _handleSharePdf,
                    icon: _sharingPdf
                        ? const SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(strokeWidth: 2.2),
                          )
                        : const Icon(Icons.share_rounded, size: 18),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _sharingPdf
                            ? (isBn ? 'অপেক্ষা...' : 'Sharing...')
                            : (isBn ? 'শেয়ার' : 'Share PDF'),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LinkedDocumentsChip extends StatelessWidget {
  const _LinkedDocumentsChip({
    required this.count,
    required this.isBn,
    required this.onTap,
  });

  final int count;
  final bool isBn;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final label = count > 0
        ? (isBn
            ? '${BengaliUtils.formatNumber(count, true)}টি স্ক্যানকৃত খাতা/কাগজপত্র সংযুক্ত'
            : '$count scanned script${count == 1 ? '' : 's'} linked')
        : (isBn
            ? 'কোনো স্ক্যানকৃত কাগজপত্র সংযুক্ত নেই'
            : 'No scanned scripts linked yet');

    return Material(
      color: count > 0 ? AppTheme.primaryLight : Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: count > 0 ? const Color(0xFF99D1D1) : AppTheme.border,
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.document_scanner_rounded,
                size: 19,
                color: count > 0 ? AppTheme.primaryDark : AppTheme.textSecondary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: count > 0 ? AppTheme.primaryDark : AppTheme.textSecondary,
                  ),
                ),
              ),
              if (onTap != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isBn ? 'দেখুন' : 'Inspect',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primary,
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, size: 18, color: AppTheme.primary),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OfficialReportCardSheet extends StatelessWidget {
  const _OfficialReportCardSheet({
    required this.school,
    required this.student,
    required this.title,
    required this.isTermMode,
    required this.termResult,
    required this.finalResult,
    required this.isBn,
  });

  final SchoolProfile school;
  final StudentModel student;
  final String title;
  final bool isTermMode;
  final StudentTermResult? termResult;
  final StudentFinalResult? finalResult;
  final bool isBn;

  @override
  Widget build(BuildContext context) {
    final totalObtained = isTermMode ? termResult!.totalObtained : finalResult!.grandTotal;
    final totalMax = isTermMode ? termResult!.totalMax : finalResult!.grandMax;
    final percentage = isTermMode ? termResult!.percentage : finalResult!.percentage;
    final gpa = isTermMode ? termResult!.gpa : finalResult!.gpa;
    final gradeLetter = isTermMode ? termResult!.gradeLetter : finalResult!.gradeLetter;
    final passed = isTermMode ? termResult!.passed : finalResult!.passed;
    final hasAnyEntry = isTermMode ? termResult!.hasAnyEntry : finalResult!.hasAnyEntry;
    final merit = isTermMode ? termResult!.meritPosition : finalResult!.meritPosition;

    final now = DateTime.now();
    final dateStr =
        '${BengaliUtils.formatNumber(now.day, isBn)}/${BengaliUtils.formatNumber(now.month, isBn)}/${BengaliUtils.formatNumber(now.year, isBn)}';

    final logoFile = _existingFile(school.logoPath);
    final photoFile = _existingFile(student.photoPath);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Official top accent bar
            Container(
              height: 6,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppTheme.primaryDark, AppTheme.primary, AppTheme.accent],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. School Header
                  _SchoolHeader(
                    school: school,
                    logoFile: logoFile,
                    title: title,
                    academicYear: student.academicYear,
                    isBn: isBn,
                  ),
                  const SizedBox(height: 16),
                  const Divider(height: 1, color: Color(0xFFCBD5E1)),
                  const SizedBox(height: 14),

                  // 2. Student Info Grid
                  _StudentInfoGrid(
                    student: student,
                    photoFile: photoFile,
                    meritPosition: merit,
                    isBn: isBn,
                  ),
                  const SizedBox(height: 16),

                  // 3. Subject-by-subject Marks Table (horizontally scrollable)
                  Text(
                    isBn ? 'বিষয়ভিত্তিক নম্বর বিবরণী' : 'Subject-wise Marks Breakdown',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  isTermMode
                      ? _TermMarksTable(
                          subjects: termResult!.subjectResults,
                          totalObtained: totalObtained,
                          totalMax: totalMax,
                          gradeLetter: gradeLetter,
                          gpa: gpa,
                          hasAnyEntry: hasAnyEntry,
                          isBn: isBn,
                        )
                      : _FinalMarksTable(
                          subjects: finalResult!.subjectResults,
                          term1Total: finalResult!.term1Total,
                          term2Total: finalResult!.term2Total,
                          term3Total: finalResult!.term3Total,
                          grandTotal: totalObtained,
                          grandMax: totalMax,
                          gradeLetter: gradeLetter,
                          gpa: gpa,
                          hasAnyEntry: hasAnyEntry,
                          isBn: isBn,
                        ),
                  const SizedBox(height: 14),

                  // 4. Summary KPI Row
                  _SummaryKpiGrid(
                    totalObtained: totalObtained,
                    totalMax: totalMax,
                    percentage: percentage,
                    gpa: gpa,
                    gradeLetter: gradeLetter,
                    hasAnyEntry: hasAnyEntry,
                    passed: passed,
                    isBn: isBn,
                  ),
                  const SizedBox(height: 12),

                  // 5. Pass / Fail Status Banner
                  _ResultStatusBanner(
                    hasAnyEntry: hasAnyEntry,
                    passed: passed,
                    isBn: isBn,
                  ),
                  const SizedBox(height: 14),

                  // 6. NCTB 5.0 Grading Scale Legend Box
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: Column(
                      children: [
                        Text(
                          isBn
                              ? 'গ্রেডিং পদ্ধতি (NCTB ৫.০ স্কেল)'
                              : 'Grading Scale (NCTB 5.0 Scale)',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primaryDark,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          GradingEngine.scaleLegend(isBn),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 10,
                            color: AppTheme.textSecondary,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),

                  // 7. Signature Footer Preview
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: _SignatureLine(label: school.classTeacherLabel(isBn)),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        child: _SignatureLine(label: school.headTeacherLabel(isBn)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Center(
                    child: Text(
                      '${AppStrings.t('date', isBn)}: $dateStr',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  File? _existingFile(String? path) {
    if (path == null || path.trim().isEmpty) return null;
    final f = File(path);
    return f.existsSync() ? f : null;
  }
}

class _SchoolHeader extends StatelessWidget {
  const _SchoolHeader({
    required this.school,
    required this.logoFile,
    required this.title,
    required this.academicYear,
    required this.isBn,
  });

  final SchoolProfile school;
  final File? logoFile;
  final String title;
  final int academicYear;
  final bool isBn;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (logoFile != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image(
              image: FileImage(logoFile!),
              width: 56,
              height: 56,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
          const SizedBox(height: 8),
        ] else ...[
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppTheme.primaryLight,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF99D1D1)),
            ),
            child: const Icon(
              Icons.account_balance_rounded,
              color: AppTheme.primaryDark,
              size: 24,
            ),
          ),
          const SizedBox(height: 8),
        ],
        Text(
          school.displayName(isBn),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppTheme.primaryDark,
            height: 1.25,
          ),
        ),
        if (school.address.trim().isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            school.address,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.textSecondary,
            ),
          ),
        ],
        if (school.eiin.trim().isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            'EIIN: ${BengaliUtils.formatDigits(school.eiin, isBn)}',
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.textSecondary,
            ),
          ),
        ],
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: AppTheme.primary,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          '${AppStrings.t('year', isBn)}: ${BengaliUtils.formatNumber(academicYear, isBn)}',
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppTheme.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _StudentInfoGrid extends StatelessWidget {
  const _StudentInfoGrid({
    required this.student,
    required this.photoFile,
    required this.meritPosition,
    required this.isBn,
  });

  final StudentModel student;
  final File? photoFile;
  final int? meritPosition;
  final bool isBn;

  @override
  Widget build(BuildContext context) {
    final meritStr = meritPosition != null
        ? BengaliUtils.formatOrdinal(meritPosition!, isBn)
        : '—';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              children: [
                _InfoPair(
                  label: AppStrings.t('name', isBn),
                  value: student.name,
                  bold: true,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: _InfoPair(
                        label: AppStrings.t('roll', isBn),
                        value: BengaliUtils.formatNumber(student.rollNumber, isBn),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _InfoPair(
                        label: AppStrings.t('merit', isBn),
                        value: meritStr,
                        valueColor: meritPosition != null ? AppTheme.primaryDark : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: _InfoPair(
                        label: AppStrings.t('class', isBn),
                        value: AppConstants.classLabel(student.className, isBn),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _InfoPair(
                        label: AppStrings.t('section', isBn),
                        value: AppConstants.sectionLabel(student.section, isBn),
                      ),
                    ),
                  ],
                ),
                if ((student.studentIdCode ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  _InfoPair(
                    label: 'ID',
                    value: student.studentIdCode!,
                  ),
                ],
              ],
            ),
          ),
          if (photoFile != null) ...[
            const SizedBox(width: 12),
            Container(
              width: 66,
              height: 80,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
                color: Colors.white,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: Image(
                  image: FileImage(photoFile!),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.person_rounded,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoPair extends StatelessWidget {
  const _InfoPair({
    required this.label,
    required this.value,
    this.bold = false,
    this.valueColor,
  });

  final String label;
  final String value;
  final bool bold;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$label: ',
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: AppTheme.textSecondary,
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
              color: valueColor ?? AppTheme.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

class _TermMarksTable extends StatelessWidget {
  const _TermMarksTable({
    required this.subjects,
    required this.totalObtained,
    required this.totalMax,
    required this.gradeLetter,
    required this.gpa,
    required this.hasAnyEntry,
    required this.isBn,
  });

  final List<SubjectTermResult> subjects;
  final double totalObtained;
  final double totalMax;
  final String gradeLetter;
  final double gpa;
  final bool hasAnyEntry;
  final bool isBn;

  @override
  Widget build(BuildContext context) {
    if (subjects.isEmpty) {
      return _NoSubjectsPlaceholder(isBn: isBn);
    }

    final headers = isBn
        ? ['বিষয়', 'মাসিক', 'সাময়িক', 'মোট', 'পূর্ণমান', 'গ্রেড', 'জিপিএ']
        : ['Subject', 'Monthly', 'Term', 'Total', 'Full', 'Grade', 'GPA'];

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            border: TableBorder.symmetric(
              inside: const BorderSide(color: Color(0xFFE2E8F0), width: 0.9),
            ),
            columnWidths: const {
              0: FixedColumnWidth(128),
              1: FixedColumnWidth(62),
              2: FixedColumnWidth(62),
              3: FixedColumnWidth(58),
              4: FixedColumnWidth(58),
              5: FixedColumnWidth(54),
              6: FixedColumnWidth(56),
            },
            children: [
              TableRow(
                decoration: const BoxDecoration(color: AppTheme.primaryLight),
                children: [
                  for (int i = 0; i < headers.length; i++)
                    _TableHeaderCell(text: headers[i], alignLeft: i == 0),
                ],
              ),
              for (int i = 0; i < subjects.length; i++)
                _buildSubjectRow(subjects[i], i),
              TableRow(
                decoration: const BoxDecoration(color: Color(0xFFF1F5F9)),
                children: [
                  _TableCell(
                    text: AppStrings.t('total', isBn),
                    alignLeft: true,
                    bold: true,
                  ),
                  const _TableCell(text: '—'),
                  const _TableCell(text: '—'),
                  _TableCell(
                    text: hasAnyEntry ? BengaliUtils.formatMark(totalObtained, isBn) : '—',
                    bold: true,
                  ),
                  _TableCell(
                    text: BengaliUtils.formatMark(totalMax, isBn),
                    bold: true,
                  ),
                  _TableCell(text: gradeLetter, bold: true),
                  _TableCell(
                    text: hasAnyEntry ? BengaliUtils.formatGpa(gpa, isBn) : '—',
                    bold: true,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  TableRow _buildSubjectRow(SubjectTermResult s, int index) {
    final isFailed = s.hasAnyEntry && !s.passed;
    final bgColor = isFailed
        ? AppTheme.dangerBg.withValues(alpha: 0.6)
        : (index.isOdd ? const Color(0xFFFAFAFA) : Colors.white);

    final mStr = s.monthlyAbsent
        ? AppStrings.t('absent', isBn)
        : BengaliUtils.formatMark(s.monthlyObtained, isBn);
    final tStr = s.termAbsent
        ? AppStrings.t('absent', isBn)
        : BengaliUtils.formatMark(s.termObtained, isBn);

    return TableRow(
      decoration: BoxDecoration(color: bgColor),
      children: [
        _TableCell(
          text: s.displayName(isBn),
          alignLeft: true,
          bold: true,
          color: isFailed ? AppTheme.danger : AppTheme.textPrimary,
        ),
        _TableCell(
          text: mStr,
          color: s.monthlyAbsent ? AppTheme.danger : AppTheme.textPrimary,
          small: s.monthlyAbsent,
        ),
        _TableCell(
          text: tStr,
          color: s.termAbsent ? AppTheme.danger : AppTheme.textPrimary,
          small: s.termAbsent,
        ),
        _TableCell(
          text: s.hasAnyEntry ? BengaliUtils.formatMark(s.combinedObtained, isBn) : '—',
          bold: true,
          color: isFailed ? AppTheme.danger : AppTheme.textPrimary,
        ),
        _TableCell(text: BengaliUtils.formatMark(s.combinedMax, isBn)),
        _TableCell(
          text: s.gradeLetter,
          bold: true,
          color: isFailed
              ? AppTheme.danger
              : (s.hasAnyEntry ? AppTheme.primaryDark : AppTheme.textSecondary),
        ),
        _TableCell(
          text: s.hasAnyEntry ? BengaliUtils.formatGpa(s.gpa, isBn) : '—',
          color: isFailed ? AppTheme.danger : AppTheme.textPrimary,
        ),
      ],
    );
  }
}

class _FinalMarksTable extends StatelessWidget {
  const _FinalMarksTable({
    required this.subjects,
    required this.term1Total,
    required this.term2Total,
    required this.term3Total,
    required this.grandTotal,
    required this.grandMax,
    required this.gradeLetter,
    required this.gpa,
    required this.hasAnyEntry,
    required this.isBn,
  });

  final List<SubjectFinalResult> subjects;
  final double term1Total;
  final double term2Total;
  final double term3Total;
  final double grandTotal;
  final double grandMax;
  final String gradeLetter;
  final double gpa;
  final bool hasAnyEntry;
  final bool isBn;

  @override
  Widget build(BuildContext context) {
    if (subjects.isEmpty) {
      return _NoSubjectsPlaceholder(isBn: isBn);
    }

    final headers = isBn
        ? ['বিষয়', '১ম পর্ব', '২য় পর্ব', '৩য় পর্ব', 'মোট', 'পূর্ণমান', 'গ্রেড', 'জিপিএ']
        : ['Subject', 'T1', 'T2', 'T3', 'Total', 'Full', 'Grade', 'GPA'];

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            border: TableBorder.symmetric(
              inside: const BorderSide(color: Color(0xFFE2E8F0), width: 0.9),
            ),
            columnWidths: const {
              0: FixedColumnWidth(122),
              1: FixedColumnWidth(52),
              2: FixedColumnWidth(52),
              3: FixedColumnWidth(52),
              4: FixedColumnWidth(58),
              5: FixedColumnWidth(58),
              6: FixedColumnWidth(52),
              7: FixedColumnWidth(54),
            },
            children: [
              TableRow(
                decoration: const BoxDecoration(color: AppTheme.primaryLight),
                children: [
                  for (int i = 0; i < headers.length; i++)
                    _TableHeaderCell(text: headers[i], alignLeft: i == 0),
                ],
              ),
              for (int i = 0; i < subjects.length; i++)
                _buildSubjectRow(subjects[i], i),
              TableRow(
                decoration: const BoxDecoration(color: Color(0xFFF1F5F9)),
                children: [
                  _TableCell(
                    text: AppStrings.t('total', isBn),
                    alignLeft: true,
                    bold: true,
                  ),
                  _TableCell(
                    text: hasAnyEntry ? BengaliUtils.formatMark(term1Total, isBn) : '—',
                    bold: true,
                  ),
                  _TableCell(
                    text: hasAnyEntry ? BengaliUtils.formatMark(term2Total, isBn) : '—',
                    bold: true,
                  ),
                  _TableCell(
                    text: hasAnyEntry ? BengaliUtils.formatMark(term3Total, isBn) : '—',
                    bold: true,
                  ),
                  _TableCell(
                    text: hasAnyEntry ? BengaliUtils.formatMark(grandTotal, isBn) : '—',
                    bold: true,
                  ),
                  _TableCell(
                    text: BengaliUtils.formatMark(grandMax, isBn),
                    bold: true,
                  ),
                  _TableCell(text: gradeLetter, bold: true),
                  _TableCell(
                    text: hasAnyEntry ? BengaliUtils.formatGpa(gpa, isBn) : '—',
                    bold: true,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  TableRow _buildSubjectRow(SubjectFinalResult s, int index) {
    final isFailed = s.hasAnyEntry && !s.passed;
    final bgColor = isFailed
        ? AppTheme.dangerBg.withValues(alpha: 0.6)
        : (index.isOdd ? const Color(0xFFFAFAFA) : Colors.white);

    return TableRow(
      decoration: BoxDecoration(color: bgColor),
      children: [
        _TableCell(
          text: s.displayName(isBn),
          alignLeft: true,
          bold: true,
          color: isFailed ? AppTheme.danger : AppTheme.textPrimary,
        ),
        _TableCell(text: BengaliUtils.formatMark(s.term1Total, isBn)),
        _TableCell(text: BengaliUtils.formatMark(s.term2Total, isBn)),
        _TableCell(text: BengaliUtils.formatMark(s.term3Total, isBn)),
        _TableCell(
          text: s.hasAnyEntry ? BengaliUtils.formatMark(s.grandTotal, isBn) : '—',
          bold: true,
          color: isFailed ? AppTheme.danger : AppTheme.textPrimary,
        ),
        _TableCell(text: BengaliUtils.formatMark(s.grandMax, isBn)),
        _TableCell(
          text: s.gradeLetter,
          bold: true,
          color: isFailed
              ? AppTheme.danger
              : (s.hasAnyEntry ? AppTheme.primaryDark : AppTheme.textSecondary),
        ),
        _TableCell(
          text: s.hasAnyEntry ? BengaliUtils.formatGpa(s.gpa, isBn) : '—',
          color: isFailed ? AppTheme.danger : AppTheme.textPrimary,
        ),
      ],
    );
  }
}

class _TableHeaderCell extends StatelessWidget {
  const _TableHeaderCell({required this.text, this.alignLeft = false});

  final String text;
  final bool alignLeft;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
      child: Text(
        text,
        textAlign: alignLeft ? TextAlign.left : TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          color: AppTheme.primaryDark,
        ),
      ),
    );
  }
}

class _TableCell extends StatelessWidget {
  const _TableCell({
    required this.text,
    this.alignLeft = false,
    this.bold = false,
    this.small = false,
    this.color,
  });

  final String text;
  final bool alignLeft;
  final bool bold;
  final bool small;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      child: Text(
        text,
        textAlign: alignLeft ? TextAlign.left : TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: small ? 10 : 11.5,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          color: color ?? AppTheme.textPrimary,
        ),
      ),
    );
  }
}

class _NoSubjectsPlaceholder extends StatelessWidget {
  const _NoSubjectsPlaceholder({required this.isBn});

  final bool isBn;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Text(
        isBn ? 'কোনো বিষয় পাওয়া যায়নি।' : 'No subjects available.',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
      ),
    );
  }
}

class _SummaryKpiGrid extends StatelessWidget {
  const _SummaryKpiGrid({
    required this.totalObtained,
    required this.totalMax,
    required this.percentage,
    required this.gpa,
    required this.gradeLetter,
    required this.hasAnyEntry,
    required this.passed,
    required this.isBn,
  });

  final double totalObtained;
  final double totalMax;
  final double percentage;
  final double gpa;
  final String gradeLetter;
  final bool hasAnyEntry;
  final bool passed;
  final bool isBn;

  @override
  Widget build(BuildContext context) {
    final totalStr = hasAnyEntry
        ? '${BengaliUtils.formatMark(totalObtained, isBn)} / ${BengaliUtils.formatMark(totalMax, isBn)}'
        : '—';
    final pctStr = hasAnyEntry
        ? '${BengaliUtils.formatNumber(percentage, isBn, decimals: 1)}%'
        : '—';
    final gpaStr = hasAnyEntry ? BengaliUtils.formatGpa(gpa, isBn) : '—';
    final highlightColor = !hasAnyEntry
        ? AppTheme.textSecondary
        : (passed ? AppTheme.primaryDark : AppTheme.danger);

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _SummaryBox(
                label: AppStrings.t('grand_total', isBn),
                value: totalStr,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _SummaryBox(
                label: AppStrings.t('percentage', isBn),
                value: pctStr,
                color: AppTheme.textPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _SummaryBox(
                label: AppStrings.t('gpa', isBn),
                value: gpaStr,
                color: highlightColor,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _SummaryBox(
                label: AppStrings.t('grade', isBn),
                value: gradeLetter,
                color: highlightColor,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SummaryBox extends StatelessWidget {
  const _SummaryBox({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ResultStatusBanner extends StatelessWidget {
  const _ResultStatusBanner({
    required this.hasAnyEntry,
    required this.passed,
    required this.isBn,
  });

  final bool hasAnyEntry;
  final bool passed;
  final bool isBn;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    final IconData icon;
    final String text;

    if (!hasAnyEntry) {
      bg = AppTheme.accentLight;
      fg = AppTheme.accent;
      icon = Icons.hourglass_empty_rounded;
      text = isBn ? 'ফলাফল: নম্বর এন্ট্রি হয়নি (Pending)' : 'Result: Pending Marks Entry';
    } else if (passed) {
      bg = AppTheme.successBg;
      fg = AppTheme.success;
      icon = Icons.verified_rounded;
      text = isBn ? 'ফলাফল: উত্তীর্ণ (Passed)' : 'Result: Passed';
    } else {
      bg = AppTheme.dangerBg;
      fg = AppTheme.danger;
      icon = Icons.error_rounded;
      text = isBn ? 'ফলাফল: অনুত্তীর্ণ (Failed)' : 'Result: Failed';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: fg, size: 20),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SignatureLine extends StatelessWidget {
  const _SignatureLine({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          height: 1,
          color: const Color(0xFF475569),
        ),
        const SizedBox(height: 5),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: AppTheme.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({
    required this.message,
    required this.isBn,
    required this.onRetry,
  });

  final String message;
  final bool isBn;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, size: 44, color: AppTheme.danger),
            const SizedBox(height: 10),
            Text(
              isBn ? 'প্রগতিপত্র লোড করা যায়নি' : 'Could not load report card',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(isBn ? 'পুনরায় চেষ্টা করুন' : 'Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
