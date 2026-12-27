import 'package:sqflite_sqlcipher/sqflite.dart';

import '../database/database_helper.dart';
import '../models/student_model.dart';

class StudentRepository {
  StudentRepository._();
  static final StudentRepository instance = StudentRepository._();

  Future<List<StudentModel>> getStudents({
    String? className,
    String? section,
    int? academicYear,
    String? query,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final where = <String>[];
    final args = <Object?>[];

    if (className != null && className.isNotEmpty) {
      where.add('class_name = ?');
      args.add(className);
    }
    if (section != null && section.isNotEmpty) {
      where.add('section = ?');
      args.add(section);
    }
    if (academicYear != null) {
      where.add('academic_year = ?');
      args.add(academicYear);
    }
    if (query != null && query.trim().isNotEmpty) {
      final q = '%${query.trim()}%';
      where.add('(name LIKE ? OR CAST(roll_number AS TEXT) LIKE ? OR COALESCE(student_id_code, "") LIKE ?)');
      args.addAll([q, q, q]);
    }

    final rows = await db.query(
      'students',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'academic_year DESC, class_name ASC, section ASC, roll_number ASC',
    );
    return rows.map(StudentModel.fromMap).toList();
  }

  Future<StudentModel?> getById(int id) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query('students', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    return StudentModel.fromMap(rows.first);
  }

  Future<bool> isRollTaken({
    required int rollNumber,
    required String className,
    required String section,
    required int academicYear,
    int? excludeStudentId,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final where = excludeStudentId == null
        ? 'roll_number = ? AND class_name = ? AND section = ? AND academic_year = ?'
        : 'roll_number = ? AND class_name = ? AND section = ? AND academic_year = ? AND id != ?';
    final args = excludeStudentId == null
        ? [rollNumber, className, section, academicYear]
        : [rollNumber, className, section, academicYear, excludeStudentId];
    final rows = await db.query('students', columns: ['id'], where: where, whereArgs: args, limit: 1);
    return rows.isNotEmpty;
  }

  Future<int> insert(StudentModel student) async {
    final db = await DatabaseHelper.instance.database;
    return db.insert('students', student.toMap(), conflictAlgorithm: ConflictAlgorithm.abort);
  }

  Future<int> update(StudentModel student) async {
    final db = await DatabaseHelper.instance.database;
    return db.update(
      'students',
      student.toMap(),
      where: 'id = ?',
      whereArgs: [student.id],
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
  }

  Future<int> delete(int id) async {
    final db = await DatabaseHelper.instance.database;
    return db.delete('students', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> bulkInsertIgnoreDuplicates(List<StudentModel> students) async {
    final db = await DatabaseHelper.instance.database;
    int inserted = 0;
    await db.transaction((txn) async {
      for (final s in students) {
        final id = await txn.insert(
          'students',
          s.toMap(),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        if (id > 0) inserted++;
      }
    });
    return inserted;
  }

  Future<int> countAll({int? academicYear}) async {
    final db = await DatabaseHelper.instance.database;
    final rows = academicYear == null
        ? await db.rawQuery('SELECT COUNT(*) AS c FROM students')
        : await db.rawQuery(
            'SELECT COUNT(*) AS c FROM students WHERE academic_year = ?',
            [academicYear],
          );
    return (rows.first['c'] as int?) ?? 0;
  }
}
