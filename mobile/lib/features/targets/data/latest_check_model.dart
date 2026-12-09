class LatestCheck {
  final DateTime? checkedAt;
  final bool isUp;
  final int? statusCode;
  final int? responseTimeMs;
  final String? failureReason;

  const LatestCheck({
    required this.checkedAt,
    required this.isUp,
    required this.statusCode,
    required this.responseTimeMs,
    required this.failureReason,
  });

  factory LatestCheck.fromJson(Map<String, dynamic> json) {
    return LatestCheck(
      checkedAt: DateTime.tryParse((json['checked_at'] ?? '').toString()),
      isUp: json['is_up'] == true,
      statusCode: json['status_code'] is int ? json['status_code'] as int : int.tryParse('${json['status_code']}'),
      responseTimeMs: json['response_time_ms'] is int
          ? json['response_time_ms'] as int
          : int.tryParse('${json['response_time_ms']}'),
      failureReason: json['failure_reason']?.toString(),
    );
  }
}
