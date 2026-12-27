import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/constants/app_constants.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/scanned_document_model.dart';
import '../../data/models/student_model.dart';
import '../../data/models/subject_model.dart';
import '../../data/repositories/document_repository.dart';
import '../../data/repositories/student_repository.dart';
import '../../data/repositories/subject_repository.dart';
import '../../providers/app_state_provider.dart';
import 'camera_scanner_screen.dart';

class DocumentsGalleryScreen extends StatefulWidget {
  const DocumentsGalleryScreen({
    super.key,
    this.filterStudentId,
  });

  final int? filterStudentId;

  @override
  State<DocumentsGalleryScreen> createState() => _DocumentsGalleryScreenState();
}

class _DocumentsGalleryScreenState extends State<DocumentsGalleryScreen> {
  List<ScannedDocumentModel> _docs = const [];
  List<StudentModel> _students = const [];
  List<SubjectModel> _subjects = const [];
  Map<int, StudentModel> _studentMap = const {};
  Map<int, SubjectModel> _subjectMap = const {};

  int? _selectedStudentId;
  int? _selectedSubjectId;
  ExamTerm? _selectedTerm;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _selectedStudentId = widget.filterStudentId;
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final activeYear = context.read<AppStateProvider>().activeYear;
    try {
      final results = await Future.wait([
        StudentRepository.instance.getStudents(academicYear: activeYear),
        SubjectRepository.instance.getSubjects(includeArchived: true),
        DocumentRepository.instance.getDocuments(
          studentId: _selectedStudentId,
          subjectId: _selectedSubjectId,
          term: _selectedTerm,
        ),
      ]);

      final students = results[0] as List<StudentModel>;
      final subjects = results[1] as List<SubjectModel>;
      final docs = results[2] as List<ScannedDocumentModel>;

      // If filtering by a student from another year, keep them in the map
      final sMap = <int, StudentModel>{
        for (final s in students)
          if (s.id != null) s.id!: s,
      };
      if (_selectedStudentId != null && !sMap.containsKey(_selectedStudentId)) {
        final extra = await StudentRepository.instance.getById(_selectedStudentId!);
        if (extra != null) {
          students.insert(0, extra);
          sMap[extra.id!] = extra;
        }
      }

      final subjMap = <int, SubjectModel>{
        for (final sub in subjects)
          if (sub.id != null) sub.id!: sub,
      };

      if (!mounted) return;
      setState(() {
        _students = students;
        _subjects = subjects;
        _studentMap = sMap;
        _subjectMap = subjMap;
        _docs = docs;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _openScanner() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => CameraScannerScreen(
          initialStudentId: _selectedStudentId,
          initialSubjectId: _selectedSubjectId,
          initialTerm: _selectedTerm,
        ),
      ),
    );
    if (saved == true && mounted) {
      await _loadData();
    }
  }

