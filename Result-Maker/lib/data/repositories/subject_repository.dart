import '../database/database_helper.dart';
import '../models/subject_model.dart';

class SubjectRepository {
  SubjectRepository._();
  static final SubjectRepository instance = SubjectRepository._();

  Future<List<SubjectModel>> getSubjects({bool includeArchived = false}) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'subjects',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'is_archived ASC, sort_order ASC, id ASC',
    );
    return rows.map(SubjectModel.fromMap).toList();
  }

  Future<int> insert(SubjectModel subject) async {
    final db = await DatabaseHelper.instance.database;
    return db.insert('subjects', subject.toMap());
  }

  Future<int> update(SubjectModel subject) async {
    final db = await DatabaseHelper.instance.database;
    return db.update(
      'subjects',
      subject.toMap(),
      where: 'id = ?',
      whereArgs: [subject.id],
    );
  }

  Future<bool> hasExistingMarks(int subjectId) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'exam_marks',
      columns: ['id'],
      where: 'subject_id = ?',
      whereArgs: [subjectId],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// Soft-archives the subject if exam marks already reference it; otherwise deletes safely.
  Future<bool> archiveOrDelete(int subjectId) async {
    final db = await DatabaseHelper.instance.database;
    final used = await hasExistingMarks(subjectId);
    if (used) {
      await db.update('subjects', {'is_archived': 1}, where: 'id = ?', whereArgs: [subjectId]);
      return true; // archived
    }
    await db.delete('subjects', where: 'id = ?', whereArgs: [subjectId]);
    return false; // deleted
  }

  Future<void> restore(int subjectId) async {
    final db = await DatabaseHelper.instance.database;
    await db.update('subjects', {'is_archived': 0}, where: 'id = ?', whereArgs: [subjectId]);
  }
}
