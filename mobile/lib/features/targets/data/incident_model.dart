class IncidentModel {
  final String id;
  final String targetId;
  final DateTime? startedAt;
  final DateTime? resolvedAt;
  final int? durationSeconds;
  final String? cause;
  final String? lastError;
  final bool isOpen;

  const IncidentModel({
    required this.id,
    required this.targetId,
    required this.startedAt,
    required this.resolvedAt,
    required this.durationSeconds,
    required this.cause,
    required this.lastError,
    required this.isOpen,
  });

  factory IncidentModel.fromJson(Map<String, dynamic> json) {
    final resolvedAt = DateTime.tryParse((json['resolved_at'] ?? '').toString());
    return IncidentModel(
      id: (json['id'] ?? '').toString(),
      targetId: (json['target_id'] ?? '').toString(),
      startedAt: DateTime.tryParse((json['started_at'] ?? '').toString()),
      resolvedAt: resolvedAt,
      durationSeconds: json['duration_seconds'] is int
          ? json['duration_seconds'] as int
          : int.tryParse('${json['duration_seconds']}'),
      cause: json['cause']?.toString(),
      lastError: json['last_error']?.toString(),
      isOpen: json['is_open'] == true || (json.containsKey('resolved_at') && resolvedAt == null),
    );
  }
}
