import 'package:flutter/material.dart';

import '../../../../core/theme/colors.dart';
import '../../../../core/theme/typography.dart';
import '../../data/target_model.dart';

class TargetCard extends StatefulWidget {
  final MonitoredTarget target;
  final Future<void> Function() onCheck;
  final Future<void> Function(bool enabled) onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onOpen;

  const TargetCard({
    super.key,
    required this.target,
    required this.onCheck,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
    this.onOpen,
  });

  @override
  State<TargetCard> createState() => _TargetCardState();
}

class _TargetCardState extends State<TargetCard> with SingleTickerProviderStateMixin {
  late final AnimationController _spin;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  Future<void> _handleCheck() async {
    if (_checking) return;
    setState(() => _checking = true);
    _spin.repeat();
    try {
      await widget.onCheck();
    } finally {
      if (mounted) {
        _spin.stop();
        _spin.reset();
        setState(() => _checking = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.target;
    final status = _statusFor(t);

    return Material(
      color: AppColors.transparent,
      child: InkWell(
        onTap: widget.onOpen,
        borderRadius: BorderRadius.circular(8),
        child: Ink(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.border),
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _StatusDot(color: status.color),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                t.name,
                                style: AppTypography.bodyStrong.copyWith(color: AppColors.textPrimary),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            _StatusPill(label: status.label, color: status.color),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          t.url,
                          style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.chevron_right, size: 18, color: AppColors.textMuted),
                ],
              ),
              const SizedBox(height: 14),
              Container(height: 1, color: AppColors.border),
              const SizedBox(height: 12),
              Row(
                children: [
                  _MetaChip(
                    label: 'LATENCY',
                    value: t.latestCheck?.responseTimeMs != null ? '${t.latestCheck!.responseTimeMs}ms' : '--',
                  ),
                  const SizedBox(width: 16),
                  _MetaChip(
                    label: 'HTTP',
                    value: _httpLabel(t),
                  ),
                  const SizedBox(width: 16),
                  _MetaChip(
                    label: 'INTERVAL',
                    value: _intervalLabel(t.checkIntervalSeconds),
                  ),
                  const Spacer(),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _IconAction(
                    tooltip: 'Run check',
                    onTap: _checking ? null : _handleCheck,
                    child: RotationTransition(
                      turns: _spin,
                      child: Icon(
                        Icons.refresh,
                        size: 16,
                        color: _checking ? AppColors.accent : AppColors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  _IconAction(
                    tooltip: 'Edit',
                    onTap: widget.onEdit,
                    child: const Icon(Icons.edit_outlined, size: 16, color: AppColors.textSecondary),
                  ),
                  const SizedBox(width: 4),
                  _IconAction(
                    tooltip: 'Delete',
                    onTap: widget.onDelete,
                    child: const Icon(Icons.delete_outline, size: 16, color: AppColors.danger),
                  ),
                  const Spacer(),
                  Text(
                    t.isEnabled ? 'ENABLED' : 'PAUSED',
                    style: AppTypography.microMono.copyWith(
                      color: t.isEnabled ? AppColors.textSecondary : AppColors.paused,
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 28,
                    child: Switch(
                      value: t.isEnabled,
                      onChanged: (v) => widget.onToggle(v),
                      activeThumbColor: AppColors.accent,
                      activeTrackColor: AppColors.accentMuted,
                      inactiveThumbColor: AppColors.textMuted,
                      inactiveTrackColor: AppColors.surfaceAlt,
                      trackOutlineColor: const WidgetStatePropertyAll(AppColors.border),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  _StatusInfo _statusFor(MonitoredTarget t) {
    if (!t.isEnabled) {
      return const _StatusInfo('PAUSED', AppColors.paused);
    }
    final check = t.latestCheck;
    if (check == null) {
      return const _StatusInfo('PENDING', AppColors.warning);
    }
    if (check.isUp) return const _StatusInfo('UP', AppColors.success);
    return const _StatusInfo('DOWN', AppColors.danger);
  }

  String _httpLabel(MonitoredTarget t) {
    final code = t.latestCheck?.statusCode;
    if (code == null) return '--';
    return '$code';
  }

  String _intervalLabel(int seconds) {
    if (seconds < 60) return '${seconds}s';
    if (seconds % 3600 == 0) return '${seconds ~/ 3600}h';
    if (seconds % 60 == 0) return '${seconds ~/ 60}m';
    return '${seconds}s';
  }
}

class _StatusInfo {
  final String label;
  final Color color;
  const _StatusInfo(this.label, this.color);
}

class _StatusDot extends StatelessWidget {
  final Color color;
  const _StatusDot({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 4),
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(99),
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 6, spreadRadius: 1),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String label;
  final Color color;
  const _StatusPill({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: AppTypography.microMono.copyWith(color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  final String label;
  final String value;
  const _MetaChip({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTypography.microMono.copyWith(color: AppColors.textMuted, fontSize: 9)),
        const SizedBox(height: 2),
        Text(value, style: AppTypography.microMono.copyWith(color: AppColors.textPrimary)),
      ],
    );
  }
}

class _IconAction extends StatelessWidget {
  final String tooltip;
  final VoidCallback? onTap;
  final Widget child;
  const _IconAction({required this.tooltip, required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      icon: child,
      iconSize: 16,
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      padding: const EdgeInsets.all(8),
      style: IconButton.styleFrom(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: const BorderSide(color: AppColors.border),
        ),
        backgroundColor: AppColors.surfaceAlt,
      ),
    );
  }
}
