import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

// Savanna design foundations: spacing, radii, semantic colours, text styles
// and a few shared building blocks. Screens should use these instead of raw
// hex colours and one-off sizes.

class Sp {
  static const double x4 = 4, x8 = 8, x12 = 12, x16 = 16, x20 = 20, x24 = 24, x32 = 32;
  static const double page = 16; // horizontal page margin
}

class Rd {
  static const double chip = 12; // chips, compact controls
  static const double field = 14; // text fields, buttons
  static const double card = 16; // cards, panels
  static const double sheet = 22; // sheets, hero panels
}

@immutable
class SvColors extends ThemeExtension<SvColors> {
  final Color brandPrimary, brandDeep, brandAccent;
  final Color surface, surfaceRaised, surfaceSubtle;
  final Color textPrimary, textSecondary, textMuted;
  final Color borderSubtle, divider;
  final Color success, warning, error, info, verified;

  const SvColors({
    required this.brandPrimary,
    required this.brandDeep,
    required this.brandAccent,
    required this.surface,
    required this.surfaceRaised,
    required this.surfaceSubtle,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.borderSubtle,
    required this.divider,
    required this.success,
    required this.warning,
    required this.error,
    required this.info,
    required this.verified,
  });

  static const light = SvColors(
    brandPrimary: Color(0xFF7A3E12),
    brandDeep: Color(0xFF3B1A05),
    brandAccent: Color(0xFFA87948),
    surface: Color(0xFFFFF8F1),
    surfaceRaised: Color(0xFFFFFFFF),
    surfaceSubtle: Color(0xFFF8EFE4),
    textPrimary: Color(0xFF241A12),
    textSecondary: Color(0xFF5E5247),
    textMuted: Color(0xFF7A6E63),
    borderSubtle: Color(0xFFEADFD2),
    divider: Color(0xFFF0E6DA),
    success: Color(0xFF2E7D32),
    warning: Color(0xFFB26A00),
    error: Color(0xFFB3261E),
    info: Color(0xFF1565C0),
    verified: Color(0xFF1D7AE0),
  );

  static const dark = SvColors(
    brandPrimary: Color(0xFFE0A36B),
    brandDeep: Color(0xFFF6DDBF),
    brandAccent: Color(0xFFC79A68),
    surface: Color(0xFF1B1511),
    surfaceRaised: Color(0xFF26201B),
    surfaceSubtle: Color(0xFF2E2620),
    textPrimary: Color(0xFFF3E9DD),
    textSecondary: Color(0xFFCDBFB0),
    textMuted: Color(0xFFA89988),
    borderSubtle: Color(0xFF3A312A),
    divider: Color(0xFF332B25),
    success: Color(0xFF66BB6A),
    warning: Color(0xFFFFB74D),
    error: Color(0xFFEF9A9A),
    info: Color(0xFF64B5F6),
    verified: Color(0xFF4A9BFF),
  );

  @override
  SvColors copyWith() => this;

  @override
  SvColors lerp(ThemeExtension<SvColors>? other, double t) {
    if (other is! SvColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return SvColors(
      brandPrimary: l(brandPrimary, other.brandPrimary),
      brandDeep: l(brandDeep, other.brandDeep),
      brandAccent: l(brandAccent, other.brandAccent),
      surface: l(surface, other.surface),
      surfaceRaised: l(surfaceRaised, other.surfaceRaised),
      surfaceSubtle: l(surfaceSubtle, other.surfaceSubtle),
      textPrimary: l(textPrimary, other.textPrimary),
      textSecondary: l(textSecondary, other.textSecondary),
      textMuted: l(textMuted, other.textMuted),
      borderSubtle: l(borderSubtle, other.borderSubtle),
      divider: l(divider, other.divider),
      success: l(success, other.success),
      warning: l(warning, other.warning),
      error: l(error, other.error),
      info: l(info, other.info),
      verified: l(verified, other.verified),
    );
  }
}

extension SvContext on BuildContext {
  SvColors get sv => Theme.of(this).extension<SvColors>() ?? SvColors.light;
}

/// Reusable text styles. Colours come from the theme at use time.
class SvText {
  static const screenTitle = TextStyle(fontSize: 24, fontWeight: FontWeight.w700);
  static const sectionTitle = TextStyle(fontSize: 17, fontWeight: FontWeight.w700);
  static const cardTitle = TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600);
  static const body = TextStyle(fontSize: 14.5, height: 1.4);
  static const price = TextStyle(fontSize: 17, fontWeight: FontWeight.w800);
  static const meta = TextStyle(fontSize: 12.5);
  static const button = TextStyle(fontSize: 14, fontWeight: FontWeight.w600);
}

// ---------------------------------------------------------------- widgets

/// Icon-only button with a 44x44 touch area.
class SvIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final String tooltip;
  final Color? color;
  final double size;
  const SvIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    this.color,
    this.size = 22,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      icon: Icon(icon, size: size, color: color),
    );
  }
}

/// Compact filter chip (34-38px high).
class SvChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;
  const SvChip({
    super.key,
    required this.label,
    this.icon,
    this.selected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sv;
    final fg = selected ? c.surface : c.textSecondary;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: selected ? c.brandPrimary : c.surfaceRaised,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Rd.chip),
          side: BorderSide(color: selected ? c.brandPrimary : c.borderSubtle),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(Rd.chip),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: fg),
                  const SizedBox(width: 6),
                ],
                Text(label,
                    style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600, color: fg)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Section heading with an optional trailing action.
class SvSectionTitle extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  const SvSectionTitle(this.title, {super.key, this.subtitle, this.trailing});

  @override
  Widget build(BuildContext context) {
    final c = context.sv;
    return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: SvText.sectionTitle.copyWith(color: c.textPrimary)),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(subtitle!,
                  style: SvText.meta.copyWith(color: c.textMuted)),
            ),
        ]),
      ),
      if (trailing != null) trailing!,
    ]);
  }
}

/// Bordered surface used for panels and cards.
class SvCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  const SvCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Sp.x16),
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sv;
    return Material(
      color: c.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Rd.card),
        side: BorderSide(color: c.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
    );
  }
}

/// Verified seller tick. One colour and one icon everywhere.
class VerifiedBadge extends StatelessWidget {
  final double size;
  const VerifiedBadge({super.key, this.size = 16});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Verified seller',
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.hexagon, size: size, color: const Color(0xFFD9822B)),
          Icon(Icons.check_rounded, size: size * 0.65, color: Colors.white),
        ],
      ),
    );
  }
}

/// Empty state with an optional action.
class SvEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;
  const SvEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.sv;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Sp.x32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
                color: c.surfaceSubtle, shape: BoxShape.circle),
            child: Icon(icon, size: 28, color: c.brandAccent),
          ),
          const SizedBox(height: Sp.x16),
          Text(title,
              textAlign: TextAlign.center,
              style: SvText.sectionTitle.copyWith(color: c.textPrimary)),
          if (message != null) ...[
            const SizedBox(height: Sp.x8),
            Text(message!,
                textAlign: TextAlign.center,
                style: SvText.body.copyWith(color: c.textSecondary)),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: Sp.x20),
            FilledButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ]),
      ),
    );
  }
}
