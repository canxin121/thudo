import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/campus_runtime.dart';
import 'campus_auth_controller.dart';

/// Reads actual local Rust evidence; overview cache freshness is unrelated.
/// Identity changes refresh this projection without starting authentication.
final campusAccountSessionsProvider =
    FutureProvider.autoDispose<CampusAccountSessions>((ref) async {
      ref.watch(
        campusAuthProvider.select(
          (value) =>
              (value.value?.phase, value.value?.username, value.value?.isBusy),
        ),
      );
      final runtime = await ref.watch(campusRuntimeProvider.future);
      if (runtime is! CampusAccountManagementRuntimeGateway) {
        throw UnsupportedError('当前组件不支持账号管理');
      }
      return (runtime as CampusAccountManagementRuntimeGateway)
          .accountSessions();
    }, retry: (_, _) => null);
