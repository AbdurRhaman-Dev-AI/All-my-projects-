import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/student_model.dart';
import '../../data/repositories/student_repository.dart';
import '../../providers/app_state_provider.dart';

class StudentFormScreen extends StatefulWidget {
  const StudentFormScreen({
    super.key,
    this.existing,
    this.defaultClass,
    this.defaultSection,
  });

  final StudentModel? existing;
  final String? defaultClass;
  final String? defaultSection;

  @override
  State<StudentFormScreen> createState() => _StudentFormScreenState();
}

class _StudentFormScreenState extends State<StudentFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _rollController = TextEditingController();
  final _studentIdController = TextEditingController();
  final _picker = ImagePicker();

  late String _className;
  late String _section;
  late int _academicYear;

  String? _photoPath;
  String? _pendingNewPhotoPath;
  bool _processingPhoto = false;
  bool _saving = false;
  bool _checkingRoll = false;
  bool _isRollDuplicate = false;
  Timer? _rollCheckDebounce;
  int _rollCheckToken = 0;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final appState = context.read<AppStateProvider>();
    final existing = widget.existing;
    if (existing != null) {
      _nameController.text = existing.name;
      _rollController.text = existing.rollNumber.toString();
      _studentIdController.text = existing.studentIdCode ?? '';
      _className = existing.className;
      _section = existing.section;
      _academicYear = existing.academicYear;
      _photoPath = existing.photoPath;
    } else {
      _className = widget.defaultClass ?? AppConstants.classes.first.value;
      _section = widget.defaultSection ?? AppConstants.sections.first.value;
      _academicYear = appState.activeYear;
    }
    _rollController.addListener(_scheduleRollCheck);
  }

  @override
  void dispose() {
    _rollCheckDebounce?.cancel();
    _rollController.removeListener(_scheduleRollCheck);
    _nameController.dispose();
    _rollController.dispose();
    _studentIdController.dispose();
    // Clean up unsaved temp copy if user backed out without saving.
    final pending = _pendingNewPhotoPath;
    if (pending != null && !_saving) {
      File(pending).exists().then((exists) {
        if (exists) File(pending).delete().catchError((_) => File(pending));
      });
    }
    super.dispose();
  }

  List<int> _availableYears() {
    final years = AppConstants.academicYears().toSet()..add(_academicYear);
    return years.toList()..sort();
  }

  void _scheduleRollCheck() {
    _rollCheckDebounce?.cancel();
    _rollCheckDebounce = Timer(const Duration(milliseconds: 220), _checkDuplicateRoll);
  }

  Future<void> _checkDuplicateRoll() async {
    final parsed = BengaliUtils.parseFlexibleInt(_rollController.text);
    final token = ++_rollCheckToken;
    if (parsed == null || parsed <= 0) {
      if (mounted) {
        setState(() {
          _checkingRoll = false;
          _isRollDuplicate = false;
        });
      }
      return;
    }
    if (mounted) {
      setState(() => _checkingRoll = true);
    }
    try {
      final taken = await StudentRepository.instance.isRollTaken(
        rollNumber: parsed,
        className: _className,
        section: _section,
        academicYear: _academicYear,
        excludeStudentId: widget.existing?.id,
      );
      if (!mounted || token != _rollCheckToken) return;
      setState(() {
        _isRollDuplicate = taken;
        _checkingRoll = false;
      });
    } catch (_) {
      if (!mounted || token != _rollCheckToken) return;
      setState(() => _checkingRoll = false);
    }
  }

  Future<void> _pickPhoto(ImageSource source, bool isBn) async {
    setState(() => _processingPhoto = true);
    try {
      final picked = await _picker.pickImage(source: source, imageQuality: 95);
      if (picked == null) {
        if (mounted) setState(() => _processingPhoto = false);
        return;
      }

      final bytes = await picked.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) {
        throw Exception(isBn ? 'ছবিটি পড়া যায়নি' : 'Could not decode image');
      }

      // Preserve camera EXIF orientation before resizing.
      final oriented = img.bakeOrientation(decoded);
      const maxDim = 600;
      img.Image resized = oriented;
      if (oriented.width > maxDim || oriented.height > maxDim) {
        if (oriented.width >= oriented.height) {
          resized = img.copyResize(oriented, width: maxDim);
        } else {
          resized = img.copyResize(oriented, height: maxDim);
        }
      }

      final jpgBytes = img.encodeJpg(resized, quality: 82);
      final docDir = await getApplicationDocumentsDirectory();
      final photosDir = Directory(p.join(docDir.path, 'student_photos'));
      if (!await photosDir.exists()) {
        await photosDir.create(recursive: true);
      }

      final fileName = 'student_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final savedFile = File(p.join(photosDir.path, fileName));
      await savedFile.writeAsBytes(jpgBytes, flush: true);

      // Remove previous unsaved picked photo if user picked twice before saving.
      if (_pendingNewPhotoPath != null && _pendingNewPhotoPath != savedFile.path) {
        final prev = File(_pendingNewPhotoPath!);
        if (await prev.exists()) {
          await prev.delete().catchError((_) => prev);
        }
      }

      if (!mounted) return;
      setState(() {
        _pendingNewPhotoPath = savedFile.path;
        _photoPath = savedFile.path;
        _processingPhoto = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _processingPhoto = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.danger,
          content: Text(
            isBn ? 'ছবি সংরক্ষণ করা যায়নি: $e' : 'Failed to process photo: $e',
          ),
        ),
      );
    }
  }

  void _removePhoto() {
    final pending = _pendingNewPhotoPath;
    if (pending != null) {
      File(pending).exists().then((exists) {
        if (exists) File(pending).delete().catchError((_) => File(pending));
      });
    }
    setState(() {
      _pendingNewPhotoPath = null;
      _photoPath = null;
    });
  }

  String _duplicateMessage(int roll, bool isBn) {
    final rollText = BengaliUtils.formatNumber(roll, isBn);
    return isBn
        ? 'এই শ্রেণি, শাখা ও শিক্ষাবর্ষে রোল $rollText ইতিমধ্যেই ব্যবহৃত হয়েছে।'
        : 'Roll $rollText is already taken in this class, section, and academic year.';
  }

  Future<void> _save(bool isBn) async {
    if (_saving || _processingPhoto) return;
    if (!_formKey.currentState!.validate()) return;

    final roll = BengaliUtils.parseFlexibleInt(_rollController.text);
    if (roll == null || roll <= 0) return;

    setState(() => _saving = true);
    try {
      // Authoritative check right before saving.
      final taken = await StudentRepository.instance.isRollTaken(
        rollNumber: roll,
        className: _className,
        section: _section,
        academicYear: _academicYear,
        excludeStudentId: widget.existing?.id,
      );
      if (taken) {
        if (!mounted) return;
        setState(() {
          _isRollDuplicate = true;
          _saving = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppTheme.danger,
            content: Text(_duplicateMessage(roll, isBn)),
          ),
        );
        return;
      }

      final idCode = _studentIdController.text.trim();
      final model = StudentModel(
        id: widget.existing?.id,
        name: _nameController.text.trim(),
        rollNumber: roll,
        className: _className,
        section: _section,
        academicYear: _academicYear,
        studentIdCode: idCode.isEmpty ? null : idCode,
        photoPath: _photoPath,
        createdAt: widget.existing?.createdAt ?? DateTime.now().toIso8601String(),
      );

      if (_isEditing) {
        await StudentRepository.instance.update(model);
        // Clean up replaced previous managed photo after successful update.
        final oldPath = widget.existing?.photoPath;
        if (oldPath != null && oldPath != _photoPath) {
          await _deleteManagedPhoto(oldPath);
        }
      } else {
        await StudentRepository.instance.insert(model);
      }

      // Mark pending photo as committed so dispose() does not delete it.
      _pendingNewPhotoPath = null;

      if (!mounted) return;
      context.read<AppStateProvider>().notifyDataChanged();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.t('saved_success', isBn))),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.danger,
          content: Text(
            isBn ? 'সংরক্ষণ ব্যর্থ হয়েছে: $e' : 'Failed to save student: $e',
          ),
        ),
      );
    }
  }

  Future<void> _deleteManagedPhoto(String photoPath) async {
    try {
      final docDir = await getApplicationDocumentsDirectory();
      final photosDir = p.normalize(p.join(docDir.path, 'student_photos'));
      final normalized = p.normalize(photoPath);
      if (p.isWithin(photosDir, normalized)) {
        final file = File(normalized);
        if (await file.exists()) await file.delete();
      }
    } catch (_) {
      // Ignore cleanup failures.
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBn = context.watch<AppStateProvider>().isBn;
    final years = _availableYears();
    final parsedRoll = BengaliUtils.parseFlexibleInt(_rollController.text);
    final hasPhoto =
        _photoPath != null && _photoPath!.isNotEmpty && File(_photoPath!).existsSync();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isEditing
              ? (isBn ? 'শিক্ষার্থী সম্পাদনা' : 'Edit Student')
              : (isBn ? 'নতুন শিক্ষার্থী যোগ' : 'Add Student'),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            // Photo card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        CircleAvatar(
                          radius: 48,
                          backgroundColor: AppTheme.primaryLight,
                          backgroundImage:
                              hasPhoto ? FileImage(File(_photoPath!)) : null,
                          child: hasPhoto
                              ? null
                              : const Icon(
                                  Icons.person_rounded,
                                  size: 48,
                                  color: AppTheme.primary,
                                ),
                        ),
                        if (_processingPhoto)
                          Container(
                            width: 96,
                            height: 96,
                            decoration: const BoxDecoration(
                              color: Colors.black38,
                              shape: BoxShape.circle,
                            ),
                            child: const Center(
                              child: CircularProgressIndicator(color: Colors.white),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      isBn ? 'শিক্ষার্থীর ছবি (ঐচ্ছিক)' : 'Student Photo (Optional)',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _processingPhoto
                              ? null
                              : () => _pickPhoto(ImageSource.camera, isBn),
                          icon: const Icon(Icons.camera_alt_outlined, size: 18),
                          label: Text(isBn ? 'ক্যামেরা' : 'Camera'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _processingPhoto
                              ? null
                              : () => _pickPhoto(ImageSource.gallery, isBn),
                          icon: const Icon(Icons.photo_library_outlined, size: 18),
                          label: Text(isBn ? 'গ্যালারি' : 'Gallery'),
                        ),
                        if (hasPhoto)
                          TextButton.icon(
                            onPressed: _processingPhoto ? null : _removePhoto,
                            style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
                            icon: const Icon(Icons.delete_outline_rounded, size: 18),
                            label: Text(isBn ? 'মুছুন' : 'Remove'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Student details card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _nameController,
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        labelText: '${isBn ? 'শিক্ষার্থীর নাম' : 'Student Name'} *',
                        hintText: isBn ? 'যেমন: তাসনিম জাহান' : 'e.g. Tasnim Jahan',
                        prefixIcon: const Icon(Icons.badge_outlined),
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) {
                          return isBn ? 'শিক্ষার্থীর নাম আবশ্যক' : 'Student name is required';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _rollController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: '${isBn ? 'রোল নম্বর' : 'Roll Number'} *',
                        hintText: isBn ? 'বাংলা বা ইংরেজি সংখ্যায় (১ / 1)' : 'e.g. 1 or ১',
                        prefixIcon: const Icon(Icons.format_list_numbered_rounded),
                        suffixIcon: _checkingRoll
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                ),
                              )
                            : _isRollDuplicate
                                ? const Icon(Icons.error_rounded, color: AppTheme.danger)
                                : (parsedRoll != null && parsedRoll > 0)
                                    ? const Icon(Icons.check_circle_rounded, color: AppTheme.success)
                                    : null,
                        errorText: _isRollDuplicate && parsedRoll != null
                            ? _duplicateMessage(parsedRoll, isBn)
                            : null,
                        errorMaxLines: 2,
                      ),
                      validator: (val) {
                        final roll = BengaliUtils.parseFlexibleInt(val ?? '');
                        if (roll == null || roll <= 0) {
                          return isBn
                              ? 'সঠিক রোল নম্বর লিখুন (১ বা ততোধিক)'
                              : 'Enter a valid positive roll number';
                        }
                        if (_isRollDuplicate) {
                          return _duplicateMessage(roll, isBn);
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _className,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: AppStrings.t('class', isBn),
                            ),
                            items: AppConstants.classes
                                .map(
                                  (c) => DropdownMenuItem(
                                    value: c.value,
                                    child: Text(c.label(isBn)),
                                  ),
                                )
                                .toList(),
                            onChanged: (val) {
                              if (val == null) return;
                              setState(() => _className = val);
                              _checkDuplicateRoll();
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _section,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: AppStrings.t('section', isBn),
                            ),
                            items: AppConstants.sections
                                .map(
                                  (s) => DropdownMenuItem(
                                    value: s.value,
                                    child: Text(s.label(isBn)),
                                  ),
                                )
                                .toList(),
                            onChanged: (val) {
                              if (val == null) return;
                              setState(() => _section = val);
                              _checkDuplicateRoll();
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<int>(
                      initialValue: _academicYear,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: AppStrings.t('year', isBn),
                        prefixIcon: const Icon(Icons.calendar_today_outlined),
                      ),
                      items: years
                          .map(
                            (y) => DropdownMenuItem(
                              value: y,
                              child: Text(BengaliUtils.formatNumber(y, isBn)),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val == null) return;
                        setState(() => _academicYear = val);
                        _checkDuplicateRoll();
                      },
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _studentIdController,
                      decoration: InputDecoration(
                        labelText: isBn
                            ? 'শিক্ষার্থী আইডি (ঐচ্ছিক)'
                            : 'Student ID (Optional)',
                        hintText: isBn ? 'যেমন: STU-2026-001' : 'e.g. STU-2026-001',
                        prefixIcon: const Icon(Icons.qr_code_rounded),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            SizedBox(
              height: 50,
              child: ElevatedButton.icon(
                onPressed: (_saving || _processingPhoto || _isRollDuplicate)
                    ? null
                    : () => _save(isBn),
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save_rounded),
                label: Text(AppStrings.t('save', isBn)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
