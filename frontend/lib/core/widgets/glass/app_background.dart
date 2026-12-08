import 'package:flutter/material.dart';

enum AppBackgroundPreset {
  pastelSky,
  abstractGradient,
  communicationWaves,
  recordingWave,
  mobileGradient,
  cleanEnterprise,
}

/// Clean flat light-grey canvas without animated gradient orbs or glass blobs.
class AppBackground extends StatelessWidget {
  final Widget child;
  final AppBackgroundPreset preset;
  final bool animateBlobs;
  final bool showArtworkOverlay;
  final String? customArtworkAsset;
  final String? backgroundImageAsset;
  final double backgroundImageOpacity;

  const AppBackground({
    super.key,
    required this.child,
    this.preset = AppBackgroundPreset.cleanEnterprise,
    this.animateBlobs = false,
    this.showArtworkOverlay = false,
    this.customArtworkAsset,
    this.backgroundImageAsset,
    this.backgroundImageOpacity = 0.08,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFF3F4F6),
      child: child,
    );
  }
}
