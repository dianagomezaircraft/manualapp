import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// SVG de la Propuesta 2. Los archivos traen mucho margen interno, así que se
/// dibujan más grandes (`zoom`) y se recortan al cuadro visible de `size`.
class P2Svg extends StatelessWidget {
  const P2Svg(
    this.asset, {
    super.key,
    required this.size,
    this.zoom = 2.2,
    this.color,
  });

  final String asset;
  final double size;
  final double zoom;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: OverflowBox(
        maxWidth: size * zoom,
        maxHeight: size * zoom,
        child: SvgPicture.asset(
          asset,
          width: size * zoom,
          height: size * zoom,
          fit: BoxFit.contain,
          colorFilter:
              color == null ? null : ColorFilter.mode(color!, BlendMode.srcIn),
        ),
      ),
    );
  }
}
