import '../../../core/api_client.dart';
import 'check_result_model.dart';
import 'incident_model.dart';
import 'latest_check_model.dart';
import 'metrics_model.dart';
import 'target_model.dart';

class TargetRepository {
  TargetRepository({ApiClient? apiClient}) : _api = apiClient ?? ApiClient();

  final ApiClient _api;

  Future<List<MonitoredTarget>> fetchTargets() async {
    final response = await _api.get('/targets', auth: true);
    final data = response['data'] as Map<String, dynamic>? ?? {};
    final items = data['targets'] as List<dynamic>? ?? const [];
    return items
        .whereType<Map<String, dynamic>>()
        .map(MonitoredTarget.fromJson)
        .toList();
  }

  Future<MonitoredTarget> fetchTarget(String id) async {
    final response = await _api.get('/targets/$id', auth: true);
    final data = response['data'] as Map<String, dynamic>? ?? {};
    return MonitoredTarget.fromJson(data['target'] as Map<String, dynamic>? ?? {});
  }

  Future<MonitoredTarget> createTarget({
    required String name,
    required String url,
    required int checkIntervalSeconds,
    required int timeoutSeconds,
    bool isEnabled = true,
  }) async {
    final response = await _api.post('/targets', auth: true, body: {
      'name': name.trim(),
      'url': url.trim(),
      'check_interval_seconds': checkIntervalSeconds,
      'timeout_seconds': timeoutSeconds,
      'is_enabled': isEnabled,
    });
    final data = response['data'] as Map<String, dynamic>? ?? {};
    return MonitoredTarget.fromJson(data['target'] as Map<String, dynamic>? ?? {});
  }

  Future<MonitoredTarget> updateTarget({
    required String id,
    String? name,
    String? url,
    int? checkIntervalSeconds,
    int? timeoutSeconds,
    bool? isEnabled,
  }) async {
    final body = <String, dynamic>{};
    if (name != null) body['name'] = name.trim();
    if (url != null) body['url'] = url.trim();
    if (checkIntervalSeconds != null) body['check_interval_seconds'] = checkIntervalSeconds;
    if (timeoutSeconds != null) body['timeout_seconds'] = timeoutSeconds;
    if (isEnabled != null) body['is_enabled'] = isEnabled;

    final response = await _api.put('/targets/$id', auth: true, body: body);
    final data = response['data'] as Map<String, dynamic>? ?? {};
    return MonitoredTarget.fromJson(data['target'] as Map<String, dynamic>? ?? {});
  }

  Future<void> deleteTarget(String id) async {
    await _api.delete('/targets/$id', auth: true);
  }

  Future<LatestCheck?> triggerManualCheck(String id) async {
    final response = await _api.post('/targets/$id/check', auth: true);
    final data = response['data'] as Map<String, dynamic>? ?? {};
    final check = data['check'] as Map<String, dynamic>?;
    if (check == null) return null;
    return LatestCheck.fromJson({
      'checked_at': check['checked_at'],
      'is_up': check['is_up'],
      'status_code': check['status_code'],
      'response_time_ms': check['response_time_ms'],
      'failure_reason': check['failure_reason'],
    });
  }

  Future<List<CheckResultModel>> fetchChecks(String targetId, {int page = 1, int perPage = 20}) async {
    final response = await _api.get('/targets/$targetId/checks?page=$page&per_page=$perPage', auth: true);
    final data = response['data'] as Map<String, dynamic>? ?? {};
    final items = data['checks'] as List<dynamic>? ?? const [];
    return items.whereType<Map<String, dynamic>>().map(CheckResultModel.fromJson).toList();
  }

  Future<List<IncidentModel>> fetchIncidents(String targetId, {String status = 'all'}) async {
    final response = await _api.get('/targets/$targetId/incidents?status=$status', auth: true);
    final data = response['data'] as Map<String, dynamic>? ?? {};
    final items = data['incidents'] as List<dynamic>? ?? const [];
    return items.whereType<Map<String, dynamic>>().map(IncidentModel.fromJson).toList();
  }

  Future<TargetMetrics> fetchMetrics(String targetId) async {
    final response = await _api.get('/targets/$targetId/metrics', auth: true);
    final data = response['data'] as Map<String, dynamic>? ?? {};
    return TargetMetrics.fromJson(data);
  }
}
