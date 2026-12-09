import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';


import '../../../../core/theme/colors.dart';
import '../../../../core/theme/typography.dart';
import '../../../auth/data/auth_notifier.dart';
import '../../data/target_model.dart';
import '../providers/targets_notifier.dart';
import '../widgets/add_edit_target_modal.dart';
import '../widgets/delete_target_dialog.dart';
import '../widgets/target_card.dart';
import 'target_detail_screen.dart';

class TargetListScreen extends ConsumerWidget {
  const TargetListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authNotifierProvider);
    final targetsAsync = ref.watch(targetsProvider);

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.accent,
          backgroundColor: AppColors.surface,
          onRefresh: () => ref.read(targetsProvider.notifier).refresh(),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                  child: _Header(
                    email: auth.user?.email ?? '',
                    displayName: auth.user?.displayName,
                    onSignOut: () => ref.read(authNotifierProvider.notifier).logout(),
                    onAdd: () => _openAdd(context, ref),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                  child: _OverviewRow(targets: targetsAsync.valueOrNull ?? const []),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
                  child: Row(
                    children: [
                      Text('TARGETS', style: AppTypography.microMono.copyWith(
                        color: AppColors.textMuted, letterSpacing: 1.2)),
                      const Spacer(),
                      Text(
                        '${targetsAsync.valueOrNull?.length ?? 0} registered',
                        style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ),
              ..._buildBody(context, ref, targetsAsync),
              const SliverToBoxAdapter(child: SizedBox(height: 96)),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openAdd(context, ref),
        backgroundColor: AppColors.accent,
        foregroundColor: AppColors.onAccent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: const Icon(Icons.add),
      ),
    );
  }

  List<Widget> _buildBody(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<MonitoredTarget>> targetsAsync,
  ) {
    return targetsAsync.when(
      loading: () => [
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverList.separated(
            itemCount: 4,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (_, _) => const _SkeletonCard(),
          ),
        ),
      ],
      error: (err, _) => [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _ErrorState(
              message: friendlyApiError(err, fallback: 'Could not load targets.'),
              onRetry: () => ref.read(targetsProvider.notifier).refresh(),
            ),
          ),
        ),
      ],
      data: (targets) {
        if (targets.isEmpty) {
          return [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _EmptyState(onAdd: () => _openAdd(context, ref)),
              ),
            ),
          ];
        }
        return [
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            sliver: SliverList.separated(
              itemCount: targets.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final target = targets[index];
                return TargetCard(
                  target: target,
                  onCheck: () => _runCheck(context, ref, target),
                  onToggle: (_) => _toggle(context, ref, target),
                  onEdit: () => _openEdit(context, ref, target),
                  onDelete: () => _confirmDelete(context, ref, target),
                  onOpen: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => TargetDetailScreen(target: target),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ];
      },
    );
  }

  Future<void> _openAdd(BuildContext context, WidgetRef ref) async {
    final result = await showAddEditTargetModal(context);
    if (result == null) return;
    try {
      await ref.read(targetsProvider.notifier).createTarget(
            name: result.name,
            url: result.url,
            checkIntervalSeconds: result.checkIntervalSeconds,
            timeoutSeconds: result.timeoutSeconds,
          );
      if (context.mounted) _toast(context, 'Target added.');
    } catch (e) {
      if (context.mounted) _toast(context, friendlyApiError(e, fallback: 'Failed to add target.'), error: true);
    }
  }

  Future<void> _openEdit(BuildContext context, WidgetRef ref, MonitoredTarget target) async {
    final result = await showAddEditTargetModal(context, existing: target);
    if (result == null) return;
    try {
      await ref.read(targetsProvider.notifier).updateTarget(
            id: target.id,
            name: result.name,
            url: result.url,
            checkIntervalSeconds: result.checkIntervalSeconds,
            timeoutSeconds: result.timeoutSeconds,
            isEnabled: result.isEnabled,
          );
      if (context.mounted) _toast(context, 'Target updated.');
    } catch (e) {
      if (context.mounted) _toast(context, friendlyApiError(e, fallback: 'Failed to update target.'), error: true);
    }
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref, MonitoredTarget target) async {
    final confirmed = await showDeleteTargetDialog(context, target);
    if (!confirmed) return;
    try {
      await ref.read(targetsProvider.notifier).deleteTarget(target.id);
      if (context.mounted) _toast(context, 'Target deleted.');
    } catch (e) {
      if (context.mounted) _toast(context, friendlyApiError(e, fallback: 'Failed to delete target.'), error: true);
    }
  }

  Future<void> _toggle(BuildContext context, WidgetRef ref, MonitoredTarget target) async {
    try {
      await ref.read(targetsProvider.notifier).toggleEnabled(target);
    } catch (e) {
      if (context.mounted) _toast(context, friendlyApiError(e, fallback: 'Failed to update target.'), error: true);
    }
  }

  Future<void> _runCheck(BuildContext context, WidgetRef ref, MonitoredTarget target) async {
    try {
      await ref.read(targetsProvider.notifier).triggerCheck(target.id);
      if (context.mounted) _toast(context, 'Check completed.');
    } catch (e) {
      if (context.mounted) _toast(context, friendlyApiError(e, fallback: 'Check failed.'), error: true);
    }
  }

  void _toast(BuildContext context, String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message, style: AppTypography.body.copyWith(
        color: error ? AppColors.danger : AppColors.textPrimary)),
      backgroundColor: error ? AppColors.dangerMuted : AppColors.surfaceAlt,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: error ? AppColors.danger.withValues(alpha: 0.4) : AppColors.border),
      ),
    ));
  }
}

