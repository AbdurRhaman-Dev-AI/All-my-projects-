import 'package:sqflite_sqlcipher/sqflite.dart';

import '../../core/constants/app_constants.dart';
import '../database/database_helper.dart';
import '../models/exam_mark_model.dart';

class MarkRepository {
  MarkRepository._();
  static final MarkRepository instance = MarkRepository._();

  Future<List<ExamMarkModel>> getMarksForExam({
    required int academicYear,
    required ExamTerm term,
    required ExamType examType,
    required int subjectId,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'exam_marks',
      where: 'academic_year = ? AND term = ? AND exam_type = ? AND subject_id = ?',
      whereArgs: [academicYear, term.value, examType.value, subjectId],
    );
    return rows.map(ExamMarkModel.fromMap).toList();
  }

  Future<List<ExamMarkModel>> getMarksForClassYear({
    required String className,
    required String section,
    required int academicYear,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.rawQuery('''
      SELECT m.* FROM exam_marks m
      INNER JOIN students s ON s.id = m.student_id
      WHERE s.class_name = ? AND s.section = ? AND m.academic_year = ?
    ''', [className, section, academicYear]);
    return rows.map(ExamMarkModel.fromMap).toList();
  }

  Future<List<ExamMarkModel>> getMarksForStudent({
    required int studentId,
    required int academicYear,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'exam_marks',
      where: 'student_id = ? AND academic_year = ?',
      whereArgs: [studentId, academicYear],
    );
    return rows.map(ExamMarkModel.fromMap).toList();
  }

  Future<void> upsertMarksBatch(List<ExamMarkModel> marks) async {
    if (marks.isEmpty) return;
    final db = await DatabaseHelper.instance.database;
    await db.transaction((txn) async {
      for (final mark in marks) {
        final existing = await txn.query(
          'exam_marks',
          columns: ['id'],
          where: 'student_id = ? AND subject_id = ? AND academic_year = ? AND term = ? AND exam_type = ?',
          whereArgs: [
            mark.studentId,
            mark.subjectId,
            mark.academicYear,
            mark.term.value,
            mark.examType.value,
          ],
          limit: 1,
        );
        final map = mark.toMap()..remove('id');
        if (existing.isEmpty) {
          await txn.insert('exam_marks', map, conflictAlgorithm: ConflictAlgorithm.replace);
        } else {
          await txn.update(
            'exam_marks',
            map,
            where: 'id = ?',
            whereArgs: [existing.first['id']],
          );
        }
      }
    });
  }

  Future<void> deleteMark({
    required int studentId,
    required int subjectId,
    required int academicYear,
    required ExamTerm term,
    required ExamType examType,
  }) async {
    final db = await DatabaseHelper.instance.database;
    await db.delete(
      'exam_marks',
      where: 'student_id = ? AND subject_id = ? AND academic_year = ? AND term = ? AND exam_type = ?',
      whereArgs: [studentId, subjectId, academicYear, term.value, examType.value],
    );
  }
}
