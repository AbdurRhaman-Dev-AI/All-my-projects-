import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'package:school_result_manager/core/constants/app_constants.dart';
import 'package:school_result_manager/core/l10n/app_strings.dart';
import 'package:school_result_manager/core/theme/app_theme.dart';
import 'package:school_result_manager/data/models/exam_mark_model.dart';
import 'package:school_result_manager/data/models/student_model.dart';
import 'package:school_result_manager/data/models/subject_model.dart';
import 'package:school_result_manager/data/repositories/mark_repository.dart';
import 'package:school_result_manager/data/repositories/student_repository.dart';
import 'package:school_result_manager/data/repositories/subject_repository.dart';
import 'package:school_result_manager/providers/app_state_provider.dart';

class MarkEntryScreen extends StatefulWidget {
  const MarkEntryScreen({
    super.key,
    required this.term,
    required this.examType,
    this.onOpenScanner,
  });

  final ExamTerm term;
  final ExamType examType;
  final void Function({
    int? studentId,
    int? subjectId,
    ExamTerm? term,
    ExamType? examType,
  })? onOpenScanner;

  @override
  State<MarkEntryScreen> createState() => _MarkEntryScreenState();
}

class _MarkEntryScreenState extends State<MarkEntryScreen> {
  String _selectedClass = AppConstants.classes.first.value;
  String _selectedSection = AppConstants.sections.first.value;
  List<SubjectModel> _subjects = [];
  SubjectModel? _selectedSubject;

  List<StudentModel> _students = [];
  Map<int, ExamMarkModel> _existingMarks = {};
  Map<int, TextEditingController> _controllers = {};
  Map<int, FocusNode> _focusNodes = {};
  final Map<int, bool> _absentFlags = {};
  final Map<int, String> _draftBeforeAbsent = {};
  final Set<int> _dirtyIds = {};
  final Map<int, double?> _initialValues = {};
  final Map<int, bool> _initialAbsent = {};

  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;
  String? _loadError;
  int _loadToken = 0;
  int _lastDataRevision = -1;
  int _lastYear = -1;
  bool _lastIsBn = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _bootstrap();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final appState = context.watch<AppStateProvider>();
    final rev = appState.dataRevision;
    final year = appState.activeYear;
    final isBn = appState.isBn;

    if (_lastDataRevision == -1) {
      _lastDataRevision = rev;
      _lastYear = year;
      _lastIsBn = isBn;
      return;
    }

    if (isBn != _lastIsBn) {
      _lastIsBn = isBn;
      _syncAbsentDisplayLabels(isBn);
    }

