import 'package:flutter/material.dart';

/// Semantic color tokens for PulseCheck dark UI.
/// Do not use ad-hoc hex values in widgets; import this file instead.
abstract final class AppColors {
  // Surfaces & structure
  static const Color bg = Color(0xFF0B0F17);
  static const Color surface = Color(0xFF141A25);
  static const Color surfaceAlt = Color(0xFF1E2638);
  static const Color border = Color(0xFF2A3447);
  static const Color borderStrong = Color(0xFF3A4761);

  // Brand / accent
  static const Color accent = Color(0xFF00F0FF);
  static const Color accentActive = Color(0xFF00D8E6);
  static const Color accentMuted = Color(0x1F00F0FF); // 12%
  static const Color onAccent = Color(0xFF0B0F17);

  // Status semantics
  static const Color success = Color(0xFF10B981);
  static const Color successMuted = Color(0x1F10B981);
  static const Color warning = Color(0xFFF59E0B);
  static const Color warningMuted = Color(0x1FF59E0B);
  static const Color danger = Color(0xFFEF4444);
  static const Color dangerMuted = Color(0x1FEF4444);
  static const Color paused = Color(0xFF6B7280);
  static const Color pausedMuted = Color(0x1F6B7280);
  static const Color info = Color(0xFF38BDF8);
  static const Color infoMuted = Color(0x1F38BDF8);

  // Text
  static const Color textPrimary = Color(0xFFF9FAFB);
  static const Color textSecondary = Color(0xFF9CA3AF);
  static const Color textMuted = Color(0xFF6B7280);

  // Utility
  static const Color transparent = Colors.transparent;
  static const Color white = Colors.white;
}