  Future<void> _shareDoc(ScannedDocumentModel doc) async {
    final file = File(doc.filePath);
    if (!file.existsSync()) {
      final isBn = context.read<AppStateProvider>().isBn;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isBn ? 'ফাইলটি খুঁজে পাওয়া যায়নি' : 'File not found on device',
          ),
        ),
      );
      return;
    }
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(doc.filePath)],
        subject: doc.title,
      ),
    );
  }

  Future<bool> _confirmAndDelete(ScannedDocumentModel doc) async {
    final isBn = context.read<AppStateProvider>().isBn;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppStrings.t('delete', isBn)),
        content: Text(
          isBn
              ? '"${doc.title}" স্থায়ীভাবে মুছে ফেলতে চান?'
              : 'Permanently delete "${doc.title}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(AppStrings.t('cancel', isBn)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(AppStrings.t('delete', isBn)),
          ),
        ],
      ),
    );

    if (confirmed != true) return false;
    await DocumentRepository.instance.delete(doc);
    if (mounted) {
      context.read<AppStateProvider>().notifyDataChanged();
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isBn ? 'কাগজটি মুছে ফেলা হয়েছে' : 'Document deleted'),
          ),
        );
      }
    }
    return true;
  }

  void _openViewer(ScannedDocumentModel doc) {
    final isBn = context.read<AppStateProvider>().isBn;
    final student = doc.studentId == null ? null : _studentMap[doc.studentId];
    final subject = doc.subjectId == null ? null : _subjectMap[doc.subjectId];

    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.94),
      builder: (ctx) {
        final file = File(doc.filePath);
        return Dialog.fullscreen(
          backgroundColor: Colors.black,
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close_rounded, color: Colors.white),
                      ),
                      Expanded(
                        child: Text(
                          doc.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => _shareDoc(doc),
                        tooltip: isBn ? 'শেয়ার করুন' : 'Share',
                        icon: const Icon(Icons.share_rounded, color: Colors.white),
                      ),
                      IconButton(
                        onPressed: () async {
                          final deleted = await _confirmAndDelete(doc);
                          if (deleted && ctx.mounted) {
                            Navigator.of(ctx).pop();
                          }
                        },
                        tooltip: AppStrings.t('delete', isBn),
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          color: Color(0xFFFCA5A5),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: file.existsSync()
                      ? InteractiveViewer(
                          minScale: 0.8,
                          maxScale: 5.0,
                          child: Center(
                            child: Image.file(
                              file,
                              fit: BoxFit.contain,
                            ),
                          ),
                        )
                      : Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.broken_image_outlined,
                                color: Colors.white54,
                                size: 52,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                isBn
                                    ? 'ছবির ফাইলটি পাওয়া যায়নি'
                                    : 'Image file missing',
                                style: const TextStyle(color: Colors.white70),
                              ),
                            ],
                          ),
                        ),
                ),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  color: const Color(0xFF0F172A),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _MetaPill(
                        icon: Icons.auto_fix_high_rounded,
                        label: _filterLabel(doc.filterMode, isBn),
                      ),
                      if (student != null)
                        _MetaPill(
                          icon: Icons.person_outline_rounded,
                          label: student.name,
                        ),
                      if (subject != null)
                        _MetaPill(
                          icon: Icons.menu_book_outlined,
                          label: subject.displayName(isBn),
                        ),
                      if (doc.term != null)
                        _MetaPill(
                          icon: Icons.event_note_outlined,
                          label: AppStrings.termTitle(doc.term!, isBn),
                        ),
                      if (doc.examType != null)
                        _MetaPill(
                          icon: Icons.assignment_outlined,
                          label: AppStrings.examShortLabel(doc.examType!, isBn),
                        ),
                      _MetaPill(
                        icon: Icons.calendar_today_outlined,
                        label: _formatDate(doc.createdAt, isBn),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _filterLabel(String mode, bool isBn) {
    return switch (mode) {
      'enhanced' => isBn ? 'উজ্জ্বল' : 'Enhanced',
      'grayscale' => isBn ? 'সাদাকালো' : 'Grayscale',
      'bw' => isBn ? 'B&W স্ক্যান' : 'B&W Scan',
      _ => isBn ? 'মূল' : 'Original',
    };
  }

  String _formatDate(String iso, bool isBn) {
    final dt = DateTime.tryParse(iso);
    if (dt == null) return iso;
    final formatted = DateFormat('dd MMM yyyy').format(dt);
    return isBn ? BengaliUtils.toBengaliDigits(formatted) : formatted;
  }

  bool get _hasActiveFilters =>
      _selectedTerm != null ||
      _selectedSubjectId != null ||
      (_selectedStudentId != null && _selectedStudentId != widget.filterStudentId);

  @override
  Widget build(BuildContext context) {
    final isBn = context.watch<AppStateProvider>().isBn;

    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('documents', isBn)),
        actions: [
          if (_hasActiveFilters)
            TextButton(
              onPressed: () {
                setState(() {
                  _selectedTerm = null;
                  _selectedSubjectId = null;
                  _selectedStudentId = widget.filterStudentId;
                });
                _loadData();
              },
              child: Text(isBn ? 'রিসেট' : 'Reset'),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openScanner,
        icon: const Icon(Icons.document_scanner_rounded),
        label: Text(AppStrings.t('scan_doc', isBn)),
      ),
      body: Column(
        children: [
          // Filter bar
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Column(
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: Text(isBn ? 'সব পর্ব' : 'All Terms'),
                        selected: _selectedTerm == null,
                        selectedColor: AppTheme.primaryLight,
                        onSelected: (_) {
                          setState(() => _selectedTerm = null);
                          _loadData();
                        },
                      ),
                      const SizedBox(width: 8),
                      ...ExamTerm.values.map(
                        (t) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(AppStrings.termTitle(t, isBn)),
                            selected: _selectedTerm == t,
                            selectedColor: AppTheme.primaryLight,
                            onSelected: (_) {
                              setState(() => _selectedTerm = t);
                              _loadData();
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int?>(
                        initialValue: _selectedSubjectId,
                        isExpanded: true,
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          labelText: AppStrings.t('subject', isBn),
                        ),
                        items: [
                          DropdownMenuItem<int?>(
                            value: null,
                            child: Text(isBn ? 'সব বিষয়' : 'All Subjects'),
                          ),
                          ..._subjects.map(
                            (sub) => DropdownMenuItem<int?>(
                              value: sub.id,
                              child: Text(
                                sub.displayName(isBn),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: (v) {
                          setState(() => _selectedSubjectId = v);
                          _loadData();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<int?>(
                        initialValue: _selectedStudentId,
                        isExpanded: true,
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          labelText: isBn ? 'শিক্ষার্থী' : 'Student',
                        ),
                        items: [
                          DropdownMenuItem<int?>(
                            value: null,
                            child: Text(isBn ? 'সব শিক্ষার্থী' : 'All Students'),
                          ),
                          ..._students.map(
                            (st) => DropdownMenuItem<int?>(
                              value: st.id,
                              child: Text(
                                '${BengaliUtils.formatNumber(st.rollNumber, isBn)}. ${st.name}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: (v) {
                          setState(() => _selectedStudentId = v);
                          _loadData();
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppTheme.border),

          // Documents grid
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _docs.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(18),
                                decoration: const BoxDecoration(
                                  color: AppTheme.primaryLight,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.document_scanner_outlined,
                                  size: 40,
                                  color: AppTheme.primary,
                                ),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                isBn
                                    ? 'কোনো স্ক্যানকৃত কাগজ নেই'
                                    : 'No Scanned Documents',
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                isBn
                                    ? 'উত্তরপত্র, নোটিশ বা গুরুত্বপূর্ণ কাগজ অফলাইনে স্ক্যান করে সংরক্ষণ করুন।'
                                    : 'Scan answer sheets, notices, or records to keep them organized offline.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: AppTheme.textSecondary,
                                  fontSize: 13.5,
                                ),
                              ),
                              const SizedBox(height: 18),
                              OutlinedButton.icon(
                                onPressed: _openScanner,
                                icon: const Icon(Icons.camera_alt_outlined),
                                label: Text(AppStrings.t('scan_doc', isBn)),
                              ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _loadData,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final crossAxisCount = constraints.maxWidth >= 900
                                ? 4
                                : constraints.maxWidth >= 600
                                    ? 3
                                    : 2;
                            return GridView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 14, 16, 92),
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: crossAxisCount,
                                mainAxisSpacing: 12,
                                crossAxisSpacing: 12,
                                childAspectRatio: 0.72,
                              ),
                              itemCount: _docs.length,
                              itemBuilder: (context, index) {
                                final doc = _docs[index];
                                final file = File(doc.filePath);
                                final student = doc.studentId == null
                                    ? null
                                    : _studentMap[doc.studentId];

                                return Card(
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    onTap: () => _openViewer(doc),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(
                                          child: Stack(
                                            fit: StackFit.expand,
                                            children: [
                                              if (file.existsSync())
                                                Image.file(
                                                  file,
                                                  fit: BoxFit.cover,
                                                  cacheWidth: 420,
                                                )
                                              else
                                                Container(
                                                  color: AppTheme.surface,
                                                  child: const Icon(
                                                    Icons.broken_image_outlined,
                                                    color: AppTheme.textSecondary,
                                                  ),
                                                ),
                                              Positioned(
                                                top: 8,
                                                left: 8,
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 3,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.black
                                                        .withValues(alpha: 0.62),
                                                    borderRadius:
                                                        BorderRadius.circular(10),
                                                  ),
                                                  child: Text(
                                                    _filterLabel(
                                                      doc.filterMode,
                                                      isBn,
                                                    ),
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 10.5,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.all(10),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                doc.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppTheme.textPrimary,
                                                ),
                                              ),
                                              const SizedBox(height: 3),
                                              if (student != null)
                                                Text(
                                                  student.name,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 11.5,
                                                    color: AppTheme.primaryDark,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              const SizedBox(height: 2),
                                              Row(
                                                children: [
                                                  const Icon(
                                                    Icons.calendar_today_outlined,
                                                    size: 11,
                                                    color: AppTheme.textSecondary,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Expanded(
                                                    child: Text(
                                                      _formatDate(
                                                        doc.createdAt,
                                                        isBn,
                                                      ),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        fontSize: 11,
                                                        color:
                                                            AppTheme.textSecondary,
                                                      ),
                                                    ),
                                                  ),
                                                  if (doc.term != null)
                                                    Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                        horizontal: 5,
                                                        vertical: 1,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: AppTheme
                                                            .primaryLight,
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                          6,
                                                        ),
                                                      ),
                                                      child: Text(
                                                        'T${doc.term!.value}',
                                                        style: const TextStyle(
                                                          fontSize: 10,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: AppTheme
                                                              .primaryDark,
                                                        ),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: const Color(0xFF5EEAD4)),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
