import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart';

import '../../core/constants/app_constants.dart';
import '../../core/services/security_service.dart';

class DatabaseHelper {
  DatabaseHelper._();
  static final DatabaseHelper instance = DatabaseHelper._();

  static const _dbName = 'school_result_manager.db';
  static const _dbVersion = 1;

  Database? _database;

  Future<Database> get database async {
    if (_database != null && _database!.isOpen) return _database!;
    _database = await _open();
    return _database!;
  }

  Future<Database> _open() async {
    final dbDir = await getDatabasesPath();
    final dbPath = p.join(dbDir, _dbName);
    final key = await SecurityService.instance.getOrCreateDatabaseKey();

    return openDatabase(
      dbPath,
      password: key,
      version: _dbVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE school_profile (
            id INTEGER PRIMARY KEY CHECK (id = 1),
            name_bn TEXT NOT NULL,
            name_en TEXT NOT NULL,
            address TEXT NOT NULL DEFAULT '',
            eiin TEXT NOT NULL DEFAULT '',
            logo_path TEXT,
            class_teacher_label_bn TEXT NOT NULL DEFAULT 'শ্রেণি শিক্ষক',
            class_teacher_label_en TEXT NOT NULL DEFAULT 'Class Teacher',
            head_teacher_label_bn TEXT NOT NULL DEFAULT 'প্রধান শিক্ষক',
            head_teacher_label_en TEXT NOT NULL DEFAULT 'Head Teacher'
          )
        ''');

        await db.execute('''
          CREATE TABLE subjects (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name_bn TEXT NOT NULL,
            name_en TEXT NOT NULL,
            monthly_max REAL NOT NULL DEFAULT 20,
            term_max REAL NOT NULL DEFAULT 80,
            pass_percentage REAL NOT NULL DEFAULT 33,
            sort_order INTEGER NOT NULL DEFAULT 0,
            is_archived INTEGER NOT NULL DEFAULT 0
          )
        ''');

        await db.execute('''
          CREATE TABLE students (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            roll_number INTEGER NOT NULL,
            class_name TEXT NOT NULL,
            section TEXT NOT NULL,
            academic_year INTEGER NOT NULL,
            student_id_code TEXT,
            photo_path TEXT,
            created_at TEXT NOT NULL,
            UNIQUE(roll_number, class_name, section, academic_year)
          )
        ''');

        await db.execute('''
          CREATE TABLE exam_marks (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            student_id INTEGER NOT NULL,
            subject_id INTEGER NOT NULL,
            academic_year INTEGER NOT NULL,
            term INTEGER NOT NULL,
            exam_type TEXT NOT NULL,
            marks_obtained REAL,
            is_absent INTEGER NOT NULL DEFAULT 0,
            max_marks_snapshot REAL NOT NULL,
            subject_name_bn_snapshot TEXT NOT NULL,
            subject_name_en_snapshot TEXT NOT NULL,
            pass_percentage_snapshot REAL NOT NULL DEFAULT 33,
            updated_at TEXT NOT NULL,
            UNIQUE(student_id, subject_id, academic_year, term, exam_type),
            FOREIGN KEY (student_id) REFERENCES students(id) ON DELETE CASCADE,
            FOREIGN KEY (subject_id) REFERENCES subjects(id) ON DELETE RESTRICT
          )
        ''');

        await db.execute('''
          CREATE TABLE scanned_documents (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            student_id INTEGER,
            subject_id INTEGER,
            academic_year INTEGER NOT NULL,
            term INTEGER,
            exam_type TEXT,
            title TEXT NOT NULL,
            file_path TEXT NOT NULL,
            filter_mode TEXT NOT NULL DEFAULT 'original',
            created_at TEXT NOT NULL,
            FOREIGN KEY (student_id) REFERENCES students(id) ON DELETE SET NULL,
            FOREIGN KEY (subject_id) REFERENCES subjects(id) ON DELETE SET NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE app_settings (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
          )
        ''');

        await db.execute(
          'CREATE INDEX idx_students_class_sec_year ON students(class_name, section, academic_year)',
        );
        await db.execute(
          'CREATE INDEX idx_marks_lookup ON exam_marks(academic_year, term, exam_type, subject_id)',
        );
        await db.execute(
          'CREATE INDEX idx_marks_student ON exam_marks(student_id, academic_year)',
        );

        await db.insert('school_profile', {
          'id': 1,
          'name_bn': 'আদর্শ বিদ্যালয়',
          'name_en': 'Model School',
          'address': 'বাংলাদেশ',
          'eiin': '',
          'class_teacher_label_bn': 'শ্রেণি শিক্ষক',
          'class_teacher_label_en': 'Class Teacher',
          'head_teacher_label_bn': 'প্রধান শিক্ষক',
          'head_teacher_label_en': 'Head Teacher',
        });

        for (final s in AppConstants.defaultSubjects) {
          await db.insert('subjects', {
            'name_bn': s.nameBn,
            'name_en': s.nameEn,
            'monthly_max': s.monthlyMax,
            'term_max': s.termMax,
            'pass_percentage': s.passPercentage,
            'sort_order': s.sortOrder,
            'is_archived': 0,
          });
        }

        await db.insert('app_settings', {'key': 'language', 'value': 'bn'});
        await db.insert('app_settings', {
          'key': 'active_year',
          'value': DateTime.now().year.toString(),
        });
        await db.insert('app_settings', {'key': 'onboarding_done', 'value': 'false'});
      },
    );
  }
}
