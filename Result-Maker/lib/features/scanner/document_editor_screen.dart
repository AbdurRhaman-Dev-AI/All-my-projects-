import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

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

enum _ScanFilterMode {
  original('original'),
  enhanced('enhanced'),
  grayscale('grayscale'),
  bw('bw');

  const _ScanFilterMode(this.dbValue);
  final String dbValue;

  String label(bool isBn) {
    return switch (this) {
      _ScanFilterMode.original => isBn ? 'মূল' : 'Original',
      _ScanFilterMode.enhanced => isBn ? 'উজ্জ্বল' : 'Enhanced',
      _ScanFilterMode.grayscale => isBn ? 'সাদাকালো ছায়া' : 'Grayscale',
      _ScanFilterMode.bw => isBn ? 'স্পষ্ট স্ক্যান' : 'B&W Scan',
    };
  }
}

class _ProcessRequest {
  const _ProcessRequest({
    required this.bytes,
    required this.rotationDegrees,
    required this.cropPercent,
    required this.filterMode,
    required this.maxWidth,
    required this.quality,
  });

  final Uint8List bytes;
  final int rotationDegrees;
  final double cropPercent;
  final String filterMode;
  final int maxWidth;
  final int quality;
}

/// Pure-Dart offline image processing run inside an isolate via [compute].
Uint8List _processDocumentBytes(_ProcessRequest req) {
  final decoded = img.decodeImage(req.bytes);
  if (decoded == null) {
    throw const FormatException('Could not decode image.');
  }

  var work = img.bakeOrientation(decoded);

  final rot = req.rotationDegrees % 360;
  if (rot != 0) {
    work = img.copyRotate(work, angle: rot);
  }

  if (req.cropPercent > 0.0) {
    final frac = (req.cropPercent / 100.0).clamp(0.0, 0.15);
    final dx = (work.width * frac).round();
    final dy = (work.height * frac).round();
    final cropW = work.width - (dx * 2);
    final cropH = work.height - (dy * 2);
    if (cropW > 40 && cropH > 40) {
      work = img.copyCrop(work, x: dx, y: dy, width: cropW, height: cropH);
    }
  }

  if (work.width > req.maxWidth) {
    work = img.copyResize(work, width: req.maxWidth);
  }

  switch (req.filterMode) {
    case 'enhanced':
      work = img.adjustColor(
        work,
        contrast: 1.32,
        brightness: 1.08,
        saturation: 1.05,
      );
    case 'grayscale':
      work = img.grayscale(work);
      work = img.adjustColor(work, contrast: 1.18, brightness: 1.04);
    case 'bw':
      work = img.grayscale(work);
      work = img.adjustColor(work, contrast: 1.35, brightness: 1.12);
      work = img.luminanceThreshold(work, threshold: 0.56);
    case 'original':
    default:
      break;
  }

  return Uint8List.fromList(img.encodeJpg(work, quality: req.quality));
}

class DocumentEditorScreen extends StatefulWidget {
  const DocumentEditorScreen({
    super.key,
    required this.imagePath,
    this.initialStudentId,
    this.initialSubjectId,
    this.initialTerm,
    this.initialExamType,
  });

  final String imagePath;
  final int? initialStudentId;
  final int? initialSubjectId;
  final ExamTerm? initialTerm;
  final ExamType? initialExamType;

  @override
  State<DocumentEditorScreen> createState() => _DocumentEditorScreenState();
}

class _DocumentEditorScreenState extends State<DocumentEditorScreen> {
  final _titleController = TextEditingController();

  Uint8List? _sourceBytes;
  Uint8List? _previewBytes;

  int _rotationDegrees = 0;
  double _cropPercent = 0.0;
  _ScanFilterMode _filter = _ScanFilterMode.enhanced;

  int _renderToken = 0;
  bool _loadingSource = true;
  bool _processing = false;
  bool _saving = false;
  String? _loadError;

  List<StudentModel> _students = const [];
  List<SubjectModel> _subjects = const [];
  int? _selectedStudentId;
  int? _selectedSubjectId;
  ExamTerm? _selectedTerm;
  ExamType? _selectedExamType;

