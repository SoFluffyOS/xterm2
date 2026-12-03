import 'dart:async';
import 'dart:math' show max, min;
import 'dart:ui';

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:xterm2_core/xterm2_core.dart';
import 'package:xterm2/src/ui/controller.dart';
import 'package:xterm2/src/ui/painter.dart';
import 'package:xterm2/src/ui/paint_extension.dart';
import 'package:xterm2/src/ui/selection_mode.dart';
import 'package:xterm2/src/ui/terminal_size.dart';
import 'package:xterm2/src/ui/terminal_text_style.dart';
import 'package:xterm2/src/ui/terminal_theme.dart';

typedef EditableRectCallback = void Function(Rect rect, Rect caretRect);

class RenderTerminal extends RenderBox with RelayoutWhenSystemFontsChangeMixin {
  RenderTerminal({
    required Terminal terminal,
    required TerminalController controller,
    required ViewportOffset offset,
    required EdgeInsets padding,
    required bool autoResize,
    required double backgroundOpacity,
    required TerminalStyle textStyle,
    required TextScaler textScaler,
    double devicePixelRatio = 1.0,
    required TerminalTheme theme,
    required FocusNode focusNode,
    required TerminalCursorType cursorType,
    bool? cursorBlink,
    required bool alwaysShowCursor,
    TerminalPaintExtension? paintExtension,
    int? activeHyperlinkId,
    EditableRectCallback? onEditableRect,
    String? composingText,
  })  : _terminal = terminal,
        _controller = controller,
        _offset = offset,
        _padding = padding,
        _autoResize = autoResize,
        _backgroundOpacity = backgroundOpacity,
        _focusNode = focusNode,
        _cursorType = cursorType,
        _cursorBlink = cursorBlink,
        _alwaysShowCursor = alwaysShowCursor,
        _paintExtension = paintExtension,
        _activeHyperlinkId = activeHyperlinkId,
        _onEditableRect = onEditableRect,
        _composingText = composingText,
        _painter = TerminalPainter(
          theme: theme,
          textStyle: textStyle,
          textScaler: textScaler,
          cellForegroundFilter: paintExtension?.cellForegroundFilter,
        )..devicePixelRatio = devicePixelRatio;

  Terminal _terminal;
  set terminal(Terminal terminal) {
    if (_terminal == terminal) return;
    if (attached) _terminal.removeListener(_onTerminalChange);
    _terminal = terminal;
    _recordTerminalLayoutState();
    if (attached) _terminal.addListener(_onTerminalChange);
    _resizeTerminalIfNeeded();
    markNeedsLayout();
  }

  TerminalController _controller;
  set controller(TerminalController controller) {
    if (_controller == controller) return;
    if (attached) _controller.removeListener(_onControllerUpdate);
    _controller = controller;
    if (attached) _controller.addListener(_onControllerUpdate);
    markNeedsPaint();
  }

  ViewportOffset _offset;
  set offset(ViewportOffset value) {
    if (value == _offset) return;
    if (attached) _offset.removeListener(_onScroll);
    _offset = value;
    if (attached) _offset.addListener(_onScroll);
    markNeedsLayout();
  }

  EdgeInsets _padding;
  set padding(EdgeInsets value) {
    if (value == _padding) return;
    _padding = value;
    markNeedsLayout();
  }

  bool _autoResize;
  set autoResize(bool value) {
    if (value == _autoResize) return;
    _autoResize = value;
    markNeedsLayout();
  }

  double _backgroundOpacity;
  set backgroundOpacity(double value) {
    if (value == _backgroundOpacity) return;
    _backgroundOpacity = value;
    markNeedsPaint();
  }

  set textStyle(TerminalStyle value) {
    if (value == _painter.textStyle) return;
    _painter.textStyle = value;
    markNeedsLayout();
  }

  set textScaler(TextScaler value) {
    if (value == _painter.textScaler) return;
    _painter.textScaler = value;
    markNeedsLayout();
  }

  set devicePixelRatio(double value) {
    if (value == _painter.devicePixelRatio) return;
    _painter.devicePixelRatio = value;
    markNeedsPaint();
  }

  set theme(TerminalTheme value) {
    if (value == _painter.theme) return;
    _painter.theme = value;
    markNeedsPaint();
  }

  FocusNode _focusNode;
  set focusNode(FocusNode value) {
    if (value == _focusNode) return;
    if (attached) _focusNode.removeListener(_onFocusChange);
    _focusNode = value;
    if (attached) _focusNode.addListener(_onFocusChange);
    markNeedsPaint();
  }

  TerminalCursorType _cursorType;
  set cursorType(TerminalCursorType value) {
    if (value == _cursorType) return;
    _cursorType = value;
    markNeedsPaint();
  }

  bool _alwaysShowCursor;
  set alwaysShowCursor(bool value) {
    if (value == _alwaysShowCursor) return;
    _alwaysShowCursor = value;
    markNeedsPaint();
  }

  int? get activeHyperlinkId => _activeHyperlinkId;
  int? _activeHyperlinkId;
  set activeHyperlinkId(int? value) {
    if (value == _activeHyperlinkId) return;
    _activeHyperlinkId = value;
    markNeedsPaint();
  }

  EditableRectCallback? _onEditableRect;
  set onEditableRect(EditableRectCallback? value) {
    if (value == _onEditableRect) return;
    _onEditableRect = value;
    markNeedsLayout();
  }

  String? _composingText;
  set composingText(String? value) {
    if (value == _composingText) return;
    _composingText = value;
    markNeedsPaint();
  }

