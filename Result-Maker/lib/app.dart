import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/constants/app_constants.dart';
import 'core/theme/app_theme.dart';
import 'features/exams/mark_entry_screen.dart';
import 'features/exams/term_exams_screen.dart';
import 'features/home/home_screen.dart';
import 'features/results/results_dashboard_screen.dart';
import 'features/scanner/camera_scanner_screen.dart';
import 'features/scanner/documents_gallery_screen.dart';
import 'features/security/lock_screen.dart';
import 'features/security/onboarding_screen.dart';
import 'features/settings/management_hub_screen.dart';
import 'features/students/student_list_screen.dart';
import 'features/subjects/subject_management_screen.dart';
import 'providers/app_state_provider.dart';

class SchoolResultApp extends StatefulWidget {
  const SchoolResultApp({super.key});

  @override
  State<SchoolResultApp> createState() => _SchoolResultAppState();
}

class _SchoolResultAppState extends State<SchoolResultApp>
    with WidgetsBindingObserver {
  bool _backgrounded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _backgrounded = true;
    } else if (state == AppLifecycleState.resumed && _backgrounded) {
      _backgrounded = false;
      final appState = context.read<AppStateProvider>();
      if (appState.initialized && appState.onboardingDone && appState.pinEnabled) {
        appState.lockApp();
      }
    }
  }

  void _openScanner(
    BuildContext context, {
    int? studentId,
    int? subjectId,
    ExamTerm? term,
    ExamType? examType,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CameraScannerScreen(
          initialStudentId: studentId,
          initialSubjectId: subjectId,
          initialTerm: term,
          initialExamType: examType,
        ),
      ),
    );
  }

  void _openDocuments(BuildContext context, {int? studentId}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DocumentsGalleryScreen(filterStudentId: studentId),
      ),
    );
  }

  void _openResults(BuildContext context, {ExamTerm? term}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => ResultsDashboardScreen(
          initialTerm: term,
          onOpenDocuments: (studentId) => _openDocuments(ctx, studentId: studentId),
        ),
      ),
    );
  }

  void _openTerm(BuildContext context, ExamTerm term) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (termCtx) => TermExamsScreen(
          term: term,
          onOpenMarkEntry: (selectedTerm, examType) {
            Navigator.of(termCtx).push(
              MaterialPageRoute<void>(
                builder: (markCtx) => MarkEntryScreen(
                  term: selectedTerm,
                  examType: examType,
                  onOpenScanner: ({
                    int? studentId,
                    int? subjectId,
                    ExamTerm? term,
                    ExamType? examType,
                  }) =>
                      _openScanner(
                    markCtx,
                    studentId: studentId,
                    subjectId: subjectId,
                    term: term,
                    examType: examType,
                  ),
                ),
              ),
            );
          },
          onOpenTermResult: (selectedTerm) =>
              _openResults(termCtx, term: selectedTerm),
        ),
      ),
    );
  }

  void _openManagement(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (hubCtx) => ManagementHubScreen(
          onOpenStudents: () {
            Navigator.of(hubCtx).push(
              MaterialPageRoute<void>(
                builder: (_) => const StudentListScreen(),
              ),
            );
          },
          onOpenSubjects: () {
            Navigator.of(hubCtx).push(
              MaterialPageRoute<void>(
                builder: (_) => const SubjectManagementScreen(),
              ),
            );
          },
          onOpenDocuments: () => _openDocuments(hubCtx),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appNameEn,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: Consumer<AppStateProvider>(
        builder: (context, appState, _) {
          if (!appState.initialized) {
            return const _SplashScreen();
          }
          if (!appState.onboardingDone) {
            return OnboardingScreen(
              onCompleted: () => appState.completeOnboarding(),
            );
          }
          if (appState.isLocked) {
            return LockScreen(
              onUnlocked: () => appState.unlockApp(),
            );
          }
          return Builder(
            builder: (homeCtx) => HomeScreen(
              onOpenTerm: (term) => _openTerm(homeCtx, term),
              onOpenFinalResult: () => _openResults(homeCtx),
              onOpenManagement: () => _openManagement(homeCtx),
            ),
          );
        },
      ),
    );
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.primary,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(24),
              ),
              child: const Icon(
                Icons.school_rounded,
                size: 56,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              AppConstants.appNameBn,
              style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              AppConstants.appNameEn,
              style: TextStyle(
                color: Colors.white70,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 28),
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(
                strokeWidth: 2.6,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
