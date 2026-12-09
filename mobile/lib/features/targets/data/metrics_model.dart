class MetricWindow {
  final int totalChecks;
  final int successfulChecks;
  final int failedChecks;
  final double? uptimePercent;

  const MetricWindow({
    required this.totalChecks,
    required this.successfulChecks,
    required this.failedChecks,
    required this.uptimePercent,
  });

  factory MetricWindow.fromJson(Map<String, dynamic> json) {
    final raw = json['uptime_percent'];
    return MetricWindow(
      totalChecks: (json['total_checks'] as num?)?.toInt() ?? int.tryParse('${json['total_checks']}') ?? 0,
      successfulChecks: (json['successful_checks'] as num?)?.toInt() ?? int.tryParse('${json['successful_checks']}') ?? 0,
      failedChecks: (json['failed_checks'] as num?)?.toInt() ?? int.tryParse('${json['failed_checks']}') ?? 0,
      uptimePercent: raw == null ? null : (raw as num?)?.toDouble() ?? double.tryParse('$raw'),
    );
  }
}

class TargetMetrics {
  final MetricWindow? uptime24h;
  final MetricWindow? uptime7d;
  final MetricWindow? uptime30d;
  final int totalChecks;
  final bool hasOpenIncident;

  const TargetMetrics({
    required this.uptime24h,
    required this.uptime7d,
    required this.uptime30d,
    required this.totalChecks,
    required this.hasOpenIncident,
  });

  factory TargetMetrics.fromJson(Map<String, dynamic> json) {
    final metrics = (json['metrics'] as Map<String, dynamic>? ?? const {});
    MetricWindow? pick(String key) {
      final v = metrics[key];
      if (v is Map<String, dynamic>) return MetricWindow.fromJson(v);
      return null;
    }
    final m24 = pick('24h');
    final m7 = pick('7d');
    final m30 = pick('30d');
    // Derive total from available windows (prefer 30d) for display when needed.
    final total = m30?.totalChecks ?? m7?.totalChecks ?? m24?.totalChecks ?? 0;
    return TargetMetrics(
      uptime24h: m24,
      uptime7d: m7,
      uptime30d: m30,
      totalChecks: total,
      hasOpenIncident: json['has_open_incident'] == true,
    );
  }
}
