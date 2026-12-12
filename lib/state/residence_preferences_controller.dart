import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/residence_preferences.dart';
import 'campus_auth_controller.dart';

final residencePreferencesStoreProvider = Provider<ResidencePreferencesStore>(
  (ref) => const FileResidencePreferencesStore(),
);

final residencePreferencesProvider =
    AsyncNotifierProvider<ResidencePreferencesController, ResidencePreferences>(
      ResidencePreferencesController.new,
      retry: (_, _) => null,
    );

class ResidencePreferencesController
    extends AsyncNotifier<ResidencePreferences> {
  int _generation = 0;

  @override
  Future<ResidencePreferences> build() async {
    _generation++;
    ref.onDispose(() => _generation++);
    final auth = ref.watch(campusAuthProvider.select((state) => state.value));
    // An expired session may still show its account's cached dashboard, but a
    // signed-out login screen must not reveal that account's room details.
    final accountScopeIsKnown =
        auth?.isAuthenticated == true || auth?.phase == CampusAuthPhase.expired;
    final rawAccount = accountScopeIsKnown ? auth?.username?.trim() : null;
    final account = rawAccount?.isEmpty == true ? null : rawAccount;
    final store = ref.watch(residencePreferencesStoreProvider);
    return store.load(account);
  }

  Future<void> save(ResidencePreferences value) async {
    final generation = _generation;
    final auth = ref.read(campusAuthProvider).value;
    final canEditAccountLocation = auth?.isAuthenticated == true;
    final rawAccount = canEditAccountLocation ? auth?.username?.trim() : null;
    final account = rawAccount?.isEmpty == true ? null : rawAccount;
    final store = ref.read(residencePreferencesStoreProvider);
    final currentDormitory = state.value?.dormitory;
    final valueToSave = canEditAccountLocation
        ? value
        : value.copyWith(clearDormitory: true);
    final saved = await store.save(account, valueToSave);
    if (ref.mounted && generation == _generation) {
      state = AsyncData(
        canEditAccountLocation || currentDormitory == null
            ? saved
            : saved.copyWith(dormitory: currentDormitory),
      );
    }
  }

  Future<void> dismissDormitoryPrompt() async {
    try {
      await future;
    } on Object {
      // Allow dismissing the prompt even if initial preference read failed.
    }
    if (!ref.mounted) return;
    final generation = _generation;
    final auth = ref.read(campusAuthProvider).value;
    if (auth?.isAuthenticated != true) return;
    final account = auth?.username?.trim();
    if (account == null || account.isEmpty) return;
    final store = ref.read(residencePreferencesStoreProvider);
    if (store case final DormitoryPromptPreferencesStore promptStore) {
      await promptStore.saveDormitoryPromptSkipped(account, true);
      final reloaded = await store.load(account);
      if (ref.mounted && generation == _generation) {
        state = AsyncData(reloaded);
      }
      return;
    }
    final current = state.value ?? await store.load(account);
    final saved = await store.save(
      account,
      current.copyWith(dormitoryPromptSkipped: true),
    );
    if (ref.mounted && generation == _generation) {
      state = AsyncData(saved);
    }
  }
}
