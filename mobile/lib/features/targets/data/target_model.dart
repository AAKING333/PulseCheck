import 'latest_check_model.dart';

class MonitoredTarget {
  final String id;
  final String name;
  final String url;
  final bool isEnabled;
  final int checkIntervalSeconds;
  final int timeoutSeconds;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final LatestCheck? latestCheck;

  const MonitoredTarget({
    required this.id,
    required this.name,
    required this.url,
    required this.isEnabled,
    required this.checkIntervalSeconds,
    required this.timeoutSeconds,
    required this.createdAt,
    required this.updatedAt,
    required this.latestCheck,
  });

  factory MonitoredTarget.fromJson(Map<String, dynamic> json) {
    final latest = json['latest_check'];
    return MonitoredTarget(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      url: (json['url'] ?? '').toString(),
      isEnabled: json['is_enabled'] == true,
      checkIntervalSeconds: json['check_interval_seconds'] is int
          ? json['check_interval_seconds'] as int
          : int.tryParse('${json['check_interval_seconds']}') ?? 300,
      timeoutSeconds: json['timeout_seconds'] is int
          ? json['timeout_seconds'] as int
          : int.tryParse('${json['timeout_seconds']}') ?? 5,
      createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()),
      updatedAt: DateTime.tryParse((json['updated_at'] ?? '').toString()),
      latestCheck: latest is Map<String, dynamic> ? LatestCheck.fromJson(latest) : null,
    );
  }

  MonitoredTarget copyWith({
    String? name,
    String? url,
    bool? isEnabled,
    int? checkIntervalSeconds,
    int? timeoutSeconds,
    DateTime? updatedAt,
    LatestCheck? latestCheck,
    bool clearLatestCheck = false,
  }) {
    return MonitoredTarget(
      id: id,
      name: name ?? this.name,
      url: url ?? this.url,
      isEnabled: isEnabled ?? this.isEnabled,
      checkIntervalSeconds: checkIntervalSeconds ?? this.checkIntervalSeconds,
      timeoutSeconds: timeoutSeconds ?? this.timeoutSeconds,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      latestCheck: clearLatestCheck ? null : (latestCheck ?? this.latestCheck),
    );
  }
}
