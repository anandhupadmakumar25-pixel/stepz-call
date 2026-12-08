import 'package:flutter/material.dart';

/// Clean white enterprise card with neutral grey border and zero blur/gold glow.
class GlassCard extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final dynamic borderRadius;
  final double blur;
  final double? opacity;
  final Color? backgroundColor;
  final Color? borderColor;
  final Border? customBorder;
  final VoidCallback? onTap;
  final bool enableHoverEffect;
  final double? width;
  final double? height;

  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.margin,
    this.borderRadius = 14.0,
    this.blur = 0.0,
    this.opacity,
    this.backgroundColor,
    this.borderColor,
    this.customBorder,
    this.onTap,
    this.enableHoverEffect = true,
    this.width,
    this.height,
  });

  @override
  State<GlassCard> createState() => _GlassCardState();
}

class _GlassCardState extends State<GlassCard> {
  bool _isHovered = false;

  BorderRadius _resolveRadius() {
    if (widget.borderRadius is BorderRadius) {
      return widget.borderRadius as BorderRadius;
    }
    if (widget.borderRadius is double) {
      return BorderRadius.circular(widget.borderRadius as double);
    }
    return BorderRadius.circular(14.0);
  }

  @override
  Widget build(BuildContext context) {
    final isClickable = widget.onTap != null;
    final hover = widget.enableHoverEffect && _isHovered;
    final radius = _resolveRadius();

    final Color effectiveBg = widget.backgroundColor ?? Colors.white;
    final Border effectiveBorder = widget.customBorder ??
        Border.all(
          color: widget.borderColor ??
              (hover ? const Color(0xFF9CA3AF) : const Color(0xFFE5E7EB)),
          width: 1.0,
        );

    final Widget cardContent = Container(
      width: widget.width,
      height: widget.height,
      margin: widget.margin,
      padding: widget.padding,
      decoration: BoxDecoration(
        color: effectiveBg,
        borderRadius: radius,
        border: effectiveBorder,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF111827).withValues(alpha: hover ? 0.06 : 0.025),
            blurRadius: hover ? 12 : 6,
            offset: Offset(0, hover ? 4 : 2),
          ),
        ],
      ),
      child: widget.child,
    );

    if (widget.enableHoverEffect || isClickable) {
      return MouseRegion(
        cursor: isClickable ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: isClickable ? GestureDetector(onTap: widget.onTap, child: cardContent) : cardContent,
      );
    }

    return cardContent;
  }
}

class GlassPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color? color;
  final Border? border;
  final double blur;

  const GlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 12.0,
    this.color,
    this.border,
    this.blur = 0.0,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? Colors.white,
        borderRadius: BorderRadius.circular(borderRadius),
        border: border ?? Border.all(color: const Color(0xFFE5E7EB), width: 1.0),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF111827).withValues(alpha: 0.025),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }
}
