import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Canonical display order of the processed variants (matches the original
/// Python image processor).
const List<String> variantOrder = [
  'original',
  'clahe_enhanced',
  'heatmap',
  'canny_edges',
  'morphological_open_close',
  'contours_detected',
];

const Map<String, String> variantLabels = {
  'original': 'Original',
  'clahe_enhanced': 'CLAHE Enhanced',
  'heatmap': 'Heatmap',
  'canny_edges': 'Canny Edges',
  'morphological_open_close': 'Morphological Open Close',
  'contours_detected': 'Contours Detected',
};

const Map<String, String> variantDescriptions = {
  'original': 'Shows the untouched input image for baseline comparison.',
  'clahe_enhanced':
      'Improves local contrast to reveal hidden details in low-light or uneven regions.',
  'heatmap':
      'Converts intensity into a colour map to highlight brightness distribution patterns.',
  'canny_edges':
      'Detects sharp boundaries and outlines of structures in the image.',
  'morphological_open_close':
      'Opening removes noise, closing fills gaps — highlights solid bright regions.',
  'contours_detected':
      'Extracts and draws object boundaries to visualize distinct shapes in the image.',
};

class ImageDimensions {
  const ImageDimensions(this.width, this.height);
  final int width;
  final int height;
}

/// Image resized and JPEG-encoded for the NVIDIA VLM request, together with
/// the original (orientation-corrected) dimensions.
class PreparedImage {
  const PreparedImage({
    required this.jpegBytes,
    required this.width,
    required this.height,
  });

  final Uint8List jpegBytes;
  final int width;
  final int height;
}

class ProcessedVariant {
  const ProcessedVariant({
    required this.key,
    required this.label,
    required this.description,
    required this.bytes,
  });

  final String key;
  final String label;
  final String description;
  final Uint8List bytes;
}

// ── Public top-level functions (safe to run in an isolate) ──────────────────

/// Decodes the image and returns its orientation-corrected dimensions.
ImageDimensions readImageDimensions(Uint8List bytes) {
  final oriented = _decodeOriented(bytes);
  if (oriented == null) {
    throw const FormatException('Unsupported or corrupted image file.');
  }
  return ImageDimensions(oriented.width, oriented.height);
}

/// Downscales the image to at most [maxDimension] on its longest side and
/// encodes it as JPEG for the VLM API payload.
PreparedImage prepareImageForVlm(
  Uint8List bytes, {
  int maxDimension = 1024,
}) {
  final oriented = _decodeOriented(bytes);
  if (oriented == null) {
    throw const FormatException('Unsupported or corrupted image file.');
  }
  final originalWidth = oriented.width;
  final originalHeight = oriented.height;
  final resized = _fitWithin(oriented, maxDimension);
  final rgb = _toRgb8(resized);
  return PreparedImage(
    jpegBytes: img.encodeJpg(rgb, quality: 85),
    width: originalWidth,
    height: originalHeight,
  );
}

/// Generates the six processed views (original, CLAHE, heatmap, Canny edges,
/// morphological open+close, contours) for display and the PDF report.
List<ProcessedVariant> generateVariants(
  Uint8List imageBytes, {
  int maxDimension = 512,
}) {
  final oriented = _decodeOriented(imageBytes);
  if (oriented == null) {
    throw const FormatException('Unsupported or corrupted image file.');
  }
  final base = _fitWithin(oriented, maxDimension);
  final rgbImage = _toRgb8(base);
  final w = rgbImage.width;
  final h = rgbImage.height;
  final rgb = rgbImage.getBytes(order: img.ChannelOrder.rgb);
  final gray = _toGray(rgb, w, h);

  ProcessedVariant variant(String key, Uint8List rgbBytes) => ProcessedVariant(
        key: key,
        label: variantLabels[key] ?? key,
        description: variantDescriptions[key] ?? '',
        bytes: _rgbToJpeg(rgbBytes, w, h),
      );

  final variants = <ProcessedVariant>[
    variant('original', Uint8List.fromList(rgb)),
    variant('clahe_enhanced', _grayToRgb(_clahe(gray, w, h), w, h)),
    variant('heatmap', _jetHeatmap(gray)),
    variant('canny_edges', _grayToRgb(_canny(gray, w, h), w, h)),
    variant(
      'morphological_open_close',
      _grayToRgb(_morphologicalOpenClose(gray, w, h), w, h),
    ),
    variant('contours_detected', _drawContours(rgb, gray, w, h).rgb),
  ];

  // Keep the canonical order even if the list above is edited later.
  variants.sort(
    (a, b) => variantOrder.indexOf(a.key).compareTo(variantOrder.indexOf(b.key)),
  );
  return variants;
}

// ── Decoding helpers ────────────────────────────────────────────────────────

img.Image? _decodeOriented(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  return img.bakeOrientation(decoded);
}

img.Image _fitWithin(img.Image image, int maxDimension) {
  final longest = math.max(image.width, image.height);
  if (longest <= maxDimension) return image;
  return image.width >= image.height
      ? img.copyResize(
          image,
          width: maxDimension,
          interpolation: img.Interpolation.average,
        )
      : img.copyResize(
          image,
          height: maxDimension,
          interpolation: img.Interpolation.average,
        );
}

img.Image _toRgb8(img.Image image) {
  if (image.format == img.Format.uint8 &&
      image.numChannels == 3 &&
      !image.hasPalette) {
    return image;
  }
  return image.convert(format: img.Format.uint8, numChannels: 3);
}

Uint8List _rgbToJpeg(Uint8List rgb, int w, int h, {int quality = 90}) {
  final image = img.Image.fromBytes(
    width: w,
    height: h,
    bytes: rgb.buffer,
    bytesOffset: rgb.offsetInBytes,
    numChannels: 3,
    order: img.ChannelOrder.rgb,
  );
  return img.encodeJpg(image, quality: quality);
}

Uint8List _toGray(Uint8List rgb, int w, int h) {
  final count = w * h;
  final gray = Uint8List(count);
  for (int i = 0, p = 0; i < count; i++, p += 3) {
    gray[i] = (0.299 * rgb[p] + 0.587 * rgb[p + 1] + 0.114 * rgb[p + 2])
        .round()
        .clamp(0, 255);
  }
  return gray;
}

Uint8List _grayToRgb(Uint8List gray, int w, int h) {
  final out = Uint8List(gray.length * 3);
  for (int i = 0, p = 0; i < gray.length; i++, p += 3) {
    final v = gray[i];
    out[p] = v;
    out[p + 1] = v;
    out[p + 2] = v;
  }
  return out;
}

// ── Variant algorithms ──────────────────────────────────────────────────────

/// Contrast Limited Adaptive Histogram Equalization (8×8 tiles, clip 2.0),
/// with bilinear interpolation between tile mappings — same idea as
/// `cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8))`.
Uint8List _clahe(
  Uint8List gray,
  int w,
  int h, {
  int tilesX = 8,
  int tilesY = 8,
  double clipLimit = 2.0,
}) {
  final tileW = (w + tilesX - 1) ~/ tilesX;
  final tileH = (h + tilesY - 1) ~/ tilesY;
  final luts = List<Uint8List>.generate(tilesX * tilesY, (_) => Uint8List(256));

  for (int ty = 0; ty < tilesY; ty++) {
    for (int tx = 0; tx < tilesX; tx++) {
      final x0 = tx * tileW;
      final y0 = ty * tileH;
      final x1 = math.min(x0 + tileW, w);
      final y1 = math.min(y0 + tileH, h);
      final hist = List<int>.filled(256, 0);
      int count = 0;
      for (int y = y0; y < y1; y++) {
        final row = y * w;
        for (int x = x0; x < x1; x++) {
          hist[gray[row + x]]++;
          count++;
        }
      }

      final lut = luts[ty * tilesX + tx];
      if (count == 0) {
        for (int i = 0; i < 256; i++) {
          lut[i] = i;
        }
        continue;
      }

      final clip = math.max(1, (clipLimit * count / 256.0).round());
      int excess = 0;
      for (int i = 0; i < 256; i++) {
        if (hist[i] > clip) {
          excess += hist[i] - clip;
          hist[i] = clip;
        }
      }
      final redistributed = excess ~/ 256;
      final residual = excess % 256;
      for (int i = 0; i < 256; i++) {
        hist[i] += redistributed;
      }
      for (int i = 0; i < residual; i++) {
        hist[i]++;
      }

      int sum = 0;
      for (int i = 0; i < 256; i++) {
        sum += hist[i];
        lut[i] = ((sum * 255) / count).round().clamp(0, 255);
      }
    }
  }

  final out = Uint8List(w * h);
  for (int y = 0; y < h; y++) {
    final gy = ((y + 0.5) / h) * tilesY - 0.5;
    int ty0 = gy.floor();
    double fy = gy - ty0;
    if (ty0 < 0) {
      ty0 = 0;
      fy = 0;
    } else if (ty0 >= tilesY) {
      ty0 = tilesY - 1;
      fy = 0;
    }
    final ty1 = math.min(ty0 + 1, tilesY - 1);
    final row = y * w;
    for (int x = 0; x < w; x++) {
      final gx = ((x + 0.5) / w) * tilesX - 0.5;
      int tx0 = gx.floor();
      double fx = gx - tx0;
      if (tx0 < 0) {
        tx0 = 0;
        fx = 0;
      } else if (tx0 >= tilesX) {
        tx0 = tilesX - 1;
        fx = 0;
      }
      final tx1 = math.min(tx0 + 1, tilesX - 1);
      final v = gray[row + x];
      final v00 = luts[ty0 * tilesX + tx0][v];
      final v01 = luts[ty0 * tilesX + tx1][v];
      final v10 = luts[ty1 * tilesX + tx0][v];
      final v11 = luts[ty1 * tilesX + tx1][v];
      final top = v00 + (v01 - v00) * fx;
      final bottom = v10 + (v11 - v10) * fx;
      out[row + x] = (top + (bottom - top) * fy).round().clamp(0, 255);
    }
  }
  return out;
}

/// JET colour map of the grayscale intensity (matches `cv2.COLORMAP_JET`).
Uint8List _jetHeatmap(Uint8List gray) {
  final out = Uint8List(gray.length * 3);
  for (int i = 0, p = 0; i < gray.length; i++, p += 3) {
    final t = gray[i] / 255.0;
    final r = (1.5 - (4.0 * t - 3.0).abs()).clamp(0.0, 1.0);
    final g = (1.5 - (4.0 * t - 2.0).abs()).clamp(0.0, 1.0);
    final b = (1.5 - (4.0 * t - 1.0).abs()).clamp(0.0, 1.0);
    out[p] = (r * 255).round();
    out[p + 1] = (g * 255).round();
    out[p + 2] = (b * 255).round();
  }
  return out;
}

/// Canny edge detection: 3×3 Gaussian blur → Sobel → non-max suppression →
/// hysteresis with thresholds 100 / 200 (same defaults as the Python service).
Uint8List _canny(Uint8List gray, int w, int h, {double low = 100, double high = 200}) {
  // 3x3 Gaussian blur with border replicate.
  final blurred = Uint8List(w * h);
  for (int y = 0; y < h; y++) {
    final y0 = y > 0 ? y - 1 : 0;
    final y2 = y < h - 1 ? y + 1 : h - 1;
    for (int x = 0; x < w; x++) {
      final x0 = x > 0 ? x - 1 : 0;
      final x2 = x < w - 1 ? x + 1 : w - 1;
      final sum = gray[y0 * w + x0] +
          2 * gray[y0 * w + x] +
          gray[y0 * w + x2] +
          2 * gray[y * w + x0] +
          4 * gray[y * w + x] +
          2 * gray[y * w + x2] +
          gray[y2 * w + x0] +
          2 * gray[y2 * w + x] +
          gray[y2 * w + x2];
      blurred[y * w + x] = (sum + 8) >> 4;
    }
  }

  // Sobel gradient magnitude and quantised direction.
  final magnitude = Float32List(w * h);
  final direction = Uint8List(w * h);
  for (int y = 1; y < h - 1; y++) {
    for (int x = 1; x < w - 1; x++) {
      final i = y * w + x;
      final tl = blurred[i - w - 1];
      final t = blurred[i - w];
      final tr = blurred[i - w + 1];
      final l = blurred[i - 1];
      final r = blurred[i + 1];
      final bl = blurred[i + w - 1];
      final b = blurred[i + w];
      final br = blurred[i + w + 1];
      final gx = -tl - 2 * l - bl + tr + 2 * r + br;
      final gy = -tl - 2 * t - tr + bl + 2 * b + br;
      magnitude[i] = math.sqrt(gx * gx + gy * gy);
      double angle = math.atan2(gy.toDouble(), gx.toDouble()) * 180 / math.pi;
      if (angle < 0) angle += 180;
      if (angle < 22.5 || angle >= 157.5) {
        direction[i] = 0; // horizontal gradient → compare left/right
      } else if (angle < 67.5) {
        direction[i] = 1; // 45° → compare ↘ / ↖
      } else if (angle < 112.5) {
        direction[i] = 2; // vertical gradient → compare up/down
      } else {
        direction[i] = 3; // 135° → compare ↙ / ↗
      }
    }
  }

  // Non-maximum suppression.
  final nms = Float32List(w * h);
  for (int y = 1; y < h - 1; y++) {
    for (int x = 1; x < w - 1; x++) {
      final i = y * w + x;
      final m = magnitude[i];
      if (m <= 0) continue;
      double a;
      double b;
      switch (direction[i]) {
        case 0:
          a = magnitude[i - 1];
          b = magnitude[i + 1];
        case 1:
          a = magnitude[i - w - 1];
          b = magnitude[i + w + 1];
        case 2:
          a = magnitude[i - w];
          b = magnitude[i + w];
        default:
          a = magnitude[i - w + 1];
          b = magnitude[i + w - 1];
      }
      if (m >= a && m >= b) nms[i] = m;
    }
  }

  // Double threshold + hysteresis.
  final out = Uint8List(w * h);
  final state = Uint8List(w * h); // 1 = weak, 2 = strong
  final stack = <int>[];
  for (int i = 0; i < w * h; i++) {
    if (nms[i] >= high) {
      state[i] = 2;
      stack.add(i);
    } else if (nms[i] >= low) {
      state[i] = 1;
    }
  }
  while (stack.isNotEmpty) {
    final i = stack.removeLast();
    out[i] = 255;
    final x = i % w;
    final y = i ~/ w;
    for (int dy = -1; dy <= 1; dy++) {
      for (int dx = -1; dx <= 1; dx++) {
        if (dx == 0 && dy == 0) continue;
        final nx = x + dx;
        final ny = y + dy;
        if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
        final ni = ny * w + nx;
        if (state[ni] == 1) {
          state[ni] = 2;
          stack.add(ni);
        }
      }
    }
  }
  return out;
}

/// 5×5 ellipse structuring element, matching `cv2.getStructuringElement(
/// cv2.MORPH_ELLIPSE, (5, 5))`.
const List<List<int>> _ellipse5 = [
  [0, 0, 1, 0, 0],
  [0, 1, 1, 1, 0],
  [1, 1, 1, 1, 1],
  [0, 1, 1, 1, 0],
  [0, 0, 1, 0, 0],
];

Uint8List _morph(Uint8List mask, int w, int h, {required bool dilate}) {
  final out = Uint8List(w * h);
  final borderValue = dilate ? 0 : 255;
  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      bool hit = !dilate;
      outer:
      for (int ky = 0; ky < 5; ky++) {
        for (int kx = 0; kx < 5; kx++) {
          if (_ellipse5[ky][kx] == 0) continue;
          final nx = x + kx - 2;
          final ny = y + ky - 2;
          final v = (nx < 0 || ny < 0 || nx >= w || ny >= h)
              ? borderValue
              : mask[ny * w + nx];
          if (dilate) {
            if (v != 0) {
              hit = true;
              break outer;
            }
          } else {
            if (v == 0) {
              hit = false;
              break outer;
            }
          }
        }
      }
      out[y * w + x] = hit ? 255 : 0;
    }
  }
  return out;
}

