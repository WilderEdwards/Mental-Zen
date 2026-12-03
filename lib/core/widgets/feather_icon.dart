import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:mental_zen/core/theme/app_theme.dart';

/// Renders an SVG icon from the bundled `assets/icons/feather/` icon pack.
class FeatherIcon extends StatelessWidget {
  const FeatherIcon(
    this.name, {
    super.key,
    this.size = 20,
    this.color = AppColors.primary,
  });

  final String name;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/icons/feather/$name.svg',
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }
}
