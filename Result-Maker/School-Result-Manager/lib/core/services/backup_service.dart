import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/database/database_helper.dart';

class BackupService {
  BackupService._();

  static Future<File> createBackupFile() async {
    final db = await DatabaseHelper.instance.database;
    final data = <String, dynamic>{
      'format': 'school_result_manager_backup',
      'version': 1,
      'exported_at': DateTime.now().toIso8601String(),
      'school_profile': await db.query('school_profile'),
      'subjects': await db.query('subjects'),
      'students': await db.query('students'),
      'exam_marks': await db.query('exam_marks'),
      'scanned_documents': await db.query('scanned_documents'),
      'app_settings': await db.query('app_settings'),
    };
    final payload = jsonEncode(data);
    final checksum = sha256.convert(utf8.encode(payload)).toString();
    final envelope = jsonEncode({
      'checksum': checksum,
      'payload': payload,
    });

    final docs = await getApplicationDocumentsDirectory();
    final backupDir = Directory(p.join(docs.path, 'backups'));
    if (!backupDir.existsSync()) backupDir.createSync(recursive: true);
    final stamp = DateTime.now().toIso8601String().replaceAll(RegExp(r'[:.]'), '-');
    final file = File(p.join(backupDir.path, 'school_result_backup_$stamp.srmbackup'));
    await file.writeAsString(envelope);
    return file;
  }

  static Future<void> shareBackupFile(File file) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: 'School Result Manager Backup',
      ),
    );
  }

  static Future<Map<String, int>> restoreFromFile(File file) async {
    final raw = await file.readAsString();
    final envelope = jsonDecode(raw) as Map<String, dynamic>;
    final checksum = envelope['checksum'] as String?;
    final payload = envelope['payload'] as String?;
    if (checksum == null || payload == null) {
      throw const FormatException('Invalid backup file format.');
    }
    final computed = sha256.convert(utf8.encode(payload)).toString();
    if (computed != checksum) {
      throw const FormatException('Backup file integrity check failed (checksum mismatch).');
    }

    final data = jsonDecode(payload) as Map<String, dynamic>;
    if (data['format'] != 'school_result_manager_backup') {
      throw const FormatException('Unsupported backup format.');
    }

    final db = await DatabaseHelper.instance.database;
    int studentsCount = 0;
    int marksCount = 0;
    int subjectsCount = 0;

    await db.transaction((txn) async {
      await txn.delete('exam_marks');
      await txn.delete('scanned_documents');
      await txn.delete('students');
      await txn.delete('subjects');
      await txn.delete('school_profile');
      await txn.delete('app_settings');

      for (final row in (data['school_profile'] as List? ?? [])) {
        await txn.insert('school_profile', Map<String, Object?>.from(row as Map));
      }
      for (final row in (data['subjects'] as List? ?? [])) {
        await txn.insert('subjects', Map<String, Object?>.from(row as Map));
        subjectsCount++;
      }
      for (final row in (data['students'] as List? ?? [])) {
        await txn.insert('students', Map<String, Object?>.from(row as Map));
        studentsCount++;
      }
      for (final row in (data['exam_marks'] as List? ?? [])) {
        await txn.insert('exam_marks', Map<String, Object?>.from(row as Map));
        marksCount++;
      }
      for (final row in (data['scanned_documents'] as List? ?? [])) {
        await txn.insert('scanned_documents', Map<String, Object?>.from(row as Map));
      }
      for (final row in (data['app_settings'] as List? ?? [])) {
        await txn.insert('app_settings', Map<String, Object?>.from(row as Map));
      }
    });

    return {
      'students': studentsCount,
      'subjects': subjectsCount,
      'marks': marksCount,
    };
  }
}
