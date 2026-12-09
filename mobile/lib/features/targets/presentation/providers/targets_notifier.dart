import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/api_client.dart';
import '../../data/target_model.dart';
import '../../data/target_repository.dart';

final targetRepositoryProvider = Provider<TargetRepository>((ref) {
  return TargetRepository();
});

final targetsProvider =
    AutoDisposeAsyncNotifierProvider<TargetsNotifier, List<MonitoredTarget>>(TargetsNotifier.new);

class TargetsNotifier extends AutoDisposeAsyncNotifier<List<MonitoredTarget>> {
  @override
  Future<List<MonitoredTarget>> build() async {
    return _repo.fetchTargets();
  }

  TargetRepository get _repo => ref.read(targetRepositoryProvider);

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => _repo.fetchTargets());
  }

  Future<void> silentRefresh() async {
    final result = await AsyncValue.guard(() => _repo.fetchTargets());
    if (result.hasValue) state = result;
  }

  Future<void> createTarget({
    required String name,
    required String url,
    required int checkIntervalSeconds,
    required int timeoutSeconds,
  }) async {
    final created = await _repo.createTarget(
      name: name,
      url: url,
      checkIntervalSeconds: checkIntervalSeconds,
      timeoutSeconds: timeoutSeconds,
    );
    final current = state.valueOrNull ?? <MonitoredTarget>[];
    state = AsyncData([created, ...current]);
  }

  Future<void> updateTarget({
    required String id,
    String? name,
    String? url,
    int? checkIntervalSeconds,
    int? timeoutSeconds,
    bool? isEnabled,
  }) async {
    final updated = await _repo.updateTarget(
      id: id,
      name: name,
      url: url,
      checkIntervalSeconds: checkIntervalSeconds,
      timeoutSeconds: timeoutSeconds,
      isEnabled: isEnabled,
    );
    _replace(updated);
  }

  Future<void> toggleEnabled(MonitoredTarget target) async {
    final previous = state.valueOrNull ?? <MonitoredTarget>[];
    final optimistic = target.copyWith(isEnabled: !target.isEnabled);
    _replace(optimistic);
    try {
      final updated = await _repo.updateTarget(id: target.id, isEnabled: !target.isEnabled);
      _replace(updated);
    } catch (e) {
      state = AsyncData(previous);
      rethrow;
    }
  }

  Future<void> deleteTarget(String id) async {
    final previous = state.valueOrNull ?? <MonitoredTarget>[];
    state = AsyncData(previous.where((t) => t.id != id).toList());
    try {
      await _repo.deleteTarget(id);
    } catch (e) {
      state = AsyncData(previous);
      rethrow;
    }
  }

  Future<void> triggerCheck(String id) async {
    final check = await _repo.triggerManualCheck(id);
    if (check == null) return;
    final current = state.valueOrNull ?? <MonitoredTarget>[];
    state = AsyncData([
      for (final t in current)
        if (t.id == id) t.copyWith(latestCheck: check) else t,
    ]);
  }

  void _replace(MonitoredTarget updated) {
    final current = state.valueOrNull ?? <MonitoredTarget>[];
    state = AsyncData([
      for (final t in current)
        if (t.id == updated.id) updated else t,
    ]);
  }
}

/// Helper to map API errors to user-facing messages in UI.
String friendlyApiError(Object error, {String fallback = 'Something went wrong.'}) {
  if (error is ApiException) return error.message;
  return fallback;
}
