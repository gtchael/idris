import 'package:flutter/material.dart';

/// Adaptive color palette for Idris (Dark Default + Crisp Light Mode).
/// Crafted for high-density multimodal research without neon/glassmorphism clutter.
abstract final class AppColors {
  // Dark Mode Palette (Default)
  static const Color darkBackground = Color(0xFF0D0F12); // Deep Obsidian
  static const Color darkSurface = Color(0xFF151921); // Elevated Slate Card
  static const Color darkSurfaceElevated = Color(0xFF1C222D);
  static const Color darkBorder = Color(0xFF232936); // Hairline Divider
  static const Color darkTextPrimary = Color(0xFFF1F5F9);
  static const Color darkTextSecondary = Color(0xFF94A3B8);
  static const Color darkTextMuted = Color(0xFF64748B);

  // Light Mode Palette
  static const Color lightBackground = Color(0xFFF8F9FB); // Warm Alabaster
  static const Color lightSurface = Color(0xFFFFFFFF); // Pure White Card
  static const Color lightSurfaceElevated = Color(0xFFF1F5F9);
  static const Color lightBorder = Color(0xFFE2E8F0); // Crisp Slate Border
  static const Color lightTextPrimary = Color(0xFF0F172A);
  static const Color lightTextSecondary = Color(0xFF475569);
  static const Color lightTextMuted = Color(0xFF94A3B8);

  // Semantic Accents
  static const Color electricCobalt = Color(0xFF3B82F6); // Primary Action
  static const Color cobaltSoft = Color(0xFF1D4ED8);
  static const Color signalEmerald = Color(0xFF10B981); // Multi-engine Consensus
  static const Color warmAmber = Color(0xFFF59E0B); // Partial Clues / Warnings
  static const Color crimson = Color(0xFFEF4444); // Errors / Timeouts
  static const Color cyanInfo = Color(0xFF06B6D4); // Forensic / Metadata Tags
}
