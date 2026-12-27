import 'dart:io';

import '../../core/constants/app_constants.dart';
import '../database/database_helper.dart';
import '../models/scanned_document_model.dart';

class DocumentRepository {
  DocumentRepository._();
  static final DocumentRepository instance = DocumentRepository._();

  Future<List<ScannedDocumentModel>> getDocuments({
    int? studentId,
    int? subjectId,
    int? academicYear,
    ExamTerm? term,
    ExamType? examType,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final where = <String>[];
    final args = <Object?>[];

    if (studentId != null) {
      where.add('student_id = ?');
      args.add(studentId);
    }
    if (subjectId != null) {
      where.add('subject_id = ?');
      args.add(subjectId);
    }
    if (academicYear != null) {
      where.add('academic_year = ?');
      args.add(academicYear);
    }
    if (term != null) {
      where.add('term = ?');
      args.add(term.value);
    }
    if (examType != null) {
      where.add('exam_type = ?');
      args.add(examType.value);
    }

    final rows = await db.query(
      'scanned_documents',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'created_at DESC',
    );
    return rows.map(ScannedDocumentModel.fromMap).toList();
  }

  Future<int> insert(ScannedDocumentModel doc) async {
    final db = await DatabaseHelper.instance.database;
    return db.insert('scanned_documents', doc.toMap());
  }

  Future<void> delete(ScannedDocumentModel doc) async {
    final db = await DatabaseHelper.instance.database;
    if (doc.id != null) {
      await db.delete('scanned_documents', where: 'id = ?', whereArgs: [doc.id]);
    }
    try {
      final f = File(doc.filePath);
      if (f.existsSync()) f.deleteSync();
    } catch (_) {}
  }
}
