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
import '../../data/models/student_model.dart';
import '../../data/models/subject_model.dart';
import '../../data/repositories/mark_repository.dart';
import '../../data/repositories/student_repository.dart';
import '../../data/repositories/subject_repository.dart';
import '../../providers/app_state_provider.dart';
import 'report_card_screen.dart';

enum _ResultSortMode { merit, roll }

class ResultsDashboardScreen extends StatefulWidget {
  const ResultsDashboardScreen({
    super.key,
    this.initialTerm,
    this.onOpenDocuments,
  });

  final ExamTerm? initialTerm; // null = Final Result (300 marks), otherwise Term 1/2/3 (100 marks)
  final void Function(int studentId)? onOpenDocuments;

  @override
  State<ResultsDashboardScreen> createState() => _ResultsDashboardScreenState();
}

class _ResultsDashboardScreenState extends State<ResultsDashboardScreen> {
  ExamTerm? _selectedTerm;
  String _selectedClass = AppConstants.classes.first.value;
  String _selectedSection = AppConstants.sections.first.value;
  int _selectedYear = DateTime.now().year;
  _ResultSortMode _sortMode = _ResultSortMode.merit;

  bool _loading = true;
  bool _exportingPdf = false;
  bool _didInitProvider = false;
  bool _didAutoSelectFilter = false;
  int _lastDataRevision = -1;
  int _lastActiveYear = -1;
  String? _errorMessage;

  List<SubjectModel> _subjects = const [];
  List<StudentTermResult> _termResults = const [];
  List<StudentFinalResult> _finalResults = const [];

  @override
  void initState() {
    super.initState();
    _selectedTerm = widget.initialTerm;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final appState = context.watch<AppStateProvider>();
    if (!_didInitProvider) {
      _didInitProvider = true;
      _selectedYear = appState.activeYear;
      _lastActiveYear = appState.activeYear;
      _lastDataRevision = appState.dataRevision;
      _loadResults(allowAutoSelect: true);
    } else if (appState.dataRevision != _lastDataRevision ||
        appState.activeYear != _lastActiveYear) {
      final yearChanged = appState.activeYear != _lastActiveYear;
      _lastDataRevision = appState.dataRevision;
      _lastActiveYear = appState.activeYear;
      if (yearChanged) {
        _selectedYear = appState.activeYear;
      }
      _loadResults();
    }
  }

  Future<void> _loadResults({bool allowAutoSelect = false}) async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      var students = await StudentRepository.instance.getStudents(
        className: _selectedClass,
        section: _selectedSection,
        academicYear: _selectedYear,
      );

      if (allowAutoSelect && !_didAutoSelectFilter && students.isEmpty) {
        _didAutoSelectFilter = true;
        final anyInYear = await StudentRepository.instance.getStudents(
          academicYear: _selectedYear,
        );
        if (anyInYear.isNotEmpty) {
          _selectedClass = anyInYear.first.className;
          _selectedSection = anyInYear.first.section;
          students = await StudentRepository.instance.getStudents(
            className: _selectedClass,
            section: _selectedSection,
            academicYear: _selectedYear,
          );
        }
      } else if (allowAutoSelect) {
        _didAutoSelectFilter = true;
      }

      final subjects = await SubjectRepository.instance.getSubjects(includeArchived: true);
      final List<ExamMarkModel> allMarks = students.isEmpty
          ? const <ExamMarkModel>[]
          : await MarkRepository.instance.getMarksForClassYear(
              className: _selectedClass,
              section: _selectedSection,
              academicYear: _selectedYear,
            );

      final marksByStudent = <int, List<ExamMarkModel>>{};
      for (final m in allMarks) {
        marksByStudent.putIfAbsent(m.studentId, () => []).add(m);
      }

