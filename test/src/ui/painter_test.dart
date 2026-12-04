import 'dart:typed_data';

import 'dart:ui' as ui;
import 'package:flutter/widgets.dart'
    show TextDecoration, TextDecorationStyle, TextScaler;
import 'package:flutter_test/flutter_test.dart';
import 'package:xterm2/src/ui/painter.dart';
import 'package:xterm2/xterm.dart';

void main() {
  test('the cell size is the style\'s measured cell size', () {
    const style = TerminalStyle(fontSize: 17);
    const scaler = TextScaler.linear(1.3);
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: style,
      textScaler: scaler,
    );

    expect(painter.cellSize, style.measureCellSize(textScaler: scaler));
    expect(
      style.copyWith(fontSize: 34).measureCellSize().width,
      greaterThan(style.measureCellSize().width),
    );
    painter.dispose();
  });

  test('reverse display swaps normal cell backgrounds', () {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(),
      textScaler: TextScaler.noScaling,
    );
    final cell = CellData.empty();

    expect(painter.resolveCellBackgroundColor(cell), isNull);

    painter.reverseDisplay = true;
    expect(
      painter.resolveCellBackgroundColor(cell),
      TerminalThemes.whiteOnBlack.foreground,
    );

    cell.flags = CellFlags.inverse;
    expect(painter.resolveCellBackgroundColor(cell), isNull);
    painter.dispose();
  });

  test('paintLine hides blinking text during the off phase', () async {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final terminal = Terminal()..write('\x1b[5mX');
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);

    final hasBlinkingText = painter.paintLine(
      canvas,
      Offset.zero,
      terminal.buffer.lines[0],
      blinkVisible: false,
    );

    expect(hasBlinkingText, isTrue);
    expect(painter.paragraphCacheLength, 0);

    painter.paintLine(canvas, Offset.zero, terminal.buffer.lines[0]);
    expect(painter.paragraphCacheLength, 1);

    recorder.endRecording().dispose();
    painter.dispose();
  });

  test('paintLine splits backgrounds from foreground glyphs', () async {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final terminal = Terminal()..write('\x1b[48;2;12;34;56mX');
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);

    painter.paintLineBackgrounds(canvas, Offset.zero, terminal.buffer.lines[0]);
    expect(painter.paragraphCacheLength, 0);

    painter.paintLineForegrounds(canvas, Offset.zero, terminal.buffer.lines[0]);
    expect(painter.paragraphCacheLength, 1);

    recorder.endRecording().dispose();
    painter.dispose();
  });

  test('paintLine renders decorated spaces without glyph layouts', () {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final terminal = Terminal()..write('   \x1b[4m \x1b[0m ');
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);

    painter.paintLineForegrounds(canvas, Offset.zero, terminal.buffer.lines[0]);

    expect(painter.paragraphCacheLength, 0);

    recorder.endRecording().dispose();
    painter.dispose();
  });

  test('paintLine skips horizontal tab glyph layouts', () {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final terminal = Terminal()..write('\t');
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);

    painter.paintLineForegrounds(canvas, Offset.zero, terminal.buffer.lines[0]);

    expect(painter.paragraphCacheLength, 0);

    recorder.endRecording().dispose();
    painter.dispose();
  });

  test('paintLine foreground override uses separate glyph cache entry', () {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final terminal = Terminal()..write('X');
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);

    painter.paintLineForegrounds(canvas, Offset.zero, terminal.buffer.lines[0]);
    expect(painter.paragraphCacheLength, 1);

    painter.paintLineForegrounds(
      canvas,
      Offset.zero,
      terminal.buffer.lines[0],
      cursorColumn: 0,
      cursorForeground: const ui.Color(0xFF000000),
    );
    expect(painter.paragraphCacheLength, 2);

    painter.paintLineForegrounds(
      canvas,
      Offset.zero,
      terminal.buffer.lines[0],
      foregroundOverride: const ui.Color(0xFF00FF00),
    );
    expect(painter.paragraphCacheLength, 3);

    recorder.endRecording().dispose();
    painter.dispose();
  });

  test('TerminalPainter bounds its paragraph cache', () {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
      paragraphCacheSize: 2,
    );
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final cell = CellData.empty()
      ..content = 0x41 | (1 << CellContent.widthShift);

    for (var color = 1; color <= 3; color++) {
      cell.foreground = CellColor.rgb | color;
      painter.paintCellForeground(canvas, Offset.zero, cell);
    }

    expect(painter.paragraphCacheLength, 2);
    recorder.endRecording().dispose();
    painter.dispose();
  });

  test('paintLine reuses glyph layout across background colors', () {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final terminal = Terminal()..write('\x1b[41mX\x1b[42mX');
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);

    painter.paintLineForegrounds(canvas, Offset.zero, terminal.buffer.lines[0]);

    expect(painter.paragraphCacheLength, 1);

    recorder.endRecording().dispose();
    painter.dispose();
  });

  test('TerminalPainter resolves OSC color overrides', () {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final terminal = Terminal()
      ..write(
        '\x1b]4;1;#123456\x1b\\'
        '\x1b]10;#234567;#345678;#456789\x1b\\'
        '\x1b]17;#56789a\x1b\\'
        '\x1b]19;#6789ab\x1b\\',
      );

    painter.updateColorOverrides(
      terminal,
      terminal.colorRevision,
      terminal.indexedColorOverrides,
      terminal.specialColorOverrides,
      terminal.foregroundColorOverride,
      terminal.backgroundColorOverride,
      terminal.cursorColorOverride,
      terminal.selectionColorOverride,
      terminal.selectionForegroundColorOverride,
    );

    expect(
      painter.resolveForegroundColor(CellColor.named | 1),
      const ui.Color(0xff123456),
    );
    expect(
      painter.resolveForegroundColor(CellColor.normal),
      const ui.Color(0xff234567),
    );
    expect(painter.backgroundColor, const ui.Color(0xff345678));
    expect(painter.cursorColor, const ui.Color(0xff456789));
    expect(painter.selectionColor, const ui.Color(0xff56789a));
    expect(painter.selectionForegroundColor, const ui.Color(0xff6789ab));

    painter.dispose();
  });

  test('TerminalPainter falls back for invalid palette colors', () {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );

    expect(
      painter.resolveForegroundColor(CellColor.palette | 300),
      painter.foregroundColor,
    );
    expect(
      painter.resolveBackgroundColor(CellColor.palette | 300),
      painter.backgroundColor,
    );

    painter.dispose();
  });

  test('TerminalPainter maps bold ANSI colors to bright palette', () {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final redCell = CellData.empty()
      ..foreground = CellColor.named | 1
      ..flags = CellFlags.bold;
    final brightRedCell = CellData.empty()
      ..foreground = CellColor.named | 9
      ..flags = CellFlags.bold;
    final rgbCell = CellData.empty()
      ..foreground = CellColor.rgb | 0x102030
      ..flags = CellFlags.bold;

    expect(
      painter.resolveCellForegroundColor(redCell),
      TerminalThemes.whiteOnBlack.brightRed,
    );
    expect(
      painter.resolveCellForegroundColor(brightRedCell),
      TerminalThemes.whiteOnBlack.brightRed,
    );
    expect(
      painter.resolveCellForegroundColor(rgbCell),
      const ui.Color(0xff102030),
    );

    painter.dispose();
  });

  test('TerminalPainter lets OSC bold color override bold bright mapping', () {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final terminal = Terminal()..write('\x1b]5;0;#123456\x1b\\');
    painter.updateColorOverrides(
      terminal,
      terminal.colorRevision,
      terminal.indexedColorOverrides,
      terminal.specialColorOverrides,
      terminal.foregroundColorOverride,
      terminal.backgroundColorOverride,
      terminal.cursorColorOverride,
      terminal.selectionColorOverride,
      terminal.selectionForegroundColorOverride,
    );
    final cell = CellData.empty()
      ..foreground = CellColor.named | 1
      ..flags = CellFlags.bold;

    expect(
      painter.resolveCellForegroundColor(cell),
      const ui.Color(0xff123456),
    );

    painter.dispose();
  });

  test('TerminalPainter dims faint text without making it transparent', () {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final cell = CellData.empty()
      ..foreground = CellColor.rgb | 0xC86432
      ..flags = CellFlags.faint;

    final color = painter.resolveCellForegroundColor(cell);

    expect(color.a, 1);
    expect(color.r, closeTo((0xC8 / 0xFF) * 0.66, 0.001));
    expect(color.g, closeTo((0x64 / 0xFF) * 0.66, 0.001));
    expect(color.b, closeTo((0x32 / 0xFF) * 0.66, 0.001));
    painter.dispose();
  });

  test('TerminalPainter dims logical foreground before inverse swap', () {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final cell = CellData.empty()
      ..foreground = CellColor.rgb | 0xC86432
      ..background = CellColor.rgb | 0x102030
      ..flags = CellFlags.faint | CellFlags.inverse;

    final foreground = painter.resolveCellForegroundColor(cell);
    final background = painter.resolveCellBackgroundColor(cell);

    expect(foreground, const ui.Color(0xFF102030));
    expect(background, isNotNull);
    if (background case final color?) {
      expect(color.a, 1);
      expect(color.r, closeTo((0xC8 / 0xFF) * 0.66, 0.001));
      expect(color.g, closeTo((0x64 / 0xFF) * 0.66, 0.001));
      expect(color.b, closeTo((0x32 / 0xFF) * 0.66, 0.001));
    }
    painter.dispose();
  });

  test('TerminalPainter applies OSC special attribute colors', () {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final terminal = Terminal()
      ..write(
        '\x1b]5;0;#111111;2;#222222;3;#333333;4;#444444\x1b\\',
      );

    painter.updateColorOverrides(
      terminal,
      terminal.colorRevision,
      terminal.indexedColorOverrides,
      terminal.specialColorOverrides,
      terminal.foregroundColorOverride,
      terminal.backgroundColorOverride,
      terminal.cursorColorOverride,
      terminal.selectionColorOverride,
      terminal.selectionForegroundColorOverride,
    );

    final boldCell = CellData.empty()..flags = CellFlags.bold;
    final blinkCell = CellData.empty()..flags = CellFlags.blink;
    final italicCell = CellData.empty()..flags = CellFlags.italic;
    final inverseCell = CellData.empty()..flags = CellFlags.inverse;

    expect(
      painter.resolveCellForegroundColor(boldCell),
      const ui.Color(0xff111111),
    );
    expect(
      painter.resolveCellForegroundColor(blinkCell),
      const ui.Color(0xff222222),
    );
    expect(
      painter.resolveCellForegroundColor(inverseCell),
      const ui.Color(0xff333333),
    );
    expect(
      painter.resolveCellForegroundColor(italicCell),
      const ui.Color(0xff444444),
    );

    painter.dispose();
  });

  test('TerminalPainter invalidates colors when terminal changes', () {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final first = Terminal()..write('\x1b]4;1;#112233\x1b\\');
    final second = Terminal()..write('\x1b]4;1;#445566\x1b\\');

    void apply(Terminal terminal) {
      painter.updateColorOverrides(
        terminal,
        terminal.colorRevision,
        terminal.indexedColorOverrides,
        terminal.specialColorOverrides,
        terminal.foregroundColorOverride,
        terminal.backgroundColorOverride,
        terminal.cursorColorOverride,
        terminal.selectionColorOverride,
        terminal.selectionForegroundColorOverride,
      );
    }

    apply(first);
    expect(
      painter.resolveForegroundColor(CellColor.named | 1),
      const ui.Color(0xff112233),
    );

    apply(second);
    expect(
      painter.resolveForegroundColor(CellColor.named | 1),
      const ui.Color(0xff445566),
    );

    painter.dispose();
  });

  test('TerminalPainter keeps cursors visible on low-contrast cells', () {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final cell = CellData.empty()
      ..foreground = CellColor.named
      ..background = CellColor.named;

    final colors = painter.resolveCursorColors(cell);

    expect(colors.background, painter.foregroundColor);
    expect(colors.foreground, painter.backgroundColor);

    painter.dispose();
  });

  test('TerminalPainter reveals low-contrast selected text', () {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final cell = CellData.empty()..foreground = CellColor.rgb | 0xaeafad;

    final color = painter.resolveSelectionForegroundColor(cell);

    expect(color, painter.backgroundColor);
    painter.dispose();
  });

  test('TerminalPainter preserves contrasting selected text', () {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final cell = CellData.empty()..foreground = CellColor.rgb | 0xff0000;

    final color = painter.resolveSelectionForegroundColor(cell);

    expect(color, const ui.Color(0xffff0000));
    painter.dispose();
  });

  test('TerminalPainter cell width fits visible ASCII glyphs', () {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final textStyle = painter.textStyle.toTextStyle();
    final paragraphStyle = textStyle.getParagraphStyle();
    final textStyleRun = textStyle.getTextStyle(
      textScaler: painter.textScaler,
    );

    for (final codePoint in [0x21, 0x4d, 0x57, 0x6d, 0x7e]) {
      final builder = ui.ParagraphBuilder(paragraphStyle);
      builder.pushStyle(textStyleRun);
      builder.addText(String.fromCharCode(codePoint));

      final paragraph = builder.build();
      paragraph.layout(const ui.ParagraphConstraints(width: double.infinity));

      expect(
        painter.cellSize.width,
        greaterThanOrEqualTo(paragraph.maxIntrinsicWidth),
      );
      paragraph.dispose();
    }

    painter.dispose();
  });

  test('block cursor spans the requested cell width', () async {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );

    final image = await _paintCursor(
      painter,
      Offset.zero,
      TerminalCursorType.block,
      cellWidth: 2,
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final byteData = bytes;
    if (byteData == null) {
      fail('Expected cursor image bytes');
    }

    final firstCellX = (painter.cellSize.width / 2).round();
    final secondCellX = (painter.cellSize.width * 1.5).round();
    expect(_alphaAt(byteData, image.width, firstCellX, 1), greaterThan(0));
    expect(_alphaAt(byteData, image.width, secondCellX, 1), greaterThan(0));

    image.dispose();
  });

  test('paintLine shapes combining characters with their base glyph', () async {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final baseTerminal = Terminal()..write('X');
    final combinedTerminal = Terminal()..write('X\u0338');
    expect(
      combinedTerminal.buffer.lines[0].getCombiningCharacters(0),
      '\u0338',
    );

    final baseImage = await _paintLine(
      painter,
      baseTerminal.buffer.lines[0],
    );
    final combinedImage = await _paintLine(
      painter,
      combinedTerminal.buffer.lines[0],
    );

    expect(painter.paragraphCacheLength, 2);
    expect(combinedTerminal.buffer.cursorX, 1);

    baseImage.dispose();
    combinedImage.dispose();
  });

  test('paintCellForeground clips glyphs to their terminal cell span',
      () async {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 40, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final cell = CellData.empty()
      ..content = 0x1F600 | (1 << CellContent.widthShift);
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);

    painter.paintCellForeground(canvas, Offset.zero, cell);

    final picture = recorder.endRecording();
    final image = await picture.toImage(120, 60);
    picture.dispose();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final byteData = bytes;
    if (byteData == null) {
      fail('Expected glyph image bytes');
    }

    final clipEnd = painter.cellSize.width.ceil();
    expect(
      _hasAnyAlphaInRect(
        byteData,
        image.width,
        0,
        0,
        clipEnd,
        image.height,
      ),
      isTrue,
    );
    expect(
      _hasAnyAlphaInRect(
        byteData,
        image.width,
        clipEnd,
        0,
        image.width,
        image.height,
      ),
      isFalse,
    );
    expect(painter.paragraphCacheLength, 1);
    image.dispose();
    painter.dispose();
  });

  test('TerminalStyle combines text decorations', () {
    final style = const TerminalStyle().toTextStyle(
      decorationColor: const ui.Color(0xFFFF0000),
      underline: true,
      decorationStyle: TextDecorationStyle.dashed,
      strikethrough: true,
      overline: true,
    );
    final decoration = style.decoration;
    if (decoration == null) {
      fail('Expected text decoration');
    }

    expect(decoration.contains(TextDecoration.underline), isTrue);
    expect(decoration.contains(TextDecoration.lineThrough), isTrue);
    expect(decoration.contains(TextDecoration.overline), isTrue);
    expect(style.decorationStyle, TextDecorationStyle.dashed);
    expect(style.decorationColor, const ui.Color(0xFFFF0000));
  });

  test('TerminalStyle renders double underline style', () {
    final style = const TerminalStyle().toTextStyle(
      doubleUnderline: true,
      decorationStyle: TextDecorationStyle.dashed,
    );

    expect(style.decoration, TextDecoration.underline);
    expect(style.decorationStyle, TextDecorationStyle.double);
  });

  test('paintLine doubles active hyperlink underline on underlined cells',
      () async {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final line = BufferLine(1);
    final style = CursorStyle()
      ..setUnderline()
      ..hyperlinkId = 1;
    line.setCell(0, 0x41, 1, style);

    final image = await _paintLine(painter, line, activeHyperlinkId: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final byteData = bytes;
    if (byteData == null) {
      fail('Expected line image bytes');
    }

    final lowerUnderlineY = painter.cellSize.height.round() - 1;
    final upperUnderlineY = painter.cellSize.height.round() - 3;
    expect(_hasAlphaInRow(byteData, image.width, lowerUnderlineY), isTrue);
    expect(_hasAlphaInRow(byteData, image.width, upperUnderlineY), isTrue);

    image.dispose();
    painter.dispose();
  });

  test('TerminalStyle defaults include platform glyph fallbacks', () {
    const style = TerminalStyle();

    expect(
      style.fontFamilyFallback,
      containsAllInOrder([
        'SF Mono',
        'Menlo',
        'Cascadia Mono',
        'DejaVu Sans Mono',
        'Apple Color Emoji',
        'Segoe UI Emoji',
        'Noto Color Emoji',
        'Segoe UI Symbol',
        'Symbols Nerd Font Mono',
        'Symbols Nerd Font',
        'Noto Sans Symbols 2',
        'Noto Sans Symbols',
      ]),
    );
  });

  test('TerminalStyle disables ligatures and kerning by default', () {
    final style = const TerminalStyle().toTextStyle();
    final features = style.fontFeatures;
    if (features == null) {
      fail('Expected terminal font features');
    }

    expect(
      features.map((feature) => feature.feature).toSet(),
      containsAll(['calt', 'clig', 'dlig', 'hlig', 'kern', 'liga']),
    );
  });

  test('symbol glyphs can extend into an adjacent blank cell', () {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(),
      textScaler: TextScaler.noScaling,
    );

    final trailingBlank = Terminal()
      ..resize(2, 1)
      ..write('\uE000 ');
    expect(
      painter.glyphConstraintCellSpan(trailingBlank.buffer.lines[0], 0),
      2,
    );

    final trailingEnSpace = Terminal()
      ..resize(2, 1)
      ..write('\uE000\u2002');
    expect(
      painter.glyphConstraintCellSpan(trailingEnSpace.buffer.lines[0], 0),
      2,
    );

    final trailingText = Terminal()
      ..resize(2, 1)
      ..write('\uE000X');
    expect(
      painter.glyphConstraintCellSpan(trailingText.buffer.lines[0], 0),
      1,
    );

    final finalColumn = Terminal()
      ..resize(2, 1)
      ..write('X\uE000');
    expect(
      painter.glyphConstraintCellSpan(finalColumn.buffer.lines[0], 1),
      1,
    );

    final adjacentSymbols = Terminal()
      ..resize(3, 1)
      ..write('\uE000\uE001 ');
    expect(
      painter.glyphConstraintCellSpan(adjacentSymbols.buffer.lines[0], 0),
      1,
    );
    expect(
      painter.glyphConstraintCellSpan(adjacentSymbols.buffer.lines[0], 1),
      1,
    );

    final afterPowerline = Terminal()
      ..resize(3, 1)
      ..write('\uE0B0\uE000 ');
    expect(
      painter.glyphConstraintCellSpan(afterPowerline.buffer.lines[0], 1),
      2,
    );

    final ordinaryText = Terminal()
      ..resize(2, 1)
      ..write('A ');
    expect(
      painter.glyphConstraintCellSpan(ordinaryText.buffer.lines[0], 0),
      1,
    );

    final wideGlyph = Terminal()
      ..resize(2, 1)
      ..write('😀');
    expect(
      painter.glyphConstraintCellSpan(wideGlyph.buffer.lines[0], 0),
      2,
    );

    painter.dispose();
  });

  test('TerminalStyle compares values deeply', () {
    const style = TerminalStyle(
      fontSize: 14,
      height: 1.1,
      fontFamily: 'Mono',
      fontFamilyFallback: ['A', 'B'],
      drawBoldTextWithBrightColors: false,
    );

    expect(
      style,
      const TerminalStyle(
        fontSize: 14,
        height: 1.1,
        fontFamily: 'Mono',
        fontFamilyFallback: ['A', 'B'],
        drawBoldTextWithBrightColors: false,
      ),
    );
    expect(style.copyWith(fontFamilyFallback: ['A', 'C']), isNot(style));
    expect(style.copyWith(drawBoldTextWithBrightColors: true), isNot(style));
    expect(style.copyWith(boxDrawingWeight: 0.08), isNot(style));
  });

  test('TerminalStyle.boxDrawingWeight sets box lines from the font size',
      () async {
    final widths = <String, int>{};
    for (final (name, weight, scaler) in [
      ('default', null, TextScaler.noScaling),
      ('0.05', 0.05, TextScaler.noScaling),
      ('0.05 scaled twice', 0.05, const TextScaler.linear(2)),
    ]) {
      final painter = TerminalPainter(
        theme: TerminalThemes.whiteOnBlack,
        textStyle: TerminalStyle(
          fontSize: 20,
          height: 1,
          boxDrawingWeight: weight,
        ),
        textScaler: scaler,
      );
      final line = BufferLine(1)..setCell(0, 0x2500, 1, CursorStyle());

      final image = await _paintLine(painter, line);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (bytes == null) {
        fail('Expected line image bytes');
      }
      widths[name] = _alphaRunInColumn(bytes, image.width, image.height, 2);

      image.dispose();
      painter.dispose();
    }

    expect(widths['0.05'], 1);
    expect(widths['0.05 scaled twice'], 2);
    expect(widths['default'], greaterThan(widths['0.05']!));
  });

  test('box lines cover whole physical pixels at a fractional pixel ratio',
      () async {
    const ratio = 1.1;
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      // 1.2 logical pixels, 1.32 physical ones.
      textStyle: const TerminalStyle(
        fontSize: 20,
        height: 1,
        boxDrawingWeight: 0.06,
      ),
      textScaler: TextScaler.noScaling,
    )..devicePixelRatio = ratio;
    final line = BufferLine(1)..setCell(0, 0x2500, 1, CursorStyle());
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)..scale(ratio);
    for (var row = 0; row < 4; row++) {
      painter.paintLine(
        canvas,
        ui.Offset(0, row * painter.cellSize.height),
        line,
      );
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(20, 100);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (bytes == null) {
      fail('Expected line image bytes');
    }

    final runs = <int>[];
    var run = 0;
    for (var y = 0; y < image.height; y++) {
      if (_alphaAt(bytes, image.width, 2, y) != 0) {
        run++;
      } else if (run > 0) {
        runs.add(run);
        run = 0;
      }
    }
    expect(runs, [1, 1, 1, 1]);

    image.dispose();
    picture.dispose();
    painter.dispose();
  });

  test('a rounded corner meets the line it joins on the same pixels', () async {
    const ratio = 1.25;
    const origin = ui.Offset(1, 0.2);
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      // One logical pixel, 1.25 physical ones, drawn as one.
      textStyle: const TerminalStyle(
        fontSize: 20,
        height: 1,
        boxDrawingWeight: 0.05,
      ),
      textScaler: TextScaler.noScaling,
    )..devicePixelRatio = ratio;
    final line = BufferLine(2)
      ..setCell(0, 0x256d, 1, CursorStyle())
      ..setCell(1, 0x2500, 1, CursorStyle());

    final image = await _paintLineAtRatio(painter, line, origin, ratio);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (bytes == null) {
      fail('Expected corner image bytes');
    }

    final join = ((origin.dx + painter.cellSize.width) * ratio).round();
    final straight = _alphasInColumn(bytes, image.width, image.height, join);
    expect(straight.values, [255]);
    expect(
      _alphasInColumn(bytes, image.width, image.height, join - 1),
      straight,
    );

    image.dispose();
    painter.dispose();
  });

  test('paintLine strikes through procedural glyphs', () async {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final line = BufferLine(1);
    final style = CursorStyle()..setStrikethrough();
    line.setCell(0, 0x2502, 1, style);

    final image = await _paintLine(painter, line);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final byteData = bytes;
    if (byteData == null) {
      fail('Expected line image bytes');
    }

    final strikeY = (painter.cellSize.height / 2).round();
    expect(_hasAlphaNear(byteData, image.width, 1, strikeY), isTrue);

    image.dispose();
  });

  test('paintLine spans decorations across wide procedural glyphs', () async {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final line = BufferLine(2);
    final style = CursorStyle()..setStrikethrough();
    line.setCell(0, 0x2500, 2, style);

    final image = await _paintLine(painter, line);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final byteData = bytes;
    if (byteData == null) {
      fail('Expected line image bytes');
    }

    final strikeY = (painter.cellSize.height / 2).round();
    final secondCellX = painter.cellSize.width.floor() + 1;
    expect(_hasAlphaNear(byteData, image.width, secondCellX, strikeY), isTrue);

    image.dispose();
  });

  test('paintLine renders dotted underlines for procedural glyphs', () async {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final line = BufferLine(1);
    final style = CursorStyle()..setDottedUnderline();
    line.setCell(0, 0x2500, 1, style);

    final image = await _paintLine(painter, line);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final byteData = bytes;
    if (byteData == null) {
      fail('Expected line image bytes');
    }

    final underlineY = painter.cellSize.height.round() - 1;
    final paintedColumns = _paintedColumnCount(
      byteData,
      image.width,
      underlineY,
      painter.cellSize.width.floor(),
    );
    expect(paintedColumns, greaterThan(0));
    expect(paintedColumns, lessThan(painter.cellSize.width.floor()));

    image.dispose();
  });

  test('paintLine skips invisible cell foregrounds', () async {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final line = BufferLine(1);
    final style = CursorStyle()..setInvisible();
    line.setCell(0, 'X'.codeUnitAt(0), 1, style);

    final image = await _paintLine(painter, line);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final byteData = bytes;
    if (byteData == null) {
      fail('Expected line image bytes');
    }

    expect(_hasAnyAlpha(byteData, image.width, image.height), isFalse);

    image.dispose();
  });

  test('paintLine keeps braille pattern blank invisible', () async {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final terminal = Terminal()..write('\u2800');

    expect(terminal.buffer.cursorX, 1);
    expect(painter.paragraphCacheLength, 0);

    final image = await _paintLine(painter, terminal.buffer.lines[0]);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final byteData = bytes;
    if (byteData == null) {
      fail('Expected line image bytes');
    }

    expect(_hasAnyAlpha(byteData, image.width, image.height), isFalse);
    expect(painter.paragraphCacheLength, 0);

    image.dispose();
    painter.dispose();
  });

  test('paintLine renders decorations across blank cells', () async {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final line = BufferLine(3);
    final underlineStyle = CursorStyle()..setUnderline();
    final strikeStyle = CursorStyle()..setStrikethrough();
    final overlineStyle = CursorStyle()..setOverline();
    line.setCell(0, 0x20, 1, underlineStyle);
    line.setCell(1, 0x20, 1, strikeStyle);
    line.setCell(2, 0x2800, 1, overlineStyle);

    final image = await _paintLine(painter, line);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final byteData = bytes;
    if (byteData == null) {
      fail('Expected line image bytes');
    }

    final cellWidth = painter.cellSize.width;
    final underlineX = (cellWidth / 2).round();
    final strikeX = (cellWidth * 1.5).round();
    final overlineX = (cellWidth * 2.5).round();
    expect(
      _hasAlphaNear(
        byteData,
        image.width,
        underlineX,
        painter.cellSize.height.round() - 1,
      ),
      isTrue,
    );
    expect(
      _hasAlphaNear(
        byteData,
        image.width,
        strikeX,
        (painter.cellSize.height / 2).round(),
      ),
      isTrue,
    );
    expect(_alphaAt(byteData, image.width, overlineX, 0), greaterThan(0));
    expect(painter.paragraphCacheLength, 0);

    image.dispose();
    painter.dispose();
  });

  test('paintLine renders framed and encircled SGR decorations', () async {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final line = BufferLine(2);
    final frameStyle = CursorStyle()..setFramed();
    final circleStyle = CursorStyle()..setEncircled();
    line.setCell(0, 0x20, 1, frameStyle);
    line.setCell(1, 0x20, 1, circleStyle);

    final image = await _paintLine(painter, line);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final byteData = bytes;
    if (byteData == null) {
      fail('Expected line image bytes');
    }

    final cellWidth = painter.cellSize.width.ceil();
    final cellHeight = painter.cellSize.height.ceil();
    expect(
      _hasAnyAlphaInRect(byteData, image.width, 0, 0, cellWidth, cellHeight),
      isTrue,
    );
    expect(
      _hasAnyAlphaInRect(
        byteData,
        image.width,
        cellWidth,
        0,
        cellWidth * 2,
        cellHeight,
      ),
      isTrue,
    );
    expect(painter.paragraphCacheLength, 0);

    image.dispose();
    painter.dispose();
  });

  test('paintLine batches same-color backgrounds without seams', () async {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final line = BufferLine(4);
    for (var i = 0; i < line.length; i++) {
      line.setBackground(i, CellColor.rgb | 0x123456);
    }

    final image = await _paintLine(painter, line);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final byteData = bytes;
    if (byteData == null) {
      fail('Expected line image bytes');
    }

    final paintedWidth = (painter.cellSize.width * line.length).ceil();
    final y = (painter.cellSize.height / 2).round();
    for (var x = 0; x < paintedWidth; x++) {
      final alpha = _alphaAt(byteData, image.width, x, y);
      expect(alpha, greaterThan(0));
    }

    image.dispose();
  });

  test('paintLine backgrounds do not bleed into transparent cells', () async {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    final line = BufferLine(2)..setBackground(0, CellColor.rgb | 0x123456);

    final image = await _paintLine(painter, line);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final byteData = bytes;
    if (byteData == null) {
      fail('Expected line image bytes');
    }

    final transparentCellX = painter.cellSize.width.ceil();
    final y = (painter.cellSize.height / 2).round();
    expect(_alphaAt(byteData, image.width, transparentCellX, y), 0);

    image.dispose();
    painter.dispose();
  });

  test('underline cursor is painted at the requested row offset', () async {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    const offset = ui.Offset(10, 20);

    final image = await _paintCursor(
      painter,
      offset,
      TerminalCursorType.underline,
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final byteData = bytes;
    if (byteData == null) {
      fail('Expected cursor image bytes');
    }

    final expectedY = (offset.dy + painter.cellSize.height - 1).round();
    expect(
      _hasAlphaInRow(byteData, image.width, expectedY),
      isTrue,
    );
    expect(
      _hasAlphaInRow(byteData, image.width, expectedY - 1),
      isTrue,
    );
    expect(
      _hasAlphaInRow(
          byteData, image.width, painter.cellSize.height.round() - 1),
      isFalse,
    );

    image.dispose();
  });

  test('vertical bar cursor is painted at the requested row offset', () async {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(fontSize: 20, height: 1),
      textScaler: TextScaler.noScaling,
    );
    const offset = ui.Offset(10, 20);

    final image = await _paintCursor(
      painter,
      offset,
      TerminalCursorType.verticalBar,
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final byteData = bytes;
    if (byteData == null) {
      fail('Expected cursor image bytes');
    }

    final expectedX = offset.dx.round();
    expect(
      _hasAlphaInColumn(byteData, image.width, expectedX, offset.dy.round()),
      isTrue,
    );
    expect(
      _hasAlphaInColumn(
          byteData, image.width, expectedX + 1, offset.dy.round()),
      isTrue,
    );
    expect(
      _hasAlphaInColumn(byteData, image.width, expectedX, 0),
      isFalse,
    );

    image.dispose();
  });

  test(
      'the painter keeps its last pixel ratio for one that is not positive '
      'and finite', () {
    final painter = TerminalPainter(
      theme: TerminalThemes.whiteOnBlack,
      textStyle: const TerminalStyle(),
      textScaler: TextScaler.noScaling,
    )..devicePixelRatio = 2;

    for (final ratio in [0.0, -1.0, double.nan, double.infinity]) {
      painter.devicePixelRatio = ratio;
      expect(painter.devicePixelRatio, 2);
    }
    painter.dispose();
  });

  test(
      'TerminalStyle refuses a boxDrawingWeight that is not positive and '
      'finite', () {
    for (final weight in [0.0, -0.1, double.nan, double.infinity]) {
      expect(
        () => TerminalStyle(boxDrawingWeight: weight),
        throwsAssertionError,
      );
    }
    expect(
      const TerminalStyle().copyWith(boxDrawingWeight: 0.08).boxDrawingWeight,
      0.08,
    );
  });
}

