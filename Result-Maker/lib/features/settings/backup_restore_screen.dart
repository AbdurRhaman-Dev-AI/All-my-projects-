import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/services/backup_service.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/app_state_provider.dart';

class BackupRestoreScreen extends StatefulWidget {
  const BackupRestoreScreen({super.key});

  @override
  State<BackupRestoreScreen> createState() => _BackupRestoreScreenState();
}

class _BackupRestoreScreenState extends State<BackupRestoreScreen> {
  File? _latestBackup;
  List<File> _existingBackups = const [];
  bool _creating = false;
  bool _restoring = false;
  Map<String, int>? _lastRestoreSummary;

  @override
  void initState() {
    super.initState();
    _loadExistingBackups();
  }

  Future<void> _loadExistingBackups() async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      final backupDir = Directory(p.join(docs.path, 'backups'));
      if (!backupDir.existsSync()) {
        if (mounted) setState(() => _existingBackups = const []);
        return;
      }
      final files = backupDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.toLowerCase().endsWith('.srmbackup'))
          .toList()
        ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
      if (!mounted) return;
      setState(() {
        _existingBackups = files;
        _latestBackup ??= files.isNotEmpty ? files.first : null;
      });
    } catch (_) {}
  }

  Future<void> _createBackup() async {
    if (_creating || _restoring) return;
    final isBn = context.read<AppStateProvider>().isBn;
    setState(() => _creating = true);
    try {
      final file = await BackupService.createBackupFile();
      if (!mounted) return;
      setState(() => _latestBackup = file);
      await _loadExistingBackups();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isBn
                ? 'ব্যাকআপ ফাইল সফলভাবে তৈরি হয়েছে'
                : 'Verified backup file created',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.danger,
          content: Text(
            isBn ? 'ব্যাকআপ তৈরি ব্যর্থ হয়েছে: $e' : 'Backup failed: $e',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _shareBackup(File file) async {
    final isBn = context.read<AppStateProvider>().isBn;
    if (!file.existsSync()) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isBn ? 'ফাইলটি পাওয়া যায়নি' : 'Backup file not found',
          ),
        ),
      );
      return;
    }
    try {
      await BackupService.shareBackupFile(file);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.danger,
          content: Text(
            isBn ? 'শেয়ার করা যায়নি: $e' : 'Could not share backup: $e',
          ),
        ),
      );
    }
  }

  Future<void> _pickAndRestore() async {
    if (_creating || _restoring) return;
    final isBn = context.read<AppStateProvider>().isBn;

    File? tempFile;
    try {
      // FileType.any avoids Android SAF hiding custom .srmbackup MIME types
      final picked = await FilePicker.pickFile(
        type: FileType.any,
        dialogTitle: isBn
            ? '.srmbackup ফাইল নির্বাচন করুন'
            : 'Select .srmbackup file',
      );
      if (picked == null || !mounted) return;

      File targetFile;
      if (picked.path != null && File(picked.path!).existsSync()) {
        targetFile = File(picked.path!);
      } else {
        // Handle Android content:// URIs cleanly by copying to temp file
        final bytes = await picked.readAsBytes();
        final tmpDir = await getTemporaryDirectory();
        tempFile = File(
          p.join(
            tmpDir.path,
            'restore_${DateTime.now().millisecondsSinceEpoch}.srmbackup',
          ),
        );
        await tempFile.writeAsBytes(bytes, flush: true);
        targetFile = tempFile;
      }

      final fileSize = await targetFile.length();
      if (!mounted) return;

      final isSrmExt = picked.name.toLowerCase().endsWith('.srmbackup');
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            isBn ? 'ব্যাকআপ পুনরুদ্ধার নিশ্চিত করুন' : 'Confirm Restore',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isBn
                    ? 'এই ফাইল থেকে তথ্য পুনরুদ্ধার করলে বর্তমান সকল ডেটা প্রতিস্থাপিত হবে।'
                    : 'Restoring from this file will replace all current records in the local database.',
                style: const TextStyle(fontSize: 13.5),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      picked.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _formatSize(fileSize),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (!isSrmExt) ...[
                const SizedBox(height: 10),
                Text(
                  isBn
                      ? 'সতর্কতা: ফাইলের এক্সটেনশন .srmbackup নয়। চেকসাম যাচাই করা হবে।'
                      : 'Note: File extension is not .srmbackup. Format and checksum will still be verified.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(AppStrings.t('cancel', isBn)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accent),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(isBn ? 'পুনরুদ্ধার করুন' : 'Restore Now'),
            ),
          ],
        ),
      );

      if (confirmed != true || !mounted) return;

      setState(() => _restoring = true);
      final summary = await BackupService.restoreFromFile(targetFile);
      if (!mounted) return;
      await context.read<AppStateProvider>().reloadAll();
      if (!mounted) return;

      setState(() => _lastRestoreSummary = summary);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isBn
                ? 'তথ্য সফলভাবে পুনরুদ্ধার হয়েছে!'
                : 'Backup restored successfully!',
          ),
        ),
      );
    } on FormatException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.danger,
          content: Text(
            isBn
                ? 'ব্যাকআপ ফাইল সঠিক নয়: ${e.message}'
                : 'Invalid backup file: ${e.message}',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.danger,
          content: Text(
            isBn ? 'পুনরুদ্ধার ব্যর্থ হয়েছে: $e' : 'Restore failed: $e',
          ),
        ),
      );
    } finally {
      if (tempFile != null) {
        try {
          if (tempFile.existsSync()) tempFile.deleteSync();
        } catch (_) {}
      }
      if (mounted) setState(() => _restoring = false);
    }
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  String _formatModified(File file, bool isBn) {
    final dt = file.existsSync() ? file.lastModifiedSync() : null;
    if (dt == null) return '';
    final str = DateFormat('dd MMM yyyy, hh:mm a').format(dt);
    return isBn ? BengaliUtils.toBengaliDigits(str) : str;
  }

  @override
  Widget build(BuildContext context) {
    final isBn = context.watch<AppStateProvider>().isBn;

    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('backup', isBn)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          // Create Backup card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryLight,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.cloud_upload_outlined,
                          color: AppTheme.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isBn
                                  ? 'ব্যাকআপ তৈরি করুন'
                                  : 'Create Verified Backup',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              isBn
                                  ? 'SHA-256 চেকসামসহ .srmbackup ফাইল'
                                  : 'Creates an integrity-checked .srmbackup file',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    isBn
                        ? 'বিদ্যালয়ের প্রোফাইল, শিক্ষার্থী, বিষয়, সকল পরীক্ষার নম্বর, স্ক্যান তালিকা ও সেটিংস একটি অফলাইন ফাইলে সংরক্ষিত হবে।'
                        : 'Exports school profile, students, subjects, all exam marks, document records, and settings into a single offline file.',
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: (_creating || _restoring) ? null : _createBackup,
                    icon: _creating
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.backup_rounded),
                    label: Text(
                      _creating
                          ? (isBn ? 'তৈরি হচ্ছে...' : 'Creating Backup...')
                          : (isBn ? 'নতুন ব্যাকআপ তৈরি করুন' : 'Create Backup File'),
                    ),
                  ),
                  if (_latestBackup != null && _latestBackup!.existsSync()) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.successBg.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppTheme.success.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.check_circle_outline_rounded,
                                size: 18,
                                color: AppTheme.success,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  isBn
                                      ? 'সর্বশেষ ব্যাকআপ ফাইল'
                                      : 'Latest Backup',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.success,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              Text(
                                _formatSize(_latestBackup!.lengthSync()),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          SelectableText(
                            _latestBackup!.path,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: () => _shareBackup(_latestBackup!),
                              icon: const Icon(Icons.share_rounded, size: 18),
                              label: Text(
                                isBn ? 'ব্যাকআপ শেয়ার করুন' : 'Share Backup',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Restore Backup card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.accentLight,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.restore_rounded,
                          color: AppTheme.accent,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isBn
                                  ? 'ব্যাকআপ থেকে পুনরুদ্ধার'
                                  : 'Restore from Backup',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              isBn
                                  ? 'বর্তমান তথ্য প্রতিস্থাপিত হবে'
                                  : 'Replaces current database records',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.accentLight.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          size: 18,
                          color: AppTheme.accent,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            isBn
                                ? 'পুনরুদ্ধারের আগে চেকসাম যাচাই করা হয়। ভুল বা ক্ষতিগ্রস্ত ফাইল হলে কোনো তথ্য মুছবে না।'
                                : 'File integrity checksum is verified before restoring. Corrupted files are safely rejected.',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed:
                        (_creating || _restoring) ? null : _pickAndRestore,
                    icon: _restoring
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2.2),
                          )
                        : const Icon(Icons.folder_open_rounded),
                    label: Text(
                      _restoring
                          ? (isBn ? 'পুনরুদ্ধার হচ্ছে...' : 'Restoring...')
                          : (isBn
                              ? '.srmbackup ফাইল নির্বাচন করুন'
                              : 'Pick .srmbackup File'),
                    ),
                  ),
                  if (_lastRestoreSummary != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryLight,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isBn
                                ? 'পুনরুদ্ধারের সারসংক্ষেপ'
                                : 'Restore Summary',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primaryDark,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              _SummaryChip(
                                label: isBn ? 'শিক্ষার্থী' : 'Students',
                                value: BengaliUtils.formatNumber(
                                  _lastRestoreSummary!['students'] ?? 0,
                                  isBn,
                                ),
                              ),
                              const SizedBox(width: 8),
                              _SummaryChip(
                                label: isBn ? 'বিষয়' : 'Subjects',
                                value: BengaliUtils.formatNumber(
                                  _lastRestoreSummary!['subjects'] ?? 0,
                                  isBn,
                                ),
                              ),
                              const SizedBox(width: 8),
                              _SummaryChip(
                                label: isBn ? 'নম্বর' : 'Marks',
                                value: BengaliUtils.formatNumber(
                                  _lastRestoreSummary!['marks'] ?? 0,
                                  isBn,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          if (_existingBackups.isNotEmpty) ...[
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                isBn ? 'সংরক্ষিত ব্যাকআপ তালিকা' : 'Saved Local Backups',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textSecondary,
                ),
              ),
            ),
            Card(
              child: Column(
                children: [
                  for (int i = 0; i < _existingBackups.length; i++) ...[
                    if (i > 0)
                      const Divider(
                        height: 1,
                        indent: 56,
                        color: AppTheme.border,
                      ),
                    ListTile(
                      leading: const Icon(
                        Icons.insert_drive_file_outlined,
                        color: AppTheme.primary,
                      ),
                      title: Text(
                        p.basename(_existingBackups[i].path),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        '${_formatModified(_existingBackups[i], isBn)} • ${_formatSize(_existingBackups[i].lengthSync())}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.share_rounded, size: 20),
                        tooltip: isBn ? 'শেয়ার করুন' : 'Share',
                        onPressed: () => _shareBackup(_existingBackups[i]),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppTheme.primaryDark,
              ),
            ),
            Text(
              label,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
