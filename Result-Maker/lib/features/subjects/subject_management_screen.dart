import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/subject_model.dart';
import '../../data/repositories/subject_repository.dart';
import '../../providers/app_state_provider.dart';

class SubjectManagementScreen extends StatefulWidget {
  const SubjectManagementScreen({super.key});

  @override
  State<SubjectManagementScreen> createState() => _SubjectManagementScreenState();
}

class _SubjectManagementScreenState extends State<SubjectManagementScreen> {
  bool _loading = true;
  bool _showArchived = false;
  String? _error;
  List<SubjectModel> _allSubjects = const [];

  @override
  void initState() {
    super.initState();
    _loadSubjects();
  }

  Future<void> _loadSubjects() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await SubjectRepository.instance.getSubjects(
        includeArchived: true,
      );
      if (!mounted) return;
      setState(() {
        _allSubjects = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _openSubjectDialog({SubjectModel? existing}) async {
    final isBn = context.read<AppStateProvider>().isBn;
    final activeCount = _allSubjects.where((s) => !s.isArchived).length;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SubjectFormDialog(
        existing: existing,
        defaultSortOrder: activeCount + 1,
        isBn: isBn,
      ),
    );
    if (saved == true && mounted) {
      context.read<AppStateProvider>().notifyDataChanged();
      await _loadSubjects();
    }
  }

  Future<void> _confirmArchiveOrDelete(SubjectModel subject, bool isBn) async {
    final id = subject.id;
    if (id == null) return;

    final hasMarks = await SubjectRepository.instance.hasExistingMarks(id);
    if (!mounted) return;

    final title = hasMarks
        ? (isBn ? 'বিষয় সংরক্ষণাগারে পাঠান' : 'Archive Subject')
        : (isBn ? 'বিষয় মুছে ফেলুন' : 'Delete Subject');
    final body = hasMarks
        ? (isBn
            ? '“${subject.displayName(true)}” বিষয়ের জন্য ইতিমধ্যেই পরীক্ষার নম্বর সংরক্ষিত আছে। পুরোনো ফলাফল সুরক্ষিত রাখতে এটি সম্পূর্ণ মুছে ফেলা হবে না—নিরাপদে আর্কাইভ করা হবে এবং পরে যেকোনো সময় পুনরুদ্ধার করা যাবে।'
            : '“${subject.displayName(false)}” already has saved exam marks. To protect historical records, it will be safely archived (not deleted) and can be restored anytime.')
        : (isBn
            ? 'আপনি কি “${subject.displayName(true)}” বিষয়টি মুছে ফেলতে চান? এই বিষয়ে এখনো কোনো নম্বর সংরক্ষিত নেই।'
            : 'Are you sure you want to delete “${subject.displayName(false)}”? No exam marks are linked to it yet.');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(AppStrings.t('cancel', isBn)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: hasMarks ? AppTheme.accent : AppTheme.danger,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              hasMarks
                  ? (isBn ? 'আর্কাইভ করুন' : 'Archive')
                  : AppStrings.t('delete', isBn),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      final archived = await SubjectRepository.instance.archiveOrDelete(id);
      if (!mounted) return;
      context.read<AppStateProvider>().notifyDataChanged();
      await _loadSubjects();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            archived
                ? (isBn
                    ? 'পুরোনো নম্বর সুরক্ষিত রাখতে বিষয়টি নিরাপদে আর্কাইভ করা হয়েছে।'
                    : 'Subject safely archived (not deleted) to protect existing exam records.')
                : (isBn
                    ? 'বিষয়টি সফলভাবে মুছে ফেলা হয়েছে।'
                    : 'Subject deleted successfully.'),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.danger,
          content: Text(isBn ? 'ব্যর্থ হয়েছে: $e' : 'Operation failed: $e'),
        ),
      );
    }
  }

  Future<void> _restoreSubject(SubjectModel subject, bool isBn) async {
    final id = subject.id;
    if (id == null) return;
    try {
      await SubjectRepository.instance.restore(id);
      if (!mounted) return;
      context.read<AppStateProvider>().notifyDataChanged();
      await _loadSubjects();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isBn
                ? '“${subject.displayName(true)}” পুনরুদ্ধার করা হয়েছে।'
                : '“${subject.displayName(false)}” restored.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.danger,
          content: Text(isBn ? 'পুনরুদ্ধার ব্যর্থ: $e' : 'Failed to restore: $e'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBn = context.watch<AppStateProvider>().isBn;
    final activeSubjects = _allSubjects.where((s) => !s.isArchived).toList();
    final archivedSubjects = _allSubjects.where((s) => s.isArchived).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('subjects', isBn)),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openSubjectDialog(),
        icon: const Icon(Icons.add_rounded),
        label: Text(isBn ? 'নতুন বিষয়' : 'Add Subject'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.error_outline_rounded, size: 48, color: AppTheme.danger),
                        const SizedBox(height: 12),
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          onPressed: _loadSubjects,
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text(isBn ? 'আবার চেষ্টা করুন' : 'Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadSubjects,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
                    children: [
                      // Snapshot protection banner
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryLight,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: AppTheme.primary.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.info_outline_rounded,
                              color: AppTheme.primaryDark,
                              size: 22,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                isBn
                                    ? 'বিষয়ের নাম বা পূর্ণমান পরিবর্তন করলে তা কেবল নতুন করে এন্ট্রি করা নম্বরের ক্ষেত্রেই প্রযোজ্য হবে। পূর্বে সংরক্ষিত পরীক্ষার ফলাফল ও নম্বরপত্রগুলোর স্ন্যাপশট অপরিবর্তিত ও নিরাপদ থাকবে।'
                                    : 'Changes to subject names or full marks only apply to newly recorded marks. Existing exam records retain their saved snapshots and are never accidentally altered.',
                                style: const TextStyle(
                                  fontSize: 12.8,
                                  height: 1.4,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.primaryDark,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Summary + Archived toggle row
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              isBn
                                  ? 'সক্রিয় বিষয়: ${BengaliUtils.formatNumber(activeSubjects.length, true)} টি'
                                  : 'Active Subjects: ${activeSubjects.length}',
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                          ),
                          FilterChip(
                            selected: _showArchived,
                            onSelected: (val) => setState(() => _showArchived = val),
                            avatar: const Icon(Icons.archive_outlined, size: 16),
                            label: Text(
                              isBn
                                  ? 'আর্কাইভ (${BengaliUtils.formatNumber(archivedSubjects.length, true)})'
                                  : 'Archived (${archivedSubjects.length})',
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      if (activeSubjects.isEmpty)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              children: [
                                const Icon(Icons.menu_book_outlined, size: 42, color: AppTheme.textSecondary),
                                const SizedBox(height: 8),
                                Text(
                                  isBn ? 'কোনো সক্রিয় বিষয় নেই' : 'No active subjects found',
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        ...activeSubjects.map(
                          (subject) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _SubjectCard(
                              subject: subject,
                              isBn: isBn,
                              onEdit: () => _openSubjectDialog(existing: subject),
                              onArchiveOrDelete: () =>
                                  _confirmArchiveOrDelete(subject, isBn),
                            ),
                          ),
                        ),

                      if (_showArchived) ...[
                        const SizedBox(height: 12),
                        Text(
                          isBn ? 'আর্কাইভকৃত বিষয়সমূহ' : 'Archived Subjects',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (archivedSubjects.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppTheme.border),
                            ),
                            child: Text(
                              isBn
                                  ? 'কোনো আর্কাইভকৃত বিষয় নেই।'
                                  : 'No archived subjects.',
                              style: const TextStyle(color: AppTheme.textSecondary),
                            ),
                          )
                        else
                          ...archivedSubjects.map(
                            (subject) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: _SubjectCard(
                                subject: subject,
                                isBn: isBn,
                                onRestore: () => _restoreSubject(subject, isBn),
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
    );
  }
}

class _SubjectCard extends StatelessWidget {
  const _SubjectCard({
    required this.subject,
    required this.isBn,
    this.onEdit,
    this.onArchiveOrDelete,
    this.onRestore,
  });

  final SubjectModel subject;
  final bool isBn;
  final VoidCallback? onEdit;
  final VoidCallback? onArchiveOrDelete;
  final VoidCallback? onRestore;

  @override
  Widget build(BuildContext context) {
    final archived = subject.isArchived;
    final primaryName = subject.displayName(isBn);
    final secondaryName = isBn ? subject.nameEn : subject.nameBn;

    return Card(
      color: archived ? const Color(0xFFF8FAFC) : AppTheme.cardColor,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: archived ? const Color(0xFFE2E8F0) : AppTheme.primaryLight,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    BengaliUtils.formatNumber(subject.sortOrder, isBn),
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: archived ? AppTheme.textSecondary : AppTheme.primaryDark,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              primaryName,
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: archived
                                    ? AppTheme.textSecondary
                                    : AppTheme.textPrimary,
                              ),
                            ),
                          ),
                          if (archived)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.accentLight,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                isBn ? 'আর্কাইভ' : 'Archived',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF92400E),
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (secondaryName.trim().isNotEmpty &&
                          secondaryName.trim() != primaryName.trim())
                        Text(
                          secondaryName,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                if (archived && onRestore != null)
                  OutlinedButton.icon(
                    onPressed: onRestore,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.restore_rounded, size: 16),
                    label: Text(
                      isBn ? 'পুনরুদ্ধার' : 'Restore',
                      style: const TextStyle(fontSize: 12),
                    ),
                  )
                else ...[
                  IconButton(
                    tooltip: AppStrings.t('edit', isBn),
                    onPressed: onEdit,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.edit_outlined, size: 20, color: AppTheme.primary),
                  ),
                  IconButton(
                    tooltip: isBn ? 'মুছুন / আর্কাইভ' : 'Delete / Archive',
                    onPressed: onArchiveOrDelete,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      size: 20,
                      color: AppTheme.danger,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _MarkChip(
                  label: isBn ? 'মাসিক' : 'Monthly',
                  value: BengaliUtils.formatMark(subject.monthlyMax, isBn),
                ),
                _MarkChip(
                  label: isBn ? 'সাময়িক' : 'Term',
                  value: BengaliUtils.formatMark(subject.termMax, isBn),
                ),
                _MarkChip(
                  label: isBn ? 'সমন্বিত' : 'Combined',
                  value: BengaliUtils.formatMark(subject.combinedTermMax, isBn),
                  highlighted: !archived,
                ),
                _MarkChip(
                  label: isBn ? 'চূড়ান্ত' : 'Final',
                  value: BengaliUtils.formatMark(subject.finalMax, isBn),
                ),
                _MarkChip(
                  label: isBn ? 'পাস' : 'Pass',
                  value: '${BengaliUtils.formatMark(subject.passPercentage, isBn)}%',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MarkChip extends StatelessWidget {
  const _MarkChip({
    required this.label,
    required this.value,
    this.highlighted = false,
  });

  final String label;
  final String value;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: highlighted ? AppTheme.primaryLight : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: highlighted ? AppTheme.primaryDark : AppTheme.textSecondary,
        ),
      ),
    );
  }
}

class _SubjectFormDialog extends StatefulWidget {
  const _SubjectFormDialog({
    this.existing,
    required this.defaultSortOrder,
    required this.isBn,
  });

  final SubjectModel? existing;
  final int defaultSortOrder;
  final bool isBn;

  @override
  State<_SubjectFormDialog> createState() => _SubjectFormDialogState();
}

class _SubjectFormDialogState extends State<_SubjectFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameBnCtrl;
  late final TextEditingController _nameEnCtrl;
  late final TextEditingController _monthlyCtrl;
  late final TextEditingController _termCtrl;
  late final TextEditingController _passCtrl;
  late final TextEditingController _orderCtrl;

  bool _saving = false;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameBnCtrl = TextEditingController(text: e?.nameBn ?? '');
    _nameEnCtrl = TextEditingController(text: e?.nameEn ?? '');
    _monthlyCtrl = TextEditingController(
      text: _numStr(e?.monthlyMax ?? AppConstants.defaultMonthlyMax),
    );
    _termCtrl = TextEditingController(
      text: _numStr(e?.termMax ?? AppConstants.defaultTermMax),
    );
    _passCtrl = TextEditingController(
      text: _numStr(e?.passPercentage ?? AppConstants.defaultPassPercentage),
    );
    _orderCtrl = TextEditingController(
      text: (e?.sortOrder ?? widget.defaultSortOrder).toString(),
    );

    _monthlyCtrl.addListener(_refreshPreview);
    _termCtrl.addListener(_refreshPreview);
  }

  String _numStr(double val) =>
      (val - val.roundToDouble()).abs() < 0.001
          ? val.round().toString()
          : val.toStringAsFixed(1);

  void _refreshPreview() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _monthlyCtrl.removeListener(_refreshPreview);
    _termCtrl.removeListener(_refreshPreview);
    _nameBnCtrl.dispose();
    _nameEnCtrl.dispose();
    _monthlyCtrl.dispose();
    _termCtrl.dispose();
    _passCtrl.dispose();
    _orderCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    final isBn = widget.isBn;
    final monthly = BengaliUtils.parseFlexibleDouble(_monthlyCtrl.text) ?? 0;
    final term = BengaliUtils.parseFlexibleDouble(_termCtrl.text) ?? 0;
    final pass = BengaliUtils.parseFlexibleDouble(_passCtrl.text) ?? 33;
    final order = BengaliUtils.parseFlexibleInt(_orderCtrl.text) ?? widget.defaultSortOrder;

    if (monthly + term <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.danger,
          content: Text(
            isBn
                ? 'মাসিক ও সাময়িক মিলিয়ে পূর্ণমান ০-এর বেশি হতে হবে।'
                : 'Combined Monthly + Term marks must be greater than 0.',
          ),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final model = SubjectModel(
        id: widget.existing?.id,
        nameBn: _nameBnCtrl.text.trim(),
        nameEn: _nameEnCtrl.text.trim(),
        monthlyMax: monthly,
        termMax: term,
        passPercentage: pass,
        sortOrder: order,
        isArchived: widget.existing?.isArchived ?? false,
      );
      if (_isEditing) {
        await SubjectRepository.instance.update(model);
      } else {
        await SubjectRepository.instance.insert(model);
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.danger,
          content: Text(isBn ? 'সংরক্ষণ ব্যর্থ: $e' : 'Save failed: $e'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBn = widget.isBn;
    final monthly = BengaliUtils.parseFlexibleDouble(_monthlyCtrl.text) ?? 0;
    final term = BengaliUtils.parseFlexibleDouble(_termCtrl.text) ?? 0;
    final combined = monthly + term;
    final finalTotal = combined * 3;

    return AlertDialog(
      title: Text(
        _isEditing
            ? (isBn ? 'বিষয় সম্পাদনা' : 'Edit Subject')
            : (isBn ? 'নতুন বিষয় যোগ করুন' : 'Add Subject'),
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _nameBnCtrl,
                  decoration: InputDecoration(
                    labelText: '${isBn ? 'বাংলা নাম' : 'Bengali Name'} *',
                    hintText: 'যেমন: বাংলা',
                    isDense: true,
                  ),
                  validator: (val) => (val == null || val.trim().isEmpty)
                      ? (isBn ? 'বাংলা নাম আবশ্যক' : 'Bengali name is required')
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _nameEnCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: '${isBn ? 'ইংরেজি নাম' : 'English Name'} *',
                    hintText: 'e.g. Bangla',
                    isDense: true,
                  ),
                  validator: (val) => (val == null || val.trim().isEmpty)
                      ? (isBn ? 'ইংরেজি নাম আবশ্যক' : 'English name is required')
                      : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _monthlyCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          labelText: isBn ? 'মাসিক পূর্ণমান' : 'Monthly Max',
                          isDense: true,
                        ),
                        validator: (val) {
                          final v = BengaliUtils.parseFlexibleDouble(val ?? '');
                          if (v == null || v < 0) {
                            return isBn ? 'সঠিক মান দিন' : 'Invalid';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _termCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          labelText: isBn ? 'সাময়িক পূর্ণমান' : 'Term Max',
                          isDense: true,
                        ),
                        validator: (val) {
                          final v = BengaliUtils.parseFlexibleDouble(val ?? '');
                          if (v == null || v < 0) {
                            return isBn ? 'সঠিক মান দিন' : 'Invalid';
                          }
                          if ((BengaliUtils.parseFlexibleDouble(_monthlyCtrl.text) ?? 0) + v <= 0) {
                            return isBn ? 'মোট > ০ হতে হবে' : 'Total > 0';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _passCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          labelText: isBn ? 'পাসের হার (%)' : 'Pass %',
                          isDense: true,
                        ),
                        validator: (val) {
                          final v = BengaliUtils.parseFlexibleDouble(val ?? '');
                          if (v == null || v <= 0 || v > 100) {
                            return isBn ? '১-১০০ এর মধ্যে' : '1–100';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _orderCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: isBn ? 'ক্রম নম্বর' : 'Sort Order',
                          isDense: true,
                        ),
                        validator: (val) {
                          final v = BengaliUtils.parseFlexibleInt(val ?? '');
                          if (v == null || v < 0) {
                            return isBn ? 'সঠিক সংখ্যা' : 'Invalid';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryLight,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isBn
                            ? 'সমন্বিত: ${BengaliUtils.formatMark(combined, true)}'
                            : 'Combined: ${BengaliUtils.formatMark(combined, false)}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primaryDark,
                        ),
                      ),
                      Text(
                        isBn
                            ? 'চূড়ান্ত (×৩): ${BengaliUtils.formatMark(finalTotal, true)}'
                            : 'Final (×3): ${BengaliUtils.formatMark(finalTotal, false)}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primaryDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: Text(AppStrings.t('cancel', isBn)),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.save_rounded, size: 18),
          label: Text(AppStrings.t('save', isBn)),
        ),
      ],
    );
  }
}
