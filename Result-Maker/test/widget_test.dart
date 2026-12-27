import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:school_result_manager/core/constants/app_constants.dart';
import 'package:school_result_manager/core/theme/app_theme.dart';
import 'package:school_result_manager/features/home/home_screen.dart';
import 'package:school_result_manager/providers/app_state_provider.dart';

void main() {
  testWidgets('HomeScreen displays strictly 4 primary exam cards and fires callbacks',
      (tester) async {
    ExamTerm? openedTerm;
    bool openedFinal = false;
    bool openedMgmt = false;

    final appState = AppStateProvider();

    await tester.pumpWidget(
      ChangeNotifierProvider<AppStateProvider>.value(
        value: appState,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: HomeScreen(
            onOpenTerm: (term) => openedTerm = term,
            onOpenFinalResult: () => openedFinal = true,
            onOpenManagement: () => openedMgmt = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('home_card_term_1')), findsOneWidget);
    expect(find.byKey(const Key('home_card_term_2')), findsOneWidget);
    expect(find.byKey(const Key('home_card_term_3')), findsOneWidget);
    expect(find.byKey(const Key('home_card_final')), findsOneWidget);

    expect(find.text('১ম পর্ব'), findsOneWidget);
    expect(find.text('২য় পর্ব'), findsOneWidget);
    expect(find.text('৩য় পর্ব'), findsOneWidget);
    expect(find.text('চূড়ান্ত ফলাফল'), findsOneWidget);

    await tester.tap(find.byKey(const Key('home_card_term_2')));
    await tester.pumpAndSettle();
    expect(openedTerm, ExamTerm.second);

    await tester.tap(find.byKey(const Key('home_card_final')));
    await tester.pumpAndSettle();
    expect(openedFinal, isTrue);

    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle();
    expect(openedMgmt, isTrue);
  });
}