Uint8List _morphologicalOpenClose(Uint8List gray, int w, int h) {
  final mask = Uint8List(w * h);
  for (int i = 0; i < mask.length; i++) {
    mask[i] = gray[i] > 127 ? 255 : 0;
  }
  // Open (erode → dilate) removes noise, then close (dilate → erode) fills gaps.
  final opened = _morph(_morph(mask, w, h, dilate: false), w, h, dilate: true);
  return _morph(_morph(opened, w, h, dilate: true), w, h, dilate: false);
}

class _ContourResult {
  const _ContourResult(this.rgb, this.count);
  final Uint8List rgb;
  final int count;
}

/// Finds bright connected regions (threshold 210), keeps those larger than
/// [minArea] pixels and outlines them in green on the original image.
_ContourResult _drawContours(
  Uint8List rgb,
  Uint8List gray,
  int w,
  int h, {
  int minArea = 100,
}) {
  final n = w * h;
  final mask = Uint8List(n);
  for (int i = 0; i < n; i++) {
    mask[i] = gray[i] > 210 ? 1 : 0;
  }

  final visited = Uint8List(n);
  final queue = Int32List(n);
  final component = <int>[];
  final out = Uint8List.fromList(rgb);
  int count = 0;

  void paint(int x, int y) {
    for (int dy = 0; dy < 2; dy++) {
      for (int dx = 0; dx < 2; dx++) {
        final nx = x + dx;
        final ny = y + dy;
        if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
        final p = (ny * w + nx) * 3;
        out[p] = 0;
        out[p + 1] = 255;
        out[p + 2] = 0;
      }
    }
  }

  for (int start = 0; start < n; start++) {
    if (mask[start] == 0 || visited[start] == 1) continue;

    // 8-connected component via BFS.
    int head = 0;
    int tail = 0;
    queue[tail++] = start;
    visited[start] = 1;
    component.clear();
    while (head < tail) {
      final i = queue[head++];
      component.add(i);
      final x = i % w;
      final y = i ~/ w;
      for (int dy = -1; dy <= 1; dy++) {
        for (int dx = -1; dx <= 1; dx++) {
          if (dx == 0 && dy == 0) continue;
          final nx = x + dx;
          final ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
          final ni = ny * w + nx;
          if (mask[ni] == 1 && visited[ni] == 0) {
            visited[ni] = 1;
            queue[tail++] = ni;
          }
        }
      }
    }

    if (component.length <= minArea) continue;
    count++;

    // Outline the component boundary (pixels touching background).
    for (final i in component) {
      final x = i % w;
      final y = i ~/ w;
      bool boundary = false;
      for (int dy = -1; dy <= 1 && !boundary; dy++) {
        for (int dx = -1; dx <= 1; dx++) {
          if (dx == 0 && dy == 0) continue;
          final nx = x + dx;
          final ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
          if (mask[ny * w + nx] == 0) {
            boundary = true;
            break;
          }
        }
      }
      if (boundary) paint(x, y);
    }
  }

  return _ContourResult(out, count);
}
