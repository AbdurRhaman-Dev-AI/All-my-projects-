import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:school_result_manager/core/constants/app_constants.dart';
import 'package:school_result_manager/core/l10n/app_strings.dart';
import 'package:school_result_manager/core/theme/app_theme.dart';
import 'package:school_result_manager/providers/app_state_provider.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onOpenTerm,
    required this.onOpenFinalResult,
    required this.onOpenManagement,
  });

  final void Function(ExamTerm term) onOpenTerm;
  final VoidCallback onOpenFinalResult;
  final VoidCallback onOpenManagement;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entranceController;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 680),
    )..forward();
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  Animation<double> _cardAnimation(int index) {
    final start = index * 0.12;
    final end = (start + 0.56).clamp(0.0, 1.0);
    return CurvedAnimation(
      parent: _entranceController,
      curve: Interval(start, end, curve: Curves.easeOutCubic),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppStateProvider>();
    final isBn = appState.isBn;
    final schoolName = appState.schoolProfile.displayName(isBn);
    final yearText = BengaliUtils.formatNumber(appState.activeYear, isBn);

    final cards = <_HomeCardData>[
      _HomeCardData(
        key: const Key('home_card_term_1'),
        title: AppStrings.termTitle(ExamTerm.first, isBn),
        subtitle: AppStrings.termSubtitle(ExamTerm.first, isBn),
        badgeText: isBn ? '১' : '1',
        gradient: const [Color(0xFF0D6E6E), Color(0xFF14919B)],
        shadowColor: const Color(0xFF0D6E6E),
        onTap: () => widget.onOpenTerm(ExamTerm.first),
      ),
      _HomeCardData(
        key: const Key('home_card_term_2'),
        title: AppStrings.termTitle(ExamTerm.second, isBn),
        subtitle: AppStrings.termSubtitle(ExamTerm.second, isBn),
        badgeText: isBn ? '২' : '2',
        gradient: const [Color(0xFF3730A3), Color(0xFF4F46E5)],
        shadowColor: const Color(0xFF3730A3),
        onTap: () => widget.onOpenTerm(ExamTerm.second),
      ),
      _HomeCardData(
        key: const Key('home_card_term_3'),
        title: AppStrings.termTitle(ExamTerm.third, isBn),
        subtitle: AppStrings.termSubtitle(ExamTerm.third, isBn),
        badgeText: isBn ? '৩' : '3',
        gradient: const [Color(0xFF047857), Color(0xFF10B981)],
        shadowColor: const Color(0xFF047857),
        onTap: () => widget.onOpenTerm(ExamTerm.third),
      ),
      _HomeCardData(
        key: const Key('home_card_final'),
        title: AppStrings.finalResultTitle(isBn),
        subtitle: AppStrings.finalResultSubtitle(isBn),
        icon: Icons.emoji_events_rounded,
        gradient: const [Color(0xFFB45309), Color(0xFFD97706)],
        shadowColor: const Color(0xFFB45309),
        onTap: widget.onOpenFinalResult,
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 68,
        titleSpacing: 16,
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppTheme.primaryLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.school_rounded,
                color: AppTheme.primary,
                size: 21,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    schoolName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryLight,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${AppStrings.t('year', isBn)}: $yearText',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primaryDark,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: IconButton(
              icon: const Icon(Icons.tune_rounded),
              tooltip: AppStrings.t('management', isBn),
              onPressed: widget.onOpenManagement,
              style: IconButton.styleFrom(
                backgroundColor: AppTheme.surface,
                foregroundColor: AppTheme.textPrimary,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isGrid = constraints.maxWidth >= 500;
            final horizontalPadding = isGrid ? 24.0 : 18.0;
            final verticalPadding = isGrid ? 20.0 : 18.0;
            final spacing = isGrid ? 16.0 : 14.0;

            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: verticalPadding,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - verticalPadding * 2)
                      .clamp(0.0, double.infinity),
                ),
                child: isGrid
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: _AnimatedHomeCard(
                                    animation: _cardAnimation(0),
                                    data: cards[0],
                                    compact: false,
                                    minHeight: 168,
                                  ),
                                ),
                                SizedBox(width: spacing),
                                Expanded(
                                  child: _AnimatedHomeCard(
                                    animation: _cardAnimation(1),
                                    data: cards[1],
                                    compact: false,
                                    minHeight: 168,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(height: spacing),
                          IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: _AnimatedHomeCard(
                                    animation: _cardAnimation(2),
                                    data: cards[2],
                                    compact: false,
                                    minHeight: 168,
                                  ),
                                ),
                                SizedBox(width: spacing),
                                Expanded(
                                  child: _AnimatedHomeCard(
                                    animation: _cardAnimation(3),
                                    data: cards[3],
                                    compact: false,
                                    minHeight: 168,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (int i = 0; i < cards.length; i++) ...[
                            if (i > 0) SizedBox(height: spacing),
                            _AnimatedHomeCard(
                              animation: _cardAnimation(i),
                              data: cards[i],
                              compact: true,
                              minHeight: ((constraints.maxHeight -
                                          verticalPadding * 2 -
                                          spacing * 3) /
                                      4)
                                  .clamp(108.0, 148.0),
                            ),
                          ],
                        ],
                      ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _HomeCardData {
  const _HomeCardData({
    required this.key,
    required this.title,
    required this.subtitle,
    required this.gradient,
    required this.shadowColor,
    required this.onTap,
    this.badgeText,
    this.icon,
  });

  final Key key;
  final String title;
  final String subtitle;
  final List<Color> gradient;
  final Color shadowColor;
  final VoidCallback onTap;
  final String? badgeText;
  final IconData? icon;
}

class _AnimatedHomeCard extends StatelessWidget {
  const _AnimatedHomeCard({
    required this.animation,
    required this.data,
    required this.compact,
    required this.minHeight,
  });

  final Animation<double> animation;
  final _HomeCardData data;
  final bool compact;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final t = animation.value;
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, 22 * (1 - t)),
            child: child,
          ),
        );
      },
      child: _ExaminationCard(
        data: data,
        compact: compact,
        minHeight: minHeight,
      ),
    );
  }
}

