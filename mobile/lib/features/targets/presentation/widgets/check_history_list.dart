import 'package:flutter/material.dart';

import '../../../../core/theme/colors.dart';
import '../../../../core/theme/typography.dart';
import '../../data/check_result_model.dart';

class CheckHistoryList extends StatelessWidget {
  final List<CheckResultModel> checks;
  final bool hasMore;
  final bool loadingMore;
  final VoidCallback? onLoadMore;

  const CheckHistoryList({
    super.key,
    required this.checks,
    this.hasMore = false,
    this.loadingMore = false,
    this.onLoadMore,
  });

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
              Text('RECENT CHECKS', style: AppTypography.microMono.copyWith(color: AppColors.textMuted, letterSpacing: 1.1)),
              const Spacer(),
              Text('${checks.length} shown', style: AppTypography.caption.copyWith(color: AppColors.textSecondary)),
            ],
          ),
          const SizedBox(height: 14),
          if (checks.isEmpty)
            Text('No checks recorded yet.', style: AppTypography.body.copyWith(color: AppColors.textSecondary))
          else
            ...[
              for (int i = 0; i < checks.length; i++) ...[
                _CheckRow(check: checks[i]),
                if (i != checks.length - 1)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 10),
                    child: Divider(height: 1, color: AppColors.border),
                  ),
              ],
              if (hasMore) ...[
                const SizedBox(height: 14),
                OutlinedButton(
                  onPressed: loadingMore ? null : onLoadMore,
                  child: loadingMore
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Load more'),
                ),
              ],
            ],
        ],
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  final CheckResultModel check;
  const _CheckRow({required this.check});

  @override
  Widget build(BuildContext context) {
    final ok = check.isUp;
    final color = ok ? AppColors.success : AppColors.danger;
    final status = _httpLabel(check);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(top: 4),
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(99)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(_fmt(check.checkedAt), style: AppTypography.caption.copyWith(color: AppColors.textPrimary)),
                  const Spacer(),
                  Text(check.responseTimeMs != null ? '${check.responseTimeMs}ms' : '--', style: AppTypography.microMono.copyWith(color: AppColors.textSecondary)),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  _badge(status, color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      ok ? (check.outcome ?? 'up') : (check.failureReason ?? check.outcome ?? 'down'),
                      style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _badge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(text, style: AppTypography.microMono.copyWith(color: color, fontWeight: FontWeight.w600)),
    );
  }

  String _httpLabel(CheckResultModel c) {
    final code = c.statusCode;
    if (code != null) {
      const labels = <int, String>{
        200: '200 OK',
        201: '201 Created',
        204: '204 No Content',
        301: '301 Redirect',
        302: '302 Redirect',
        400: '400 Bad Request',
        401: '401 Unauthorized',
        403: '403 Forbidden',
        404: '404 Not Found',
        429: '429 Rate Limited',
        500: '500 Internal Error',
        502: '502 Bad Gateway',
        503: '503 Unavailable',
        504: '504 Timeout',
      };
      return labels[code] ?? '$code Error';
    }
    if (c.isUp) return 'UP';
    return 'ERR';
  }

  String _fmt(DateTime? dt) {
    if (dt == null) return '--';
    final local = dt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${local.month}/${local.day} ${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
  }
}


