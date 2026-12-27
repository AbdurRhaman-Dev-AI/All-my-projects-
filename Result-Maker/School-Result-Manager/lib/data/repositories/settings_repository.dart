import 'package:sqflite_sqlcipher/sqflite.dart';

import '../database/database_helper.dart';
import '../models/school_profile.dart';

class SettingsRepository {
  SettingsRepository._();
  static final SettingsRepository instance = SettingsRepository._();

  Future<SchoolProfile> getSchoolProfile() async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query('school_profile', where: 'id = 1', limit: 1);
    if (rows.isEmpty) {
      return const SchoolProfile(
        nameBn: 'আদর্শ বিদ্যালয়',
        nameEn: 'Model School',
      );
    }
    return SchoolProfile.fromMap(rows.first);
  }

  Future<void> saveSchoolProfile(SchoolProfile profile) async {
    final db = await DatabaseHelper.instance.database;
    await db.insert(
      'school_profile',
      profile.copyWith(id: 1).toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<String?> getSetting(String key) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query('app_settings', where: 'key = ?', whereArgs: [key], limit: 1);
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> setSetting(String key, String value) async {
    final db = await DatabaseHelper.instance.database;
    await db.insert(
      'app_settings',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