  TerminalPaintExtension? _paintExtension;
  set paintExtension(TerminalPaintExtension? value) {
    if (identical(value, _paintExtension)) return;
    if (attached) _paintExtension?.repaint?.removeListener(markNeedsPaint);
    _paintExtension = value;
    _painter.cellForegroundFilter = value?.cellForegroundFilter;
    if (attached) _paintExtension?.repaint?.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  TerminalSize? _viewportSize;

  final TerminalPainter _painter;

  var _stickToBottom = true;

  bool? _cursorBlink;
  set cursorBlink(bool? value) {
    if (_cursorBlink == value) return;
    _cursorBlink = value;
    _updateCursorBlinking(force: true);
    markNeedsPaint();
  }

  Timer? _cursorBlinkTimer;

  Timer? _cursorBlinkTimeout;

  Timer? _textBlinkTimer;

  bool _cursorBlinkVisible = true;

  bool _cursorBlinkWasEnabled = false;

  bool _textBlinkVisible = true;

  bool get isCursorBlinkVisible => _cursorBlinkVisible;

  Color? debugBackgroundFillColor() {
    _updatePainterColorState();
    final backgroundOverride = _painter.backgroundColorOverride;
    if (backgroundOverride == null) return null;
    return backgroundOverride.withValues(alpha: _backgroundOpacity);
  }

  var _lastTerminalLineCount = 0;

  var _lastTerminalWidth = 0;

  var _lastTerminalHeight = 0;

  var _lastCursorY = 0;

  var _lastForceScrollToBottomGeneration = 0;

  var _lastScreenClearGeneration = 0;

  var _lastEvictedLineCount = 0;

  Buffer? _lastTerminalBuffer;

  /// Offset from the top of the buffer the reader chose when they scrolled
  /// away from the bottom. Layout returns to it whenever the buffer collapses
  /// and regrows underneath (an application clearing and reprinting its
  /// transcript), which plain clamping would turn into a jump to the top.
  var _anchorPixels = 0.0;

  Timer? _clearFollowTimer;

  /// How long a screen clear may stay empty before the viewport follows it to
  /// the bottom. A clear-and-reprint refills the buffer well inside this.
  static const clearFollowGrace = Duration(milliseconds: 300);

  void _onScroll() {
    _stickToBottom = _scrollOffset >= _stickyScrollOffset;
    if (!_stickToBottom) {
      _anchorPixels = _scrollOffset;
    }
    // The reader picked a place after the clear; that decision stands.
    _cancelClearFollow();
    markNeedsLayout();
    _notifyEditableRect();
  }

  void _onFocusChange() {
    _updateCursorBlinking(force: true);
    markNeedsPaint();
  }

  /// Whether [performLayout] is running. Its resize of the terminal ends
  /// synchronized output (mode 2026) when the application is in the middle of
  /// a frame, and the terminal notifies at once, inside the layout: the change
  /// is the one this layout is making, and asking for another would dirty a
  /// render object while it is being laid out.
  var _layingOut = false;

  /// Whether the editable rect is to be reported after the frame: inside a
  /// layout the cursor's place on screen is not known yet.
  var _editableRectAfterFrame = false;

  void _onTerminalChange() {
    _updateCursorBlinking();
    final buffer = _terminal.buffer;
    final bufferChanged = !identical(buffer, _lastTerminalBuffer);
    if (bufferChanged && _controller.selection != null) {
      _controller.clearSelection();
    }
    final forceScrollToBottom = buffer.forceScrollToBottomGeneration !=
        _lastForceScrollToBottomGeneration;
    var anchorMoved = false;
    if (forceScrollToBottom) {
      _stickToBottom = true;
      _cancelClearFollow();
    } else if (!bufferChanged && !_stickToBottom) {
      anchorMoved = _followEvictedLines(buffer);
      if (buffer.screenClearGeneration != _lastScreenClearGeneration) {
        _scheduleClearFollow();
      }
    }
    final needsLayout = forceScrollToBottom ||
        anchorMoved ||
        buffer.lines.length != _lastTerminalLineCount ||
        _terminal.viewWidth != _lastTerminalWidth ||
        _terminal.viewHeight != _lastTerminalHeight ||
        // A view taller than its terminal follows the cursor, not the end.
        (!_autoResize &&
            _stickToBottom &&
            _terminal.buffer.absoluteCursorY != _lastCursorY);
    _recordTerminalLayoutState();
    if (_layingOut) {
      // The layout under way reads the state just recorded and lays the lines
      // out after it; what was painted before is stale.
      markNeedsPaint();
      _notifyEditableRectAfterFrame();
      return;
    }
    if (needsLayout) {
      markNeedsLayout();
    } else {
      markNeedsPaint();
    }
    _notifyEditableRect();
  }

  void _notifyEditableRectAfterFrame() {
    if (_editableRectAfterFrame) return;
    _editableRectAfterFrame = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _editableRectAfterFrame = false;
      if (attached) _notifyEditableRect();
    });
  }

  /// A full buffer drops its oldest line for every new one, which moves all
  /// content up a line; the anchor moves with the text it points at.
  bool _followEvictedLines(Buffer buffer) {
    final evicted = buffer.lines.evictedCount - _lastEvictedLineCount;
    if (evicted <= 0) return false;
    final moved = max(0.0, _anchorPixels - evicted * lineHeight);
    if (moved == _anchorPixels) return false;
    _anchorPixels = moved;
    return true;
  }

  /// An erase leaves the reader where they are for [clearFollowGrace]. If the
  /// application refills the buffer in that time it reprinted, and layout has
  /// already put the same text back under the anchor; if it stays empty the
  /// screen really was cleared and the viewport follows it down.
  void _scheduleClearFollow() {
    if (_terminal.buffer.linesPushedSinceScreenClear > 0) {
      _cancelClearFollow();
      return;
    }
    _clearFollowTimer?.cancel();
    _clearFollowTimer = Timer(clearFollowGrace, () {
      _clearFollowTimer = null;
      if (!attached || _stickToBottom) return;
      if (_terminal.buffer.linesPushedSinceScreenClear > 0) return;
      _stickToBottom = true;
      markNeedsLayout();
    });
  }

  void _cancelClearFollow() {
    _clearFollowTimer?.cancel();
    _clearFollowTimer = null;
  }

  void _recordTerminalLayoutState() {
    final buffer = _terminal.buffer;
    _lastTerminalBuffer = buffer;
    _lastTerminalLineCount = buffer.lines.length;
    _lastTerminalWidth = _terminal.viewWidth;
    _lastTerminalHeight = _terminal.viewHeight;
    _lastCursorY = buffer.absoluteCursorY;
    _lastForceScrollToBottomGeneration = buffer.forceScrollToBottomGeneration;
    _lastScreenClearGeneration = buffer.screenClearGeneration;
    _lastEvictedLineCount = buffer.lines.evictedCount;
  }

  void _onControllerUpdate() {
    markNeedsPaint();
  }

  @override
  final isRepaintBoundary = true;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _recordTerminalLayoutState();
    _offset.addListener(_onScroll);
    _terminal.addListener(_onTerminalChange);
    _controller.addListener(_onControllerUpdate);
    _focusNode.addListener(_onFocusChange);
    _paintExtension?.repaint?.addListener(markNeedsPaint);
    _updateCursorBlinking(force: true);
  }

  @override
  void detach() {
    _stopCursorBlinking();
    _stopTextBlinking();
    _cancelClearFollow();
    _offset.removeListener(_onScroll);
    _terminal.removeListener(_onTerminalChange);
    _controller.removeListener(_onControllerUpdate);
    _focusNode.removeListener(_onFocusChange);
    _paintExtension?.repaint?.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void dispose() {
    _stopCursorBlinking();
    _stopTextBlinking();
    _wholeFrame?.picture.dispose();
    _wholeFrame = null;
    _painter.dispose();
    super.dispose();
  }

  void _updateCursorBlinking({bool force = false}) {
    final enabled =
        (_cursorBlink ?? _terminal.cursorBlinkMode) && _focusNode.hasFocus;
    final blinkTimerActive = _cursorBlinkTimer != null;
    if (!force &&
        enabled == _cursorBlinkWasEnabled &&
        (!enabled || blinkTimerActive)) {
      return;
    }

    _stopCursorBlinking();
    _cursorBlinkWasEnabled = enabled;
    _cursorBlinkVisible = true;
    if (!enabled || !attached) return;

    _cursorBlinkTimer = Timer.periodic(
      const Duration(milliseconds: 750),
      (_) {
        _cursorBlinkVisible = !_cursorBlinkVisible;
        markNeedsPaint();
      },
    );
    _cursorBlinkTimeout = Timer(const Duration(seconds: 5), () {
      _cursorBlinkTimer?.cancel();
      _cursorBlinkTimer = null;
      _cursorBlinkVisible = true;
      markNeedsPaint();
    });
  }

  void _stopCursorBlinking() {
    _cursorBlinkTimer?.cancel();
    _cursorBlinkTimeout?.cancel();
    _cursorBlinkTimer = null;
    _cursorBlinkTimeout = null;
    _cursorBlinkVisible = true;
  }

  void _updateTextBlinking(bool enabled) {
    if (!enabled) {
      _stopTextBlinking();
      return;
    }
    if (_textBlinkTimer != null || !attached) return;

    _textBlinkTimer = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) {
        _textBlinkVisible = !_textBlinkVisible;
        markNeedsPaint();
      },
    );
  }

  void _stopTextBlinking() {
    _textBlinkTimer?.cancel();
    _textBlinkTimer = null;
    _textBlinkVisible = true;
  }

  @override
  bool hitTestSelf(Offset position) {
    return true;
  }

  @override
  void systemFontsDidChange() {
    _painter.clearFontCache();
    super.systemFontsDidChange();
  }

  @override
  void performLayout() {
    size = constraints.biggest;

    _layingOut = true;
    try {
      _updateViewportSize();
    } finally {
      _layingOut = false;
    }
    _recordTerminalLayoutState();

    _updateScrollOffset();

    if (_stickToBottom) {
      _offset.correctBy(_stickyScrollOffset - _scrollOffset);
      return;
    }
    // Clamping alone keeps the pixel count, not the text: after a clear and
    // reprint the buffer shrank and regrew, and the reader would land at the
    // top instead of on the lines they were reading.
    final target = _anchorPixels.clamp(0.0, _maxScrollExtent);
    if (target != _scrollOffset) {
      _offset.correctBy(target - _scrollOffset);
    }
  }

  /// Where a view that follows the output scrolls to: the end. A terminal
  /// sized by someone else can be taller than the view, with empty rows
  /// below the cursor; the view scrolls only far enough to show the
  /// cursor's row.
  double get _stickyScrollOffset {
    final cellHeight = _painter.cellSize.height;
    final screenTop =
        (_terminal.buffer.lines.length - _terminal.viewHeight) * cellHeight;
    // The whole screen fits, or the view sizes the terminal.
    if (_autoResize || screenTop >= _maxScrollExtent) return _maxScrollExtent;
    final cursorBottom = (_terminal.buffer.absoluteCursorY + 1) * cellHeight;
    return (cursorBottom - _viewportHeight).clamp(
      max(screenTop, 0.0),
      _maxScrollExtent,
    );
  }

  /// Total height of the terminal in pixels. Includes scrollback buffer.
  double get _terminalHeight =>
      _terminal.buffer.lines.length * _painter.cellSize.height;

  /// The distance from the top of the terminal to the top of the viewport.
  // double get _scrollOffset => _offset.pixels;
  double get _scrollOffset {
    // return _offset.pixels ~/ _painter.cellSize.height * _painter.cellSize.height;
    return _offset.pixels;
  }

  /// The height of a terminal line in pixels. This includes the line spacing.
  /// Height of the entire terminal is expected to be a multiple of this value.
  double get lineHeight => _painter.cellSize.height;

  /// Get the top-left corner of the cell at [cellOffset] in pixels.
  Offset getOffset(CellOffset cellOffset) {
    final row = cellOffset.y;
    final col = cellOffset.x;
    final x = col * _painter.cellSize.width;
    final y = row * _painter.cellSize.height;
    return Offset(x + _padding.left, y + _padding.top - _scrollOffset);
  }

  /// Get the [CellOffset] of the cell that [offset] is in.
  CellOffset getCellOffset(Offset offset) {
    final x = offset.dx - _padding.left;
    final y = offset.dy - _padding.top + _scrollOffset;
    final row = y ~/ _painter.cellSize.height;
    final col = x ~/ _painter.cellSize.width;
    return CellOffset(
      col.clamp(0, _terminal.viewWidth - 1),
      row.clamp(0, _terminal.buffer.lines.length - 1),
    );
  }

  /// Get the viewport-local [CellOffset] of the cell that [offset] is in.
  ///
  /// Mouse reports are screen-relative, not scrollback-buffer-relative.
  CellOffset _getViewportCellOffset(Offset offset) {
    final x = offset.dx - _padding.left;
    final y = offset.dy - _padding.top;
    final row = y ~/ _painter.cellSize.height;
    final col = x ~/ _painter.cellSize.width;
    return CellOffset(
      col.clamp(0, _terminal.viewWidth - 1),
      row.clamp(0, _terminal.viewHeight - 1),
    );
  }

  CellOffset _getViewportPixelOffset(Offset offset) {
    final x = (offset.dx - _padding.left).floor();
    final y = (offset.dy - _padding.top).floor();
    final maxX =
        max(0, (_terminal.viewWidth * _painter.cellSize.width).floor());
    final maxY =
        max(0, (_terminal.viewHeight * _painter.cellSize.height).floor());
    return CellOffset(
      x.clamp(0, max(0, maxX - 1)),
      y.clamp(0, max(0, maxY - 1)),
    );
  }

  /// Selects entire words in the terminal that contains [from] and [to].
  void selectWord(Offset from, [Offset? to]) {
    final fromOffset = getCellOffset(from);
    final fromBoundary = _terminal.buffer.getWordBoundary(fromOffset);
    if (fromBoundary == null) return;
    if (to == null) {
      _controller.setSelection(
        _terminal.buffer.createAnchorFromOffset(fromBoundary.begin),
        _terminal.buffer.createAnchorFromOffset(fromBoundary.end),
        mode: SelectionMode.line,
      );
    } else {
      final toOffset = getCellOffset(to);
      final toBoundary = _terminal.buffer.getWordBoundary(toOffset);
      if (toBoundary == null) return;
      final range = fromBoundary.merge(toBoundary);
      _controller.setSelection(
        _terminal.buffer.createAnchorFromOffset(range.begin),
        _terminal.buffer.createAnchorFromOffset(range.end),
        mode: SelectionMode.line,
      );
    }
  }

  /// Selects entire visual lines in the terminal that contain [from] and [to].
  ///
  /// Soft-wrapped rows are treated as one logical line, matching terminal
  /// triple-click selection behavior.
  void selectLine(Offset from, [Offset? to]) {
    final fromOffset = getCellOffset(from);
    final fromBoundary = _terminal.buffer.getLineBoundary(fromOffset);
    if (fromBoundary == null) return;
    if (to == null) {
      _controller.setSelection(
        _terminal.buffer.createAnchorFromOffset(fromBoundary.begin),
        _terminal.buffer.createAnchorFromOffset(fromBoundary.end),
        mode: SelectionMode.line,
      );
    } else {
      final toOffset = getCellOffset(to);
      final toBoundary = _terminal.buffer.getLineBoundary(toOffset);
      if (toBoundary == null) return;
      final range = fromBoundary.merge(toBoundary);
      _controller.setSelection(
        _terminal.buffer.createAnchorFromOffset(range.begin),
        _terminal.buffer.createAnchorFromOffset(range.end),
        mode: SelectionMode.line,
      );
    }
  }

  /// Selects characters in the terminal that starts from [from] to [to]. At
  /// least one cell is selected even if [from] and [to] are same.
  void selectCharacters(
    Offset from, [
    Offset? to,
    SelectionMode mode = SelectionMode.line,
  ]) {
    final fromPosition = getCellOffset(from);
    final fromStart = _cellSelectionStart(fromPosition);
    final fromEnd = _cellSelectionEnd(fromPosition);
    if (to == null) {
      _controller.setSelection(
        _terminal.buffer.createAnchorFromOffset(fromStart),
        _terminal.buffer.createAnchorFromOffset(fromEnd),
        mode: mode,
      );
    } else {
      final toPosition = getCellOffset(to);
      if (toPosition.isAfterOrSame(fromPosition)) {
        _controller.setSelection(
          _terminal.buffer.createAnchorFromOffset(fromStart),
          _terminal.buffer.createAnchorFromOffset(
            _cellSelectionEnd(toPosition),
          ),
          mode: mode,
        );
        return;
      }
      _controller.setSelection(
        _terminal.buffer.createAnchorFromOffset(fromEnd),
        _terminal.buffer.createAnchorFromOffset(
          _cellSelectionStart(toPosition),
        ),
        mode: mode,
      );
    }
  }

  CellOffset _cellSelectionStart(CellOffset position) {
    final line = _terminal.buffer.lines[position.y];
    if (position.x > 0 &&
        line.getWidth(position.x) == 0 &&
        line.getWidth(position.x - 1) == 2) {
      return CellOffset(position.x - 1, position.y);
    }
    return position;
  }

  CellOffset _cellSelectionEnd(CellOffset position) {
    final start = _cellSelectionStart(position);
    final line = _terminal.buffer.lines[start.y];
    final width = switch (line.getWidth(start.x)) {
      2 => 2,
      _ => 1,
    };
    return CellOffset(
      min(start.x + width, _terminal.viewWidth),
      start.y,
    );
  }

  /// Send a mouse event at [offset] with [button] being currently in [buttonState].
  bool mouseEvent(
    TerminalMouseButton button,
    TerminalMouseButtonState buttonState,
    Offset offset, {
    bool motion = false,
    TerminalMouseModifiers modifiers = TerminalMouseModifiers.none,
  }) {
    final position = _getViewportCellOffset(offset);
    return _terminal.mouseInput(
      button,
      buttonState,
      position,
      motion: motion,
      modifiers: modifiers,
      pixelPosition: _getViewportPixelOffset(offset),
    );
  }

  void _notifyEditableRect() {
    final onEditableRect = _onEditableRect;
    if (onEditableRect == null) return;

    final cursor = localToGlobal(cursorOffset);

    final rect = Rect.fromLTRB(
      cursor.dx,
      cursor.dy,
      size.width,
      cursor.dy + _painter.cellSize.height,
    );

    final caretRect = cursor & cursorSize;

    onEditableRect(rect, caretRect);
  }

  /// Update the viewport size in cells based on the current widget size in
  /// pixels.
  void _updateViewportSize() {
    final viewportWidth = size.width - _padding.horizontal;
    final viewportHeight = _viewportHeight;
    if (viewportWidth < _painter.cellSize.width ||
        viewportHeight < _painter.cellSize.height) {
      return;
    }

    final viewportSize = TerminalSize(
      viewportWidth ~/ _painter.cellSize.width,
      viewportHeight ~/ _painter.cellSize.height,
    );

    if (_viewportSize != viewportSize) {
      _viewportSize = viewportSize;
      _resizeTerminalIfNeeded();
    }
  }

  /// Notify the underlying terminal that the viewport size has changed.
  void _resizeTerminalIfNeeded() {
    if (!_autoResize) {
      return;
    }
    if (_viewportSize case final viewportSize?) {
      _terminal.resize(
        viewportSize.width,
        viewportSize.height,
        _painter.cellSize.width.round(),
        _painter.cellSize.height.round(),
      );
    }
  }

  /// Update the scroll offset based on the current terminal state. This should
  /// be called in [performLayout] after the viewport size has been updated.
  void _updateScrollOffset() {
    _offset.applyViewportDimension(_viewportHeight);
    _offset.applyContentDimensions(0, _maxScrollExtent);
  }

  bool get _isComposingText {
    if (_composingText case final composingText?) {
      return composingText.isNotEmpty;
    }
    return false;
  }

  bool get _shouldShowCursor {
    if (_alwaysShowCursor || _isComposingText) return true;
    if (!_terminal.cursorVisibleMode) return false;
    if (!(_cursorBlink ?? _terminal.cursorBlinkMode) || !_focusNode.hasFocus) {
      return true;
    }
    return _cursorBlinkVisible;
  }

  double get _viewportHeight {
    return max(size.height - _padding.vertical, 0);
  }

  double get _maxScrollExtent {
    return max(_terminalHeight - _viewportHeight, 0.0);
  }

  double get _lineOffset {
    return -_scrollOffset + _padding.top;
  }

  /// The offset of the cursor from the top left corner of this render object.
  Offset get cursorOffset {
    final cursorColumn = _cursorRenderColumn();
    return Offset(
      _padding.left + cursorColumn * _painter.cellSize.width,
      _terminal.buffer.absoluteCursorY * _painter.cellSize.height + _lineOffset,
    );
  }

  Size get cellSize {
    return _painter.cellSize;
  }

  Size get cursorSize {
    final cursorWidth = _cursorRenderWidth(_cursorRenderColumn());
    return Size(
      _painter.cellSize.width * cursorWidth,
      _painter.cellSize.height,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    canvas.save();
    canvas.clipRect(offset & size);
    canvas.translate(offset.dx, offset.dy);
    canvas.drawPicture(_frame());
    canvas.restore();
    context.setWillChangeHint();
  }

  // Under synchronized output (mode 2026) the buffer holds a frame the
  // program is still writing, and a paint asked for before the update began
  // would show half of it. Every paint is kept, and until the update ends the
  // last whole one is drawn again.
  ({Picture picture, Size size, Terminal terminal})? _wholeFrame;

  Picture _frame() {
    final whole = _wholeFrame;
    if (whole != null &&
        _terminal.synchronizedUpdateMode &&
        whole.size == size &&
        identical(whole.terminal, _terminal)) {
      return whole.picture;
    }
    final recorder = PictureRecorder();
    _paint(Canvas(recorder), Offset.zero);
    whole?.picture.dispose();
    final picture = recorder.endRecording();
    _wholeFrame = (picture: picture, size: size, terminal: _terminal);
    return picture;
  }

  void _paint(Canvas canvas, Offset offset) {
    _updatePainterColorState();

    final backgroundOverride = _painter.backgroundColorOverride;
    if (backgroundOverride != null) {
      final paint = Paint()
        ..color = backgroundOverride.withValues(alpha: _backgroundOpacity);
      canvas.drawRect(offset & size, paint);
    }

    if (_terminal.reverseDisplayMode) {
      final paint = Paint()
        ..color =
            _painter.foregroundColor.withValues(alpha: _backgroundOpacity);
      canvas.drawRect(offset & size, paint);
    }

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(
      offset.dx + _padding.left,
      offset.dy + _padding.top,
      max(size.width - _padding.horizontal, 0),
      _viewportHeight,
    ));

    final lines = _terminal.buffer.lines;
    final charHeight = _painter.cellSize.height;

    final firstLineOffset = _scrollOffset;
    final lastLineOffset = _scrollOffset + _viewportHeight;

    final (effectFirstLine, effectLastLine) = _visibleLineRange(
      lines.length,
      firstLineOffset,
      lastLineOffset,
      charHeight,
    );

    final extension = _paintExtension;
    final frame = extension == null
        ? null
        : TerminalPaintContext(
            canvas: canvas,
            viewport: Rect.fromLTWH(
              offset.dx + _padding.left,
              offset.dy + _padding.top,
              max(size.width - _padding.horizontal, 0),
              _viewportHeight,
            ),
            firstRow: effectFirstLine,
            endRow: effectLastLine + 1,
            cellSize: _painter.cellSize,
            terminal: _terminal,
            controller: _controller,
            paintOffset: offset,
            bufferOffset: Offset(_padding.left, _lineOffset),
          );
    _paintExtensionCallback(extension?.beforeCellBackgrounds, frame);

    for (var i = effectFirstLine; i <= effectLastLine; i++) {
      _painter.paintLineBackgrounds(
        canvas,
        offset.translate(
          _padding.left,
          (i * charHeight + _lineOffset).truncateToDouble(),
        ),
        lines[i],
      );
    }

    _paintExtensionCallback(extension?.beforeCellForegrounds, frame);

    if (_terminal.cursorLineHighlightMode &&
        _terminal.buffer.absoluteCursorY >= effectFirstLine &&
        _terminal.buffer.absoluteCursorY <= effectLastLine) {
      final paint = Paint()..color = _painter.cursorLineHighlightColor;
      canvas.drawRect(
        Rect.fromLTWH(
          offset.dx + _padding.left,
          offset.dy +
              (_terminal.buffer.absoluteCursorY * charHeight + _lineOffset)
                  .truncateToDouble(),
          max(size.width - _padding.horizontal, 0),
          charHeight,
        ),
        paint,
      );
    }

    _paintSearchHighlightBackgrounds(
      canvas,
      offset,
      effectFirstLine,
      effectLastLine,
    );

    _paintHighlights(
      canvas,
      offset,
      _controller.highlights,
      effectFirstLine,
      effectLastLine,
    );

    final selection = _controller.selectionFor(_terminal.buffer);
    if (selection != null) {
      _paintSelection(
        canvas,
        offset,
        selection,
        effectFirstLine,
        effectLastLine,
      );
    }

    final cursorType = _terminal.applicationCursorType ?? _cursorType;
    final shouldPaintCursor =
        _terminal.buffer.absoluteCursorY >= effectFirstLine &&
            _terminal.buffer.absoluteCursorY <= effectLastLine &&
            _shouldShowCursor;
    final shouldPaintBlockCursor =
        shouldPaintCursor && cursorType == TerminalCursorType.block;
    final cursorRenderColumn = _cursorRenderColumn();
    final cursorRenderWidth = _cursorRenderWidth(cursorRenderColumn);
    final cursorColors = _cursorColors(cursorRenderColumn);
    final cursorForeground =
        switch (shouldPaintBlockCursor && _focusNode.hasFocus) {
      true => cursorColors.foreground,
      false => _painter.backgroundColor,
    };

    if (shouldPaintBlockCursor && _focusNode.hasFocus) {
      _painter.paintCursor(
        canvas,
        offset + _cursorRenderOffset(cursorRenderColumn),
        cursorType: cursorType,
        cellWidth: cursorRenderWidth,
        color: cursorColors.background,
      );
    }

    var hasBlinkingText = false;
    for (var i = effectFirstLine; i <= effectLastLine; i++) {
      hasBlinkingText = _painter.paintLineForegrounds(
            canvas,
            offset.translate(
              _padding.left,
              (i * charHeight + _lineOffset).truncateToDouble(),
            ),
            lines[i],
            blinkVisible: _textBlinkVisible,
            activeHyperlinkId: _activeHyperlinkId,
            cursorColumn: switch (shouldPaintBlockCursor &&
                _focusNode.hasFocus &&
                i == _terminal.buffer.absoluteCursorY) {
              true => cursorRenderColumn,
              false => null,
            },
            cursorForeground: cursorForeground,
          ) ||
          hasBlinkingText;
    }
    _updateTextBlinking(hasBlinkingText);

    _paintSearchHighlightForegrounds(
      canvas,
      offset,
      effectFirstLine,
      effectLastLine,
      cursorColumn: switch (shouldPaintBlockCursor && _focusNode.hasFocus) {
        true => cursorRenderColumn,
        false => null,
      },
      cursorForeground: cursorForeground,
    );

    if (selection != null) {
      _paintSelectionForegrounds(
        canvas,
        offset,
        selection,
        effectFirstLine,
        effectLastLine,
        _painter.selectionForegroundColor,
        cursorColumn: switch (shouldPaintBlockCursor && _focusNode.hasFocus) {
          true => cursorRenderColumn,
          false => null,
        },
        cursorForeground: cursorForeground,
      );
    }

    _paintUnderlines(
      canvas,
      offset,
      _controller.underlines,
      effectFirstLine,
      effectLastLine,
    );

    _paintExtensionCallback(extension?.afterCellForegrounds, frame);

    if (shouldPaintCursor) {
      if (_isComposingText) {
        _paintComposingText(canvas, offset, cursorOffset);
      }

      if (!shouldPaintBlockCursor || !_focusNode.hasFocus) {
        _painter.paintCursor(
          canvas,
          offset + _cursorRenderOffset(cursorRenderColumn),
          cursorType: cursorType,
          hasFocus: _focusNode.hasFocus,
          cellWidth: cursorRenderWidth,
          color: cursorColors.background,
        );
      }
    }
    canvas.restore();
  }

  void _paintExtensionCallback(
    TerminalPaintCallback? callback,
    TerminalPaintContext? frame,
  ) {
    if (callback == null || frame == null) return;
    final canvas = frame.canvas;
    final saveCount = canvas.getSaveCount();
    canvas.save();
    try {
      canvas.clipRect(frame.viewport);
      callback(frame);
    } finally {
      canvas.restoreToCount(saveCount);
    }
  }

  void _updatePainterColorState() {
    _painter.updateColorOverrides(
      _terminal,
      _terminal.colorRevision,
      _terminal.indexedColorOverrides,
      _terminal.specialColorOverrides,
      _terminal.foregroundColorOverride,
      _terminal.backgroundColorOverride,
      _terminal.cursorColorOverride,
      _terminal.selectionColorOverride,
      _terminal.selectionForegroundColorOverride,
    );
    _painter.reverseDisplay = _terminal.reverseDisplayMode;
  }

  @visibleForTesting
  (int, int) debugVisibleLineRange() {
    return _visibleLineRange(
      _terminal.buffer.lines.length,
      _scrollOffset,
      _scrollOffset + _viewportHeight,
      _painter.cellSize.height,
    );
  }

  @visibleForTesting
  double debugComposingTextStart(double cursorX, double textWidth) {
    return _composingTextStart(cursorX, textWidth);
  }

  (int, int) _visibleLineRange(
    int lineCount,
    double firstLineOffset,
    double lastLineOffset,
    double charHeight,
  ) {
    if (lineCount <= 0) return (0, -1);
    final firstLine = firstLineOffset ~/ charHeight;
    final hasVisibleHeight = lastLineOffset > firstLineOffset;
    final lastLine = switch (hasVisibleHeight) {
      true => ((lastLineOffset - 0.000001) ~/ charHeight),
      false => firstLine,
    };
    return (
      firstLine.clamp(0, lineCount - 1),
      lastLine.clamp(0, lineCount - 1),
    );
  }

  int _cursorRenderColumn() {
    final line = _terminal.buffer.lines[_terminal.buffer.absoluteCursorY];
    final cursorX = _terminal.buffer.cursorX;
    final cellData = CellData.empty();
    line.getCellData(cursorX, cellData);

    final charWidth = cellData.content >> CellContent.widthShift;
    if (charWidth != 0 || cursorX == 0) {
      return cursorX;
    }

    line.getCellData(cursorX - 1, cellData);
    final previousCharWidth = cellData.content >> CellContent.widthShift;
    if (previousCharWidth == 2) {
      return cursorX - 1;
    }

    return cursorX;
  }

  int _cursorRenderWidth(int cursorColumn) {
    final line = _terminal.buffer.lines[_terminal.buffer.absoluteCursorY];
    final cellData = CellData.empty();
    line.getCellData(cursorColumn, cellData);

    final charWidth = cellData.content >> CellContent.widthShift;
    if (charWidth == 2) {
      return 2;
    }

    return 1;
  }

  ({Color background, Color foreground}) _cursorColors(int cursorColumn) {
    final line = _terminal.buffer.lines[_terminal.buffer.absoluteCursorY];
    final cellData = CellData.empty();
    line.getCellData(cursorColumn, cellData);
    return _painter.resolveCursorColors(cellData);
  }

  Offset _cursorRenderOffset(int cursorColumn) {
    return Offset(
      _padding.left + cursorColumn * _painter.cellSize.width,
      _terminal.buffer.absoluteCursorY * _painter.cellSize.height + _lineOffset,
    );
  }

  double _composingTextStart(double cursorX, double textWidth) {
    final contentLeft = _padding.left;
    final contentRight = max(size.width - _padding.right, contentLeft);
    final latestStart = contentRight - max(textWidth, 0);
    return max(contentLeft, min(cursorX, latestStart));
  }

  void _paintComposingText(
    Canvas canvas,
    Offset paintOffset,
    Offset cursorOffset,
  ) {
    final composingText = _composingText;
    if (composingText == null) {
      return;
    }

    final style = _painter.textStyle.toTextStyle(
      color: switch (_terminal.reverseDisplayMode) {
        true => _painter.resolveBackgroundColor(_terminal.cursor.background),
        false => _painter.resolveForegroundColor(_terminal.cursor.foreground),
      },
      backgroundColor: switch (_terminal.reverseDisplayMode) {
        true => _painter.foregroundColor,
        false => _painter.backgroundColor,
      },
      underline: true,
    );

    final builder = ParagraphBuilder(style.getParagraphStyle());
    builder.pushStyle(
      style.getTextStyle(textScaler: _painter.textScaler),
    );
    builder.addText(composingText);

    final paragraph = builder.build();
    paragraph.layout(const ParagraphConstraints(width: double.infinity));

    final textStart = _composingTextStart(
      cursorOffset.dx,
      paragraph.maxIntrinsicWidth,
    );
    canvas.drawParagraph(
      paragraph,
      paintOffset + Offset(textStart, cursorOffset.dy),
    );
    paragraph.dispose();
  }

  void _paintSelection(
    Canvas canvas,
    Offset offset,
    BufferRange selection,
    int firstLine,
    int lastLine,
  ) {
    for (final segment in selection.toSegments()) {
      if (segment.line >= _terminal.buffer.lines.length) {
        break;
      }

      if (segment.line < firstLine) {
        continue;
      }

      if (segment.line > lastLine) {
        break;
      }

      _paintSegment(canvas, offset, segment, _painter.selectionColor);
    }
  }

  void _paintSelectionForegrounds(
    Canvas canvas,
    Offset offset,
    BufferRange selection,
    int firstLine,
    int lastLine,
    Color? foreground, {
    int? cursorColumn,
    Color? cursorForeground,
  }) {
    for (final segment in selection.toSegments()) {
      if (segment.line >= _terminal.buffer.lines.length) {
        break;
      }

      if (segment.line < firstLine) {
        continue;
      }

      if (segment.line > lastLine) {
        break;
      }

      final start = segment.start ?? 0;
      final end = segment.end ?? _terminal.viewWidth;
      final segmentOffset = getSegmentOffset(segment, offset);
      canvas.save();
      canvas.clipRect(
        Rect.fromLTWH(
          segmentOffset.dx,
          segmentOffset.dy,
          (end - start) * _painter.cellSize.width,
          _painter.cellSize.height,
        ),
      );
      _painter.paintLineForegrounds(
        canvas,
        offset.translate(
          _padding.left,
          segment.line * _painter.cellSize.height + _lineOffset,
        ),
        _terminal.buffer.lines[segment.line],
        blinkVisible: _textBlinkVisible,
        activeHyperlinkId: _activeHyperlinkId,
        cursorColumn: switch (
            segment.line == _terminal.buffer.absoluteCursorY) {
          true => cursorColumn,
          false => null,
        },
        cursorForeground: cursorForeground,
        foregroundOverride: foreground,
        ensureSelectionContrast: true,
      );
      canvas.restore();
    }
  }

  void _paintHighlights(
    Canvas canvas,
    Offset offset,
    List<TerminalHighlight> highlights,
    int firstLine,
    int lastLine,
  ) {
    for (var highlight in _controller.highlights) {
      final range = highlight.rangeFor(_terminal.buffer)?.normalized;

      if (range == null ||
          range.begin.y > lastLine ||
          range.end.y < firstLine) {
        continue;
      }

      for (var segment in range.toSegments()) {
        if (segment.line < firstLine) {
          continue;
        }

        if (segment.line > lastLine) {
          break;
        }

        _paintSegment(canvas, offset, segment, highlight.color);
      }
    }
  }

  void _paintSearchHighlightBackgrounds(
    Canvas canvas,
    Offset offset,
    int firstLine,
    int lastLine,
  ) {
    final highlights = _controller.searchHighlights;
    for (var index = 0; index < highlights.length; index++) {
      final range = _visibleSearchHighlightRange(
        highlights[index],
        firstLine,
        lastLine,
      );
      if (range == null) continue;

      final color = switch (index == _controller.currentSearchHighlight) {
        true => _painter.searchHitBackgroundCurrentColor,
        false => _painter.searchHitBackgroundColor,
      };
      for (final segment in range.toSegments()) {
        if (segment.line < firstLine) continue;
        if (segment.line > lastLine) break;
        _paintSegment(canvas, offset, segment, color);
      }
    }
  }

  void _paintSearchHighlightForegrounds(
    Canvas canvas,
    Offset offset,
    int firstLine,
    int lastLine, {
    required int? cursorColumn,
    required Color cursorForeground,
  }) {
    final clipPath = Path();
    var hasVisibleHighlights = false;
    for (final highlight in _controller.searchHighlights) {
      final range = _visibleSearchHighlightRange(
        highlight,
        firstLine,
        lastLine,
      );
      if (range == null) continue;

      for (final segment in range.toSegments()) {
        if (segment.line < firstLine) continue;
        if (segment.line > lastLine) break;

        final start = segment.start ?? 0;
        final end = segment.end ?? _terminal.viewWidth;
        final segmentOffset = getSegmentOffset(segment, offset);
        clipPath.addRect(
          Rect.fromLTWH(
            segmentOffset.dx,
            segmentOffset.dy,
            (end - start) * _painter.cellSize.width,
            _painter.cellSize.height,
          ),
        );
        hasVisibleHighlights = true;
      }
    }
    if (!hasVisibleHighlights) return;

    canvas.save();
    canvas.clipPath(clipPath);
    for (var line = firstLine; line <= lastLine; line++) {
      _painter.paintLineForegrounds(
        canvas,
        offset.translate(
          _padding.left,
          line * _painter.cellSize.height + _lineOffset,
        ),
        _terminal.buffer.lines[line],
        blinkVisible: _textBlinkVisible,
        activeHyperlinkId: _activeHyperlinkId,
        cursorColumn: switch (
            cursorColumn != null && line == _terminal.buffer.absoluteCursorY) {
          true => cursorColumn,
          false => null,
        },
        cursorForeground: cursorForeground,
        foregroundOverride: _painter.searchHitForegroundColor,
        ensureSelectionContrast: true,
      );
    }
    canvas.restore();
  }

  BufferRangeLine? _visibleSearchHighlightRange(
    TerminalSearchHighlight highlight,
    int firstLine,
    int lastLine,
  ) {
    final buffer = _terminal.buffer;
    if (!buffer.ownsAnchor(highlight.p1) || !buffer.ownsAnchor(highlight.p2)) {
      return null;
    }

    final beginY = highlight.p1.y;
    final endY = highlight.p2.y;
    if (beginY > lastLine || endY < firstLine) return null;

    return BufferRangeLine(
      CellOffset(highlight.p1.x, beginY),
      CellOffset(highlight.p2.x, endY),
    );
  }

  void _paintUnderlines(
    Canvas canvas,
    Offset offset,
    List<TerminalUnderline> underlines,
    int firstLine,
    int lastLine,
  ) {
    for (final underline in underlines) {
      final range = underline.rangeFor(_terminal.buffer)?.normalized;

      if (range == null ||
          range.begin.y > lastLine ||
          range.end.y < firstLine) {
        continue;
      }

      for (final segment in range.toSegments()) {
        if (segment.line < firstLine) {
          continue;
        }

        if (segment.line > lastLine) {
          break;
        }

        _paintUnderline(canvas, offset, segment, underline.color);
      }
    }
  }

  @pragma('vm:prefer-inline')
  void _paintUnderline(
    Canvas canvas,
    Offset offset,
    BufferSegment segment,
    Color color,
  ) {
    final start = segment.start ?? 0;
    final end = segment.end ?? _terminal.viewWidth;
    final startOffset = getSegmentOffset(segment, offset);
    final y = startOffset.dy + _painter.cellSize.height - 1;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(startOffset.dx, y),
      Offset(startOffset.dx + (end - start) * _painter.cellSize.width, y),
      paint,
    );
  }

  @pragma('vm:prefer-inline')
  void _paintSegment(
    Canvas canvas,
    Offset offset,
    BufferSegment segment,
    Color color,
  ) {
    final start = segment.start ?? 0;
    final end = segment.end ?? _terminal.viewWidth;

    final startOffset = getSegmentOffset(segment, offset);

    _painter.paintHighlight(canvas, startOffset, end - start, color);
  }

  Offset getSegmentOffset(BufferSegment segment, Offset paintOffset) {
    final start = segment.start ?? 0;
    return paintOffset +
        Offset(
          _padding.left + start * _painter.cellSize.width,
          segment.line * _painter.cellSize.height + _lineOffset,
        );
  }
}
