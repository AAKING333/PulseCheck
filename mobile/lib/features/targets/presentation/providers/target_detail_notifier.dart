import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/check_result_model.dart';
import '../../data/incident_model.dart';
import '../../data/metrics_model.dart';
import '../../data/target_model.dart';
import '../../data/target_repository.dart';
import 'targets_notifier.dart';

class TargetDetailState {
  final MonitoredTarget? target;
  final TargetMetrics? metrics;
  final List<IncidentModel> incidents;
  final List<CheckResultModel> checks;
  final bool isLoading;
  final bool isRefreshing;
  final bool loadingMoreChecks;
  final bool hasMoreChecks;
  final int checksPage;
  final String? error;

  const TargetDetailState({
    required this.target,
    required this.metrics,
    required this.incidents,
    required this.checks,
    required this.isLoading,
    required this.isRefreshing,
    required this.loadingMoreChecks,
    required this.hasMoreChecks,
    required this.checksPage,
    required this.error,
  });

  factory TargetDetailState.initial() => const TargetDetailState(
        target: null,
        metrics: null,
        incidents: [],
        checks: [],
        isLoading: true,
        isRefreshing: false,
        loadingMoreChecks: false,
        hasMoreChecks: false,
        checksPage: 1,
        error: null,
      );

  TargetDetailState copyWith({
    MonitoredTarget? target,
    TargetMetrics? metrics,
    List<IncidentModel>? incidents,
    List<CheckResultModel>? checks,
    bool? isLoading,
    bool? isRefreshing,
    bool? loadingMoreChecks,
    bool? hasMoreChecks,
    int? checksPage,
    String? error,
    bool clearError = false,
  }) {
    return TargetDetailState(
      target: target ?? this.target,
      metrics: metrics ?? this.metrics,
      incidents: incidents ?? this.incidents,
      checks: checks ?? this.checks,
      isLoading: isLoading ?? this.isLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      loadingMoreChecks: loadingMoreChecks ?? this.loadingMoreChecks,
      hasMoreChecks: hasMoreChecks ?? this.hasMoreChecks,
      checksPage: checksPage ?? this.checksPage,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

final targetDetailProvider = AutoDisposeNotifierProviderFamily<TargetDetailNotifier, TargetDetailState, String>(
  TargetDetailNotifier.new,
);

class TargetDetailNotifier extends AutoDisposeFamilyNotifier<TargetDetailState, String> {
  TargetRepository get _repo => ref.read(targetRepositoryProvider);

  @override
  TargetDetailState build(String arg) {
    // Kick off initial load.
    Future.microtask(load);
    return TargetDetailState.initial();
  }

  String get targetId => arg;

  static const int _pageSize = 20;

  Future<void> load() async {
    state = state.copyWith(isLoading: state.target == null, clearError: true);
    try {
      final results = await Future.wait([
        _repo.fetchTarget(targetId),
        _repo.fetchMetrics(targetId),
        _repo.fetchIncidents(targetId),
        _repo.fetchChecks(targetId, page: 1, perPage: _pageSize),
      ]);
      final checks = results[3] as List<CheckResultModel>;
      state = state.copyWith(
        target: results[0] as MonitoredTarget,
        metrics: results[1] as TargetMetrics,
        incidents: results[2] as List<IncidentModel>,
        checks: checks,
        isLoading: false,
        isRefreshing: false,
        checksPage: 1,
        hasMoreChecks: checks.length == _pageSize,
        loadingMoreChecks: false,
        clearError: true,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, isRefreshing: false, loadingMoreChecks: false, error: friendlyApiError(e, fallback: 'Could not load target details.'));
    }
  }

  Future<void> loadMoreChecks() async {
    if (state.isLoading || state.isRefreshing || state.loadingMoreChecks || !state.hasMoreChecks) return;
    state = state.copyWith(loadingMoreChecks: true);
    try {
      final nextPage = state.checksPage + 1;
      final more = await _repo.fetchChecks(targetId, page: nextPage, perPage: _pageSize);
      state = state.copyWith(
        checks: [...state.checks, ...more],
        checksPage: nextPage,
        hasMoreChecks: more.length == _pageSize,
        loadingMoreChecks: false,
      );
    } catch (e) {
      state = state.copyWith(loadingMoreChecks: false, error: friendlyApiError(e, fallback: 'Could not load more checks.'));
    }
  }

  Future<void> refresh() async {
    state = state.copyWith(isRefreshing: true, clearError: true);
    await load();
  }

  Future<void> runManualCheck() async {
    final target = state.target;
    if (target == null) return;
    await ref.read(targetsProvider.notifier).triggerCheck(target.id);
    // Reload detail data (metrics/checks/incidents) after manual check.
    await load();
  }
}