class _Header extends StatelessWidget {
  final String email;
  final String? displayName;
  final VoidCallback onSignOut;
  final VoidCallback onAdd;

  const _Header({
    required this.email,
    required this.displayName,
    required this.onSignOut,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 10),
            Text('PULSECHECK', style: AppTypography.microMono.copyWith(color: AppColors.accent, letterSpacing: 1.6, fontSize: 11)),
            const Spacer(),
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  (displayName != null && displayName!.trim().isNotEmpty) ? displayName! : email,
                  style: AppTypography.microMono.copyWith(color: AppColors.textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              onPressed: onSignOut,
              tooltip: 'Sign out',
              icon: const Icon(Icons.logout, size: 16, color: AppColors.textSecondary),
              style: IconButton.styleFrom(
                backgroundColor: AppColors.surface,
                side: const BorderSide(color: AppColors.border),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Targets', style: AppTypography.display),
                  const SizedBox(height: 6),
                  Text(
                    'Monitor endpoint availability and response health.',
                    style: AppTypography.body.copyWith(color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            OutlinedButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Add target'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
            ),
          ],
        ),
      ],
    );
  }
}

class _OverviewRow extends StatelessWidget {
  final List<MonitoredTarget> targets;
  const _OverviewRow({required this.targets});

  @override
  Widget build(BuildContext context) {
    final total = targets.length;
    final up = targets.where((t) => t.isEnabled && t.latestCheck?.isUp == true).length;
    final down = targets.where((t) => t.isEnabled && t.latestCheck?.isUp == false).length;
    final paused = targets.where((t) => !t.isEnabled).length;

    return Row(
      children: [
        Expanded(child: _StatPill(label: 'TOTAL', value: '$total', color: AppColors.accent)),
        const SizedBox(width: 8),
        Expanded(child: _StatPill(label: 'UP', value: '$up', color: AppColors.success)),
        const SizedBox(width: 8),
        Expanded(child: _StatPill(label: 'DOWN', value: '$down', color: AppColors.danger)),
        const SizedBox(width: 8),
        Expanded(child: _StatPill(label: 'PAUSED', value: '$paused', color: AppColors.paused)),
      ],
    );
  }
}

class _StatPill extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _StatPill({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppTypography.microMono.copyWith(color: AppColors.textMuted, fontSize: 9)),
          const SizedBox(height: 6),
          Text(value, style: AppTypography.title.copyWith(color: color, fontSize: 20)),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onAdd;
  const _EmptyState({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: AppColors.accentMuted,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.accent.withValues(alpha: 0.3)),
            ),
            child: const Icon(Icons.radar_outlined, color: AppColors.accent, size: 26),
          ),
          const SizedBox(height: 16),
          Text('No targets registered yet', style: AppTypography.title),
          const SizedBox(height: 8),
          Text(
            'Add an HTTP or HTTPS endpoint to start monitoring uptime, latency, and incidents.',
            textAlign: TextAlign.center,
            style: AppTypography.body.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add, size: 16),
            label: const Text('Add your first endpoint'),
          ),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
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
              const Icon(Icons.error_outline, color: AppColors.danger, size: 18),
              const SizedBox(width: 8),
              Text('Could not load targets', style: AppTypography.bodyStrong),
            ],
          ),
          const SizedBox(height: 8),
          Text(message, style: AppTypography.caption.copyWith(color: AppColors.textSecondary)),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh, size: 14),
            label: const Text('Retry'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
          ),
        ],
      ),
    );
  }
}

class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard();

  @override
  Widget build(BuildContext context) {
    return Container(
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
              _bone(8, 8, radius: 99),
              const SizedBox(width: 10),
              Expanded(child: _bone(double.infinity, 14)),
              const SizedBox(width: 12),
              _bone(52, 22),
            ],
          ),
          const SizedBox(height: 10),
          _bone(220, 10),
          const SizedBox(height: 16),
          Row(children: [
            _bone(56, 28), const SizedBox(width: 16), _bone(56, 28), const SizedBox(width: 16), _bone(56, 28),
          ]),
        ],
      ),
    );
  }

  Widget _bone(double w, double h, {double radius = 4}) {
    return Container(
      width: w == double.infinity ? null : w,
      height: h,
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

