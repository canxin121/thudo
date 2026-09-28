import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tsinghua_kit/learn.dart' as sdk;
import 'package:tsinghua_kit/read.dart' as provenance;

import '../data/tsinghua_kit_failure.dart';
import '../data/tsinghua_kit_learn_read.dart';
import 'tsinghua_kit_client_provider.dart';

/// The app-scope Learn reader. It resolves to the one Client created by
/// [tsinghuaKitClientProvider]; offline tests override this provider with a
/// deterministic fake. Until the production route switches, the legacy learn
/// repositories remain the only live path.
final tsinghuaKitLearnReadProvider = FutureProvider<TsinghuaKitLearnRead>((
  ref,
) async {
  final client = await ref.watch(tsinghuaKitClientProvider.future);
  return ClientLearnRead(client);
});

/// Message mapping for Learn failures shown to the user. Only the SDK's
/// structured error or the generic fallback may be rendered.
String learnFailureMessage(Object error) => switch (error) {
  TsinghuaKitFailure failure => tsinghuaKitErrorMessage(failure),
  _ => '网络学堂读取失败，请稍后重试',
};

/// The course directory is the prerequisite of every course-scoped Learn
/// read. A successful refresh replaces the course references, so pages must
/// re-select a course from the latest value instead of keeping an old one.
final tsinghuaKitLearnCoursesProvider =
    AsyncNotifierProvider.autoDispose<
      TsinghuaKitLearnCoursesController,
      provenance.ReadResult<sdk.LearnCourseCatalog>
    >(TsinghuaKitLearnCoursesController.new, retry: (_, _) => null);

class TsinghuaKitLearnCoursesController
    extends AsyncNotifier<provenance.ReadResult<sdk.LearnCourseCatalog>> {
  Future<void>? _refresh;
  int _generation = 0;

  @override
  Future<provenance.ReadResult<sdk.LearnCourseCatalog>> build() async {
    final generation = ++_generation;
    _refresh = null;
    ref.onDispose(() => _generation++);
    final read = await ref.watch(tsinghuaKitLearnReadProvider.future);
    final result = await read.courses();
    if (!ref.mounted || generation != _generation) {
      throw StateError('网络学堂课程会话已改变');
    }
    return result;
  }

  Future<void> refresh() {
    if (_refresh != null) return _refresh!;
    if (state.isLoading) return Future<void>.value();
    final generation = _generation;
    state = const AsyncLoading();
    return _refresh = () async {
      try {
        final read = await ref.read(tsinghuaKitLearnReadProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await read.courses();
        if (ref.mounted && generation == _generation) {
          state = AsyncData(result);
        }
      } on Object catch (error, stack) {
        if (ref.mounted && generation == _generation) {
          state = AsyncError(error, stack);
        }
      } finally {
        if (generation == _generation) _refresh = null;
      }
    }();
  }
}