      if (_selectedTerm != null) {
        final raw = students.map((student) {
          final studentMarks = student.id == null
              ? const <ExamMarkModel>[]
              : (marksByStudent[student.id!] ?? const <ExamMarkModel>[]);
          return GradingEngine.computeStudentTermResult(
            student: student,
            subjects: subjects,
            studentMarks: studentMarks,
            term: _selectedTerm!,
          );
        }).toList();
        final ranked = GradingEngine.assignTermMeritPositions(raw);

        if (!mounted) return;
        setState(() {
          _subjects = subjects;
          _termResults = ranked;
          _finalResults = const [];
          _loading = false;
        });
      } else {
        final raw = students.map((student) {
          final studentMarks = student.id == null
              ? const <ExamMarkModel>[]
              : (marksByStudent[student.id!] ?? const <ExamMarkModel>[]);
          return GradingEngine.computeStudentFinalResult(
            student: student,
            subjects: subjects,
            studentMarks: studentMarks,
          );
        }).toList();
        final ranked = GradingEngine.assignFinalMeritPositions(raw);

        if (!mounted) return;
        setState(() {
          _subjects = subjects;
          _finalResults = ranked;
          _termResults = const [];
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

  List<_ResultRow> _sortedRows() {
    final rows = _selectedTerm != null
        ? _termResults.map(_ResultRow.fromTerm).toList()
        : _finalResults.map(_ResultRow.fromFinal).toList();

    rows.sort((a, b) {
      if (_sortMode == _ResultSortMode.roll) {
        return a.rollNumber.compareTo(b.rollNumber);
      }
      // Merit sort: passed (with merit) first, then failed with entries, then pending.
      int rankGroup(_ResultRow r) {
        if (r.hasAnyEntry && r.passed && r.meritPosition != null) return 0;
        if (r.hasAnyEntry) return 1;
        return 2;
      }

      final ga = rankGroup(a);
      final gb = rankGroup(b);
      if (ga != gb) return ga.compareTo(gb);

      if (ga == 0) {
        return a.meritPosition!.compareTo(b.meritPosition!);
      }
      if (ga == 1) {
        final cmpTotal = b.totalObtained.compareTo(a.totalObtained);
        if (cmpTotal != 0) return cmpTotal;
        final cmpGpa = b.gpa.compareTo(a.gpa);
        if (cmpGpa != 0) return cmpGpa;
      }
      return a.rollNumber.compareTo(b.rollNumber);
    });
    return rows;
  }

  _DashboardStats _computeStats(List<_ResultRow> rows) {
    final total = rows.length;
    final evaluated = rows.where((r) => r.hasAnyEntry).toList();
    final passed = evaluated.where((r) => r.passed).length;
    final failed = evaluated.where((r) => !r.passed).length;
    final pending = total - evaluated.length;
    final passRate = evaluated.isEmpty ? 0.0 : (passed / evaluated.length) * 100.0;

    double highest = 0;
    double highestMax = 0;
    for (final r in evaluated) {
      if (r.totalObtained >= highest) {
        highest = r.totalObtained;
        highestMax = r.totalMax;
      }
    }

    return _DashboardStats(
      total: total,
      passed: passed,
      failed: failed,
      pending: pending,
      hasAnyMarks: evaluated.isNotEmpty,
      passRate: passRate,
      highestMarks: highest,
      highestMax: highestMax,
    );
  }

  List<SubjectModel> _activeSubjectsForTabulation() {
    final usedIds = <int>{};
    if (_selectedTerm != null) {
      for (final r in _termResults) {
        for (final s in r.subjectResults) {
          usedIds.add(s.subjectId);
        }
      }
    } else {
      for (final r in _finalResults) {
        for (final s in r.subjectResults) {
          usedIds.add(s.subjectId);
        }
      }
    }
    return _subjects.where((s) => s.id != null && usedIds.contains(s.id)).toList();
  }

  Future<void> _exportTabulationPdf() async {
    final appState = context.read<AppStateProvider>();
    final isBn = appState.isBn;
    final rowsData = _sortedRows();

    if (rowsData.isEmpty) {
      _showSnack(
        isBn
            ? 'পিডিএফ তৈরি করার জন্য কোনো শিক্ষার্থী নেই।'
            : 'No students available to export tabulation PDF.',
        isError: true,
      );
      return;
    }

    setState(() => _exportingPdf = true);

    try {
      final stats = _computeStats(rowsData);
      final subjectCols = _activeSubjectsForTabulation();
      final isFinal = _selectedTerm == null;
      final modeTitle = isFinal
          ? AppStrings.finalResultTitle(isBn)
          : AppStrings.termTitle(_selectedTerm!, isBn);

      final columns = <String>[
        isBn ? 'মেধা' : 'Merit',
        AppStrings.t('roll', isBn),
        AppStrings.t('name', isBn),
        for (final subj in subjectCols) subj.displayName(isBn),
        AppStrings.t('total', isBn),
        '%',
        AppStrings.t('gpa', isBn),
        AppStrings.t('grade', isBn),
        isBn ? 'ফলাফল' : 'Status',
      ];

      final subjectWeight = subjectCols.length > 7 ? 0.85 : 0.95;
      final weights = <double>[
        0.7,
        0.65,
        2.1,
        for (final _ in subjectCols) subjectWeight,
        0.95,
        0.75,
        0.75,
        0.7,
        0.95,
      ];

      final tableRows = rowsData.map((r) {
        final subjectScoreById = <int, String>{};
        if (r.termResult != null) {
          for (final s in r.termResult!.subjectResults) {
            subjectScoreById[s.subjectId] = s.hasAnyEntry
                ? BengaliUtils.formatMark(s.combinedObtained, isBn)
                : '—';
          }
        } else if (r.finalResult != null) {
          for (final s in r.finalResult!.subjectResults) {
            subjectScoreById[s.subjectId] = s.hasAnyEntry
                ? BengaliUtils.formatMark(s.grandTotal, isBn)
                : '—';
          }
        }

        final meritStr = r.meritPosition != null
            ? BengaliUtils.formatOrdinal(r.meritPosition!, isBn)
            : '—';
        final statusStr = !r.hasAnyEntry
            ? (isBn ? 'বাকি' : 'Pending')
            : (r.passed ? AppStrings.t('passed', isBn) : AppStrings.t('failed', isBn));

        return <String>[
          meritStr,
          BengaliUtils.formatNumber(r.rollNumber, isBn),
          r.studentName,
          for (final subj in subjectCols) subjectScoreById[subj.id!] ?? '—',
          r.hasAnyEntry
              ? '${BengaliUtils.formatMark(r.totalObtained, isBn)}/${BengaliUtils.formatMark(r.totalMax, isBn)}'
              : '—',
          r.hasAnyEntry
              ? '${BengaliUtils.formatNumber(r.percentage, isBn, decimals: 1)}%'
              : '—',
          r.hasAnyEntry ? BengaliUtils.formatGpa(r.gpa, isBn) : '—',
          r.gradeLetter,
          statusStr,
        ];
      }).toList();

      final classLabel = AppConstants.classLabel(_selectedClass, isBn);
      final sectionLabel = AppConstants.sectionLabel(_selectedSection, isBn);
      final yearLabel = BengaliUtils.formatNumber(_selectedYear, isBn);

      final summaryLine = isBn
          ? 'মোট: ${BengaliUtils.formatNumber(stats.total, true)}  |  '
              'উত্তীর্ণ: ${BengaliUtils.formatNumber(stats.passed, true)}  |  '
              'অনুত্তীর্ণ: ${BengaliUtils.formatNumber(stats.failed, true)}  |  '
              'পাসের হার: ${BengaliUtils.formatNumber(stats.passRate, true, decimals: 1)}%  |  '
              'সর্বোচ্চ: ${stats.hasAnyMarks ? BengaliUtils.formatMark(stats.highestMarks, true) : "—"}'
          : 'Total: ${stats.total}  |  '
              'Passed: ${stats.passed}  |  '
              'Failed: ${stats.failed}  |  '
              'Pass Rate: ${stats.passRate.toStringAsFixed(1)}%  |  '
              'Highest: ${stats.hasAnyMarks ? BengaliUtils.formatMark(stats.highestMarks, false) : "—"}';

      final file = await PdfService.generateTabulationPdf(
        school: appState.schoolProfile,
        title: '${AppStrings.t('tabulation_sheet', isBn)} — $modeTitle',
        subtitle:
            '${AppStrings.t('class', isBn)}: $classLabel  |  ${AppStrings.t('section', isBn)}: $sectionLabel  |  ${AppStrings.t('year', isBn)}: $yearLabel',
        summaryLine: summaryLine,
        columns: columns,
        weights: weights,
        rows: tableRows,
        fileKey:
            '${_selectedClass}_${_selectedSection}_${isFinal ? 'final' : 't${_selectedTerm!.value}'}_$_selectedYear',
        isBn: isBn,
      );

      if (!mounted) return;
      await _showPdfReadySheet(file, modeTitle, isBn);
    } catch (e) {
      if (!mounted) return;
      _showSnack(
        isBn
            ? 'পিডিএফ তৈরিতে সমস্যা হয়েছে: $e'
            : 'Failed to generate PDF: $e',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _exportingPdf = false);
    }
  }

  Future<void> _showPdfReadySheet(File file, String modeTitle, bool isBn) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: AppTheme.successBg,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Icon(
                    Icons.picture_as_pdf_rounded,
                    color: AppTheme.success,
                    size: 30,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  isBn
                      ? 'ট্যাবুলেশন পিডিএফ প্রস্তুত'
                      : 'Tabulation PDF Ready',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$modeTitle • ${AppConstants.classLabel(_selectedClass, isBn)} (${AppConstants.sectionLabel(_selectedSection, isBn)})',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          Navigator.pop(ctx);
                          try {
                            await PdfService.sharePdf(
                              file,
                              subject: '${AppStrings.t('tabulation_sheet', isBn)} - $modeTitle',
                            );
                          } catch (e) {
                            if (mounted) {
                              _showSnack(
                                isBn ? 'শেয়ার করা যায়নি: $e' : 'Could not share PDF: $e',
                                isError: true,
                              );
                            }
                          }
                        },
                        icon: const Icon(Icons.share_rounded, size: 18),
                        label: Text(isBn ? 'শেয়ার' : 'Share'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          Navigator.pop(ctx);
                          try {
                            await PdfService.openPdf(file);
                          } catch (e) {
                            if (mounted) {
                              _showSnack(
                                isBn ? 'ফাইল খোলা যায়নি: $e' : 'Could not open PDF: $e',
                                isError: true,
                              );
                            }
                          }
                        },
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: Text(isBn ? 'পিডিএফ দেখুন' : 'Open PDF'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openReportCard(_ResultRow row) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReportCardScreen(
          student: row.student,
          term: _selectedTerm,
          termResult: row.termResult,
          finalResult: row.finalResult,
          onOpenDocuments: widget.onOpenDocuments,
        ),
      ),
    );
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
    final rows = _sortedRows();
    final stats = _computeStats(rows);
    final isFinal = _selectedTerm == null;

    final yearOptions = <int>{
      ...AppConstants.academicYears(),
      _selectedYear,
      appState.activeYear,
    }.toList()
      ..sort((a, b) => b.compareTo(a));

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isBn ? 'ফলাফল ও মেধাতালিকা' : 'Results & Merit List',
        ),
        actions: [
          IconButton(
            tooltip: isBn ? 'ট্যাবুলেশন পিডিএফ' : 'Export Tabulation Sheet PDF',
            onPressed: (_loading || _exportingPdf || rows.isEmpty) ? null : _exportTabulationPdf,
            icon: _exportingPdf
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  )
                : const Icon(Icons.picture_as_pdf_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppTheme.primary,
        onRefresh: () => _loadResults(),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ModeSegmentedTabs(
                      selectedTerm: _selectedTerm,
                      isBn: isBn,
                      onChanged: (term) {
                        if (_selectedTerm == term) return;
                        setState(() => _selectedTerm = term);
                        _loadResults();
                      },
                    ),
                    const SizedBox(height: 12),
                    _FilterCard(
                      selectedClass: _selectedClass,
                      selectedSection: _selectedSection,
                      selectedYear: _selectedYear,
                      yearOptions: yearOptions,
                      isBn: isBn,
                      onClassChanged: (val) {
                        if (val == null || val == _selectedClass) return;
                        setState(() => _selectedClass = val);
                        _loadResults();
                      },
                      onSectionChanged: (val) {
                        if (val == null || val == _selectedSection) return;
                        setState(() => _selectedSection = val);
                        _loadResults();
                      },
                      onYearChanged: (val) {
                        if (val == null || val == _selectedYear) return;
                        setState(() => _selectedYear = val);
                        _loadResults();
                      },
                    ),
                    const SizedBox(height: 12),
                    if (!_loading && _errorMessage == null && rows.isNotEmpty) ...[
                      _StatsGrid(stats: stats, isBn: isBn),
                      const SizedBox(height: 14),
                      _ListHeaderWithSort(
                        count: rows.length,
                        isFinal: isFinal,
                        sortMode: _sortMode,
                        isBn: isBn,
                        onSortChanged: (mode) => setState(() => _sortMode = mode),
                      ),
                      if (!stats.hasAnyMarks) ...[
                        const SizedBox(height: 10),
                        _InfoBanner(
                          icon: Icons.edit_note_rounded,
                          color: AppTheme.accent,
                          bgColor: AppTheme.accentLight,
                          message: isBn
                              ? 'এই শ্রেণি ও পর্বের জন্য এখনো কোনো নম্বর এন্ট্রি করা হয়নি। নম্বর এন্ট্রি করলে মেধাক্রম ও জিপিএ স্বয়ংক্রিয়ভাবে হিসাব হবে।'
                              : 'No marks have been entered for this class and mode yet. Once marks are entered, merit ranking and GPA will calculate automatically.',
                        ),
                      ],
                      const SizedBox(height: 10),
                    ],
                  ],
                ),
              ),
            ),
            if (_loading)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: CircularProgressIndicator(),
                  ),
                ),
              )
            else if (_errorMessage != null)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _EmptyStateCard(
                  icon: Icons.error_outline_rounded,
                  iconColor: AppTheme.danger,
                  iconBg: AppTheme.dangerBg,
                  title: isBn ? 'ফলাফল লোড করা যায়নি' : 'Failed to load results',
                  subtitle: _errorMessage!,
                  actionLabel: isBn ? 'পুনরায় চেষ্টা করুন' : 'Retry',
                  onAction: () => _loadResults(),
                ),
              )
            else if (rows.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _EmptyStateCard(
                  icon: Icons.school_outlined,
                  iconColor: AppTheme.primary,
                  iconBg: AppTheme.primaryLight,
                  title: AppStrings.t('no_students', isBn),
                  subtitle: isBn
                      ? '${AppConstants.classLabel(_selectedClass, true)} (${AppConstants.sectionLabel(_selectedSection, true)}), ${BengaliUtils.formatNumber(_selectedYear, true)} শিক্ষাবর্ষে কোনো শিক্ষার্থী নেই।\n${AppStrings.t('add_students_hint', true)}'
                      : 'No students found in ${AppConstants.classLabel(_selectedClass, false)} (${AppConstants.sectionLabel(_selectedSection, false)}), $_selectedYear.\n${AppStrings.t('add_students_hint', false)}',
                  actionLabel: isBn ? 'রিফ্রেশ করুন' : 'Refresh',
                  onAction: () => _loadResults(),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                sliver: SliverList.separated(
                  itemCount: rows.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    return _StudentResultCard(
                      row: rows[index],
                      isBn: isBn,
                      onTap: () => _openReportCard(rows[index]),
                    );
                  },
                ),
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
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: (_loading || _exportingPdf || rows.isEmpty) ? null : _exportTabulationPdf,
                icon: _exportingPdf
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.picture_as_pdf_rounded, size: 20),
                label: Text(
                  _exportingPdf
                      ? (isBn ? 'ট্যাবুলেশন পিডিএফ তৈরি হচ্ছে...' : 'Generating Tabulation PDF...')
                      : (isBn
                          ? 'ট্যাবুলেশন শিট পিডিএফ এক্সপোর্ট'
                          : 'Export Tabulation Sheet PDF'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ResultRow {
  const _ResultRow({
    required this.student,
    required this.rollNumber,
    required this.studentName,
    required this.totalObtained,
    required this.totalMax,
    required this.percentage,
    required this.gpa,
    required this.gradeLetter,
    required this.passed,
    required this.hasAnyEntry,
    required this.meritPosition,
    this.termResult,
    this.finalResult,
  });

  factory _ResultRow.fromTerm(StudentTermResult r) => _ResultRow(
        student: r.student,
        rollNumber: r.student.rollNumber,
        studentName: r.student.name,
        totalObtained: r.totalObtained,
        totalMax: r.totalMax,
        percentage: r.percentage,
        gpa: r.gpa,
        gradeLetter: r.gradeLetter,
        passed: r.passed,
        hasAnyEntry: r.hasAnyEntry,
        meritPosition: r.meritPosition,
        termResult: r,
      );

  factory _ResultRow.fromFinal(StudentFinalResult r) => _ResultRow(
        student: r.student,
        rollNumber: r.student.rollNumber,
        studentName: r.student.name,
        totalObtained: r.grandTotal,
        totalMax: r.grandMax,
        percentage: r.percentage,
        gpa: r.gpa,
        gradeLetter: r.gradeLetter,
        passed: r.passed,
        hasAnyEntry: r.hasAnyEntry,
        meritPosition: r.meritPosition,
        finalResult: r,
      );

  final StudentModel student;
  final int rollNumber;
  final String studentName;
  final double totalObtained;
  final double totalMax;
  final double percentage;
  final double gpa;
  final String gradeLetter;
  final bool passed;
  final bool hasAnyEntry;
  final int? meritPosition;
  final StudentTermResult? termResult;
  final StudentFinalResult? finalResult;
}

class _DashboardStats {
  const _DashboardStats({
    required this.total,
    required this.passed,
    required this.failed,
    required this.pending,
    required this.hasAnyMarks,
    required this.passRate,
    required this.highestMarks,
    required this.highestMax,
  });

  final int total;
  final int passed;
  final int failed;
  final int pending;
  final bool hasAnyMarks;
  final double passRate;
  final double highestMarks;
  final double highestMax;
}

class _ModeSegmentedTabs extends StatelessWidget {
  const _ModeSegmentedTabs({
    required this.selectedTerm,
    required this.isBn,
    required this.onChanged,
  });

  final ExamTerm? selectedTerm;
  final bool isBn;
  final ValueChanged<ExamTerm?> onChanged;

  @override
  Widget build(BuildContext context) {
    final items = <(ExamTerm?, String, String?)>[
      (null, isBn ? 'চূড়ান্ত ফলাফল' : 'Final', isBn ? 'Final' : null),
      (ExamTerm.first, AppStrings.termTitle(ExamTerm.first, isBn), null),
      (ExamTerm.second, AppStrings.termTitle(ExamTerm.second, isBn), null),
      (ExamTerm.third, AppStrings.termTitle(ExamTerm.third, isBn), null),
    ];

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        children: items.map((item) {
          final isSelected = selectedTerm == item.$1;
          return Expanded(
            child: InkWell(
              onTap: () => onChanged(item.$1),
              borderRadius: BorderRadius.circular(12),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                decoration: BoxDecoration(
                  color: isSelected ? AppTheme.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: isBn ? 11.5 : 12.5,
                        fontWeight: FontWeight.w700,
                        color: isSelected ? Colors.white : AppTheme.textPrimary,
                      ),
                    ),
                    if (item.$3 != null)
                      Text(
                        item.$3!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          color: isSelected
                              ? Colors.white.withValues(alpha: 0.85)
                              : AppTheme.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _FilterCard extends StatelessWidget {
  const _FilterCard({
    required this.selectedClass,
    required this.selectedSection,
    required this.selectedYear,
    required this.yearOptions,
    required this.isBn,
    required this.onClassChanged,
    required this.onSectionChanged,
    required this.onYearChanged,
  });

  final String selectedClass;
  final String selectedSection;
  final int selectedYear;
  final List<int> yearOptions;
  final bool isBn;
  final ValueChanged<String?> onClassChanged;
  final ValueChanged<String?> onSectionChanged;
  final ValueChanged<int?> onYearChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 12,
            child: DropdownButtonFormField<String>(
              initialValue: AppConstants.classes.any((c) => c.value == selectedClass)
                  ? selectedClass
                  : AppConstants.classes.first.value,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: AppStrings.t('class', isBn),
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                isDense: true,
              ),
              items: AppConstants.classes
                  .map(
                    (c) => DropdownMenuItem<String>(
                      value: c.value,
                      child: Text(
                        c.label(isBn),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: onClassChanged,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 8,
            child: DropdownButtonFormField<String>(
              initialValue: AppConstants.sections.any((s) => s.value == selectedSection)
                  ? selectedSection
                  : AppConstants.sections.first.value,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: AppStrings.t('section', isBn),
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                isDense: true,
              ),
              items: AppConstants.sections
                  .map(
                    (s) => DropdownMenuItem<String>(
                      value: s.value,
                      child: Text(
                        s.label(isBn),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: onSectionChanged,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 9,
            child: DropdownButtonFormField<int>(
              initialValue: yearOptions.contains(selectedYear) ? selectedYear : yearOptions.first,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: AppStrings.t('year', isBn),
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                isDense: true,
              ),
              items: yearOptions
                  .map(
                    (y) => DropdownMenuItem<int>(
                      value: y,
                      child: Text(
                        BengaliUtils.formatNumber(y, isBn),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: onYearChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatsGrid extends StatelessWidget {
  const _StatsGrid({required this.stats, required this.isBn});

  final _DashboardStats stats;
  final bool isBn;

  @override
  Widget build(BuildContext context) {
    final passRateStr = stats.hasAnyMarks
        ? '${BengaliUtils.formatNumber(stats.passRate, isBn, decimals: 1)}%'
        : '—';
    final highestStr = stats.hasAnyMarks
        ? '${BengaliUtils.formatMark(stats.highestMarks, isBn)} / ${BengaliUtils.formatMark(stats.highestMax, isBn)}'
        : '—';

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _KpiTile(
                label: isBn ? 'মোট শিক্ষার্থী' : 'Total Students',
                value: BengaliUtils.formatNumber(stats.total, isBn),
                icon: Icons.groups_rounded,
                accent: AppTheme.primary,
                bg: AppTheme.primaryLight,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KpiTile(
                label: AppStrings.t('passed', isBn),
                value: BengaliUtils.formatNumber(stats.passed, isBn),
                icon: Icons.check_circle_rounded,
                accent: AppTheme.success,
                bg: AppTheme.successBg,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KpiTile(
                label: AppStrings.t('failed', isBn),
                value: BengaliUtils.formatNumber(stats.failed, isBn),
                icon: Icons.cancel_rounded,
                accent: AppTheme.danger,
                bg: AppTheme.dangerBg,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.pie_chart_rounded,
                          size: 16,
                          color: stats.passRate >= 50 ? AppTheme.success : AppTheme.accent,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            AppStrings.t('pass_rate', isBn),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      passRateStr,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: stats.hasAnyMarks ? (stats.passRate / 100.0).clamp(0.0, 1.0) : 0,
                        minHeight: 5,
                        backgroundColor: AppTheme.border,
                        color: stats.passRate >= 50 ? AppTheme.success : AppTheme.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.emoji_events_rounded,
                          size: 16,
                          color: AppTheme.accent,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            AppStrings.t('highest', isBn),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        highestStr,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      stats.pending > 0
                          ? (isBn
                              ? '${BengaliUtils.formatNumber(stats.pending, true)} জনের নম্বর বাকি'
                              : '${stats.pending} pending marks')
                          : (isBn ? 'সকল নম্বর হালনাগাদ' : 'All students evaluated'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: stats.pending > 0 ? AppTheme.accent : AppTheme.success,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
    required this.bg,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color accent;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 16, color: accent),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppTheme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ListHeaderWithSort extends StatelessWidget {
  const _ListHeaderWithSort({
    required this.count,
    required this.isFinal,
    required this.sortMode,
    required this.isBn,
    required this.onSortChanged,
  });

  final int count;
  final bool isFinal;
  final _ResultSortMode sortMode;
  final bool isBn;
  final ValueChanged<_ResultSortMode> onSortChanged;

  @override
  Widget build(BuildContext context) {
    final subtitle = isBn
        ? '${BengaliUtils.formatNumber(count, true)} জন শিক্ষার্থী'
        : '$count Students';

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isFinal
                    ? (isBn ? 'চূড়ান্ত মেধাতালিকা' : 'Final Merit List')
                    : (isBn ? 'পর্বের মেধাতালিকা' : 'Term Merit List'),
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _SortChip(
                label: isBn ? 'মেধা' : 'Merit',
                icon: Icons.emoji_events_outlined,
                selected: sortMode == _ResultSortMode.merit,
                onTap: () => onSortChanged(_ResultSortMode.merit),
              ),
              _SortChip(
                label: AppStrings.t('roll', isBn),
                icon: Icons.format_list_numbered_rounded,
                selected: sortMode == _ResultSortMode.roll,
                onTap: () => onSortChanged(_ResultSortMode.roll),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SortChip extends StatelessWidget {
  const _SortChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primaryLight : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: selected ? AppTheme.primaryDark : AppTheme.textSecondary,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? AppTheme.primaryDark : AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StudentResultCard extends StatelessWidget {
  const _StudentResultCard({
    required this.row,
    required this.isBn,
    required this.onTap,
  });

  final _ResultRow row;
  final bool isBn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final badgeStyle = _resolveBadgeStyle(row);
    final isTopThree = row.passed && row.meritPosition != null && row.meritPosition! <= 3;

    final rollText =
        '${AppStrings.t('roll', isBn)}: ${BengaliUtils.formatNumber(row.rollNumber, isBn)}';
    final marksText = row.hasAnyEntry
        ? '${BengaliUtils.formatMark(row.totalObtained, isBn)} / ${BengaliUtils.formatMark(row.totalMax, isBn)}'
        : (isBn ? 'নম্বর বাকি' : 'Pending marks');
    final pctText = row.hasAnyEntry
        ? '${BengaliUtils.formatNumber(row.percentage, isBn, decimals: 1)}%'
        : '—';

    final pillBg = !row.hasAnyEntry
        ? const Color(0xFFF1F5F9)
        : (row.passed ? AppTheme.successBg : AppTheme.dangerBg);
    final pillFg = !row.hasAnyEntry
        ? AppTheme.textSecondary
        : (row.passed ? AppTheme.success : AppTheme.danger);
    final pillLabel = !row.hasAnyEntry
        ? '—'
        : '${row.gradeLetter} • ${BengaliUtils.formatGpa(row.gpa, isBn)}';

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isTopThree ? badgeStyle.borderColor : AppTheme.border,
              width: isTopThree ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              // Merit / Status Badge
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  gradient: badgeStyle.gradient,
                  color: badgeStyle.gradient == null ? badgeStyle.bgColor : null,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: badgeStyle.borderColor, width: 1.2),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (isTopThree)
                      Icon(
                        Icons.workspace_premium_rounded,
                        size: 16,
                        color: badgeStyle.fgColor,
                      ),
                    Text(
                      badgeStyle.text(isBn),
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: isTopThree ? 12 : (badgeStyle.text(isBn).length > 3 ? 11.5 : 15),
                        fontWeight: FontWeight.w800,
                        color: badgeStyle.fgColor,
                        height: 1.1,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // Student details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      row.studentName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 8,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          rollText,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        Text(
                          '•',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary.withValues(alpha: 0.6),
                          ),
                        ),
                        Text(
                          marksText,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primaryDark,
                          ),
                        ),
                      ],
                    ),
                    if (row.hasAnyEntry) ...[
                      const SizedBox(height: 2),
                      Text(
                        '${AppStrings.t('percentage', isBn)}: $pctText',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Grade & GPA pill + chevron
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                      color: pillBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      pillLabel,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: pillFg,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: AppTheme.textSecondary,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  _RankBadgeStyle _resolveBadgeStyle(_ResultRow row) {
    if (!row.hasAnyEntry) {
      return const _RankBadgeStyle(
        labelBn: '—',
        labelEn: '—',
        bgColor: Color(0xFFF1F5F9),
        fgColor: AppTheme.textSecondary,
        borderColor: AppTheme.border,
      );
    }
    if (!row.passed) {
      return const _RankBadgeStyle(
        labelBn: 'F',
        labelEn: 'F',
        bgColor: AppTheme.dangerBg,
        fgColor: AppTheme.danger,
        borderColor: Color(0xFFFCA5A5),
      );
    }
    final pos = row.meritPosition ?? 0;
    if (pos == 1) {
      return _RankBadgeStyle(
        labelBn: BengaliUtils.formatOrdinal(1, true),
        labelEn: BengaliUtils.formatOrdinal(1, false),
        bgColor: const Color(0xFFFEF3C7),
        fgColor: const Color(0xFF92400E),
        borderColor: const Color(0xFFF59E0B),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFEF3C7), Color(0xFFFDE68A)],
        ),
      );
    }
    if (pos == 2) {
      return _RankBadgeStyle(
        labelBn: BengaliUtils.formatOrdinal(2, true),
        labelEn: BengaliUtils.formatOrdinal(2, false),
        bgColor: const Color(0xFFF1F5F9),
        fgColor: const Color(0xFF334155),
        borderColor: const Color(0xFF94A3B8),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF8FAFC), Color(0xFFE2E8F0)],
        ),
      );
    }
    if (pos == 3) {
      return _RankBadgeStyle(
        labelBn: BengaliUtils.formatOrdinal(3, true),
        labelEn: BengaliUtils.formatOrdinal(3, false),
        bgColor: const Color(0xFFFFEDD5),
        fgColor: const Color(0xFF9A3412),
        borderColor: const Color(0xFFEA580C),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFEDD5), Color(0xFFFED7AA)],
        ),
      );
    }
    return _RankBadgeStyle(
      labelBn: pos > 0 ? BengaliUtils.formatOrdinal(pos, true) : '—',
      labelEn: pos > 0 ? BengaliUtils.formatOrdinal(pos, false) : '—',
      bgColor: AppTheme.primaryLight,
      fgColor: AppTheme.primaryDark,
      borderColor: const Color(0xFF99D1D1),
    );
  }
}

class _RankBadgeStyle {
  const _RankBadgeStyle({
    required this.labelBn,
    required this.labelEn,
    required this.bgColor,
    required this.fgColor,
    required this.borderColor,
    this.gradient,
  });

  final String labelBn;
  final String labelEn;
  final Color bgColor;
  final Color fgColor;
  final Color borderColor;
  final Gradient? gradient;

  String text(bool isBn) => isBn ? labelBn : labelEn;
}

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({
    required this.icon,
    required this.color,
    required this.bgColor,
    required this.message,
  });

  final IconData icon;
  final Color color;
  final Color bgColor;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12.5,
                color: color,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyStateCard extends StatelessWidget {
  const _EmptyStateCard({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 360),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppTheme.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(icon, size: 32, color: iconColor),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppTheme.textSecondary,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(actionLabel),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
