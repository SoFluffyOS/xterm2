import 'dart:math' show max;
import 'dart:ui' show ParagraphBuilder, ParagraphConstraints;

import 'package:flutter/widgets.dart';

const _kDefaultFontSize = 13.0;

const _kDefaultHeight = 1.2;

const _kDefaultFontFamily = 'monospace';

const _kDefaultFontFamilyFallback = [
  'SF Mono',
  'Menlo',
  'Monaco',
  'Cascadia Mono',
  'Consolas',
  'Liberation Mono',
  'DejaVu Sans Mono',
  'Courier New',
  'Noto Sans Mono CJK SC',
  'Noto Sans Mono CJK TC',
  'Noto Sans Mono CJK KR',
  'Noto Sans Mono CJK JP',
  'Noto Sans Mono CJK HK',
  'Apple Color Emoji',
  'Segoe UI Emoji',
  'Noto Color Emoji',
  'Segoe UI Symbol',
  'Symbols Nerd Font Mono',
  'Symbols Nerd Font',
  'Noto Sans Symbols 2',
  'Noto Sans Symbols',
  'monospace',
  'sans-serif',
];

const _kTerminalFontFeatures = [
  FontFeature.disable('calt'),
  FontFeature.disable('clig'),
  FontFeature.disable('dlig'),
  FontFeature.disable('hlig'),
  FontFeature.disable('kern'),
  FontFeature.disable('liga'),
];

class TerminalStyle {
  const TerminalStyle({
    this.fontSize = _kDefaultFontSize,
    this.height = _kDefaultHeight,
    this.fontFamily = _kDefaultFontFamily,
    this.fontFamilyFallback = _kDefaultFontFamilyFallback,
    this.drawBoldTextWithBrightColors = true,
    this.fontWeight,
    this.boxDrawingWeight,
  }) : assert(
          boxDrawingWeight == null ||
              (boxDrawingWeight > 0 && boxDrawingWeight < double.infinity),
          'boxDrawingWeight must be a positive, finite number',
        );

  factory TerminalStyle.fromTextStyle(TextStyle textStyle) {
    return TerminalStyle(
      fontSize: textStyle.fontSize ?? _kDefaultFontSize,
      height: textStyle.height ?? _kDefaultHeight,
      fontFamily: textStyle.fontFamily ??
          textStyle.fontFamilyFallback?.first ??
          _kDefaultFontFamily,
      fontFamilyFallback:
          textStyle.fontFamilyFallback ?? _kDefaultFontFamilyFallback,
      drawBoldTextWithBrightColors: true,
      fontWeight: textStyle.fontWeight?.value,
    );
  }

  final double fontSize;

  final double height;

  final String fontFamily;

  final List<String> fontFamilyFallback;

  final bool drawBoldTextWithBrightColors;

  final int? fontWeight;

  /// The width of a light box-drawing line, such as `─` or `│`, as a
  /// fraction of [fontSize], scaled with the text as its glyphs are, and
  /// rounded to whole physical pixels, at least one, so that a line is as
  /// thick wherever it falls. Heavy lines are twice as wide, and double
  /// lines are two light lines a light line apart.
  ///
  /// Set it to the font's own stroke, its light horizontal line's height
  /// over its units per em, to draw the lines as thin as the font would
  /// while keeping them whole from cell to cell. When null, the lines are
  /// 12% of the cell's width, at least one pixel, plus the overlap that
  /// joins neighbouring cells.
  final double? boxDrawingWeight;

  TextStyle toTextStyle({
    Color? color,
    Color? backgroundColor,
    Color? decorationColor,
    bool bold = false,
    bool italic = false,
    bool underline = false,
    bool doubleUnderline = false,
    TextDecorationStyle decorationStyle = TextDecorationStyle.solid,
    bool strikethrough = false,
    bool overline = false,
  }) {
    final decorations = [
      if (underline || doubleUnderline) TextDecoration.underline,
      if (strikethrough) TextDecoration.lineThrough,
      if (overline) TextDecoration.overline,
    ];
    final decoration = switch (decorations.isEmpty) {
      true => TextDecoration.none,
      false => TextDecoration.combine(decorations),
    };
    final effectiveDecorationStyle = switch (doubleUnderline) {
      true => TextDecorationStyle.double,
      false => decorationStyle,
    };

    return TextStyle(
      fontSize: fontSize,
      height: height,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      color: color,
      backgroundColor: backgroundColor,
      fontWeight: fontWeight == null
          ? (bold ? FontWeight.bold : FontWeight.normal)
          : FontWeight.values[
              ((fontWeight! + (bold ? 200 : 0)) / 100).round().clamp(1, 9) - 1],
      fontStyle: switch (italic) {
        true => FontStyle.italic,
        false => FontStyle.normal,
      },
      decoration: decoration,
      decorationStyle: effectiveDecorationStyle,
      decorationColor: decorationColor,
      fontFeatures: _kTerminalFontFeatures,
    );
  }

  /// The size of one cell of a terminal drawn in this style: the widest
  /// and tallest of the printable ASCII characters at [textScaler]. The
  /// terminal lays out its grid with it, so it also tells how many columns
  /// and rows a view would hold at another font size.
  Size measureCellSize({TextScaler textScaler = TextScaler.noScaling}) {
    final textStyle = toTextStyle();
    final paragraphStyle = textStyle.getParagraphStyle();
    final textStyleRun = textStyle.getTextStyle(textScaler: textScaler);

    var width = 0.0;
    var height = 0.0;
    for (var codePoint = 0x21; codePoint <= 0x7e; codePoint++) {
      final builder = ParagraphBuilder(paragraphStyle);
      builder.pushStyle(textStyleRun);
      builder.addText(String.fromCharCode(codePoint));

      final paragraph = builder.build();
      paragraph.layout(const ParagraphConstraints(width: double.infinity));

      width = max(width, paragraph.maxIntrinsicWidth);
      height = max(height, paragraph.height);
      paragraph.dispose();
    }

    return Size(width, height);
  }

  TerminalStyle copyWith({
    double? fontSize,
    double? height,
    String? fontFamily,
    List<String>? fontFamilyFallback,
    bool? drawBoldTextWithBrightColors,
    int? fontWeight,
    double? boxDrawingWeight,
  }) {
    return TerminalStyle(
      fontSize: fontSize ?? this.fontSize,
      fontWeight: fontWeight ?? this.fontWeight,
      boxDrawingWeight: boxDrawingWeight ?? this.boxDrawingWeight,
      height: height ?? this.height,
      fontFamily: fontFamily ?? this.fontFamily,
      fontFamilyFallback: fontFamilyFallback ?? this.fontFamilyFallback,
      drawBoldTextWithBrightColors:
          drawBoldTextWithBrightColors ?? this.drawBoldTextWithBrightColors,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! TerminalStyle) return false;
    if (fontWeight != other.fontWeight ||
        boxDrawingWeight != other.boxDrawingWeight ||
        fontSize != other.fontSize ||
        height != other.height ||
        fontFamily != other.fontFamily ||
        drawBoldTextWithBrightColors != other.drawBoldTextWithBrightColors ||
        fontFamilyFallback.length != other.fontFamilyFallback.length) {
      return false;
    }
    for (var index = 0; index < fontFamilyFallback.length; index++) {
      if (fontFamilyFallback[index] != other.fontFamilyFallback[index]) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
        fontSize,
        height,
        fontFamily,
        drawBoldTextWithBrightColors,
        Object.hashAll(fontFamilyFallback),
        fontWeight,
        boxDrawingWeight,
      );
}