    if ((rev != _lastDataRevision || year != _lastYear) && !_saving) {
      final yearChanged = year != _lastYear;
      _lastDataRevision = rev;
      _lastYear = year;
      if (!_dirty || yearChanged) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _bootstrap(preserveSelection: true);
        });
      }
    }
  }

  @override
  void dispose() {
    _disposeRowResources();
    super.dispose();
  }

  void _disposeRowResources() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    for (final f in _focusNodes.values) {
      f.dispose();
    }
    _controllers = {};
    _focusNodes = {};
  }

  void _syncAbsentDisplayLabels(bool isBn) {
    final absentLabel = AppStrings.t('absent', isBn);
    for (final entry in _absentFlags.entries) {
      if (entry.value) {
        final ctrl = _controllers[entry.key];
        if (ctrl != null && ctrl.text != absentLabel) {
          ctrl.text = absentLabel;
        }
      }
    }
  }

  double _defaultMaxForSubject(SubjectModel subject) {
    return widget.examType == ExamType.monthly
        ? subject.monthlyMax
        : subject.termMax;
  }

  double _effectiveMaxForStudent(int studentId) {
    final existing = _existingMarks[studentId];
    if (existing != null) return existing.maxMarksSnapshot;
    final subject = _selectedSubject;
    if (subject != null) return _defaultMaxForSubject(subject);
    return widget.examType == ExamType.monthly
        ? AppConstants.defaultMonthlyMax
        : AppConstants.defaultTermMax;
  }

  List<double> _differingSnapshotMaxes() {
    final subject = _selectedSubject;
    if (subject == null) return const [];
    final currentMax = _defaultMaxForSubject(subject);
    final diffs = <double>{};
    for (final student in _students) {
      final id = student.id;
      if (id == null) continue;
      final existing = _existingMarks[id];
      if (existing != null &&
          (existing.maxMarksSnapshot - currentMax).abs() > 0.001) {
        diffs.add(existing.maxMarksSnapshot);
      }
    }
    final list = diffs.toList()..sort();
    return list;
  }

  Future<void> _bootstrap({bool preserveSelection = false}) async {
    final token = ++_loadToken;
    if (!mounted) return;
    setState(() {
      _loading = true;
      _loadError = null;
    });

    try {
      final subjects = await SubjectRepository.instance.getSubjects();
      if (!mounted || token != _loadToken) return;

      SubjectModel? nextSubject;
      if (subjects.isNotEmpty) {
        if (preserveSelection && _selectedSubject?.id != null) {
          nextSubject = subjects.cast<SubjectModel?>().firstWhere(
                (s) => s?.id == _selectedSubject!.id,
                orElse: () => subjects.first,
              );
        } else {
          nextSubject = subjects.first;
        }
      }

      _subjects = subjects;
      _selectedSubject = nextSubject;

      await _loadStudentsAndMarks(token: token);
    } catch (e) {
      if (!mounted || token != _loadToken) return;
      setState(() {
        _loading = false;
        _loadError = e.toString();
      });
    }
  }

  Future<void> _loadStudentsAndMarks({int? token}) async {
    final activeToken = token ?? ++_loadToken;
    final appState = context.read<AppStateProvider>();
    final year = appState.activeYear;
    final isBn = appState.isBn;

    if (!mounted) return;
    if (token == null) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }

    try {
      final students = await StudentRepository.instance.getStudents(
        className: _selectedClass,
        section: _selectedSection,
        academicYear: year,
      );

      final subjectId = _selectedSubject?.id;
      final marks = subjectId == null
          ? <ExamMarkModel>[]
          : await MarkRepository.instance.getMarksForExam(
              academicYear: year,
              term: widget.term,
              examType: widget.examType,
              subjectId: subjectId,
            );

      if (!mounted || activeToken != _loadToken) return;

      final marksByStudent = <int, ExamMarkModel>{
        for (final m in marks) m.studentId: m,
      };

      _disposeRowResources();
      _absentFlags.clear();
      _draftBeforeAbsent.clear();
      _dirtyIds.clear();
      _initialValues.clear();
      _initialAbsent.clear();

      final absentLabel = AppStrings.t('absent', isBn);
      final newControllers = <int, TextEditingController>{};
      final newFocusNodes = <int, FocusNode>{};

      for (final student in students) {
        final id = student.id;
        if (id == null) continue;
        final existing = marksByStudent[id];
        final isAbsent = existing?.isAbsent ?? false;
        final initialText = isAbsent
            ? absentLabel
            : (existing?.marksObtained != null
                ? BengaliUtils.formatMark(existing!.marksObtained, isBn)
                : '');

        newControllers[id] = TextEditingController(text: initialText);
        newFocusNodes[id] = FocusNode();
        _absentFlags[id] = isAbsent;
        _draftBeforeAbsent[id] = '';
        _initialValues[id] = isAbsent ? null : existing?.marksObtained;
        _initialAbsent[id] = isAbsent;
      }

      setState(() {
        _students = students;
        _existingMarks = marksByStudent;
        _controllers = newControllers;
        _focusNodes = newFocusNodes;
        _dirty = false;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || activeToken != _loadToken) return;
      setState(() {
        _loading = false;
        _loadError = e.toString();
      });
    }
  }

  void _recomputeDirtyForStudent(int studentId) {
    final isAbsent = _absentFlags[studentId] ?? false;
    final wasAbsent = _initialAbsent[studentId] ?? false;
    final initialVal = _initialValues[studentId];

    bool changed;
    if (isAbsent != wasAbsent) {
      changed = true;
    } else if (isAbsent) {
      changed = false;
    } else {
      final raw = _controllers[studentId]?.text.trim() ?? '';
      if (raw.isEmpty) {
        changed = initialVal != null;
      } else {
        final parsed = BengaliUtils.parseFlexibleDouble(raw);
        if (parsed == null) {
          changed = true;
        } else if (initialVal == null) {
          changed = true;
        } else {
          changed = (parsed - initialVal).abs() > 0.0001;
        }
      }
    }

    if (changed) {
      _dirtyIds.add(studentId);
    } else {
      _dirtyIds.remove(studentId);
    }
    _dirty = _dirtyIds.isNotEmpty;
  }

  String? _validateStudentMark(int studentId, bool isBn) {
    if (_absentFlags[studentId] ?? false) return null;
    final raw = _controllers[studentId]?.text.trim() ?? '';
    if (raw.isEmpty) return null;

    final maxMarks = _effectiveMaxForStudent(studentId);
    final parsed = BengaliUtils.parseFlexibleDouble(raw);
    if (parsed == null || parsed < 0 || parsed > maxMarks) {
      final zeroText = BengaliUtils.formatMark(0, isBn);
      final maxText = BengaliUtils.formatMark(maxMarks, isBn);
      return '$zeroText–$maxText';
    }
    return null;
  }

  void _onMarkChanged(int studentId, String _) {
    setState(() {
      _recomputeDirtyForStudent(studentId);
    });
  }

  void _toggleAbsent(int studentId) {
    final isBn = context.read<AppStateProvider>().isBn;
    final controller = _controllers[studentId];
    if (controller == null) return;

    final currentlyAbsent = _absentFlags[studentId] ?? false;
    setState(() {
      if (!currentlyAbsent) {
        _draftBeforeAbsent[studentId] = controller.text;
        _absentFlags[studentId] = true;
        controller.text = AppStrings.t('absent', isBn);
        _focusNodes[studentId]?.unfocus();
      } else {
        _absentFlags[studentId] = false;
        controller.text = _draftBeforeAbsent[studentId] ?? '';
        _draftBeforeAbsent[studentId] = '';
      }
      _recomputeDirtyForStudent(studentId);
    });
  }

  void _focusNextStudent(int currentIndex) {
    for (int i = currentIndex + 1; i < _students.length; i++) {
      final id = _students[i].id;
      if (id == null) continue;
      if (!(_absentFlags[id] ?? false)) {
        final node = _focusNodes[id];
        if (node != null && node.canRequestFocus) {
          node.requestFocus();
          return;
        }
      }
    }
    FocusScope.of(context).unfocus();
  }

  Future<bool> _confirmDiscardIfDirty() async {
    if (!_dirty) return true;
    final isBn = context.read<AppStateProvider>().isBn;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isBn ? 'অসংরক্ষিত পরিবর্তন' : 'Unsaved Changes',
        ),
        content: Text(
          isBn
              ? 'আপনার প্রবেশ করানো নম্বরগুলো এখনো সংরক্ষণ করা হয়নি। এগুলো বাতিল করে ফিরে যেতে চান?'
              : 'You have unsaved mark changes. Do you want to discard them?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(AppStrings.t('cancel', isBn)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.danger,
              foregroundColor: Colors.white,
            ),
            child: Text(isBn ? 'বাতিল করে যান' : 'Discard'),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _onChangeClass(String? value) async {
    if (value == null || value == _selectedClass) return;
    final ok = await _confirmDiscardIfDirty();
    if (!ok || !mounted) return;
    setState(() => _selectedClass = value);
    await _loadStudentsAndMarks();
  }

  Future<void> _onChangeSection(String? value) async {
    if (value == null || value == _selectedSection) return;
    final ok = await _confirmDiscardIfDirty();
    if (!ok || !mounted) return;
    setState(() => _selectedSection = value);
    await _loadStudentsAndMarks();
  }

  Future<void> _onChangeSubject(int? subjectId) async {
    if (subjectId == null || subjectId == _selectedSubject?.id) return;
    final next = _subjects.cast<SubjectModel?>().firstWhere(
          (s) => s?.id == subjectId,
          orElse: () => null,
        );
    if (next == null) return;
    final ok = await _confirmDiscardIfDirty();
    if (!ok || !mounted) return;
    setState(() => _selectedSubject = next);
    await _loadStudentsAndMarks();
  }

  Future<void> _saveAll() async {
    final appState = context.read<AppStateProvider>();
    final isBn = appState.isBn;
    final subject = _selectedSubject;
    if (_saving || subject == null || subject.id == null || _students.isEmpty) {
      return;
    }

    int invalidCount = 0;
    int? firstInvalidStudentId;
    for (final student in _students) {
      final id = student.id;
      if (id == null) continue;
      if (_validateStudentMark(id, isBn) != null) {
        invalidCount++;
        firstInvalidStudentId ??= id;
      }
    }

    if (invalidCount > 0) {
      if (firstInvalidStudentId != null) {
        _focusNodes[firstInvalidStudentId]?.requestFocus();
      }
      final countText = BengaliUtils.formatNumber(invalidCount, isBn);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.danger,
          content: Text(
            isBn
                ? '$countText জন শিক্ষার্থীর নম্বর নির্ধারিত সীমার বাইরে। অনুগ্রহ করে ঠিক করুন।'
                : '$countText student mark(s) are invalid or exceed full marks.',
          ),
        ),
      );
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _saving = true);

    try {
      final year = appState.activeYear;
      final nowIso = DateTime.now().toIso8601String();
      final defaultMax = _defaultMaxForSubject(subject);
      final toUpsert = <ExamMarkModel>[];
      final toDeleteStudentIds = <int>[];

      for (final student in _students) {
        final studentId = student.id;
        if (studentId == null) continue;
        final existing = _existingMarks[studentId];
        final isAbsent = _absentFlags[studentId] ?? false;
        final raw = _controllers[studentId]?.text.trim() ?? '';

        if (!isAbsent && raw.isEmpty) {
          if (existing != null) {
            toDeleteStudentIds.add(studentId);
          }
          continue;
        }

        final double? parsed =
            isAbsent ? null : BengaliUtils.parseFlexibleDouble(raw);
        if (!isAbsent && parsed == null) continue;

        toUpsert.add(
          ExamMarkModel(
            id: existing?.id,
            studentId: studentId,
            subjectId: subject.id!,
            academicYear: year,
            term: widget.term,
            examType: widget.examType,
            marksObtained: isAbsent ? null : parsed,
            isAbsent: isAbsent,
            maxMarksSnapshot: existing?.maxMarksSnapshot ?? defaultMax,
            subjectNameBnSnapshot:
                existing?.subjectNameBnSnapshot ?? subject.nameBn,
            subjectNameEnSnapshot:
                existing?.subjectNameEnSnapshot ?? subject.nameEn,
            passPercentageSnapshot:
                existing?.passPercentageSnapshot ?? subject.passPercentage,
            updatedAt: nowIso,
          ),
        );
      }

      if (toUpsert.isNotEmpty) {
        await MarkRepository.instance.upsertMarksBatch(toUpsert);
      }
      for (final studentId in toDeleteStudentIds) {
        await MarkRepository.instance.deleteMark(
          studentId: studentId,
          subjectId: subject.id!,
          academicYear: year,
          term: widget.term,
          examType: widget.examType,
        );
      }

      if (!mounted) return;
      _dirty = false;
      _dirtyIds.clear();
      appState.notifyDataChanged();
      _lastDataRevision = appState.dataRevision;
      await _loadStudentsAndMarks();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.success,
          content: Text(AppStrings.t('saved_success', isBn)),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.danger,
          content: Text(
            isBn ? 'সংরক্ষণ করা যায়নি: $e' : 'Failed to save marks: $e',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  ({int entered, int absent, int total}) _computeCounts(bool isBn) {
    int entered = 0;
    int absent = 0;
    for (final student in _students) {
      final id = student.id;
      if (id == null) continue;
      if (_absentFlags[id] ?? false) {
        absent++;
      } else {
        final raw = _controllers[id]?.text.trim() ?? '';
        if (raw.isNotEmpty && _validateStudentMark(id, isBn) == null) {
          entered++;
        }
      }
    }
    return (entered: entered, absent: absent, total: _students.length);
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppStateProvider>();
    final isBn = appState.isBn;
    final counts = _computeCounts(isBn);
    final diffSnapshots = _differingSnapshotMaxes();
    final subject = _selectedSubject;
    final currentMax = subject != null ? _defaultMaxForSubject(subject) : null;

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final discard = await _confirmDiscardIfDirty();
        if (discard && context.mounted) {
          Navigator.of(context).pop(result);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                AppStrings.examName(widget.term, widget.examType, isBn),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '${AppStrings.termTitle(widget.term, isBn)} • ${BengaliUtils.formatNumber(appState.activeYear, isBn)}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
        body: Column(
          children: [
            _buildFilterBar(isBn, currentMax, diffSnapshots),
            Expanded(child: _buildBody(isBn)),
          ],
        ),
        bottomNavigationBar: _buildBottomBar(isBn, counts),
      ),
    );
  }

  Widget _buildFilterBar(
    bool isBn,
    double? currentMax,
    List<double> diffSnapshots,
  ) {
    final maxText =
        currentMax != null ? BengaliUtils.formatMark(currentMax, isBn) : '—';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: const BoxDecoration(
        color: AppTheme.cardColor,
        border: Border(bottom: BorderSide(color: AppTheme.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                flex: 3,
                child: _LabeledDropdown<String>(
                  label: AppStrings.t('class', isBn),
                  value: _selectedClass,
                  items: [
                    for (final c in AppConstants.classes)
                      DropdownMenuItem(
                        value: c.value,
                        child: Text(
                          c.label(isBn),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _saving ? null : _onChangeClass,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: _LabeledDropdown<String>(
                  label: AppStrings.t('section', isBn),
                  value: _selectedSection,
                  items: [
                    for (final s in AppConstants.sections)
                      DropdownMenuItem(
                        value: s.value,
                        child: Text(
                          s.label(isBn),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _saving ? null : _onChangeSection,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _LabeledDropdown<int>(
                  label: AppStrings.t('subject', isBn),
                  value: _selectedSubject?.id,
                  items: [
                    for (final sub in _subjects)
                      if (sub.id != null)
                        DropdownMenuItem(
                          value: sub.id,
                          child: Text(
                            sub.displayName(isBn),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                  ],
                  onChanged: (_saving || _subjects.isEmpty)
                      ? null
                      : _onChangeSubject,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.primaryLight,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppTheme.primary.withValues(alpha: 0.25),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      AppStrings.t('max_marks', isBn),
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primaryDark,
                      ),
                    ),
                    Text(
                      maxText,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primary,
                        height: 1.15,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (diffSnapshots.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: AppTheme.accentLight,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppTheme.accent.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: AppTheme.accent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isBn
                          ? 'পূর্ববর্তী সংরক্ষিত রেকর্ডের পূর্ণমান (${diffSnapshots.map((v) => BengaliUtils.formatMark(v, true)).join(', ')}) অপরিবর্তিত রাখা হয়েছে।'
                          : 'Existing saved records preserve their snapshot full marks (${diffSnapshots.map((v) => BengaliUtils.formatMark(v, false)).join(', ')}).',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF92400E),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBody(bool isBn) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 46,
                color: AppTheme.danger,
              ),
              const SizedBox(height: 10),
              Text(
                isBn ? 'তথ্য লোড করা যায়নি' : 'Failed to load data',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _loadError!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: () => _bootstrap(preserveSelection: true),
                icon: const Icon(Icons.refresh_rounded),
                label: Text(isBn ? 'আবার চেষ্টা করুন' : 'Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_subjects.isEmpty) {
      return _EmptyMessage(
        icon: Icons.menu_book_outlined,
        title: isBn ? 'কোনো বিষয় পাওয়া যায়নি' : 'No subjects found',
        subtitle: isBn
            ? 'ব্যবস্থাপনা মেনু থেকে অন্তত একটি সক্রিয় বিষয় যোগ করুন।'
            : 'Add at least one active subject from the Management menu.',
      );
    }

    if (_students.isEmpty) {
      return _EmptyMessage(
        icon: Icons.groups_outlined,
        title: AppStrings.t('no_students', isBn),
        subtitle: AppStrings.t('add_students_hint', isBn),
      );
    }

    final subject = _selectedSubject!;
    final defaultMax = _defaultMaxForSubject(subject);

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
      itemCount: _students.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final student = _students[index];
        final studentId = student.id;
        if (studentId == null) return const SizedBox.shrink();

        final controller = _controllers[studentId]!;
        final focusNode = _focusNodes[studentId]!;
        final isAbsent = _absentFlags[studentId] ?? false;
        final existing = _existingMarks[studentId];
        final rowMax = _effectiveMaxForStudent(studentId);
        final hasSnapshotDiff = existing != null &&
            (existing.maxMarksSnapshot - defaultMax).abs() > 0.001;
        final errorText = _validateStudentMark(studentId, isBn);
        final isRowDirty = _dirtyIds.contains(studentId);
        final isLast = index == _students.length - 1;

        return _StudentMarkRow(
          key: ValueKey('mark_row_$studentId'),
          student: student,
          isBn: isBn,
          controller: controller,
          focusNode: focusNode,
          isAbsent: isAbsent,
          isDirty: isRowDirty,
          maxMarks: rowMax,
          hasSnapshotDiff: hasSnapshotDiff,
          errorText: errorText,
          textInputAction:
              isLast ? TextInputAction.done : TextInputAction.next,
          onChanged: (val) => _onMarkChanged(studentId, val),
          onSubmitted: (_) => _focusNextStudent(index),
          onToggleAbsent: () => _toggleAbsent(studentId),
          onScan: widget.onOpenScanner == null
              ? null
              : () => widget.onOpenScanner!(
                    studentId: studentId,
                    subjectId: subject.id,
                    term: widget.term,
                    examType: widget.examType,
                  ),
        );
      },
    );
  }

  Widget _buildBottomBar(
    bool isBn,
    ({int entered, int absent, int total}) counts,
  ) {
    final canSave =
        !_saving && !_loading && _students.isNotEmpty && _selectedSubject != null;

    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.cardColor,
        border: Border(top: BorderSide(color: AppTheme.border)),
        boxShadow: [
          BoxShadow(
            color: Color(0x120F172A),
            blurRadius: 10,
            offset: Offset(0, -3),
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
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _SummaryBadge(
                      label: isBn ? 'নম্বর' : 'Entered',
                      value: BengaliUtils.formatNumber(counts.entered, isBn),
                      color: AppTheme.success,
                      bg: AppTheme.successBg,
                    ),
                    _SummaryBadge(
                      label: AppStrings.t('absent', isBn),
                      value: BengaliUtils.formatNumber(counts.absent, isBn),
                      color: AppTheme.danger,
                      bg: AppTheme.dangerBg,
                    ),
                    _SummaryBadge(
                      label: AppStrings.t('total', isBn),
                      value: BengaliUtils.formatNumber(counts.total, isBn),
                      color: AppTheme.primaryDark,
                      bg: AppTheme.primaryLight,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              ElevatedButton.icon(
                key: const Key('mark_entry_save_all'),
                onPressed: canSave ? _saveAll : null,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save_rounded, size: 19),
                label: Text(AppStrings.t('save_all', isBn)),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LabeledDropdown<T> extends StatelessWidget {
  const _LabeledDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppTheme.textSecondary,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        isDense: true,
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          isDense: true,
          items: items,
          onChanged: onChanged,
          style: const TextStyle(
            fontFamily: AppConstants.fontFamily,
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppTheme.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _StudentMarkRow extends StatelessWidget {
  const _StudentMarkRow({
    super.key,
    required this.student,
    required this.isBn,
    required this.controller,
    required this.focusNode,
    required this.isAbsent,
    required this.isDirty,
    required this.maxMarks,
    required this.hasSnapshotDiff,
    required this.errorText,
    required this.textInputAction,
    required this.onChanged,
    required this.onSubmitted,
    required this.onToggleAbsent,
    this.onScan,
  });

  final StudentModel student;
  final bool isBn;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isAbsent;
  final bool isDirty;
  final double maxMarks;
  final bool hasSnapshotDiff;
  final String? errorText;
  final TextInputAction textInputAction;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onToggleAbsent;
  final VoidCallback? onScan;

  static final List<TextInputFormatter> _markFormatters = [
    _FlexibleDecimalFormatter(),
  ];

  @override
  Widget build(BuildContext context) {
    final rollText = BengaliUtils.formatNumber(student.rollNumber, isBn);
    final maxText = BengaliUtils.formatMark(maxMarks, isBn);
    final hasError = errorText != null;

    return Container(
      decoration: BoxDecoration(
        color: isAbsent
            ? const Color(0xFFFFF5F5)
            : (isDirty ? const Color(0xFFF0FAFA) : AppTheme.cardColor),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: hasError
              ? AppTheme.danger
              : (isDirty
                  ? AppTheme.primary.withValues(alpha: 0.45)
                  : AppTheme.border),
          width: hasError || isDirty ? 1.3 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  constraints: const BoxConstraints(minWidth: 38),
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppTheme.primaryLight,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    rollText,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.primaryDark,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        student.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      if (hasSnapshotDiff)
                        Text(
                          isBn ? 'পূর্ণমান: $maxText' : 'Max: $maxText',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.accent,
                          ),
                        ),
                    ],
                  ),
                ),
                if (onScan != null)
                  IconButton(
                    icon: const Icon(Icons.document_scanner_outlined, size: 20),
                    tooltip: AppStrings.t('scan_doc', isBn),
                    color: AppTheme.primary,
                    visualDensity: VisualDensity.compact,
                    onPressed: onScan,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: Key('mark_input_${student.id}'),
                    controller: controller,
                    focusNode: focusNode,
                    enabled: !isAbsent,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textInputAction: textInputAction,
                    inputFormatters: _markFormatters,
                    onChanged: onChanged,
                    onSubmitted: onSubmitted,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color:
                          isAbsent ? AppTheme.danger : AppTheme.textPrimary,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: isAbsent
                          ? AppStrings.t('absent', isBn)
                          : (isBn ? '০ – $maxText' : '0 – $maxText'),
                      filled: true,
                      fillColor: isAbsent
                          ? const Color(0xFFFEE2E2)
                          : Colors.white,
                      errorText: errorText,
                      errorStyle: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                      suffixText: isAbsent ? null : '/ $maxText',
                      suffixStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textSecondary,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: FilterChip(
                    key: Key('absent_chip_${student.id}'),
                    selected: isAbsent,
                    label: Text(
                      AppStrings.t('absent', isBn),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: isAbsent
                            ? AppTheme.danger
                            : AppTheme.textSecondary,
                      ),
                    ),
                    avatar: isAbsent
                        ? const Icon(
                            Icons.person_off_rounded,
                            size: 16,
                            color: AppTheme.danger,
                          )
                        : null,
                    showCheckmark: false,
                    selectedColor: AppTheme.dangerBg,
                    backgroundColor: AppTheme.surface,
                    side: BorderSide(
                      color: isAbsent ? AppTheme.danger : AppTheme.border,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 6,
                    ),
                    onSelected: (_) => onToggleAbsent(),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryBadge extends StatelessWidget {
  const _SummaryBadge({
    required this.label,
    required this.value,
    required this.color,
    required this.bg,
  });

  final String label;
  final String value;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyMessage extends StatelessWidget {
  const _EmptyMessage({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: AppTheme.primaryLight,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(icon, size: 34, color: AppTheme.primary),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FlexibleDecimalFormatter extends TextInputFormatter {
  static final RegExp _allowed = RegExp(r'^[0-9০-৯.]*$');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (!_allowed.hasMatch(text)) {
      return oldValue;
    }
    if ('.'.allMatches(text).length > 1) {
      return oldValue;
    }
    return newValue;
  }
}
