import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class TelecallerLogo extends StatelessWidget {
  final bool isDark;
  final double iconSize;
  final double titleSize;
  final bool showSubtitle;

  const TelecallerLogo({
    super.key,
    this.isDark = false,
    this.iconSize = 24,
    this.titleSize = 17,
    this.showSubtitle = true,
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
              color: isDark ? Colors.white : const Color(0xFF3F3F46),
              letterSpacing: 0.6,
            ),
          ),
          TextSpan(
            text: 'DESK',
            style: GoogleFonts.inter(
              fontSize: titleSize + 2,
              fontWeight: FontWeight.w400,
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
    final logoHeight = (iconSize * 1.15).clamp(24.0, 44.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: isDark
              ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
              : EdgeInsets.zero,
          decoration: isDark
              ? BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                )
              : null,
          child: Image.asset(
            'assets/images/total_desk_logo.png',
            height: logoHeight,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => _buildWordmarkFallback(),
          ),
        ),
        if (showSubtitle) ...[
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'ENTERPRISE CRM',
                style: GoogleFonts.inter(
                  fontSize: (titleSize * 0.48).clamp(8.0, 11.0),
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white70 : const Color(0xFF4B5563),
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(width: 4),
              Container(
                width: 3.5,
                height: 3.5,
                decoration: const BoxDecoration(
                  color: Color(0xFF2563EB),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                'CLOUD SAAS',
                style: GoogleFonts.inter(
                  fontSize: (titleSize * 0.48).clamp(8.0, 11.0),
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white60 : const Color(0xFF6B7280),
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
