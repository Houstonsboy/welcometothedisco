import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Drop-in replacement for `Image.network(url, fit:, width:, height:,
/// errorBuilder:)` that caches downloads on disk and, when [width] or
/// [height] is given, decodes the image at that size instead of full
/// resolution.
///
/// Spotify artwork is up to 640x640 px. Decoded at full size, a 40 px avatar
/// costs as much memory as a full-screen image (about 1.6 MB), and
/// Image.network re-downloads it whenever it leaves the in-memory cache.
/// Without a size (e.g. the share card captured at 3x) it decodes at full
/// resolution, like Image.network.
class NetImage extends StatelessWidget {
  const NetImage(
    this.url, {
    super.key,
    this.fit,
    this.width,
    this.height,
    this.errorBuilder,
  });

  final String url;
  final BoxFit? fit;
  final double? width;
  final double? height;

  /// Same signature as [Image.errorBuilder].
  final ImageErrorWidgetBuilder? errorBuilder;

  /// Width in physical pixels to decode at, or null for full resolution.
  /// One dimension only, so the aspect ratio is kept; the larger side, so
  /// BoxFit.cover still has enough pixels to fill the box.
  @visibleForTesting
  static int? decodeWidthFor(double? width, double? height, double devicePixelRatio) {
    final logical = math.max(width ?? 0, height ?? 0);
    if (logical <= 0 || !logical.isFinite) return null;
    return (logical * devicePixelRatio).round();
  }

  @override
  Widget build(BuildContext context) {
    final decodeWidth =
        decodeWidthFor(width, height, MediaQuery.devicePixelRatioOf(context));

    return CachedNetworkImage(
      imageUrl: url,
      fit: fit,
      width: width,
      height: height,
      memCacheWidth: decodeWidth,
      fadeInDuration: const Duration(milliseconds: 150),
      errorWidget: (context, _, error) =>
          errorBuilder?.call(context, error, null) ??
          SizedBox(width: width, height: height),
    );
  }
}
