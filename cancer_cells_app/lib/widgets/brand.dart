import 'package:flutter/material.dart';

import '../config/app_theme.dart';

/// The "medAI" wordmark (dark "med" + teal "AI").
class MedAiBrand extends StatelessWidget {
  const MedAiBrand({super.key, this.fontSize = 24});

  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: 'med',
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
              color: AppColors.ink,
            ),
          ),
          TextSpan(
            text: 'AI',
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
              color: AppColors.teal,
            ),
          ),
        ],
      ),
    );
  }
}
