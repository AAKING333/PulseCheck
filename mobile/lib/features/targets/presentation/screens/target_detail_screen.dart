import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/colors.dart';
import '../../../../core/theme/typography.dart';
import '../../data/target_model.dart';
import '../providers/target_detail_notifier.dart';
import '../providers/targets_notifier.dart';
import '../widgets/check_history_list.dart';
import '../widgets/incident_timeline_widget.dart';
import '../widgets/uptime_metrics_card.dart';

class TargetDetailScreen extends ConsumerWidget {
  final MonitoredTarget target;
  const TargetDetailScreen({super.key, required this.target});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(targetDetailProvider(target.id));
    final notifier = ref.read(targetDetailProvider(target.id).notifier);
    final t = state.target ?? target;

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.accent,
          backgroundColor: AppColors.surface,
          onRefresh: notifier.refresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: _Header(
                    target: t,
                    onBack: () => Navigator.of(context).maybePop(),
                    onRunCheck: () async {
                      try {
                        await notifier.runManualCheck();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text('Check completed.', style: AppTypography.body.copyWith(color: AppColors.textPrimary)),
                            backgroundColor: AppColors.surfaceAlt,
                          ));
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(friendlyApiError(e, fallback: 'Check failed.'), style: AppTypography.body.copyWith(color: AppColors.danger)),
                            backgroundColor: AppColors.dangerMuted,
                          ));
                        }
                      }
                    },
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                  child: state.error != null && state.target == null
                      ? _ErrorCard(message: state.error!, onRetry: notifier.load)
                      : UptimeMetricsCard(metrics: state.metrics, loading: state.isLoading && state.metrics == null),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: state.isLoading && state.target == null
                      ? const _SkeletonBlock(height: 160)
                      : IncidentTimelineWidget(incidents: state.incidents),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  child: state.isLoading && state.target == null
                      ? const _SkeletonBlock(height: 220)
                      : CheckHistoryList(
                          checks: state.checks,
                          hasMore: state.hasMoreChecks,
                          loadingMore: state.loadingMoreChecks,
                          onLoadMore: notifier.loadMoreChecks,
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final MonitoredTarget target;
  final VoidCallback onBack;
  final Future<void> Function() onRunCheck;
  const _Header({required this.target, required this.onBack, required this.onRunCheck});

  @override
  Widget build(BuildContext context) {
    final status = _statusFor(target);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconButton(
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back, size: 18, color: AppColors.textPrimary),
              style: IconButton.styleFrom(
                backgroundColor: AppColors.surface,
                side: const BorderSide(color: AppColors.border),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(width: 8, height: 8, decoration: BoxDecoration(color: status.color, borderRadius: BorderRadius.circular(99))),
                      const SizedBox(width: 8),
                      Expanded(child: Text(target.name, style: AppTypography.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(target.url, style: AppTypography.caption.copyWith(color: AppColors.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            const SizedBox(width: 12),
            OutlinedButton.icon(
              onPressed: () => onRunCheck(),
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Check'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _pill(status.label, status.color),
            const SizedBox(width: 8),
            _pill(target.isEnabled ? 'ENABLED' : 'PAUSED', target.isEnabled ? AppColors.info : AppColors.paused),
          ],
        ),
      ],
    );
  }

  Widget _pill(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(label, style: AppTypography.microMono.copyWith(color: color, fontWeight: FontWeight.w600)),
    );
  }

  _StatusInfo _statusFor(MonitoredTarget t) {
    if (!t.isEnabled) return const _StatusInfo('PAUSED', AppColors.paused);
    final check = t.latestCheck;
    if (check == null) return const _StatusInfo('PENDING', AppColors.warning);
    if (check.isUp) return const _StatusInfo('UP', AppColors.success);
    return const _StatusInfo('DOWN', AppColors.danger);
  }
}

class _StatusInfo {
  final String label;
  final Color color;
  const _StatusInfo(this.label, this.color);
}

class _ErrorCard extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorCard({required this.message, required this.onRetry});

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
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Could not load details', style: AppTypography.bodyStrong),
        const SizedBox(height: 6),
        Text(message, style: AppTypography.caption.copyWith(color: AppColors.textSecondary)),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
      ]),
    );
  }
}

class _SkeletonBlock extends StatelessWidget {
  final double height;
  const _SkeletonBlock({required this.height});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
    );
  }
}


