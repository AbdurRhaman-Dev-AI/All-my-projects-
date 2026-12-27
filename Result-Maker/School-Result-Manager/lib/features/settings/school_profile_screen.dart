import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/app_state_provider.dart';

class SchoolProfileScreen extends StatefulWidget {
  const SchoolProfileScreen({super.key});

  @override
  State<SchoolProfileScreen> createState() => _SchoolProfileScreenState();
}

class _SchoolProfileScreenState extends State<SchoolProfileScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameBnCtrl;
  late final TextEditingController _nameEnCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _eiinCtrl;
  late final TextEditingController _classTeacherBnCtrl;
  late final TextEditingController _classTeacherEnCtrl;
  late final TextEditingController _headTeacherBnCtrl;
  late final TextEditingController _headTeacherEnCtrl;

  String? _logoPath;
  bool _saving = false;
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    final profile = context.read<AppStateProvider>().schoolProfile;
    _nameBnCtrl = TextEditingController(text: profile.nameBn);
    _nameEnCtrl = TextEditingController(text: profile.nameEn);
    _addressCtrl = TextEditingController(text: profile.address);
    _eiinCtrl = TextEditingController(text: profile.eiin);
    _classTeacherBnCtrl = TextEditingController(text: profile.classTeacherLabelBn);
    _classTeacherEnCtrl = TextEditingController(text: profile.classTeacherLabelEn);
    _headTeacherBnCtrl = TextEditingController(text: profile.headTeacherLabelBn);
    _headTeacherEnCtrl = TextEditingController(text: profile.headTeacherLabelEn);
    _logoPath = profile.logoPath;
  }

  @override
  void dispose() {
    _nameBnCtrl.dispose();
    _nameEnCtrl.dispose();
    _addressCtrl.dispose();
    _eiinCtrl.dispose();
    _classTeacherBnCtrl.dispose();
    _classTeacherEnCtrl.dispose();
    _headTeacherBnCtrl.dispose();
    _headTeacherEnCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickLogo() async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 600,
        imageQuality: 86,
      );
      if (picked == null) return;

      final docsDir = await getApplicationDocumentsDirectory();
      final logoDir = Directory(p.join(docsDir.path, 'school_logo'));
      if (!logoDir.existsSync()) {
        logoDir.createSync(recursive: true);
      }

      final ext = p.extension(picked.path).isNotEmpty
          ? p.extension(picked.path)
          : '.png';
      final destPath = p.join(
        logoDir.path,
        'logo_${DateTime.now().millisecondsSinceEpoch}$ext',
      );
      await File(picked.path).copy(destPath);

      if (mounted) {
        setState(() => _logoPath = destPath);
      }
    } catch (_) {
      if (!mounted) return;
      final isBn = context.read<AppStateProvider>().isBn;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isBn ? 'লোগো নির্বাচন করা যায়নি' : 'Could not select logo image',
          ),
        ),
      );
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);

    final appState = context.read<AppStateProvider>();
    final isBn = appState.isBn;
    final oldLogo = appState.schoolProfile.logoPath;

    final updated = appState.schoolProfile.copyWith(
      nameBn: _nameBnCtrl.text.trim(),
      nameEn: _nameEnCtrl.text.trim(),
      address: _addressCtrl.text.trim(),
      eiin: _eiinCtrl.text.trim(),
      logoPath: _logoPath,
      clearLogo: _logoPath == null,
      classTeacherLabelBn: _classTeacherBnCtrl.text.trim().isEmpty
          ? 'শ্রেণি শিক্ষক'
          : _classTeacherBnCtrl.text.trim(),
      classTeacherLabelEn: _classTeacherEnCtrl.text.trim().isEmpty
          ? 'Class Teacher'
          : _classTeacherEnCtrl.text.trim(),
      headTeacherLabelBn: _headTeacherBnCtrl.text.trim().isEmpty
          ? 'প্রধান শিক্ষক'
          : _headTeacherBnCtrl.text.trim(),
      headTeacherLabelEn: _headTeacherEnCtrl.text.trim().isEmpty
          ? 'Head Teacher'
          : _headTeacherEnCtrl.text.trim(),
    );

    try {
      await appState.updateSchoolProfile(updated);

      // Clean up superseded logo file if different
      if (oldLogo != null && oldLogo != _logoPath) {
        try {
          final f = File(oldLogo);
          if (f.existsSync()) f.deleteSync();
        } catch (_) {}
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.t('saved_success', isBn))),
      );
      Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBn = context.watch<AppStateProvider>().isBn;
    final logoFile = _logoPath != null ? File(_logoPath!) : null;
    final hasLogo = logoFile != null && logoFile.existsSync();

    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('school_profile', isBn)),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
          children: [
            // School Logo Picker card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Row(
                  children: [
                    Container(
                      width: 78,
                      height: 78,
                      decoration: BoxDecoration(
                        color: hasLogo ? Colors.white : AppTheme.primaryLight,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppTheme.border),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: hasLogo
                          ? Image.file(logoFile, fit: BoxFit.cover)
                          : const Icon(
                              Icons.school_rounded,
                              color: AppTheme.primary,
                              size: 36,
                            ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isBn ? 'বিদ্যালয়ের লোগো' : 'School Logo',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            isBn
                                ? 'প্রগতিপত্র ও পিডিএফের শীর্ষে দেখাবে।'
                                : 'Displayed on exported PDF report cards.',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _pickLogo,
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                ),
                                icon: const Icon(Icons.photo_outlined, size: 17),
                                label: Text(
                                  hasLogo
                                      ? (isBn ? 'পরিবর্তন' : 'Change')
                                      : (isBn ? 'লোগো যোগ' : 'Add Logo'),
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ),
                              if (hasLogo)
                                TextButton(
                                  onPressed: () =>
                                      setState(() => _logoPath = null),
                                  style: TextButton.styleFrom(
                                    foregroundColor: AppTheme.danger,
                                  ),
                                  child: Text(isBn ? 'সরান' : 'Remove'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isBn ? 'মূল তথ্য' : 'Basic Information',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _nameBnCtrl,
                      decoration: InputDecoration(
                        labelText: isBn
                            ? 'বিদ্যালয়ের নাম (বাংলা)'
                            : 'School Name (Bengali)',
                      ),
                      validator: (v) {
                        if ((v == null || v.trim().isEmpty) &&
                            _nameEnCtrl.text.trim().isEmpty) {
                          return isBn
                              ? 'অন্তত একটি নাম লিখুন'
                              : 'Enter at least one school name';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _nameEnCtrl,
                      decoration: InputDecoration(
                        labelText: isBn
                            ? 'বিদ্যালয়ের নাম (ইংরেজি)'
                            : 'School Name (English)',
                      ),
                      validator: (v) {
                        if ((v == null || v.trim().isEmpty) &&
                            _nameBnCtrl.text.trim().isEmpty) {
                          return isBn
                              ? 'অন্তত একটি নাম লিখুন'
                              : 'Enter at least one school name';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _addressCtrl,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: isBn ? 'ঠিকানা' : 'Address',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _eiinCtrl,
                      decoration: InputDecoration(
                        labelText: isBn ? 'EIIN নম্বর (ঐচ্ছিক)' : 'EIIN (Optional)',
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isBn ? 'স্বাক্ষর লেবেল' : 'Signature Labels',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isBn
                          ? 'প্রগতিপত্রের নিচের স্বাক্ষরের অংশে ব্যবহৃত হবে।'
                          : 'Printed at the bottom of report cards.',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _classTeacherBnCtrl,
                      decoration: InputDecoration(
                        labelText: isBn
                            ? 'শ্রেণি শিক্ষক লেবেল (বাংলা)'
                            : 'Class Teacher Label (Bengali)',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _classTeacherEnCtrl,
                      decoration: InputDecoration(
                        labelText: isBn
                            ? 'শ্রেণি শিক্ষক লেবেল (ইংরেজি)'
                            : 'Class Teacher Label (English)',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _headTeacherBnCtrl,
                      decoration: InputDecoration(
                        labelText: isBn
                            ? 'প্রধান শিক্ষক লেবেল (বাংলা)'
                            : 'Head Teacher Label (Bengali)',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _headTeacherEnCtrl,
                      decoration: InputDecoration(
                        labelText: isBn
                            ? 'প্রধান শিক্ষক লেবেল (ইংরেজি)'
                            : 'Head Teacher Label (English)',
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.save_rounded),
              label: Text(AppStrings.t('save', isBn)),
            ),
          ],
        ),
      ),
    );
  }
}
