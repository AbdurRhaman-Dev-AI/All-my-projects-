import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/formatters.dart';
import '../data/models/inspect_result.dart';
import 'settings_provider.dart';

class InspectorState {
  const InspectorState({
    this.isInspecting = false,
    this.forceMode = false,
    this.error,
    this.result,
  });

  final bool isInspecting;
  final bool forceMode;
  final String? error;
  final InspectResult? result;

  InspectorState copyWith({
    bool? isInspecting,
    bool? forceMode,
    String? error,
    bool clearError = false,
    InspectResult? result,
    bool clearResult = false,
  }) {
    return InspectorState(
      isInspecting: isInspecting ?? this.isInspecting,
      forceMode: forceMode ?? this.forceMode,
      error: clearError ? null : (error ?? this.error),
      result: clearResult ? null : (result ?? this.result),
    );
  }
}

class InspectorNotifier extends Notifier<InspectorState> {
  @override
  InspectorState build() => const InspectorState();

  void toggleForceMode() {
    state = state.copyWith(forceMode: !state.forceMode);
  }

  void clearError() {
    state = state.copyWith(clearError: true);
  }

  Future<InspectResult?> inspect(String rawInput, {bool? forceMode}) async {
    final extracted = extractFirstUrl(rawInput);
    if (extracted == null) {
      state = state.copyWith(
        error: 'Please paste a valid http:// or https:// link.',
        clearResult: true,
      );
      return null;
    }

    final useForce = forceMode ?? state.forceMode;
    state = state.copyWith(
      isInspecting: true,
      clearError: true,
      clearResult: true,
    );

    try {
      final res = await ref
          .read(repositoryProvider)
          .inspectUrl(extracted, forceMode: useForce);
      state = state.copyWith(
        isInspecting: false,
        result: res,
        clearError: true,
      );
      return res;
    } catch (e) {
      state = state.copyWith(
        isInspecting: false,
        error: e.toString(),
      );
      return null;
    }
  }
}

final inspectorProvider =
    NotifierProvider<InspectorNotifier, InspectorState>(InspectorNotifier.new);
