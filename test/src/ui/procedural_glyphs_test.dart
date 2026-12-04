import 'dart:math' show max, min, sqrt;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:xterm2/src/ui/procedural_glyphs.dart';

void main() {
  test('procedural box lines join without transparent seams', () async {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..color = const Color(0xffffffff);

    expect(
      paintProceduralGlyph(
        canvas,
        Offset.zero,
        const Size(10, 10),
        0x2500,
        paint,
      ),
      isTrue,
    );
    paintProceduralGlyph(
      canvas,
      const Offset(10, 0),
      const Size(10, 10),
      0x2500,
      paint,
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(20, 10);
    final bytes = await image.toByteData(format: ImageByteFormat.rawRgba);
    expect(bytes, isNotNull);

    int alphaAt(int x, int y) => bytes!.getUint8((y * 20 + x) * 4 + 3);
    expect(alphaAt(9, 5), greaterThan(0));
    expect(alphaAt(10, 5), greaterThan(0));

    image.dispose();
    picture.dispose();
  });

  test('rounded box corners match adjoining line weight', () async {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..color = const Color(0xffffffff);
    const corners = [0x256d, 0x256e, 0x256f, 0x2570];

    for (var index = 0; index < corners.length; index++) {
      final x = index * 20.0;
      paintProceduralGlyph(
        canvas,
        Offset(x, 0),
        const Size(20, 40),
        corners[index],
        paint,
      );
      paintProceduralGlyph(
        canvas,
        Offset(x, 40),
        const Size(20, 40),
        0x2502,
        paint,
      );
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(80, 80);
    final bytes = await image.toByteData(format: ImageByteFormat.rawRgba);
    if (bytes == null) {
      fail('Expected rounded-corner image bytes');
    }

    for (var index = 0; index < corners.length; index++) {
      final cornerY = switch (corners[index]) {
        0x256d || 0x256e => 35,
        _ => 5,
      };
      final x = index * 20;
      final cornerWeight = _alphaInRow(bytes, 80, cornerY, x, 20);
      final lineWeight = _alphaInRow(bytes, 80, 60, x, 20);
      expect(
        cornerWeight,
        closeTo(lineWeight, 255),
        reason: 'U+${corners[index].toRadixString(16)}',
      );
    }

    image.dispose();
    picture.dispose();
  });

  test('diagonal box lines match straight line weight', () async {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..color = const Color(0xffffffff);

    paintProceduralGlyph(
      canvas,
      Offset.zero,
      const Size(20, 40),
      0x2500,
      paint,
    );
    paintProceduralGlyph(
      canvas,
      const Offset(20, 0),
      const Size(20, 40),
      0x2571,
      paint,
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(40, 40);
    final bytes = await image.toByteData(format: ImageByteFormat.rawRgba);
    if (bytes == null) {
      fail('Expected diagonal-line image bytes');
    }

    final straightWeight = _alphaInRegion(bytes, 40, 0, 0, 20, 40) / 20;
    final diagonalLength = sqrt(20 * 20 + 40 * 40);
    final diagonalWeight =
        _alphaInRegion(bytes, 40, 20, 0, 20, 40) / diagonalLength;
    expect(diagonalWeight, closeTo(straightWeight, 255));

    image.dispose();
    picture.dispose();
  });

  test('heavy box lines are twice the light line weight', () async {
    const sizes = [Size(8, 16), Size(10, 20), Size(12, 24), Size(20, 40)];
    const linePairs = [(0x2500, 0x2501), (0x2502, 0x2503)];

    for (final size in sizes) {
      for (final (light, heavy) in linePairs) {
        final recorder = PictureRecorder();
        final canvas = Canvas(recorder);
        final paint = Paint()..color = const Color(0xffffffff);
        paintProceduralGlyph(canvas, Offset.zero, size, light, paint);
        paintProceduralGlyph(
          canvas,
          Offset(size.width, 0),
          size,
          heavy,
          paint,
        );

        final picture = recorder.endRecording();
        final imageWidth = (size.width * 2).round();
        final imageHeight = size.height.round();
        final image = await picture.toImage(imageWidth, imageHeight);
        final bytes = await image.toByteData(format: ImageByteFormat.rawRgba);
        if (bytes == null) {
          fail('Expected heavy-line image bytes');
        }

        final cellWidth = size.width.round();
        final lightWeight =
            _alphaInRegion(bytes, imageWidth, 0, 0, cellWidth, imageHeight);
        final heavyWeight = _alphaInRegion(
          bytes,
          imageWidth,
          cellWidth,
          0,
          cellWidth,
          imageHeight,
        );
        final lineLength = switch (light) {
          0x2500 => cellWidth,
          _ => imageHeight,
        };
        expect(
          heavyWeight,
          closeTo(lightWeight * 2, lineLength * 255),
          reason: '${size.width}x${size.height} U+${heavy.toRadixString(16)}',
        );

        image.dispose();
        picture.dispose();
      }
    }
  });

  test('double box lines use equal strokes and spacing', () async {
    const sizes = [Size(8, 16), Size(10, 20), Size(12, 24), Size(20, 40)];
    const scales = [1.0, 2.0, 3.0];
    const glyphs = [(0x2550, true), (0x2551, false)];

    for (final size in sizes) {
      for (final scale in scales) {
        for (final (codePoint, isHorizontal) in glyphs) {
          final recorder = PictureRecorder();
          final canvas = Canvas(recorder)..scale(scale);
          final paint = Paint()..color = const Color(0xffffffff);
          paintProceduralGlyph(canvas, Offset.zero, size, codePoint, paint);

          final picture = recorder.endRecording();
          final imageWidth = (size.width * scale).round();
          final imageHeight = (size.height * scale).round();
          final image = await picture.toImage(imageWidth, imageHeight);
          final bytes = await image.toByteData(format: ImageByteFormat.rawRgba);
          if (bytes == null) {
            fail('Expected double-line image bytes');
          }

          final runs = switch (isHorizontal) {
            true => _alphaRunsInColumn(
                bytes,
                imageWidth,
                imageHeight,
                imageWidth ~/ 2,
              ),
            false => _alphaRunsInRow(
                bytes,
                imageWidth,
                imageHeight ~/ 2,
              ),
          };
          final dimensions = '${size.width}x${size.height} at ${scale}x';
          final glyph = 'U+${codePoint.toRadixString(16)}';
          expect(runs, hasLength(3), reason: '$glyph $dimensions');
          expect(
            runs[0],
            closeTo(runs[1], 1),
            reason: 'first stroke and gap for $glyph at $dimensions',
          );
          expect(
            runs[2],
            closeTo(runs[1], 1),
            reason: 'second stroke and gap for $glyph at $dimensions',
          );

          image.dispose();
          picture.dispose();
        }
      }
    }
  });

  test('box lines keep their default width when no line width is set',
      () async {
    const sizes = [Size(8, 16), Size(10, 20), Size(20, 40)];

    for (final size in sizes) {
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      final paint = Paint()..color = const Color(0xffffffff);
      paintProceduralGlyph(canvas, Offset.zero, size, 0x2500, paint);

      final picture = recorder.endRecording();
      final imageWidth = size.width.round();
      final imageHeight = size.height.round();
      final image = await picture.toImage(imageWidth, imageHeight);
      final bytes = await image.toByteData(format: ImageByteFormat.rawRgba);
      if (bytes == null) {
        fail('Expected default-width image bytes');
      }

      // 12% of the cell's width, at least a pixel, and the half pixel of
      // overlap on either side.
      final runs =
          _alphaRunsInColumn(bytes, imageWidth, imageHeight, imageWidth ~/ 2);
      expect(runs, hasLength(1), reason: '${size.width}x${size.height}');
      expect(
        runs.single,
        closeTo(max(1.0, size.width * 0.12) + 1, 1),
        reason: '${size.width}x${size.height}',
      );

      image.dispose();
      picture.dispose();
    }
  });

  test('rounded box corners draw as before when no line width is set',
      () async {
    const ratio = 1.25;
    const origin = Offset(0.27, 0.35);
    // A cell taller than wide, as text cells are, and one wider than tall,
    // where a corner's horizontal end runs straight to the cell's edge.
    const sizes = [Size(10.3, 21.7), Size(21.7, 10.3)];
    // Room for a cell of either size.
    const pitch = Size(22, 22);
    const corners = [0x256d, 0x256e, 0x256f, 0x2570];
    final paint = Paint()..color = const Color(0xffffffff);

    // A corner as drawn before a line width could be set: one antialiased
    // stroke, 12% of the cell's width, at least a pixel, and the half pixel
    // of overlap on either side, from the middle of one edge to the middle of
    // the next, turning at half the cell's shorter side.
    void paintBefore(Canvas canvas, Offset offset, Size size, int codePoint) {
      final x = offset.dx;
      final y = offset.dy;
      final centerX = x + size.width / 2;
      final centerY = y + size.height / 2;
      final isRight = codePoint == 0x256d || codePoint == 0x2570;
      final isDown = codePoint == 0x256d || codePoint == 0x256e;
      final horizontalDirection = isRight ? 1.0 : -1.0;
      final verticalDirection = isDown ? 1.0 : -1.0;
      final radius = min(size.width, size.height) / 2;
      canvas.save();
      canvas.clipRect(offset & size, doAntiAlias: false);
      canvas.drawPath(
        Path()
          ..moveTo(centerX, isDown ? y + size.height : y)
          ..lineTo(centerX, centerY + verticalDirection * radius)
          ..cubicTo(
            centerX,
            centerY + verticalDirection * 0.25 * radius,
            centerX + horizontalDirection * 0.25 * radius,
            centerY,
            centerX + horizontalDirection * radius,
            centerY,
          )
          ..lineTo(isRight ? x + size.width : x, centerY),
        Paint()
          ..color = paint.color
          ..strokeWidth = max(1.0, size.width * 0.12) + 0.5 * 2
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.butt
          ..strokeJoin = StrokeJoin.round
          ..isAntiAlias = true,
      );
      canvas.restore();
    }

    // Each size in a row of its own, each corner in a column, apart.
    Future<ByteData> render(
      void Function(Canvas, Offset, Size, int) paintCorner,
    ) async {
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder)..scale(ratio);
      for (final (row, size) in sizes.indexed) {
        for (final (column, codePoint) in corners.indexed) {
          final offset =
              origin.translate(pitch.width * column, pitch.height * row);
          paintCorner(canvas, offset, size, codePoint);
        }
      }
      final picture = recorder.endRecording();
      final image = await picture.toImage(
        ((origin.dx + pitch.width * corners.length) * ratio).ceil(),
        ((origin.dy + pitch.height * sizes.length) * ratio).ceil(),
      );
      final bytes = await image.toByteData(format: ImageByteFormat.rawRgba);
      image.dispose();
      picture.dispose();
      if (bytes == null) {
        fail('Expected corner image bytes');
      }
      return bytes;
    }

    final before = await render(paintBefore);
    final now = await render(
      (canvas, offset, size, codePoint) => paintProceduralGlyph(
        canvas,
        offset,
        size,
        codePoint,
        paint,
        devicePixelRatio: ratio,
      ),
    );

    expect(now.buffer.asUint8List(), before.buffer.asUint8List());
  });

  test('box lines draw at a set line width, whole across cells', () async {
    const sizes = [Size(8, 16), Size(10, 20), Size(20, 40)];
    const scales = [1.0, 2.0, 3.0];
    // Light horizontal and vertical, heavy horizontal, double horizontal,
    // each with the widths of its strokes and gaps in line widths.
    const glyphs = [
      (0x2500, true, [1]),
      (0x2502, false, [1]),
      (0x2501, true, [2]),
      (0x2550, true, [1, 1, 1]),
    ];

    for (final size in sizes) {
      for (final scale in scales) {
        for (final (codePoint, isHorizontal, widths) in glyphs) {
          final recorder = PictureRecorder();
          final canvas = Canvas(recorder)..scale(scale);
          final paint = Paint()..color = const Color(0xffffffff);
          for (var cell = 0; cell < 2; cell++) {
            paintProceduralGlyph(
              canvas,
              Offset(size.width * cell, 0),
              size,
              codePoint,
              paint,
              lineWidth: 1,
            );
          }

          final picture = recorder.endRecording();
          final imageWidth = (size.width * 2 * scale).round();
          final imageHeight = (size.height * scale).round();
          final image = await picture.toImage(imageWidth, imageHeight);
          final bytes = await image.toByteData(format: ImageByteFormat.rawRgba);
          if (bytes == null) {
            fail('Expected set-width image bytes');
          }

          final dimensions = '${size.width}x${size.height} at ${scale}x';
          final glyph = 'U+${codePoint.toRadixString(16)}';
          final across = switch (isHorizontal) {
            true => _alphaRunsInColumn(
                bytes,
                imageWidth,
                imageHeight,
                imageWidth ~/ 4,
              ),
            false => _alphaRunsInRow(bytes, imageWidth, imageHeight ~/ 2)
                .take(1)
                .toList(),
          };
          expect(
            across,
            [for (final width in widths) (width * scale).round()],
            reason: '$glyph at $dimensions',
          );
          if (isHorizontal) {
            for (var y = 0; y < imageHeight; y++) {
              final x = imageWidth ~/ 4;
              if (bytes.getUint8((y * imageWidth + x) * 4 + 3) == 0) {
                continue;
              }
              expect(
                _alphaRunsInRow(bytes, imageWidth, y),
                [imageWidth],
                reason: 'no seam in row $y of $glyph at $dimensions',
              );
            }
          }

          image.dispose();
          picture.dispose();
        }
      }
    }
  });

  test('procedural glyphs do not bleed outside their cell', () async {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..color = const Color(0xffffffff);

    paintProceduralGlyph(
      canvas,
      const Offset(10, 0),
      const Size(10, 10),
      0x2588,
      paint,
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(30, 10);
    final bytes = await image.toByteData(format: ImageByteFormat.rawRgba);
    if (bytes == null) {
      fail('Expected block image bytes');
    }

    int alphaAt(int x, int y) => bytes.getUint8((y * 30 + x) * 4 + 3);
    expect(alphaAt(9, 5), 0);
    expect(alphaAt(10, 5), greaterThan(0));
    expect(alphaAt(19, 5), greaterThan(0));
    expect(alphaAt(20, 5), 0);

    image.dispose();
    picture.dispose();
  });

  test('adjacent block elements have no subpixel seams', () async {
    const scale = 2.0;
    const cellSize = Size(9.3, 18.6);
    const cellCount = 3;
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder)..scale(scale);
    final paint = Paint()..color = const Color(0xffffffff);

    for (var column = 0; column < cellCount; column++) {
      paintProceduralGlyph(
        canvas,
        Offset(column * cellSize.width, 0),
        cellSize,
        0x2580,
        paint,
      );
    }

    final picture = recorder.endRecording();
    final imageWidth = (cellSize.width * cellCount * scale).ceil();
    final imageHeight = (cellSize.height * scale).ceil();
    final image = await picture.toImage(imageWidth, imageHeight);
    final bytes = await image.toByteData(format: ImageByteFormat.rawRgba);
    if (bytes == null) {
      fail('Expected adjacent-block image bytes');
    }

    final sampleY = (cellSize.height * scale / 4).floor();
    for (var sampleX = 1; sampleX < imageWidth - 1; sampleX++) {
      expect(
        bytes.getUint8((sampleY * imageWidth + sampleX) * 4 + 3),
        255,
        reason: 'pixel $sampleX between adjacent U+2580 cells',
      );
    }

    image.dispose();
    picture.dispose();
  });

  test('procedural glyph rendering falls back for regular text', () {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);

    expect(
      paintProceduralGlyph(
        canvas,
        Offset.zero,
        const Size(10, 10),
        'A'.codeUnitAt(0),
        Paint(),
      ),
      isFalse,
    );

    recorder.endRecording().dispose();
  });

  test('procedural glyph rendering covers every block element', () {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..color = const Color(0xffffffff);

    for (var codePoint = 0x2580; codePoint <= 0x259f; codePoint++) {
      expect(
        paintProceduralGlyph(
          canvas,
          Offset.zero,
          const Size(10, 20),
          codePoint,
          paint,
        ),
        isTrue,
        reason: 'U+${codePoint.toRadixString(16)}',
      );
    }

    recorder.endRecording().dispose();
  });

  test('procedural glyph rendering covers corner triangles', () async {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..color = const Color(0xffffffff);
    const codePoints = [
      0x25e2,
      0x25e3,
      0x25e4,
      0x25e5,
      0x25f8,
      0x25f9,
      0x25fa,
      0x25ff,
    ];

    for (var index = 0; index < codePoints.length; index++) {
      expect(
        paintProceduralGlyph(
          canvas,
          Offset(index * 20, 0),
          const Size(20, 40),
          codePoints[index],
          paint,
        ),
        isTrue,
      );
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(codePoints.length * 20, 40);
    final bytes = await image.toByteData(format: ImageByteFormat.rawRgba);
    if (bytes == null) {
      fail('Expected corner-triangle image bytes');
    }

    for (var index = 0; index < codePoints.length; index++) {
      expect(
        _hasAnyAlphaInCell(
            bytes, codePoints.length * 20, index * 20, 0, 20, 40),
        isTrue,
        reason: 'U+${codePoints[index].toRadixString(16)}',
      );
    }

    image.dispose();
    picture.dispose();
  });

  test('procedural glyph rendering covers dashed and diagonal box lines', () {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..color = const Color(0xffffffff);
    const codePoints = [
      0x2504,
      0x2505,
      0x2506,
      0x2507,
      0x2508,
      0x2509,
      0x250a,
      0x250b,
      0x254c,
      0x254d,
      0x254e,
      0x254f,
      0x2571,
      0x2572,
      0x2573,
    ];

    for (final codePoint in codePoints) {
      expect(
        paintProceduralGlyph(
          canvas,
          Offset.zero,
          const Size(10, 20),
          codePoint,
          paint,
        ),
        isTrue,
        reason: 'U+${codePoint.toRadixString(16)}',
      );
    }

    recorder.endRecording().dispose();
  });

  test('procedural glyph rendering covers light and heavy box joins', () {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..color = const Color(0xffffffff);

    for (var codePoint = 0x250c; codePoint <= 0x254b; codePoint++) {
      expect(
        paintProceduralGlyph(
          canvas,
          Offset.zero,
          const Size(10, 20),
          codePoint,
          paint,
        ),
        isTrue,
        reason: 'U+${codePoint.toRadixString(16)}',
      );
    }

    recorder.endRecording().dispose();
  });

  test('procedural glyph rendering covers the full box drawing block', () {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..color = const Color(0xffffffff);

    for (var codePoint = 0x2500; codePoint <= 0x257f; codePoint++) {
      expect(
        paintProceduralGlyph(
          canvas,
          Offset.zero,
          const Size(10, 20),
          codePoint,
          paint,
        ),
        isTrue,
        reason: 'U+${codePoint.toRadixString(16)}',
      );
    }

    recorder.endRecording().dispose();
  });

  test('procedural braille blank has no visible dots', () async {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);

    expect(
      paintProceduralGlyph(
        canvas,
        Offset.zero,
        const Size(10, 20),
        0x2800,
        Paint()..color = const Color(0xffffffff),
      ),
      isTrue,
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(10, 20);
    final bytes = await image.toByteData(format: ImageByteFormat.rawRgba);
    if (bytes == null) {
      fail('Expected braille image bytes');
    }

    expect(_hasAnyAlpha(bytes, 10, 20), isFalse);

    image.dispose();
    picture.dispose();
  });

  test('procedural braille renders all eight dots', () async {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);

    expect(
      paintProceduralGlyph(
        canvas,
        Offset.zero,
        const Size(20, 40),
        0x28ff,
        Paint()..color = const Color(0xffffffff),
      ),
      isTrue,
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(20, 40);
    final bytes = await image.toByteData(format: ImageByteFormat.rawRgba);
    if (bytes == null) {
      fail('Expected braille image bytes');
    }

    for (final x in [6, 14]) {
      for (final y in [6, 15, 24, 33]) {
        expect(_alphaNear(bytes, 20, 40, x, y), greaterThan(0));
      }
    }

    image.dispose();
    picture.dispose();
  });

  test('procedural glyph rendering covers powerline separators', () {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..color = const Color(0xffffffff);

    final codePoints = [
      for (var codePoint = 0xe0b0; codePoint <= 0xe0bf; codePoint++) codePoint,
      0xe0d2,
      0xe0d4,
    ];

    for (final codePoint in codePoints) {
      expect(
        paintProceduralGlyph(
          canvas,
          Offset.zero,
          const Size(10, 20),
          codePoint,
          paint,
        ),
        isTrue,
        reason: 'U+${codePoint.toRadixString(16)}',
      );
    }

    recorder.endRecording().dispose();
  });

  test('procedural glyph rendering covers branch graph sprites', () async {
    const firstCodePoint = 0xf5d0;
    const lastCodePoint = 0xf60d;
    const cellWidth = 20;
    const cellHeight = 40;
    const glyphCount = lastCodePoint - firstCodePoint + 1;
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..color = const Color(0xffffffff);

    for (var index = 0; index < glyphCount; index++) {
      expect(
        paintProceduralGlyph(
          canvas,
          Offset((index * cellWidth).toDouble(), 0),
          const Size(20, 40),
          firstCodePoint + index,
          paint,
        ),
        isTrue,
      );
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(glyphCount * cellWidth, cellHeight);
    final bytes = await image.toByteData(format: ImageByteFormat.rawRgba);
    if (bytes == null) {
      fail('Expected branch graph image bytes');
    }

    for (var index = 0; index < glyphCount; index++) {
      expect(
        _hasAnyAlphaInCell(
          bytes,
          glyphCount * cellWidth,
          index * cellWidth,
          0,
          cellWidth,
          cellHeight,
        ),
        isTrue,
        reason: 'U+${(firstCodePoint + index).toRadixString(16)}',
      );
    }

    image.dispose();
    picture.dispose();
  });

  test('procedural branch graph sprites fade and distinguish nodes', () async {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..color = const Color(0xffffffff);

    paintProceduralGlyph(
      canvas,
      Offset.zero,
      const Size(20, 40),
      0xf5d2,
      paint,
    );
    paintProceduralGlyph(
      canvas,
      const Offset(20, 0),
      const Size(20, 40),
      0xf5ee,
      paint,
    );
    paintProceduralGlyph(
      canvas,
      const Offset(40, 0),
      const Size(20, 40),
      0xf5ef,
      paint,
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(60, 40);
    final bytes = await image.toByteData(format: ImageByteFormat.rawRgba);
    if (bytes == null) {
      fail('Expected branch graph detail image bytes');
    }

    int alphaAt(int x, int y) => bytes.getUint8((y * 60 + x) * 4 + 3);
    expect(alphaAt(1, 20), greaterThan(alphaAt(18, 20)));
    expect(alphaAt(30, 20), greaterThan(0));
    expect(alphaAt(50, 20), 0);

    image.dispose();
    picture.dispose();
  });

  test('procedural powerline triangle separators paint visible pixels',
      () async {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..color = const Color(0xffffffff);

    for (var index = 0; index < 8; index++) {
      expect(
        paintProceduralGlyph(
          canvas,
          Offset(index * 10, 0),
          const Size(10, 20),
          0xe0b8 + index,
          paint,
        ),
        isTrue,
        reason: 'U+${(0xe0b8 + index).toRadixString(16)}',
      );
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(80, 20);
    final bytes = await image.toByteData(format: ImageByteFormat.rawRgba);
    if (bytes == null) {
      fail('Expected powerline image bytes');
    }

    for (var index = 0; index < 8; index++) {
      expect(
        _hasAnyAlphaInCell(bytes, 80, index * 10, 0, 10, 20),
        isTrue,
        reason: 'U+${(0xe0b8 + index).toRadixString(16)}',
      );
    }

    image.dispose();
    picture.dispose();
  });

  test('procedural extended powerline separators paint visible pixels',
      () async {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..color = const Color(0xffffffff);
    const codePoints = [0xe0d2, 0xe0d4];

    for (var index = 0; index < codePoints.length; index++) {
      expect(
        paintProceduralGlyph(
          canvas,
          Offset(index * 10, 0),
          const Size(10, 20),
          codePoints[index],
          paint,
        ),
        isTrue,
        reason: 'U+${codePoints[index].toRadixString(16)}',
      );
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(20, 20);
    final bytes = await image.toByteData(format: ImageByteFormat.rawRgba);
    if (bytes == null) {
      fail('Expected extended powerline image bytes');
    }

    for (var index = 0; index < codePoints.length; index++) {
      expect(
        _hasAnyAlphaInCell(bytes, 20, index * 10, 0, 10, 20),
        isTrue,
        reason: 'U+${codePoints[index].toRadixString(16)}',
      );
    }

    image.dispose();
    picture.dispose();
  });

  test('procedural glyph rendering covers prompt symbol glyphs', () {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..color = const Color(0xffffffff);
    const codePoints = [
      0x00b0,
      0x2014,
      0x2190,
      0x2191,
      0x2192,
      0x2193,
      0x21b5,
      0x25a0,
      0x25b2,
      0x25b6,
      0x25bc,
      0x25c0,
      0x25c9,
      0x25cb,
      0x25cf,
      0x25e6,
      0x25ef,
      0x2713,
      0x279c,
    ];

    for (final codePoint in codePoints) {
      expect(
        paintProceduralGlyph(
          canvas,
          Offset.zero,
          const Size(20, 40),
          codePoint,
          paint,
        ),
        isTrue,
        reason: 'U+${codePoint.toRadixString(16)}',
      );
    }

    recorder.endRecording().dispose();
  });

  test('procedural prompt symbol glyphs paint visible pixels', () async {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..color = const Color(0xffffffff);

    expect(
      paintProceduralGlyph(
        canvas,
        Offset.zero,
        const Size(20, 40),
        0x279c,
        paint,
      ),
      isTrue,
    );
    expect(
      paintProceduralGlyph(
        canvas,
        const Offset(20, 0),
        const Size(20, 40),
        0x2713,
        paint,
      ),
      isTrue,
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(40, 40);
    final bytes = await image.toByteData(format: ImageByteFormat.rawRgba);
    if (bytes == null) {
      fail('Expected prompt symbol image bytes');
    }

    expect(_hasAnyAlphaInCell(bytes, 40, 0, 0, 20, 40), isTrue);
    expect(_hasAnyAlphaInCell(bytes, 40, 20, 0, 20, 40), isTrue);

    image.dispose();
    picture.dispose();
  });

  test('procedural glyph rendering covers legacy computing blocks', () {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..color = const Color(0xffffffff);
    final codePoints = <int>[
      for (var codePoint = 0x1fb00; codePoint <= 0x1fbaf; codePoint++)
        codePoint,
      for (var codePoint = 0x1fbbd; codePoint <= 0x1fbbf; codePoint++)
        codePoint,
      for (var codePoint = 0x1fbce; codePoint <= 0x1fbef; codePoint++)
        codePoint,
      for (var codePoint = 0x1cc1b; codePoint <= 0x1cc1e; codePoint++)
        codePoint,
      for (var codePoint = 0x1cc21; codePoint <= 0x1cc2f; codePoint++)
        codePoint,
      for (var codePoint = 0x1cc30; codePoint <= 0x1cc3f; codePoint++)
        codePoint,
      for (var codePoint = 0x1cd00; codePoint <= 0x1cde5; codePoint++)
        codePoint,
      0x1ce00,
      0x1ce01,
      0x1ce0b,
      0x1ce0c,
      for (var codePoint = 0x1ce16; codePoint <= 0x1ce19; codePoint++)
        codePoint,
      for (var codePoint = 0x1ce51; codePoint <= 0x1ce8f; codePoint++)
        codePoint,
      for (var codePoint = 0x1ce90; codePoint <= 0x1ceaf; codePoint++)
        codePoint,
    ];

    for (final codePoint in codePoints) {
      expect(
        paintProceduralGlyph(
          canvas,
          Offset.zero,
          const Size(10, 20),
          codePoint,
          paint,
        ),
        isTrue,
        reason: 'U+${codePoint.toRadixString(16)}',
      );
    }

    recorder.endRecording().dispose();
  });

  test('procedural extended legacy glyphs paint visible pixels', () async {
    final glyphs = <int>[
      0x1fb3c,
      0x1fb41,
      0x1fb52,
      0x1fb67,
      0x1fb68,
      0x1fb6c,
      0x1fb70,
      0x1fb76,
      0x1fb98,
      0x1fb99,
      0x1fb9a,
      0x1fb9c,
      0x1fba0,
      0x1fbae,
      0x1fbaf,
      0x1fbbd,
      0x1fbbf,
      0x1fbce,
      0x1fbcf,
      0x1fbd0,
      0x1fbdf,
      0x1fbe0,
      0x1fbe4,
      0x1fbe8,
      0x1fbef,
      for (var codePoint = 0x1cc30; codePoint <= 0x1cc3f; codePoint++)
        codePoint,
      0x1ce00,
      0x1ce01,
      0x1ce0b,
      0x1ce0c,
    ];

    for (final codePoint in glyphs) {
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      final paint = Paint()..color = const Color(0xffffffff);
      expect(
        paintProceduralGlyph(
          canvas,
          Offset.zero,
          const Size(20, 40),
          codePoint,
          paint,
        ),
        isTrue,
      );

      final picture = recorder.endRecording();
      final image = await picture.toImage(20, 40);
      final bytes = await image.toByteData(format: ImageByteFormat.rawRgba);
      if (bytes == null) {
        fail('Expected legacy glyph image bytes');
      }
      expect(
        _hasAnyAlpha(bytes, 20, 40),
        isTrue,
        reason: 'U+${codePoint.toRadixString(16)}',
      );
      image.dispose();
      picture.dispose();
    }
  });

  test('procedural negative legacy glyphs carve transparent lines', () async {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..color = const Color(0xffffffff);

    paintProceduralGlyph(
      canvas,
      Offset.zero,
      const Size(20, 40),
      0x1fbbd,
      paint,
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(20, 40);
    final bytes = await image.toByteData(format: ImageByteFormat.rawRgba);
    if (bytes == null) {
      fail('Expected negative legacy glyph image bytes');
    }

    int alphaAt(int x, int y) => bytes.getUint8((y * 20 + x) * 4 + 3);
    expect(alphaAt(10, 20), 0);
    expect(alphaAt(10, 5), greaterThan(0));

    image.dispose();
    picture.dispose();
  });

  test('procedural octants follow the Unicode 17 cell grid', () async {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..color = const Color(0xffffffff);

    paintProceduralGlyph(
      canvas,
      Offset.zero,
      const Size(20, 40),
      0x1cd00,
      paint,
    );
    paintProceduralGlyph(
      canvas,
      const Offset(20, 0),
      const Size(20, 40),
      0x1cde5,
      paint,
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(40, 40);
    final bytes = await image.toByteData(format: ImageByteFormat.rawRgba);
    if (bytes == null) {
      fail('Expected octant glyph image bytes');
    }

    int alphaAt(int x, int y) => bytes.getUint8((y * 40 + x) * 4 + 3);
    expect(alphaAt(5, 5), 0);
    expect(alphaAt(5, 15), greaterThan(0));
    expect(alphaAt(15, 15), 0);
    expect(alphaAt(25, 5), 0);
    expect(alphaAt(35, 5), greaterThan(0));
    expect(alphaAt(25, 15), greaterThan(0));

    image.dispose();
    picture.dispose();
  });

  test('procedural circle pieces join across cell boundaries', () async {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..color = const Color(0xffffffff);

    paintProceduralGlyph(
      canvas,
      Offset.zero,
      const Size(20, 40),
      0x1cc30,
      paint,
    );
    paintProceduralGlyph(
      canvas,
      const Offset(20, 0),
      const Size(20, 40),
      0x1cc31,
      paint,
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(40, 40);
    final bytes = await image.toByteData(format: ImageByteFormat.rawRgba);
    if (bytes == null) {
      fail('Expected circle-piece image bytes');
    }

    int alphaAt(int x, int y) => bytes.getUint8((y * 40 + x) * 4 + 3);
    expect(alphaAt(19, 11), greaterThan(0));
    expect(alphaAt(20, 11), greaterThan(0));

    image.dispose();
    picture.dispose();
  });
}

bool _hasAnyAlpha(ByteData bytes, int width, int height) {
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      if (bytes.getUint8((y * width + x) * 4 + 3) != 0) {
        return true;
      }
    }
  }
  return false;
}

int _alphaInRow(ByteData bytes, int imageWidth, int y, int x, int width) {
  var alpha = 0;
  for (var column = x; column < x + width; column++) {
    alpha += bytes.getUint8((y * imageWidth + column) * 4 + 3);
  }
  return alpha;
}

int _alphaInRegion(
  ByteData bytes,
  int imageWidth,
  int x,
  int y,
  int width,
  int height,
) {
  var alpha = 0;
  for (var row = y; row < y + height; row++) {
    alpha += _alphaInRow(bytes, imageWidth, row, x, width);
  }
  return alpha;
}

List<int> _alphaRunsInColumn(
  ByteData bytes,
  int imageWidth,
  int imageHeight,
  int x,
) {
  final runs = <int>[];
  var currentOpaque = false;
  var currentLength = 0;
  for (var y = 0; y < imageHeight; y++) {
    final opaque = bytes.getUint8((y * imageWidth + x) * 4 + 3) != 0;
    if (opaque == currentOpaque) {
      currentLength++;
      continue;
    }
    if (currentLength > 0 && (currentOpaque || runs.isNotEmpty)) {
      runs.add(currentLength);
    }
    currentOpaque = opaque;
    currentLength = 1;
  }
  if (currentLength > 0 && currentOpaque) {
    runs.add(currentLength);
  }
  return runs;
}

List<int> _alphaRunsInRow(
  ByteData bytes,
  int imageWidth,
  int y,
) {
  final runs = <int>[];
  var currentOpaque = false;
  var currentLength = 0;
  for (var x = 0; x < imageWidth; x++) {
    final opaque = bytes.getUint8((y * imageWidth + x) * 4 + 3) != 0;
    if (opaque == currentOpaque) {
      currentLength++;
      continue;
    }
    if (currentLength > 0 && (currentOpaque || runs.isNotEmpty)) {
      runs.add(currentLength);
    }
    currentOpaque = opaque;
    currentLength = 1;
  }
  if (currentLength > 0 && currentOpaque) {
    runs.add(currentLength);
  }
  return runs;
}

bool _hasAnyAlphaInCell(
  ByteData bytes,
  int imageWidth,
  int left,
  int top,
  int width,
  int height,
) {
  for (var y = top; y < top + height; y++) {
    for (var x = left; x < left + width; x++) {
      if (bytes.getUint8((y * imageWidth + x) * 4 + 3) != 0) {
        return true;
      }
    }
  }
  return false;
}

int _alphaNear(ByteData bytes, int width, int height, int x, int y) {
  var maximum = 0;
  for (var offsetY = -2; offsetY <= 2; offsetY++) {
    for (var offsetX = -2; offsetX <= 2; offsetX++) {
      final sampleX = x + offsetX;
      final sampleY = y + offsetY;
      if (sampleX < 0 || sampleX >= width || sampleY < 0 || sampleY >= height) {
        continue;
      }
      final alpha = bytes.getUint8((sampleY * width + sampleX) * 4 + 3);
      maximum = max(maximum, alpha);
    }
  }
  return maximum;
}
