import 'dart:convert';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart' as xl;
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/constants/app_constants.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/student_model.dart';
import '../../data/repositories/student_repository.dart';
import '../../providers/app_state_provider.dart';

enum _ImportRowStatus {
  valid,
  duplicateInDb,
  duplicateInFile,
  invalid,
}

class _RawParsedRow {
  const _RawParsedRow({
    required this.rowNumber,
    required this.name,
    required this.rollRaw,
    required this.classRaw,
    required this.sectionRaw,
    required this.yearRaw,
    required this.studentIdRaw,
  });

  final int rowNumber;
  final String name;
  final String rollRaw;
  final String classRaw;
  final String sectionRaw;
  final String yearRaw;
  final String studentIdRaw;
}

class _EvaluatedRow {
  const _EvaluatedRow({
    required this.raw,
    required this.status,
    this.model,
    this.reasonBn,
    this.reasonEn,
  });

  final _RawParsedRow raw;
  final _ImportRowStatus status;
  final StudentModel? model;
  final String? reasonBn;
  final String? reasonEn;

  String reason(bool isBn) => isBn ? (reasonBn ?? '') : (reasonEn ?? '');
}

class _ColumnMap {
  const _ColumnMap({
    this.nameIdx,
    this.rollIdx,
    this.classIdx,
    this.sectionIdx,
    this.yearIdx,
    this.studentIdIdx,
    required this.hasHeaderRow,
  });

  final int? nameIdx;
  final int? rollIdx;
  final int? classIdx;
  final int? sectionIdx;
  final int? yearIdx;
  final int? studentIdIdx;
  final bool hasHeaderRow;
}

class StudentImportScreen extends StatefulWidget {
  const StudentImportScreen({super.key});

  @override
  State<StudentImportScreen> createState() => _StudentImportScreenState();
}

class _StudentImportScreenState extends State<StudentImportScreen> {
  late String _defaultClass;
  late String _defaultSection;
  late int _defaultYear;

  String? _fileName;
  String? _parseError;
  bool _loadingFile = false;
  bool _importing = false;
  bool _didImportAny = false;

  List<_RawParsedRow> _rawRows = const [];
  List<_EvaluatedRow> _evaluatedRows = const [];
  Set<String> _existingRollKeys = {};
  _ImportRowStatus? _statusFilter;

  @override
  void initState() {
    super.initState();
    final appState = context.read<AppStateProvider>();
    _defaultClass = AppConstants.classes.first.value;
    _defaultSection = AppConstants.sections.first.value;
    _defaultYear = appState.activeYear;
  }

  List<int> _availableYears() {
    final years = AppConstants.academicYears().toSet()..add(_defaultYear);
    return years.toList()..sort();
  }

  String _rollKey(String className, String section, int year, int roll) =>
      '$className|$section|$year|$roll';

  Future<void> _loadExistingRollKeys() async {
    final existing = await StudentRepository.instance.getStudents();
    _existingRollKeys = {
      for (final s in existing)
        _rollKey(s.className, s.section, s.academicYear, s.rollNumber),
    };
  }

