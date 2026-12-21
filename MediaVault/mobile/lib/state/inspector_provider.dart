import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/platform/android_bridge.dart';
import '../core/utils/formatters.dart';
import '../core/utils/ytdlp_parser.dart';
import '../data/models/inspect_result.dart';
import 'settings_provider.dart';

class InspectorState {
  const InspectorState({
    this.isInspecting = false,
    this.error,
    this.result,
  });

  final bool isInspecting;
  final String? error;
  final InspectResult? result;

  InspectorState copyWith({
    bool? isInspecting,
    String? error,
    bool clearError = false,
    InspectResult? result,
    bool clearResult = false,
  }) {
    return InspectorState(
      isInspecting: isInspecting ?? this.isInspecting,
      error: clearError ? null : (error ?? this.error),
      result: clearResult ? null : (result ?? this.result),
    );
  }
}

class InspectorNotifier extends Notifier<InspectorState> {
  @override
  InspectorState build() => const InspectorState();

  void clearError() {
    state = state.copyWith(clearError: true);
  }

  Future<InspectResult?> inspect(String rawInput) async {
    final extracted = extractFirstUrl(rawInput);
    if (extracted == null) {
      state = state.copyWith(
        error: 'Please paste a valid http:// or https:// link.',
        clearResult: true,
      );
      return null;
    }

    state = state.copyWith(
      isInspecting: true,
      clearError: true,
      clearResult: true,
    );

    try {
      final vault = ref.read(localVaultRepositoryProvider);
      final cookiesPath =
          await vault.hasCookies() ? await vault.getCookiesPath() : null;
      final rawJson = await AndroidBridge.instance.inspectUrlJson(
        extracted,
        cookiesPath: cookiesPath,
      );
      final existing = await vault.findByUrl(extracted);
      final parsed = parseYtdlpInspectJson(
        rawJson,
        extracted,
        existingMediaId: existing?.id,
      );

      state = state.copyWith(
        isInspecting: false,
        result: parsed,
        clearError: true,
      );
      return parsed;
    } catch (e) {
      state = state.copyWith(
        isInspecting: false,
        error: classifyYtdlpError(e.toString()),
      );
      return null;
    }
  }
}

final inspectorProvider =
    NotifierProvider<InspectorNotifier, InspectorState>(InspectorNotifier.new);
