class CheckResultModel {
  final String id;
  final String targetId;
  final DateTime? checkedAt;
  final DateTime? finishedAt;
  final bool isUp;
  final int? statusCode;
  final int? responseTimeMs;
  final String? outcome;
  final String? failureReason;

  const CheckResultModel({
    required this.id,
    required this.targetId,
    required this.checkedAt,
    required this.finishedAt,
    required this.isUp,
    required this.statusCode,
    required this.responseTimeMs,
    required this.outcome,
    required this.failureReason,
  });

  factory CheckResultModel.fromJson(Map<String, dynamic> json) {
    return CheckResultModel(
      id: (json['id'] ?? '').toString(),
      targetId: (json['target_id'] ?? '').toString(),
      checkedAt: DateTime.tryParse((json['checked_at'] ?? '').toString()),
      finishedAt: DateTime.tryParse((json['finished_at'] ?? '').toString()),
      isUp: json['is_up'] == true,
      statusCode: json['status_code'] is int
          ? json['status_code'] as int
          : int.tryParse('${json['status_code']}'),
      responseTimeMs: json['response_time_ms'] is int
          ? json['response_time_ms'] as int
          : int.tryParse('${json['response_time_ms']}'),
      outcome: json['outcome']?.toString(),
      failureReason: json['failure_reason']?.toString(),
    );
  }
}