  Future<void> _shareSampleCsv(bool isBn) async {
    try {
      final rows = <List<dynamic>>[
        ['name', 'roll', 'class', 'section', 'year', 'student_id'],
        ['তাসনিম জাহান', 1, _defaultClass, _defaultSection, _defaultYear, 'STU-001'],
        ['রাফি আহমেদ', 2, _defaultClass, _defaultSection, _defaultYear, 'STU-002'],
        ['নুসরাত ইসলাম', 3, _defaultClass, _defaultSection, _defaultYear, 'STU-003'],
      ];
      // Add UTF-8 BOM so Excel displays Bengali text cleanly.
      final codec = Csv(addBom: true);
      final csvText = codec.encode(rows);

      final tmpDir = await getTemporaryDirectory();
      final file = File(p.join(tmpDir.path, 'sample_students.csv'));
      await file.writeAsBytes(utf8.encode(csvText), flush: true);

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'text/csv')],
          subject: isBn
              ? 'শিক্ষার্থী আমদানির নমুনা CSV'
              : 'Sample Student Import CSV',
          text: isBn
              ? 'এই নমুনা CSV ফাইলটিতে আপনার শিক্ষার্থীদের তথ্য বসিয়ে আমদানি করুন।'
              : 'Fill in your student details using this sample CSV template and import it.',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.danger,
          content: Text(
            isBn ? 'নমুনা CSV শেয়ার করা যায়নি: $e' : 'Failed to share sample CSV: $e',
          ),
        ),
      );
    }
  }

  Future<void> _pickAndParseFile(bool isBn) async {
    setState(() {
      _loadingFile = true;
      _parseError = null;
    });

    try {
      final pickedFiles = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['csv', 'xlsx'],
      );
      if (pickedFiles.isEmpty) {
        if (mounted) setState(() => _loadingFile = false);
        return;
      }

      final file = pickedFiles.first;
      final bytes = await file.readAsBytes();
      final ext = (file.extension ?? p.extension(file.name).replaceFirst('.', ''))
          .toLowerCase();

      List<List<String>> table;
      if (ext == 'csv') {
        table = _parseCsvBytes(bytes);
      } else if (ext == 'xlsx') {
        table = _parseXlsxBytes(bytes);
      } else {
        throw Exception(
          isBn
              ? 'শুধুমাত্র .csv অথবা .xlsx ফাইল সমর্থিত।'
              : 'Only .csv or .xlsx files are supported.',
        );
      }

      // Remove completely empty rows.
      table = table
          .where((row) => row.any((cell) => cell.trim().isNotEmpty))
          .toList();

      if (table.isEmpty) {
        throw Exception(
          isBn ? 'ফাইলটিতে কোনো তথ্য পাওয়া যায়নি।' : 'The selected file is empty.',
        );
      }

      final colMap = _detectColumns(table.first);
      final dataStart = colMap.hasHeaderRow ? 1 : 0;

      if (colMap.nameIdx == null || colMap.rollIdx == null) {
        throw Exception(
          isBn
              ? 'কলাম শনাক্ত করা যায়নি। অনুগ্রহ করে "name/নাম" এবং "roll/রোল" কলাম নিশ্চিত করুন।'
              : 'Could not detect required columns. Please include "name" and "roll" headers.',
        );
      }

      final parsed = <_RawParsedRow>[];
      for (int i = dataStart; i < table.length; i++) {
        final row = table[i];
        String cellAt(int? idx) {
          if (idx == null || idx < 0 || idx >= row.length) return '';
          return row[idx].trim();
        }

        final name = cellAt(colMap.nameIdx);
        final roll = cellAt(colMap.rollIdx);
        final cls = cellAt(colMap.classIdx);
        final sec = cellAt(colMap.sectionIdx);
        final year = cellAt(colMap.yearIdx);
        final sid = cellAt(colMap.studentIdIdx);

        if (name.isEmpty && roll.isEmpty && cls.isEmpty && sec.isEmpty && sid.isEmpty) {
          continue;
        }
        parsed.add(
          _RawParsedRow(
            rowNumber: i + 1,
            name: name,
            rollRaw: roll,
            classRaw: cls,
            sectionRaw: sec,
            yearRaw: year,
            studentIdRaw: sid,
          ),
        );
      }

      if (parsed.isEmpty) {
        throw Exception(
          isBn
              ? 'হেডারের নিচে কোনো শিক্ষার্থীর সারি পাওয়া যায়নি।'
              : 'No student rows were found below the header row.',
        );
      }

      await _loadExistingRollKeys();

      if (!mounted) return;
      setState(() {
        _fileName = file.name;
        _rawRows = parsed;
        _statusFilter = null;
        _evaluatedRows = _evaluateRows(parsed);
        _loadingFile = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingFile = false;
        _parseError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  List<List<String>> _parseCsvBytes(List<int> bytes) {
    var text = utf8.decode(bytes, allowMalformed: true);
    if (text.startsWith('\uFEFF')) {
      text = text.substring(1);
    }
    final decoded = csv.decode(text);
    return decoded
        .map((row) => row.map((cell) => cell?.toString().trim() ?? '').toList())
        .toList();
  }

  List<List<String>> _parseXlsxBytes(List<int> bytes) {
    final workbook = xl.Excel.decodeBytes(bytes);
    for (final entry in workbook.tables.entries) {
      final sheet = entry.value;
      if (sheet.rows.isEmpty) continue;
      final out = sheet.rows
          .map((row) => row.map((cell) => _cellValueToString(cell?.value)).toList())
          .toList();
      if (out.any((r) => r.any((c) => c.trim().isNotEmpty))) {
        return out;
      }
    }
    return const [];
  }

  String _cellValueToString(xl.CellValue? value) {
    if (value == null) return '';
    return switch (value) {
      xl.TextCellValue(:final value) => value.toString().trim(),
      xl.IntCellValue(:final value) => value.toString(),
      xl.DoubleCellValue(:final value) =>
        (value - value.roundToDouble()).abs() < 0.0001
            ? value.round().toString()
            : value.toString(),
      xl.BoolCellValue(:final value) => value.toString(),
      xl.DateCellValue(:final year) => year.toString(),
      xl.DateTimeCellValue(:final year) => year.toString(),
      xl.TimeCellValue() => value.toString(),
      xl.FormulaCellValue(:final formula) => formula.trim(),
    };
  }

  _ColumnMap _detectColumns(List<String> firstRow) {
    String norm(String s) => s
        .replaceAll('\uFEFF', '')
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[\s_\-\.]+'), ' ');

    const nameAliases = {
      'name',
      'student name',
      'studentname',
      'full name',
      'নাম',
      'শিক্ষার্থীর নাম',
      'ছাত্রের নাম',
    };
    const rollAliases = {
      'roll',
      'roll number',
      'roll no',
      'rollnum',
      'রোল',
      'রোল নম্বর',
      'রোল নং',
    };
    const classAliases = {
      'class',
      'class name',
      'grade',
      'শ্রেণি',
      'শ্রেণী',
    };
    const sectionAliases = {
      'section',
      'sec',
      'শাখা',
    };
    const yearAliases = {
      'year',
      'academic year',
      'session',
      'শিক্ষাবর্ষ',
      'সাল',
      'বছর',
    };
    const idAliases = {
      'student id',
      'studentid',
      'id',
      'code',
      'student id code',
      'আইডি',
      'শিক্ষার্থী আইডি',
    };

    int? nameIdx;
    int? rollIdx;
    int? classIdx;
    int? sectionIdx;
    int? yearIdx;
    int? studentIdIdx;

    for (int i = 0; i < firstRow.length; i++) {
      final h = norm(firstRow[i]);
      if (h.isEmpty) continue;
      if (nameIdx == null && nameAliases.contains(h)) {
        nameIdx = i;
      } else if (rollIdx == null && rollAliases.contains(h)) {
        rollIdx = i;
      } else if (classIdx == null && classAliases.contains(h)) {
        classIdx = i;
      } else if (sectionIdx == null && sectionAliases.contains(h)) {
        sectionIdx = i;
      } else if (yearIdx == null && yearAliases.contains(h)) {
        yearIdx = i;
      } else if (studentIdIdx == null && idAliases.contains(h)) {
        studentIdIdx = i;
      }
    }

    if (nameIdx != null || rollIdx != null) {
      return _ColumnMap(
        nameIdx: nameIdx,
        rollIdx: rollIdx,
        classIdx: classIdx,
        sectionIdx: sectionIdx,
        yearIdx: yearIdx,
        studentIdIdx: studentIdIdx,
        hasHeaderRow: true,
      );
    }

    // Fallback for headerless files where col 0 is name and col 1 is a positive integer roll.
    if (firstRow.length >= 2) {
      final maybeRoll = BengaliUtils.parseFlexibleInt(firstRow[1]);
      if (firstRow[0].trim().isNotEmpty && maybeRoll != null && maybeRoll > 0) {
        return _ColumnMap(
          nameIdx: 0,
          rollIdx: 1,
          classIdx: firstRow.length > 2 ? 2 : null,
          sectionIdx: firstRow.length > 3 ? 3 : null,
          yearIdx: firstRow.length > 4 ? 4 : null,
          studentIdIdx: firstRow.length > 5 ? 5 : null,
          hasHeaderRow: false,
        );
      }
    }

    return const _ColumnMap(hasHeaderRow: false);
  }

  String _normalizeClass(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return _defaultClass;

    final lower = trimmed.toLowerCase();
    for (final c in AppConstants.classes) {
      if (c.value.toLowerCase() == lower ||
          c.labelEn.toLowerCase() == lower ||
          c.labelBn == trimmed) {
        return c.value;
      }
    }

    // Extract digits (supports "1", "১", "class 5", "5th", "৫ম শ্রেণি")
    final eng = BengaliUtils.toEnglishDigits(trimmed);
    final match = RegExp(r'\b(10|[1-9])\b').firstMatch(eng);
    if (match != null) {
      final n = int.tryParse(match.group(1)!);
      if (n != null && n >= 1 && n <= 10) {
        return 'Class $n';
      }
    }
    return trimmed;
  }

  String _normalizeSection(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return _defaultSection;

    final upper = trimmed.toUpperCase();
    for (final s in AppConstants.sections) {
      if (s.value.toUpperCase() == upper ||
          s.labelEn.toUpperCase() == upper ||
          s.labelBn == trimmed ||
          'SECTION ${s.value}' == upper) {
        return s.value;
      }
    }
    return upper;
  }

  List<_EvaluatedRow> _evaluateRows(List<_RawParsedRow> rows) {
    final seenInFile = <String>{};
    final nowIso = DateTime.now().toIso8601String();
    final evaluated = <_EvaluatedRow>[];

    for (final row in rows) {
      final name = row.name.trim();
      final roll = BengaliUtils.parseFlexibleInt(row.rollRaw);

      if (name.isEmpty) {
        evaluated.add(
          _EvaluatedRow(
            raw: row,
            status: _ImportRowStatus.invalid,
            reasonBn: 'নাম অনুপস্থিত',
            reasonEn: 'Missing name',
          ),
        );
        continue;
      }

      if (roll == null || roll <= 0) {
        evaluated.add(
          _EvaluatedRow(
            raw: row,
            status: _ImportRowStatus.invalid,
            reasonBn: 'সঠিক রোল নম্বর নেই',
            reasonEn: 'Missing or invalid roll number',
          ),
        );
        continue;
      }

      final className = _normalizeClass(row.classRaw);
      final section = _normalizeSection(row.sectionRaw);
      int year = _defaultYear;
      if (row.yearRaw.trim().isNotEmpty) {
        final parsedYear = BengaliUtils.parseFlexibleInt(row.yearRaw);
        if (parsedYear == null || parsedYear < 1990 || parsedYear > 2100) {
          evaluated.add(
            _EvaluatedRow(
              raw: row,
              status: _ImportRowStatus.invalid,
              reasonBn: 'সঠিক শিক্ষাবর্ষ নয়',
              reasonEn: 'Invalid academic year',
            ),
          );
          continue;
        }
        year = parsedYear;
      }

      final key = _rollKey(className, section, year, roll);
      if (_existingRollKeys.contains(key)) {
        evaluated.add(
          _EvaluatedRow(
            raw: row,
            status: _ImportRowStatus.duplicateInDb,
            reasonBn: 'ডাটাবেজে এই রোল ইতিমধ্যেই আছে',
            reasonEn: 'Duplicate roll already in database',
          ),
        );
        continue;
      }

      if (!seenInFile.add(key)) {
        evaluated.add(
          _EvaluatedRow(
            raw: row,
            status: _ImportRowStatus.duplicateInFile,
            reasonBn: 'ফাইলের ভেতরেই ডুপ্লিকেট রোল',
            reasonEn: 'Duplicate roll within file',
          ),
        );
        continue;
      }

      final sid = row.studentIdRaw.trim();
      evaluated.add(
        _EvaluatedRow(
          raw: row,
          status: _ImportRowStatus.valid,
          model: StudentModel(
            name: name,
            rollNumber: roll,
            className: className,
            section: section,
            academicYear: year,
            studentIdCode: sid.isEmpty ? null : sid,
            createdAt: nowIso,
          ),
          reasonBn: 'আমদানির জন্য প্রস্তুত',
          reasonEn: 'Ready to import',
        ),
      );
    }

    return evaluated;
  }

  void _reEvaluate() {
    if (_rawRows.isEmpty) return;
    setState(() {
      _evaluatedRows = _evaluateRows(_rawRows);
    });
  }

  Future<void> _importValid(bool isBn) async {
    final validModels = _evaluatedRows
        .where((e) => e.status == _ImportRowStatus.valid && e.model != null)
        .map((e) => e.model!)
        .toList();
    if (validModels.isEmpty || _importing) return;

    final duplicateCount = _evaluatedRows
        .where((e) =>
            e.status == _ImportRowStatus.duplicateInDb ||
            e.status == _ImportRowStatus.duplicateInFile)
        .length;
    final invalidCount =
        _evaluatedRows.where((e) => e.status == _ImportRowStatus.invalid).length;

    setState(() => _importing = true);
    try {
      final inserted =
          await StudentRepository.instance.bulkInsertIgnoreDuplicates(validModels);
      await _loadExistingRollKeys();
      if (!mounted) return;
      context.read<AppStateProvider>().notifyDataChanged();
      setState(() {
        _didImportAny = _didImportAny || inserted > 0;
        _evaluatedRows = _evaluateRows(_rawRows);
        _importing = false;
      });

      final insText = BengaliUtils.formatNumber(inserted, isBn);
      final dupText = BengaliUtils.formatNumber(
        duplicateCount + (validModels.length - inserted),
        isBn,
      );
      final invText = BengaliUtils.formatNumber(invalidCount, isBn);

      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.check_circle_rounded, color: AppTheme.success, size: 42),
          title: Text(isBn ? 'আমদানি সম্পন্ন হয়েছে' : 'Import Complete'),
          content: Text(
            isBn
                ? 'সফলভাবে আমদানি: $insText জন\nডুপ্লিকেট (বাদ দেওয়া হয়েছে): $dupText জন\nঅবৈধ সারি (বাদ দেওয়া হয়েছে): $invText টি'
                : 'Imported: $insText student(s)\nDuplicates skipped: $dupText\nInvalid rows skipped: $invText',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(isBn ? 'এখানে থাকুন' : 'Stay'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).pop(true);
              },
              child: Text(isBn ? 'তালিকায় ফিরুন' : 'Done'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _importing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.danger,
          content: Text(isBn ? 'আমদানি ব্যর্থ হয়েছে: $e' : 'Import failed: $e'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBn = context.watch<AppStateProvider>().isBn;
    final years = _availableYears();

    final validCount =
        _evaluatedRows.where((e) => e.status == _ImportRowStatus.valid).length;
    final dupCount = _evaluatedRows
        .where((e) =>
            e.status == _ImportRowStatus.duplicateInDb ||
            e.status == _ImportRowStatus.duplicateInFile)
        .length;
    final invalidCount =
        _evaluatedRows.where((e) => e.status == _ImportRowStatus.invalid).length;

    final filtered = _statusFilter == null
        ? _evaluatedRows
        : _evaluatedRows.where((e) {
            if (_statusFilter == _ImportRowStatus.duplicateInDb) {
              return e.status == _ImportRowStatus.duplicateInDb ||
                  e.status == _ImportRowStatus.duplicateInFile;
            }
            return e.status == _statusFilter;
          }).toList();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          Navigator.of(context).pop(_didImportAny);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(isBn ? 'Excel/CSV শিক্ষার্থী আমদানি' : 'Import Students'),
        ),
        bottomNavigationBar: _evaluatedRows.isEmpty
            ? null
            : SafeArea(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  decoration: const BoxDecoration(
                    color: AppTheme.cardColor,
                    border: Border(top: BorderSide(color: AppTheme.border)),
                  ),
                  child: SizedBox(
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: (validCount == 0 || _importing)
                          ? null
                          : () => _importValid(isBn),
                      icon: _importing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.playlist_add_check_rounded),
                      label: Text(
                        isBn
                            ? 'বৈধ শিক্ষার্থী আমদানি করুন (${BengaliUtils.formatNumber(validCount, true)})'
                            : 'Import Valid Students ($validCount)',
                      ),
                    ),
                  ),
                ),
              ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            // Default target selectors card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.tune_rounded, size: 18, color: AppTheme.primary),
                        const SizedBox(width: 8),
                        Text(
                          isBn
                              ? 'ডিফল্ট শ্রেণি, শাখা ও শিক্ষাবর্ষ'
                              : 'Default Target Class, Section & Year',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isBn
                          ? 'ফাইলে শ্রেণি, শাখা বা শিক্ষাবর্ষের কলাম ফাঁকা থাকলে নিচের মানগুলো ব্যবহৃত হবে।'
                          : 'Used when a CSV/Excel row omits class, section, or academic year.',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          flex: 4,
                          child: DropdownButtonFormField<String>(
                            initialValue: _defaultClass,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: AppStrings.t('class', isBn),
                              isDense: true,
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
                              setState(() => _defaultClass = val);
                              _reEvaluate();
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 3,
                          child: DropdownButtonFormField<String>(
                            initialValue: _defaultSection,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: AppStrings.t('section', isBn),
                              isDense: true,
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
                              setState(() => _defaultSection = val);
                              _reEvaluate();
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 3,
                          child: DropdownButtonFormField<int>(
                            initialValue: _defaultYear,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: AppStrings.t('year', isBn),
                              isDense: true,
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
                              setState(() => _defaultYear = val);
                              _reEvaluate();
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Actions card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ElevatedButton.icon(
                      onPressed: _loadingFile ? null : () => _pickAndParseFile(isBn),
                      icon: _loadingFile
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.folder_open_rounded),
                      label: Text(
                        isBn
                            ? 'Excel (.xlsx) বা CSV ফাইল নির্বাচন করুন'
                            : 'Select Excel (.xlsx) or CSV File',
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () => _shareSampleCsv(isBn),
                      icon: const Icon(Icons.download_rounded),
                      label: Text(
                        isBn
                            ? 'নমুনা CSV ডাউনলোড / শেয়ার করুন'
                            : 'Download / Share Sample CSV',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isBn
                          ? 'সমর্থিত কলাম: name/নাম, roll/রোল, class/শ্রেণি, section/শাখা, year/শিক্ষাবর্ষ, student_id'
                          : 'Supported headers: name, roll, class, section, year, student_id (Bengali headers supported too)',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            if (_parseError != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.dangerBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.danger.withValues(alpha: 0.3)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.error_outline_rounded, color: AppTheme.danger),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _parseError!,
                        style: const TextStyle(
                          color: AppTheme.danger,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (_evaluatedRows.isNotEmpty) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  const Icon(Icons.preview_rounded, size: 18, color: AppTheme.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _fileName == null
                          ? (isBn ? 'প্রিভিউ' : 'Preview')
                          : (isBn ? 'প্রিভিউ: $_fileName' : 'Preview: $_fileName'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _FilterChipPill(
                      label: isBn
                          ? 'সব (${BengaliUtils.formatNumber(_evaluatedRows.length, true)})'
                          : 'All (${_evaluatedRows.length})',
                      selected: _statusFilter == null,
                      color: AppTheme.primary,
                      onTap: () => setState(() => _statusFilter = null),
                    ),
                    const SizedBox(width: 8),
                    _FilterChipPill(
                      label: isBn
                          ? 'বৈধ (${BengaliUtils.formatNumber(validCount, true)})'
                          : 'Valid ($validCount)',
                      selected: _statusFilter == _ImportRowStatus.valid,
                      color: AppTheme.success,
                      onTap: () => setState(() => _statusFilter = _ImportRowStatus.valid),
                    ),
                    const SizedBox(width: 8),
                    _FilterChipPill(
                      label: isBn
                          ? 'ডুপ্লিকেট (${BengaliUtils.formatNumber(dupCount, true)})'
                          : 'Duplicate ($dupCount)',
                      selected: _statusFilter == _ImportRowStatus.duplicateInDb,
                      color: AppTheme.accent,
                      onTap: () => setState(
                        () => _statusFilter = _ImportRowStatus.duplicateInDb,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _FilterChipPill(
                      label: isBn
                          ? 'অবৈধ (${BengaliUtils.formatNumber(invalidCount, true)})'
                          : 'Invalid ($invalidCount)',
                      selected: _statusFilter == _ImportRowStatus.invalid,
                      color: AppTheme.danger,
                      onTap: () => setState(() => _statusFilter = _ImportRowStatus.invalid),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              ...filtered.map((item) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _ImportPreviewCard(item: item, isBn: isBn),
                  )),
            ],
          ],
        ),
      ),
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  const _FilterChipPill({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? color : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? color : AppTheme.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : AppTheme.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _ImportPreviewCard extends StatelessWidget {
  const _ImportPreviewCard({
    required this.item,
    required this.isBn,
  });

  final _EvaluatedRow item;
  final bool isBn;

  @override
  Widget build(BuildContext context) {
    final (Color color, Color bg, IconData icon, String badge) = switch (item.status) {
      _ImportRowStatus.valid => (
          AppTheme.success,
          AppTheme.successBg,
          Icons.check_circle_rounded,
          isBn ? 'বৈধ' : 'Valid',
        ),
      _ImportRowStatus.duplicateInDb || _ImportRowStatus.duplicateInFile => (
          const Color(0xFFB45309),
          AppTheme.accentLight,
          Icons.warning_amber_rounded,
          isBn ? 'বাদ (ডুপ্লিকেট)' : 'Duplicate',
        ),
      _ImportRowStatus.invalid => (
          AppTheme.danger,
          AppTheme.dangerBg,
          Icons.cancel_rounded,
          isBn ? 'বাদ (অবৈধ)' : 'Invalid',
        ),
    };

    final model = item.model;
    final rowLabel = BengaliUtils.formatNumber(item.raw.rowNumber, isBn);
    final subtitle = model != null
        ? '${AppStrings.t('roll', isBn)} ${BengaliUtils.formatNumber(model.rollNumber, isBn)} • '
            '${AppConstants.classLabel(model.className, isBn)} • '
            '${AppConstants.sectionLabel(model.section, isBn)} • '
            '${BengaliUtils.formatNumber(model.academicYear, isBn)}'
            '${model.studentIdCode != null ? ' • ID: ${model.studentIdCode}' : ''}'
        : '${AppStrings.t('roll', isBn)}: ${item.raw.rollRaw.isEmpty ? "—" : item.raw.rollRaw}';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.raw.name.isEmpty
                            ? (isBn ? '(নাম নেই)' : '(No Name)')
                            : item.raw.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        badge,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isBn
                      ? 'সারি $rowLabel — ${item.reason(true)}'
                      : 'Row $rowLabel — ${item.reason(false)}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
