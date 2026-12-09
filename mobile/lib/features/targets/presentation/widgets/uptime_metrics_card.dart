import 'package:flutter/material.dart';

import '../../../../core/theme/colors.dart';
import '../../../../core/theme/typography.dart';
import '../../data/metrics_model.dart';

class UptimeMetricsCard extends StatelessWidget {
  final TargetMetrics? metrics;
  final bool loading;

  const UptimeMetricsCard({super.key, required this.metrics, required this.loading});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('UPTIME', style: AppTypography.microMono.copyWith(color: AppColors.textMuted, letterSpacing: 1.1)),
              const Spacer(),
              if (loading)
                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: _MetricTile(label: '24H', window: metrics?.uptime24h)),
              const SizedBox(width: 10),
              Expanded(child: _MetricTile(label: '7D', window: metrics?.uptime7d)),
              const SizedBox(width: 10),
              Expanded(child: _MetricTile(label: '30D', window: metrics?.uptime30d)),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final MetricWindow? window;
  const _MetricTile({required this.label, required this.window});

  @override
  Widget build(BuildContext context) {
    final pct = window?.uptimePercent;
    final color = _colorFor(pct);
    final value = pct == null ? 'N/A' : '${pct.toStringAsFixed(pct % 1 == 0 ? 0 : 2)}%';
    final detail = window == null || window!.totalChecks == 0
        ? 'No checks'
        : '${window!.successfulChecks}/${window!.totalChecks} ok';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppTypography.microMono.copyWith(color: AppColors.textMuted, fontSize: 9)),
          const SizedBox(height: 8),
          Text(value, style: AppTypography.microMono.copyWith(color: color, fontSize: 20, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(detail, style: AppTypography.caption.copyWith(color: AppColors.textSecondary, fontSize: 11)),
        ],
      ),
    );
  }

  Color _colorFor(double? pct) {
    if (pct == null) return AppColors.paused;
    if (pct > 99) return AppColors.success;
    if (pct >= 95) return AppColors.warning;
    return AppColors.danger;
  }
}
