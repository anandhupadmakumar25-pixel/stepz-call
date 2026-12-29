import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class TelecallerLogo extends StatelessWidget {
  final bool isDark;
  final double iconSize;
  final double titleSize;
  final bool showSubtitle;
  final bool iconOnly;

  const TelecallerLogo({
    super.key,
    this.isDark = false,
    this.iconSize = 24,
    this.titleSize = 17,
    this.showSubtitle = true,
    this.iconOnly = false,
  });

  Widget _buildWordmarkFallback() {
    return RichText(
      text: TextSpan(
        children: [
          TextSpan(
            text: 'TOTAL ',
            style: GoogleFonts.inter(
              fontSize: titleSize + 2,
              fontWeight: FontWeight.w900,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
              letterSpacing: 0.6,
            ),
          ),
          TextSpan(
            text: 'DESK',
            style: GoogleFonts.inter(
              fontSize: titleSize + 2,
              fontWeight: FontWeight.w600,
              color: isDark ? const Color(0xFF93C5FD) : const Color(0xFF1E3A8A),
              letterSpacing: 0.8,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (iconOnly) {
      return Container(
        padding: isDark ? const EdgeInsets.all(4) : EdgeInsets.zero,
        decoration: isDark
            ? BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
              )
            : null,
        child: Image.asset(
          'assets/images/total_desk_icon.png',
          width: iconSize,
          height: iconSize,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => _buildWordmarkFallback(),
        ),
      );
    }

    final logoHeight = (iconSize * 1.45).clamp(28.0, 52.0);

    return Container(
      padding: isDark
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
          : EdgeInsets.zero,
      decoration: isDark
          ? BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
            )
          : null,
      child: Image.asset(
        'assets/images/total_desk_logo.png',
        height: logoHeight,
        fit: BoxFit.contain,
        alignment: Alignment.centerLeft,
        errorBuilder: (_, __, ___) => _buildWordmarkFallback(),
      ),
    );
  }
}
