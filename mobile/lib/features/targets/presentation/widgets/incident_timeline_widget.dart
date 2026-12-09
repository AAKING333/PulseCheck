import 'package:flutter/material.dart';

import '../../../../core/theme/colors.dart';
import '../../../../core/theme/typography.dart';
import '../../data/incident_model.dart';

class IncidentTimelineWidget extends StatelessWidget {
  final List<IncidentModel> incidents;
  const IncidentTimelineWidget({super.key, required this.incidents});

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
              Text('INCIDENTS', style: AppTypography.microMono.copyWith(color: AppColors.textMuted, letterSpacing: 1.1)),
              const Spacer(),
              Text('${incidents.length} total', style: AppTypography.caption.copyWith(color: AppColors.textSecondary)),
            ],
          ),
          const SizedBox(height: 14),
          if (incidents.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.successMuted,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.success.withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.verified_outlined, color: AppColors.success, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('No downtime recorded for this target.', style: AppTypography.body.copyWith(color: AppColors.textPrimary)),
                  ),
                ],
              ),
            )
          else
            ...[
              for (int i = 0; i < incidents.length; i++) ...[
                _IncidentTile(incident: incidents[i]),
                if (i != incidents.length - 1) const SizedBox(height: 10),
              ],
            ],
        ],
      ),
    );
  }
}

class _IncidentTile extends StatelessWidget {
  final IncidentModel incident;
  const _IncidentTile({required this.incident});

  @override
  Widget build(BuildContext context) {
    final open = incident.isOpen;
    final color = open ? AppColors.danger : AppColors.paused;
    final duration = _durationLabel(incident);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: open ? AppColors.dangerMuted : AppColors.bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: open ? AppColors.danger.withValues(alpha: 0.5) : AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(99))),
              const SizedBox(width: 8),
              Text(open ? 'OPEN INCIDENT' : 'RESOLVED', style: AppTypography.microMono.copyWith(color: color, fontWeight: FontWeight.w600)),
              const Spacer(),
              Text(duration, style: AppTypography.microMono.copyWith(color: AppColors.textSecondary)),
            ],
          ),
          const SizedBox(height: 10),
          _row('Started', _fmt(incident.startedAt)),
          const SizedBox(height: 4),
          _row('Resolved', incident.resolvedAt == null ? 'Still ongoing' : _fmt(incident.resolvedAt)),
          if ((incident.cause ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            _badge(incident.cause!),
          ],
          if ((incident.lastError ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(incident.lastError!, style: AppTypography.caption.copyWith(color: AppColors.textSecondary)),
          ],
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Row(
      children: [
        SizedBox(width: 62, child: Text(label.toUpperCase(), style: AppTypography.microMono.copyWith(color: AppColors.textMuted, fontSize: 9))),
        Expanded(child: Text(value, style: AppTypography.caption.copyWith(color: AppColors.textPrimary))),
      ],
    );
  }

  Widget _badge(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(text, style: AppTypography.microMono.copyWith(color: AppColors.textSecondary)),
    );
  }

  String _durationLabel(IncidentModel i) {
    final seconds = i.durationSeconds ?? (i.startedAt == null ? null : DateTime.now().toUtc().difference(i.startedAt!).inSeconds);
    if (seconds == null) return '--';
    final d = Duration(seconds: seconds < 0 ? 0 : seconds);
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    if (h > 0) return '${h}h ${m}m ${s}s';
    if (m > 0) return '${m}m ${s}s';
    return '${s}s';
  }

  String _fmt(DateTime? dt) {
    if (dt == null) return '--';
    final local = dt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} ${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
  }
}
