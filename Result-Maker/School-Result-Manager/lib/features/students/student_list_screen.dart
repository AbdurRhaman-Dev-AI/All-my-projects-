import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/student_model.dart';
import '../../data/repositories/student_repository.dart';
import '../../providers/app_state_provider.dart';
import 'student_form_screen.dart';
import 'student_import_screen.dart';

class StudentListScreen extends StatefulWidget {
  const StudentListScreen({super.key});

  @override
  State<StudentListScreen> createState() => _StudentListScreenState();
}

class _StudentListScreenState extends State<StudentListScreen> {
  final TextEditingController _searchController = TextEditingController();

  String? _selectedClass;
  String? _selectedSection;
  int? _selectedYear;
  int _lastDataRevision = -1;

  bool _loading = true;
  String? _error;
  List<StudentModel> _students = const [];

  @override
  void initState() {
    super.initState();
    final appState = context.read<AppStateProvider>();
    _selectedYear = appState.activeYear;
    _lastDataRevision = appState.dataRevision;
    _loadStudents();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final appState = context.read<AppStateProvider>();
    if (_lastDataRevision != appState.dataRevision) {
      _lastDataRevision = appState.dataRevision;
      Future.microtask(_loadStudents);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<int> _availableYears(int activeYear) {
    final years = AppConstants.academicYears().toSet()..add(activeYear);
    if (_selectedYear != null) years.add(_selectedYear!);
    final list = years.toList()..sort();
    return list;
  }

  bool get _hasActiveFilters {
    final activeYear = context.read<AppStateProvider>().activeYear;
    return _searchController.text.trim().isNotEmpty ||
        _selectedClass != null ||
        _selectedSection != null ||
        _selectedYear != activeYear;
  }

  Future<void> _loadStudents() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rawQuery = _searchController.text.trim();
      final normalizedQuery =
          rawQuery.isEmpty ? null : BengaliUtils.toEnglishDigits(rawQuery);
      final items = await StudentRepository.instance.getStudents(
        className: _selectedClass,
        section: _selectedSection,
        academicYear: _selectedYear,
        query: normalizedQuery,
      );
      // Keep roll-sorted order (within same class/section, numeric roll ASC)
      items.sort((a, b) {
        final classCmp = _classIndex(a.className).compareTo(_classIndex(b.className));
        if (classCmp != 0) return classCmp;
        final secCmp = a.section.compareTo(b.section);
        if (secCmp != 0) return secCmp;
        return a.rollNumber.compareTo(b.rollNumber);
      });
      if (!mounted) return;
      setState(() {
        _students = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  int _classIndex(String className) {
    final idx = AppConstants.classes.indexWhere((c) => c.value == className);
    return idx == -1 ? 999 : idx;
  }

  void _resetFilters() {
    final activeYear = context.read<AppStateProvider>().activeYear;
    _searchController.clear();
    setState(() {
      _selectedClass = null;
      _selectedSection = null;
      _selectedYear = activeYear;
    });
    _loadStudents();
  }

  Future<void> _openAddForm() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => StudentFormScreen(
          defaultClass: _selectedClass,
          defaultSection: _selectedSection,
        ),
      ),
    );
    if (saved == true && mounted) {
      context.read<AppStateProvider>().notifyDataChanged();
      await _loadStudents();
    }
  }

  Future<void> _openEditForm(StudentModel student) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => StudentFormScreen(existing: student),
      ),
    );
    if (saved == true && mounted) {
      context.read<AppStateProvider>().notifyDataChanged();
      await _loadStudents();
    }
  }

  Future<void> _openImportScreen() async {
    final imported = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => const StudentImportScreen(),
      ),
    );
    if (imported == true && mounted) {
      context.read<AppStateProvider>().notifyDataChanged();
    }
    if (mounted) {
      await _loadStudents();
    }
  }

  Future<void> _confirmAndDelete(StudentModel student, bool isBn) async {
    final id = student.id;
    if (id == null) return;

    final rollText = BengaliUtils.formatNumber(student.rollNumber, isBn);
    final classText = AppConstants.classLabel(student.className, isBn);
    final sectionText = AppConstants.sectionLabel(student.section, isBn);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppStrings.t('delete', isBn)),
        content: Text(
          isBn
              ? '${student.name} (${AppStrings.t('roll', isBn)} $rollText, $classText • $sectionText)-কে মুছে ফেলতে চান? এই শিক্ষার্থীর সংরক্ষিত ফলাফলও প্রভাবিত হতে পারে।'
              : 'Are you sure you want to delete ${student.name} (Roll $rollText, $classText • $sectionText)? Saved exam records for this student may also be affected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(AppStrings.t('cancel', isBn)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(AppStrings.t('delete', isBn)),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await StudentRepository.instance.delete(id);
      await _deleteLocalPhotoIfManaged(student.photoPath);
      if (!mounted) return;
      context.read<AppStateProvider>().notifyDataChanged();
      await _loadStudents();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isBn
                ? '${student.name} মুছে ফেলা হয়েছে'
                : '${student.name} deleted successfully',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.danger,
          content: Text(
            isBn ? 'মুছে ফেলতে ব্যর্থ হয়েছে: $e' : 'Failed to delete: $e',
          ),
        ),
      );
    }
  }

  Future<void> _deleteLocalPhotoIfManaged(String? photoPath) async {
    if (photoPath == null || photoPath.trim().isEmpty) return;
    try {
      final docDir = await getApplicationDocumentsDirectory();
      final photosDir = p.normalize(p.join(docDir.path, 'student_photos'));
      final normalized = p.normalize(photoPath);
      if (p.isWithin(photosDir, normalized)) {
        final file = File(normalized);
        if (await file.exists()) {
          await file.delete();
        }
      }
    } catch (_) {
      // Best-effort cleanup only.
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppStateProvider>();
    final isBn = appState.isBn;
    final years = _availableYears(appState.activeYear);

    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('students', isBn)),
        actions: [
          IconButton(
            tooltip: isBn ? 'Excel/CSV আমদানি' : 'Import Excel/CSV',
            onPressed: _openImportScreen,
            icon: const Icon(Icons.upload_file_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAddForm,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: Text(isBn ? 'শিক্ষার্থী যোগ' : 'Add Student'),
      ),
      body: Column(
        children: [
          _buildSearchAndFilters(isBn, years),
          _buildCountStrip(isBn),
          Expanded(
            child: _buildBody(isBn),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchAndFilters(bool isBn, List<int> years) {
    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.cardColor,
        border: Border(bottom: BorderSide(color: AppTheme.border)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        children: [
          TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onChanged: (_) {
              setState(() {});
              _loadStudents();
            },
            decoration: InputDecoration(
              hintText: isBn
                  ? 'নাম, রোল (১/1) বা আইডি দিয়ে খুঁজুন...'
                  : 'Search name, roll, or student ID...',
              prefixIcon: const Icon(Icons.search_rounded, color: AppTheme.textSecondary),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        _searchController.clear();
                        setState(() {});
                        _loadStudents();
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                flex: 4,
                child: _CompactDropdown<String?>(
                  label: AppStrings.t('class', isBn),
                  value: _selectedClass,
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(isBn ? 'সকল শ্রেণি' : 'All Classes'),
                    ),
                    ...AppConstants.classes.map(
                      (c) => DropdownMenuItem<String?>(
                        value: c.value,
                        child: Text(c.label(isBn)),
                      ),
                    ),
                  ],
                  onChanged: (val) {
                    setState(() => _selectedClass = val);
                    _loadStudents();
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 3,
                child: _CompactDropdown<String?>(
                  label: AppStrings.t('section', isBn),
                  value: _selectedSection,
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(isBn ? 'সকল শাখা' : 'All Sec'),
                    ),
                    ...AppConstants.sections.map(
                      (s) => DropdownMenuItem<String?>(
                        value: s.value,
                        child: Text(s.label(isBn)),
                      ),
                    ),
                  ],
                  onChanged: (val) {
                    setState(() => _selectedSection = val);
                    _loadStudents();
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 3,
                child: _CompactDropdown<int?>(
                  label: AppStrings.t('year', isBn),
                  value: _selectedYear,
                  items: years
                      .map(
                        (y) => DropdownMenuItem<int?>(
                          value: y,
                          child: Text(BengaliUtils.formatNumber(y, isBn)),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    setState(() => _selectedYear = val);
                    _loadStudents();
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCountStrip(bool isBn) {
    final countText = BengaliUtils.formatNumber(_students.length, isBn);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      color: AppTheme.primaryLight.withValues(alpha: 0.55),
      child: Row(
        children: [
          const Icon(Icons.groups_rounded, size: 18, color: AppTheme.primaryDark),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isBn ? 'মোট শিক্ষার্থী: $countText জন' : 'Total Students: $countText',
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.primaryDark,
              ),
            ),
          ),
          if (_hasActiveFilters)
            TextButton.icon(
              onPressed: _resetFilters,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                foregroundColor: AppTheme.primaryDark,
              ),
              icon: const Icon(Icons.filter_alt_off_rounded, size: 16),
              label: Text(
                isBn ? 'ফিল্টার রিসেট' : 'Reset',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBody(bool isBn) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded, size: 48, color: AppTheme.danger),
              const SizedBox(height: 12),
              Text(
                isBn ? 'তথ্য লোড করা যায়নি' : 'Failed to load students',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _loadStudents,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(isBn ? 'আবার চেষ্টা করুন' : 'Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_students.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: AppTheme.primaryLight,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: const Icon(Icons.school_outlined, size: 38, color: AppTheme.primary),
              ),
              const SizedBox(height: 16),
              Text(
                AppStrings.t('no_students', isBn),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                isBn
                    ? 'নতুন শিক্ষার্থী যোগ করুন অথবা Excel/CSV ফাইল থেকে একসাথে আমদানি করুন।'
                    : 'Add a student manually or bulk import from an Excel/CSV file.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13.5),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  ElevatedButton.icon(
                    onPressed: _openAddForm,
                    icon: const Icon(Icons.person_add_alt_1_rounded),
                    label: Text(isBn ? 'শিক্ষার্থী যোগ করুন' : 'Add Student'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _openImportScreen,
                    icon: const Icon(Icons.upload_file_rounded),
                    label: Text(isBn ? 'Excel/CSV আমদানি' : 'Import CSV/Excel'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadStudents,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        itemCount: _students.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final student = _students[index];
          return _StudentCard(
            student: student,
            isBn: isBn,
            onEdit: () => _openEditForm(student),
            onDelete: () => _confirmAndDelete(student, isBn),
          );
        },
      ),
    );
  }
}

class _CompactDropdown<T> extends StatelessWidget {
  const _CompactDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<T>(
      initialValue: value,
      isExpanded: true,
      items: items,
      onChanged: onChanged,
      style: const TextStyle(
        fontFamily: AppConstants.fontFamily,
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: AppTheme.textPrimary,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(fontSize: 12),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      ),
    );
  }
}

class _StudentCard extends StatelessWidget {
  const _StudentCard({
    required this.student,
    required this.isBn,
    required this.onEdit,
    required this.onDelete,
  });

  final StudentModel student;
  final bool isBn;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final rollText = BengaliUtils.formatNumber(student.rollNumber, isBn);
    final classText = AppConstants.classLabel(student.className, isBn);
    final sectionText = AppConstants.sectionLabel(student.section, isBn);
    final hasPhoto = student.photoPath != null &&
        student.photoPath!.isNotEmpty &&
        File(student.photoPath!).existsSync();
    final initial = student.name.trim().isNotEmpty
        ? student.name.trim().characters.first.toUpperCase()
        : '?';

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: AppTheme.primaryLight,
                backgroundImage: hasPhoto ? FileImage(File(student.photoPath!)) : null,
                child: hasPhoto
                    ? null
                    : Text(
                        initial,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primaryDark,
                        ),
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      student.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _Badge(
                          text: '${AppStrings.t('roll', isBn)} $rollText',
                          bg: AppTheme.primaryLight,
                          fg: AppTheme.primaryDark,
                        ),
                        _Badge(
                          text: '$classText • $sectionText',
                          bg: const Color(0xFFF1F5F9),
                          fg: AppTheme.textSecondary,
                        ),
                        if (student.studentIdCode != null &&
                            student.studentIdCode!.trim().isNotEmpty)
                          _Badge(
                            text: 'ID: ${student.studentIdCode!.trim()}',
                            bg: AppTheme.accentLight,
                            fg: const Color(0xFF92400E),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: AppStrings.t('edit', isBn),
                    onPressed: onEdit,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.edit_outlined, size: 20, color: AppTheme.primary),
                  ),
                  IconButton(
                    tooltip: AppStrings.t('delete', isBn),
                    onPressed: onDelete,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.delete_outline_rounded, size: 20, color: AppTheme.danger),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.text,
    required this.bg,
    required this.fg,
  });

  final String text;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}
