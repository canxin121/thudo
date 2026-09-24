import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/experience_preferences.dart';
import 'campus_auth_controller.dart';

final experiencePreferencesProvider =
    AsyncNotifierProvider<ExperienceController, DashboardPreferences>(
      ExperienceController.new,
      retry: (_, _) => null,
    );

class ExperienceController extends AsyncNotifier<DashboardPreferences> {
  int _generation = 0;

  @override
  Future<DashboardPreferences> build() async {
    _generation++;
    ref.onDispose(() => _generation++);
    ref.watch(
      campusAuthProvider.select(
        (state) => (state.value?.username, state.value?.phase),
      ),
    );
    final gateway = await ref.watch(campusRuntimeProvider.future);
    if (gateway is ExperienceRuntimeGateway) {
      return (gateway as ExperienceRuntimeGateway).loadExperiencePreferences();
    }
    return const DashboardPreferences();
  }

  Future<void> save(DashboardPreferences preferences) async {
    final generation = _generation;
    final gateway = await ref.read(campusRuntimeProvider.future);
    if (gateway is! ExperienceRuntimeGateway) {
      throw StateError('当前运行时不支持保存首页设置');
    }
    final saved = await (gateway as ExperienceRuntimeGateway)
        .saveExperiencePreferences(preferences);
    if (ref.mounted && generation == _generation) state = AsyncData(saved);
  }
}