Future<ui.Image> _paintCursor(
  TerminalPainter painter,
  ui.Offset offset,
  TerminalCursorType cursorType, {
  int cellWidth = 1,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  painter.paintCursor(
    canvas,
    offset,
    cursorType: cursorType,
    cellWidth: cellWidth,
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(80, 80);
  picture.dispose();
  return image;
}

Future<ui.Image> _paintLine(TerminalPainter painter, BufferLine line,
    {int? activeHyperlinkId}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  painter.paintLine(
    canvas,
    ui.Offset.zero,
    line,
    activeHyperlinkId: activeHyperlinkId,
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(120, 40);
  picture.dispose();
  return image;
}

bool _hasAlphaInRow(ByteData byteData, int width, int y) {
  for (var x = 0; x < width; x++) {
    final alpha = _alphaAt(byteData, width, x, y);
    if (alpha != 0) {
      return true;
    }
  }
  return false;
}

bool _hasAlphaInColumn(ByteData byteData, int width, int x, int startY) {
  for (var y = startY; y < startY + 20; y++) {
    final alpha = _alphaAt(byteData, width, x, y);
    if (alpha != 0) {
      return true;
    }
  }
  return false;
}

int _alphaAt(ByteData byteData, int width, int x, int y) {
  return byteData.getUint8((y * width + x) * 4 + 3);
}

bool _hasAnyAlpha(ByteData byteData, int width, int height) {
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      if (_alphaAt(byteData, width, x, y) != 0) {
        return true;
      }
    }
  }
  return false;
}

bool _hasAnyAlphaInRect(
  ByteData byteData,
  int imageWidth,
  int left,
  int top,
  int right,
  int bottom,
) {
  for (var y = top; y < bottom; y++) {
    for (var x = left; x < right; x++) {
      if (_alphaAt(byteData, imageWidth, x, y) != 0) return true;
    }
  }
  return false;
}

bool _hasAlphaNear(ByteData byteData, int width, int x, int y) {
  for (var offsetY = -1; offsetY <= 1; offsetY++) {
    if (_alphaAt(byteData, width, x, y + offsetY) != 0) {
      return true;
    }
  }
  return false;
}

int _paintedColumnCount(ByteData byteData, int width, int y, int endX) {
  var count = 0;
  for (var x = 0; x < endX; x++) {
    if (_alphaAt(byteData, width, x, y) != 0) {
      count++;
    }
  }
  return count;
}

int _alphaRunInColumn(ByteData byteData, int width, int height, int x) {
  var run = 0;
  for (var y = 0; y < height; y++) {
    if (_alphaAt(byteData, width, x, y) != 0) {
      run++;
    }
  }
  return run;
}

/// Paints [line] at [origin] on a canvas scaled by [ratio], as a screen of
/// that pixel ratio shows it, into an image as large as the line.
Future<ui.Image> _paintLineAtRatio(
  TerminalPainter painter,
  BufferLine line,
  ui.Offset origin,
  double ratio,
) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)..scale(ratio);
  painter.paintLine(canvas, origin, line);
  final picture = recorder.endRecording();
  final cell = painter.cellSize;
  final image = await picture.toImage(
    ((origin.dx + cell.width * line.length) * ratio).ceil(),
    ((origin.dy + cell.height) * ratio).ceil(),
  );
  picture.dispose();
  return image;
}

/// The alpha of each painted pixel in the column at [x], by its row.
Map<int, int> _alphasInColumn(ByteData byteData, int width, int height, int x) {
  return {
    for (var y = 0; y < height; y++)
      if (_alphaAt(byteData, width, x, y) != 0)
        y: _alphaAt(byteData, width, x, y),
  };
}