  @override
  void initState() {
    super.initState();
    _selectedStudentId = widget.initialStudentId;
    _selectedSubjectId = widget.initialSubjectId;
    _selectedTerm = widget.initialTerm;
    _selectedExamType = widget.initialExamType;

    final isBn = context.read<AppStateProvider>().isBn;
    final stamp = DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now());
    _titleController.text = isBn
        ? 'স্ক্যানকৃত কাগজ - ${BengaliUtils.toBengaliDigits(stamp)}'
        : 'Scanned Document - $stamp';

    _loadInitialData();
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    final activeYear = context.read<AppStateProvider>().activeYear;
    try {
      final results = await Future.wait([
        File(widget.imagePath).readAsBytes(),
        StudentRepository.instance.getStudents(academicYear: activeYear),
        SubjectRepository.instance.getSubjects(),
      ]);

      if (!mounted) return;
      final bytes = results[0] as Uint8List;
      final students = results[1] as List<StudentModel>;
      final subjects = results[2] as List<SubjectModel>;

      // Ensure initial IDs exist in loaded lists
      if (_selectedStudentId != null &&
          !students.any((s) => s.id == _selectedStudentId)) {
        final fallbackStudent =
            await StudentRepository.instance.getById(_selectedStudentId!);
        if (fallbackStudent != null) {
          students.insert(0, fallbackStudent);
        } else {
          _selectedStudentId = null;
        }
      }
      if (_selectedSubjectId != null &&
          !subjects.any((s) => s.id == _selectedSubjectId)) {
        _selectedSubjectId = null;
      }

      if (!mounted) return;
      setState(() {
        _sourceBytes = bytes;
        _students = students;
        _subjects = subjects;
        _loadingSource = false;
      });
      await _renderPreview();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingSource = false;
        _loadError = e.toString();
      });
    }
  }

  Future<void> _renderPreview() async {
    final src = _sourceBytes;
    if (src == null) return;

    final token = ++_renderToken;
    setState(() => _processing = true);

    try {
      final processed = await compute(
        _processDocumentBytes,
        _ProcessRequest(
          bytes: src,
          rotationDegrees: _rotationDegrees,
          cropPercent: _cropPercent,
          filterMode: _filter.dbValue,
          maxWidth: 960,
          quality: 74,
        ),
      );
      if (!mounted || token != _renderToken) return;
      setState(() {
        _previewBytes = processed;
        _processing = false;
      });
    } catch (e) {
      if (!mounted || token != _renderToken) return;
      setState(() {
        _processing = false;
        _loadError = e.toString();
      });
    }
  }

  void _rotateClockwise() {
    setState(() => _rotationDegrees = (_rotationDegrees + 90) % 360);
    _renderPreview();
  }

  void _selectFilter(_ScanFilterMode mode) {
    if (_filter == mode) return;
    setState(() => _filter = mode);
    _renderPreview();
  }

  Future<void> _saveDocument() async {
    final src = _sourceBytes;
    if (src == null || _saving) return;

    final appState = context.read<AppStateProvider>();
    final isBn = appState.isBn;
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isBn ? 'অনুগ্রহ করে শিরোনাম লিখুন' : 'Please enter a document title',
          ),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final jpegBytes = await compute(
        _processDocumentBytes,
        _ProcessRequest(
          bytes: src,
          rotationDegrees: _rotationDegrees,
          cropPercent: _cropPercent,
          filterMode: _filter.dbValue,
          maxWidth: 1600,
          quality: 82,
        ),
      );

      final docsDir = await getApplicationDocumentsDirectory();
      final scansDir = Directory(p.join(docsDir.path, 'scans'));
      if (!scansDir.existsSync()) {
        scansDir.createSync(recursive: true);
      }

      final fileName = 'scan_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final destFile = File(p.join(scansDir.path, fileName));
      await destFile.writeAsBytes(jpegBytes, flush: true);

      final model = ScannedDocumentModel(
        studentId: _selectedStudentId,
        subjectId: _selectedSubjectId,
        academicYear: appState.activeYear,
        term: _selectedTerm,
        examType: _selectedExamType,
        title: title,
        filePath: destFile.path,
        filterMode: _filter.dbValue,
        createdAt: DateTime.now().toIso8601String(),
      );
      await DocumentRepository.instance.insert(model);
      appState.notifyDataChanged();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isBn ? 'স্ক্যান সফলভাবে সংরক্ষিত হয়েছে' : 'Document saved successfully',
          ),
        ),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.danger,
          content: Text(
            isBn ? 'সংরক্ষণ ব্যর্থ হয়েছে: $e' : 'Failed to save document: $e',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBn = context.watch<AppStateProvider>().isBn;

    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: Text(isBn ? 'স্ক্যান সম্পাদনা' : 'Edit Scan'),
        actions: [
          IconButton(
            onPressed: (_loadingSource || _saving) ? null : _rotateClockwise,
            tooltip: isBn ? '৯০° ঘোরান' : 'Rotate 90°',
            icon: const Icon(Icons.rotate_right_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _loadingSource
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 12),
                  Text(isBn ? 'ছবি প্রস্তুত হচ্ছে...' : 'Loading image...'),
                ],
              ),
            )
          : _loadError != null && _previewBytes == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.broken_image_outlined,
                          size: 48,
                          color: AppTheme.danger,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          isBn ? 'ছবি পড়া যায়নি' : 'Could not load image',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _loadError!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : Column(
                  children: [
                    // Image preview canvas
                    Expanded(
                      flex: 5,
                      child: Container(
                        width: double.infinity,
                        color: const Color(0xFF0F172A),
                        padding: const EdgeInsets.all(14),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            if (_previewBytes != null)
                              InteractiveViewer(
                                maxScale: 4.0,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Image.memory(
                                    _previewBytes!,
                                    gaplessPlayback: true,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                              ),
                            if (_processing)
                              Positioned(
                                top: 8,
                                right: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.65),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        isBn ? 'প্রক্রিয়াজাত হচ্ছে...' : 'Processing...',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            Positioned(
                              bottom: 8,
                              left: 8,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.58),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  '${_filter.label(isBn)} • ${BengaliUtils.formatNumber(_rotationDegrees, isBn)}° • ${isBn ? 'ক্রপ' : 'Crop'} ${BengaliUtils.formatNumber(_cropPercent.round(), isBn)}%',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Controls + metadata form
                    Expanded(
                      flex: 6,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Filters row
                            Text(
                              isBn ? 'স্ক্যান ফিল্টার' : 'Scan Filter',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: _ScanFilterMode.values.map((mode) {
                                  final selected = _filter == mode;
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: ChoiceChip(
                                      label: Text(mode.label(isBn)),
                                      selected: selected,
                                      selectedColor: AppTheme.primaryLight,
                                      labelStyle: TextStyle(
                                        color: selected
                                            ? AppTheme.primaryDark
                                            : AppTheme.textSecondary,
                                        fontWeight: selected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                      ),
                                      side: BorderSide(
                                        color: selected
                                            ? AppTheme.primary
                                            : AppTheme.border,
                                      ),
                                      onSelected: (_) => _selectFilter(mode),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                            const SizedBox(height: 12),

                            // Margin crop slider
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: AppTheme.border),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.crop_rounded,
                                        size: 18,
                                        color: AppTheme.primary,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          isBn
                                              ? 'কিনারা ক্রপ (টেবিল/দাগ বাদ দিন)'
                                              : 'Margin Crop (Trim Edges)',
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '${BengaliUtils.formatNumber(_cropPercent.round(), isBn)}%',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: AppTheme.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Slider(
                                    value: _cropPercent,
                                    min: 0,
                                    max: 15,
                                    divisions: 15,
                                    activeColor: AppTheme.primary,
                                    onChanged: (v) =>
                                        setState(() => _cropPercent = v),
                                    onChangeEnd: (_) => _renderPreview(),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),

                            // Metadata card
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: AppTheme.border),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    isBn ? 'কাগজের তথ্য' : 'Document Details',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _titleController,
                                    decoration: InputDecoration(
                                      labelText: isBn ? 'শিরোনাম' : 'Document Title',
                                      prefixIcon: const Icon(Icons.title_rounded),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  DropdownButtonFormField<int?>(
                                    initialValue: _selectedStudentId,
                                    isExpanded: true,
                                    decoration: InputDecoration(
                                      labelText: isBn
                                          ? 'শিক্ষার্থী (ঐচ্ছিক)'
                                          : 'Student (Optional)',
                                      prefixIcon: const Icon(Icons.person_outline_rounded),
                                    ),
                                    items: [
                                      DropdownMenuItem<int?>(
                                        value: null,
                                        child: Text(
                                          isBn ? 'কোনো শিক্ষার্থী নয়' : 'None / General',
                                          style: const TextStyle(
                                            color: AppTheme.textSecondary,
                                          ),
                                        ),
                                      ),
                                      ..._students.map((s) {
                                        final roll = BengaliUtils.formatNumber(
                                          s.rollNumber,
                                          isBn,
                                        );
                                        return DropdownMenuItem<int?>(
                                          value: s.id,
                                          child: Text(
                                            '$roll. ${s.name} (${AppConstants.classLabel(s.className, isBn)})',
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        );
                                      }),
                                    ],
                                    onChanged: (v) =>
                                        setState(() => _selectedStudentId = v),
                                  ),
                                  const SizedBox(height: 12),
                                  DropdownButtonFormField<int?>(
                                    initialValue: _selectedSubjectId,
                                    isExpanded: true,
                                    decoration: InputDecoration(
                                      labelText: isBn
                                          ? 'বিষয় (ঐচ্ছিক)'
                                          : 'Subject (Optional)',
                                      prefixIcon: const Icon(Icons.menu_book_outlined),
                                    ),
                                    items: [
                                      DropdownMenuItem<int?>(
                                        value: null,
                                        child: Text(
                                          isBn ? 'কোনো বিষয় নয়' : 'None',
                                          style: const TextStyle(
                                            color: AppTheme.textSecondary,
                                          ),
                                        ),
                                      ),
                                      ..._subjects.map(
                                        (subj) => DropdownMenuItem<int?>(
                                          value: subj.id,
                                          child: Text(
                                            subj.displayName(isBn),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ),
                                    ],
                                    onChanged: (v) =>
                                        setState(() => _selectedSubjectId = v),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: DropdownButtonFormField<ExamTerm?>(
                                          initialValue: _selectedTerm,
                                          isExpanded: true,
                                          decoration: InputDecoration(
                                            labelText: isBn ? 'পর্ব' : 'Term',
                                          ),
                                          items: [
                                            DropdownMenuItem<ExamTerm?>(
                                              value: null,
                                              child: Text(
                                                isBn ? 'নেই' : 'None',
                                                style: const TextStyle(
                                                  color: AppTheme.textSecondary,
                                                ),
                                              ),
                                            ),
                                            ...ExamTerm.values.map(
                                              (t) => DropdownMenuItem<ExamTerm?>(
                                                value: t,
                                                child: Text(
                                                  AppStrings.termTitle(t, isBn),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ),
                                          ],
                                          onChanged: (v) =>
                                              setState(() => _selectedTerm = v),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: DropdownButtonFormField<ExamType?>(
                                          initialValue: _selectedExamType,
                                          isExpanded: true,
                                          decoration: InputDecoration(
                                            labelText: isBn ? 'পরীক্ষার ধরন' : 'Exam Type',
                                          ),
                                          items: [
                                            DropdownMenuItem<ExamType?>(
                                              value: null,
                                              child: Text(
                                                isBn ? 'নেই' : 'None',
                                                style: const TextStyle(
                                                  color: AppTheme.textSecondary,
                                                ),
                                              ),
                                            ),
                                            ...ExamType.values.map(
                                              (e) => DropdownMenuItem<ExamType?>(
                                                value: e,
                                                child: Text(
                                                  AppStrings.examShortLabel(e, isBn),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ),
                                          ],
                                          onChanged: (v) =>
                                              setState(() => _selectedExamType = v),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),

                            // Save CTA
                            ElevatedButton.icon(
                              onPressed: _saving ? null : _saveDocument,
                              icon: _saving
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(Icons.save_rounded),
                              label: Text(
                                _saving
                                    ? (isBn ? 'সংরক্ষিত হচ্ছে...' : 'Saving Scan...')
                                    : (isBn ? 'স্ক্যান সংরক্ষণ করুন' : 'Save Scanned Document'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}