class _ExaminationCard extends StatelessWidget {
  const _ExaminationCard({
    required this.data,
    required this.compact,
    required this.minHeight,
  });

  final _HomeCardData data;
  final bool compact;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    const borderRadius = BorderRadius.all(Radius.circular(22));

    return Container(
      constraints: BoxConstraints(minHeight: minHeight),
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        gradient: LinearGradient(
          colors: data.gradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: data.shadowColor.withValues(alpha: 0.24),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Stack(
          children: [
            Positioned(
              right: -28,
              top: -28,
              child: Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.11),
                ),
              ),
            ),
            Positioned(
              right: 26,
              bottom: -36,
              child: Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
            ),
            Material(
              color: Colors.transparent,
              child: InkWell(
                key: data.key,
                borderRadius: borderRadius,
                splashColor: Colors.white.withValues(alpha: 0.18),
                highlightColor: Colors.white.withValues(alpha: 0.10),
                onTap: data.onTap,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 20 : 24,
                    vertical: compact ? 18 : 22,
                  ),
                  child: compact ? _buildRowLayout() : _buildGridLayout(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBadge(double size) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.30),
          width: 1.2,
        ),
      ),
      child: data.icon != null
          ? Icon(
              data.icon,
              color: Colors.white,
              size: size * 0.54,
            )
          : Text(
              data.badgeText ?? '',
              style: TextStyle(
                color: Colors.white,
                fontSize: size * 0.46,
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            ),
    );
  }

  Widget _buildRowLayout() {
    return Row(
      children: [
        _buildBadge(56),
        const SizedBox(width: 18),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                data.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                data.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.90),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.18),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.arrow_forward_rounded,
            color: Colors.white,
            size: 20,
          ),
        ),
      ],
    );
  }

  Widget _buildGridLayout() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildBadge(58),
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.arrow_forward_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              data.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 23,
                fontWeight: FontWeight.w800,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              data.subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.90),
                fontSize: 14,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
