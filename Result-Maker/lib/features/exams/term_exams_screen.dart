import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:school_result_manager/core/constants/app_constants.dart';
import 'package:school_result_manager/core/l10n/app_strings.dart';
import 'package:school_result_manager/core/theme/app_theme.dart';
import 'package:school_result_manager/providers/app_state_provider.dart';

class TermExamsScreen extends StatefulWidget {
  const TermExamsScreen({
    super.key,
    required this.term,
    required this.onOpenMarkEntry,
    required this.onOpenTermResult,
  });

  final ExamTerm term;
  final void Function(ExamTerm term, ExamType examType) onOpenMarkEntry;
  final void Function(ExamTerm term) onOpenTermResult;

  @override
  State<TermExamsScreen> createState() => _TermExamsScreenState();
}

class _TermExamsScreenState extends State<TermExamsScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color _accentForTerm(ExamTerm term) {
    switch (term) {
      case ExamTerm.first:
        return const Color(0xFF0D6E6E);
      case ExamTerm.second:
        return const Color(0xFF3730A3);
      case ExamTerm.third:
        return const Color(0xFF047857);
    }
  }

  Color _softBgForTerm(ExamTerm term) {
    switch (term) {
      case ExamTerm.first:
        return const Color(0xFFE3F1F1);
      case ExamTerm.second:
        return const Color(0xFFE0E7FF);
      case ExamTerm.third:
        return const Color(0xFFD1FAE5);
    }
  }

  String _termBadgeText(ExamTerm term, bool isBn) {
    switch (term) {
      case ExamTerm.first:
        return isBn ? '১' : '1';
      case ExamTerm.second:
        return isBn ? '২' : '2';
      case ExamTerm.third:
        return isBn ? '৩' : '3';
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppStateProvider>();
    final isBn = appState.isBn;
    final accent = _accentForTerm(widget.term);
    final softBg = _softBgForTerm(widget.term);
    final yearText = BengaliUtils.formatNumber(appState.activeYear, isBn);
    final monthlyMaxText =
        BengaliUtils.formatMark(AppConstants.defaultMonthlyMax, isBn);
    final termMaxText =
        BengaliUtils.formatMark(AppConstants.defaultTermMax, isBn);
    final totalMaxText = BengaliUtils.formatMark(
      AppConstants.defaultMonthlyMax + AppConstants.defaultTermMax,
      isBn,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.termTitle(widget.term, isBn)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: softBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  yearText,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: AppTheme.cardColor,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: softBg,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            _termBadgeText(widget.term, isBn),
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: accent,
                              height: 1,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppStrings.termTitle(widget.term, isBn),
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                AppStrings.termSubtitle(widget.term, isBn),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: softBg,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '$monthlyMaxText + $termMaxText = $totalMaxText',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  _StaggeredSlideFade(
                    animation: CurvedAnimation(
                      parent: _controller,
                      curve: const Interval(0.0, 0.65, curve: Curves.easeOutCubic),
                    ),
                    child: _ExamOptionCard(
                      key: Key('term_exam_monthly_${widget.term.value}'),
                      title: AppStrings.examName(
                        widget.term,
                        ExamType.monthly,
                        isBn,
                      ),
                      subtitle: isBn
                          ? 'মাসিক পরীক্ষার নম্বর এন্ট্রি ও সম্পাদনা'
                          : 'Enter and update monthly examination marks',
                      marksBadge:
                          '${AppStrings.t('max_marks', isBn)}: $monthlyMaxText',
                      icon: Icons.edit_calendar_rounded,
                      accentColor: accent,
                      softBg: softBg,
                      onTap: () => widget.onOpenMarkEntry(
                        widget.term,
                        ExamType.monthly,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _StaggeredSlideFade(
                    animation: CurvedAnimation(
                      parent: _controller,
                      curve: const Interval(0.15, 0.80, curve: Curves.easeOutCubic),
                    ),
                    child: _ExamOptionCard(
                      key: Key('term_exam_main_${widget.term.value}'),
                      title: AppStrings.examName(
                        widget.term,
                        ExamType.term,
                        isBn,
                      ),
                      subtitle: isBn
                          ? 'সাময়িক পরীক্ষার নম্বর এন্ট্রি ও সম্পাদনা'
                          : 'Enter and update term examination marks',
                      marksBadge:
                          '${AppStrings.t('max_marks', isBn)}: $termMaxText',
                      icon: Icons.assignment_rounded,
                      accentColor: accent,
                      softBg: softBg,
                      onTap: () => widget.onOpenMarkEntry(
                        widget.term,
                        ExamType.term,
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  _StaggeredSlideFade(
                    animation: CurvedAnimation(
                      parent: _controller,
                      curve: const Interval(0.30, 1.0, curve: Curves.easeOutCubic),
                    ),
                    child: OutlinedButton.icon(
                      key: Key('term_combined_result_${widget.term.value}'),
                      onPressed: () => widget.onOpenTermResult(widget.term),
                      icon: const Icon(Icons.analytics_outlined),
                      label: Text(
                        '${AppStrings.t('view_term_result', isBn)} ($totalMaxText)',
                        textAlign: TextAlign.center,
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: accent,
                        side: BorderSide(color: accent, width: 1.4),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 15,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        backgroundColor: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StaggeredSlideFade extends StatelessWidget {
  const _StaggeredSlideFade({
    required this.animation,
    required this.child,
  });

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, inner) {
        final t = animation.value;
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, 18 * (1 - t)),
            child: inner,
          ),
        );
      },
      child: child,
    );
  }
}

class _ExamOptionCard extends StatelessWidget {
  const _ExamOptionCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.marksBadge,
    required this.icon,
    required this.accentColor,
    required this.softBg,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String marksBadge;
  final IconData icon;
  final Color accentColor;
  final Color softBg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const borderRadius = BorderRadius.all(Radius.circular(20));

    return Material(
      color: AppTheme.cardColor,
      borderRadius: borderRadius,
      child: InkWell(
        borderRadius: borderRadius,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            border: Border.all(color: AppTheme.border),
            boxShadow: [
              BoxShadow(
                color: accentColor.withValues(alpha: 0.06),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: softBg,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: accentColor, size: 28),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: softBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        marksBadge,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: accentColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppTheme.border),
                ),
                child: Icon(
                  Icons.chevron_right_rounded,
                  color: accentColor,
                  size: 22,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
