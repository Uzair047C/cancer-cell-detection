import 'dart:typed_data';

import 'package:cancer_cells_app/services/image_processor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// Builds a synthetic test image: a bright circle on a dark background with
/// a gradient, so every variant has something meaningful to work on.
Uint8List _makeTestImage({int width = 160, int height = 120}) {
  final image = img.Image(width: width, height: height);
  final cx = width / 2;
  final cy = height / 2;
  final radius = width / 4;
  for (int y = 0; y < height; y++) {
    for (int x = 0; x < width; x++) {
      final inCircle =
          (x - cx) * (x - cx) + (y - cy) * (y - cy) <= radius * radius;
      if (inCircle) {
        image.setPixelRgb(x, y, 240, 235, 230);
      } else {
        final shade = (30 + (y * 60 ~/ height)).clamp(0, 255);
        image.setPixelRgb(x, y, shade, shade, shade + 10);
      }
    }
  }
  return img.encodePng(image);
}

void main() {
  group('readImageDimensions', () {
    test('returns the image size', () {
      final bytes = _makeTestImage(width: 160, height: 120);
      final dims = readImageDimensions(bytes);
      expect(dims.width, 160);
      expect(dims.height, 120);
    });

    test('throws FormatException for invalid bytes', () {
      expect(
        () => readImageDimensions(Uint8List.fromList([1, 2, 3, 4])),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('prepareImageForVlm', () {
    test('downscales the longest side to maxDimension and keeps the original '
        'dimensions in the result', () {
      final bytes = _makeTestImage(width: 400, height: 200);
      final prepared = prepareImageForVlm(bytes, maxDimension: 100);

      expect(prepared.width, 400);
      expect(prepared.height, 200);

      final decoded = img.decodeJpg(prepared.jpegBytes);
      expect(decoded, isNotNull);
      expect(decoded!.width, 100);
      expect(decoded.height, 50);
    });

    test('does not upscale small images', () {
      final bytes = _makeTestImage(width: 80, height: 60);
      final prepared = prepareImageForVlm(bytes, maxDimension: 1024);

      final decoded = img.decodeJpg(prepared.jpegBytes)!;
      expect(decoded.width, 80);
      expect(decoded.height, 60);
    });
  });

  group('generateVariants', () {
    test('produces the six variants in canonical order', () {
      final bytes = _makeTestImage();
      final variants = generateVariants(bytes, maxDimension: 128);

      expect(variants.map((v) => v.key).toList(), variantOrder);
      for (final variant in variants) {
        expect(variant.label, isNotEmpty);
        expect(variant.description, isNotEmpty);
        final decoded = img.decodeJpg(variant.bytes);
        expect(decoded, isNotNull, reason: '${variant.key} should be a JPEG');
        expect(decoded!.width, 128);
        expect(decoded.height, 96);
      }
    });

    test('canny edges output contains mostly black and white pixels', () {
      final bytes = _makeTestImage();
      final variants = generateVariants(bytes, maxDimension: 128);
      final edges =
          variants.firstWhere((v) => v.key == 'canny_edges');
      final decoded = img.decodeJpg(edges.bytes)!;

      int bright = 0;
      int total = decoded.width * decoded.height;
      for (int y = 0; y < decoded.height; y++) {
        for (int x = 0; x < decoded.width; x++) {
          final p = decoded.getPixel(x, y);
          if (p.r > 128) bright++;
        }
      }
      // Edges should be a small fraction of the image, but not empty.
      expect(bright, greaterThan(0));
      expect(bright, lessThan(total ~/ 2));
    });

    test('contours variant draws green outlines on bright regions', () {
      final bytes = _makeTestImage();
      final variants = generateVariants(bytes, maxDimension: 128);
      final contours =
          variants.firstWhere((v) => v.key == 'contours_detected');
      final decoded = img.decodeJpg(contours.bytes)!;

      int greenPixels = 0;
      for (int y = 0; y < decoded.height; y++) {
        for (int x = 0; x < decoded.width; x++) {
          final p = decoded.getPixel(x, y);
          if (p.g > 180 && p.r < 110 && p.b < 110) greenPixels++;
        }
      }
      expect(greenPixels, greaterThan(20));
    });

    test('throws FormatException for invalid bytes', () {
      expect(
        () => generateVariants(Uint8List.fromList([0, 0, 0])),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
