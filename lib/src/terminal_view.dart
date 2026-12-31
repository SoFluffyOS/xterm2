import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:xterm2_core/xterm2_core.dart';
import 'package:xterm2/src/ui/controller.dart';
import 'package:xterm2/src/ui/custom_text_edit.dart';
import 'package:xterm2/src/ui/gesture/gesture_handler.dart';
import 'package:xterm2/src/ui/input_map.dart';
import 'package:xterm2/src/ui/keyboard_listener.dart';
import 'package:xterm2/src/ui/keyboard_visibility.dart';
import 'package:xterm2/src/ui/kitty_modifier_key_filter.dart';
import 'package:xterm2/src/ui/palette_builder.dart';
import 'package:xterm2/src/ui/pointer_input.dart';
import 'package:xterm2/src/ui/paint_extension.dart';
import 'package:xterm2/src/ui/render.dart';
import 'package:xterm2/src/ui/scroll_handler.dart';
import 'package:xterm2/src/ui/shortcut/actions.dart';
import 'package:xterm2/src/ui/shortcut/shortcuts.dart';
import 'package:xterm2/src/ui/terminal_text_style.dart';
import 'package:xterm2/src/ui/terminal_theme.dart';
import 'package:xterm2/src/ui/themes.dart';

final _shiftedPrintableLogicalFallbacks = <LogicalKeyboardKey, String>{
  LogicalKeyboardKey.digit1: '!',
  LogicalKeyboardKey.digit2: '@',
  LogicalKeyboardKey.digit3: '#',
  LogicalKeyboardKey.digit4: r'$',
  LogicalKeyboardKey.digit5: '%',
  LogicalKeyboardKey.digit6: '^',
  LogicalKeyboardKey.digit7: '&',
  LogicalKeyboardKey.digit8: '*',
  LogicalKeyboardKey.digit9: '(',
  LogicalKeyboardKey.digit0: ')',
  LogicalKeyboardKey.minus: '_',
  LogicalKeyboardKey.equal: '+',
  LogicalKeyboardKey.bracketLeft: '{',
  LogicalKeyboardKey.bracketRight: '}',
  LogicalKeyboardKey.backslash: '|',
  LogicalKeyboardKey.semicolon: ':',
  LogicalKeyboardKey.quote: '"',
  LogicalKeyboardKey.backquote: '~',
  LogicalKeyboardKey.comma: '<',
  LogicalKeyboardKey.period: '>',
  LogicalKeyboardKey.slash: '?',
  LogicalKeyboardKey.numpadAdd: '+',
};

final _shiftedPrintablePhysicalFallbacks = <PhysicalKeyboardKey, String>{
  PhysicalKeyboardKey.digit1: '!',
  PhysicalKeyboardKey.digit2: '@',
  PhysicalKeyboardKey.digit3: '#',
  PhysicalKeyboardKey.digit4: r'$',
  PhysicalKeyboardKey.digit5: '%',
  PhysicalKeyboardKey.digit6: '^',
  PhysicalKeyboardKey.digit7: '&',
  PhysicalKeyboardKey.digit8: '*',
  PhysicalKeyboardKey.digit9: '(',
  PhysicalKeyboardKey.digit0: ')',
  PhysicalKeyboardKey.minus: '_',
  PhysicalKeyboardKey.equal: '+',
  PhysicalKeyboardKey.bracketLeft: '{',
  PhysicalKeyboardKey.bracketRight: '}',
  PhysicalKeyboardKey.backslash: '|',
  PhysicalKeyboardKey.semicolon: ':',
  PhysicalKeyboardKey.quote: '"',
  PhysicalKeyboardKey.backquote: '~',
  PhysicalKeyboardKey.comma: '<',
  PhysicalKeyboardKey.period: '>',
  PhysicalKeyboardKey.slash: '?',
  PhysicalKeyboardKey.numpadAdd: '+',
};

final _printableLogicalFallbacks = <LogicalKeyboardKey, String>{
  LogicalKeyboardKey.numpadAdd: '+',
  LogicalKeyboardKey.numpadSubtract: '-',
  LogicalKeyboardKey.numpadMultiply: '*',
  LogicalKeyboardKey.numpadDivide: '/',
  LogicalKeyboardKey.numpadDecimal: '.',
};

final _printablePhysicalFallbacks = <PhysicalKeyboardKey, String>{
  PhysicalKeyboardKey.numpadAdd: '+',
  PhysicalKeyboardKey.numpadSubtract: '-',
  PhysicalKeyboardKey.numpadMultiply: '*',
  PhysicalKeyboardKey.numpadDivide: '/',
  PhysicalKeyboardKey.numpadDecimal: '.',
};

class TerminalView extends StatefulWidget {
  const TerminalView(
    this.terminal, {
    super.key,
    this.controller,
    this.theme = TerminalThemes.defaultTheme,
    this.textStyle = const TerminalStyle(),
    this.textScaler,
    this.padding,
    this.scrollController,
    this.autoResize = true,
    this.backgroundOpacity = 1,
    this.focusNode,
    this.autofocus = false,
    this.onTapUp,
    this.onHover,
    this.onExit,
    this.onHyperlinkTap,
    this.onSecondaryTapDown,
    this.onSecondaryTapUp,
    this.onLongPressStart,
    this.mouseCursor = SystemMouseCursors.text,
    this.keyboardType = TextInputType.emailAddress,
    this.keyboardAppearance = Brightness.dark,
    this.cursorType = TerminalCursorType.block,
    this.alwaysShowCursor = false,
    this.paintExtension,
    this.deleteDetection = false,
    this.enableSuggestions = false,
    this.shortcuts,
    this.onKeyEvent,
    this.readOnly = false,
    this.hardwareKeyboardOnly = false,
    this.simulateScroll = true,
    this.mouseWheelSensitivity = 1,
    this.shiftOverridesMouseReporting = false,
    this.dragOverridesMouseReporting = false,
    this.onPaste,
    this.onCopy,
    this.cursorBlink,
    this.touchScrollLinesPerWheelEvent = 1,
  });

  /// The underlying terminal that this widget renders.
  final int mouseWheelSensitivity;

  /// Keep Shift available for local selection even when a TUI requests capture.
  final bool shiftOverridesMouseReporting;

  /// Keep a primary-button drag as local selection even when a TUI requests
  /// capture. Clicks and wheel input still reach the application; a press
  /// that turns into a drag is never reported, and a press that does not is
  /// reported as a click on release.
  final bool dragOverridesMouseReporting;
  final Future<void> Function()? onPaste;
  final Future<void> Function(String text)? onCopy;

  /// Null follows the application-selected cursor blinking mode.
  final bool? cursorBlink;

  final Terminal terminal;

  final TerminalController? controller;

  /// The theme to use for this terminal.
  final TerminalTheme theme;

  /// The style to use for painting characters.
  final TerminalStyle textStyle;

  final TextScaler? textScaler;

  /// Padding around the inner [Scrollable] widget.
  final EdgeInsets? padding;

  /// Scroll controller for the inner [Scrollable] widget.
  final ScrollController? scrollController;

  /// Should this widget automatically notify the underlying terminal when its
  /// size changes. [true] by default.
  final bool autoResize;

  /// Opacity of the terminal background. Set to 0 to make the terminal
  /// background transparent.
  final double backgroundOpacity;

  /// An optional focus node to use as the focus node for this widget.
  final FocusNode? focusNode;

  /// True if this widget will be selected as the initial focus when no other
  /// node in its scope is currently focused.
  final bool autofocus;

  /// Callback for when the user taps on the terminal.
  final void Function(TapUpDetails, CellOffset)? onTapUp;

  /// Callback for when a mouse pointer hovers over the terminal.
  final void Function(PointerHoverEvent, CellOffset)? onHover;

  /// Callback for when a mouse pointer exits the terminal.
  final void Function(PointerExitEvent)? onExit;

  /// Called when a cell containing an OSC 8 hyperlink is tapped.
  final void Function(String uri)? onHyperlinkTap;

  /// Function called when the user taps on the terminal with a secondary
  /// button.
  final void Function(TapDownDetails, CellOffset)? onSecondaryTapDown;

  /// Function called when the user stops holding down a secondary button.
  final void Function(TapUpDetails, CellOffset)? onSecondaryTapUp;

  /// Called when a finger holds still on the terminal for a long press. When
  /// set, a long press no longer selects the word under the finger; it is
  /// left to this callback, such as to open a menu.
  final void Function(LongPressStartDetails, CellOffset)? onLongPressStart;

  /// The mouse cursor for mouse pointers that are hovering over the terminal.
  /// [SystemMouseCursors.text] by default.
  final MouseCursor mouseCursor;

  /// The type of information for which to optimize the text input control.
  /// [TextInputType.emailAddress] by default.
  final TextInputType keyboardType;

  /// The appearance of the keyboard. [Brightness.dark] by default.
  ///
  /// This setting is only honored on iOS devices.
  final Brightness keyboardAppearance;

  /// The type of cursor to use. [TerminalCursorType.block] by default.
  final TerminalCursorType cursorType;

  /// Whether to always show the cursor. This is useful for debugging.
  /// [false] by default.
  final bool alwaysShowCursor;

  /// Application-owned graphics painted within the terminal viewport.
  final TerminalPaintExtension? paintExtension;

  /// Workaround to detect delete key for platforms and IMEs that does not
  /// emit hardware delete event. Prefered on mobile platforms. [false] by
  /// default.
  final bool deleteDetection;

  /// Whether the on-screen keyboard may suggest words. [false] by default.
  ///
  /// Android's keyboards put letters together, as Vietnamese Telex does with
  /// `ghi chus`, only when they may suggest. Some then hold each word back
  /// until it's finished, and the terminal shows it as composing text: a
  /// program that reacts to single letters gets them late. Others change
  /// letters they already typed, which reach the program as Backspace and
  /// the new letters. So offer it as a choice, and call
  /// [TerminalViewState.commitComposing] before sending a key from a button
  /// of your own.
  ///
  /// It needs a [keyboardType] that isn't [TextInputType.visiblePassword],
  /// which asks for no suggestions itself. The keyboard is still asked not
  /// to correct words and not to learn from them.
  final bool enableSuggestions;

  /// Shortcuts for this terminal. This has higher priority than input handler
  /// of the terminal If not provided, [defaultTerminalShortcuts] will be used.
  final Map<ShortcutActivator, Intent>? shortcuts;

  /// Keyboard event handler of the terminal. This has higher priority than
  /// [shortcuts] and input handler of the terminal.
  final FocusOnKeyEventCallback? onKeyEvent;

  /// True if no input should send to the terminal.
  final bool readOnly;

  /// True if only hardware keyboard events should be used as input. This will
  /// also prevent any on-screen keyboard to be shown.
  final bool hardwareKeyboardOnly;

  /// If true, when the terminal is in alternate buffer (for example running
  /// vim, man, etc), if the application does not declare that it can handle
  /// scrolling, the terminal will simulate scrolling by sending up/down arrow
  /// keys to the application. This is standard behavior for most terminal
  /// emulators. True by default.
  ///
  /// Scroll routing does not depend on [readOnly]: an application that owns
  /// its scroll (alternate screen or mouse reporting) still receives wheel
  /// reports, or these simulated keys, from a read-only view.
  final bool simulateScroll;

  /// Lines of finger travel that produce one wheel report when the
  /// application owns scrolling. 1 by default, which matches a mouse notch.
  final int touchScrollLinesPerWheelEvent;

  @override
  State<TerminalView> createState() => TerminalViewState();
}

class TerminalViewState extends State<TerminalView> {
  late FocusNode _focusNode;

  late final ShortcutManager _shortcutManager;

  final _customTextEditKey = GlobalKey<CustomTextEditState>();

  final _scrollableKey = GlobalKey<ScrollableState>();

  final _viewportKey = GlobalKey();

  String? _composingText;

  int? _hoveredHyperlinkId;

  var _hyperlinkModifierPressed = false;

  late TerminalController _controller;

  late ScrollController _scrollController;

  late final int? Function(int, int?) _colorQuery = _resolveColorQuery;

  late final void Function(String, String) _clipboardStore = _storeClipboard;

  RenderTerminal get renderTerminal {
    final context = _viewportKey.currentContext;
    if (context == null) {
      throw StateError('Terminal viewport is not mounted');
    }

    final renderObject = context.findRenderObject();
    if (renderObject is RenderTerminal) {
      return renderObject;
    }

    throw StateError('Terminal viewport render object is not available');
  }

  ScrollableState? get scrollableState => _scrollableKey.currentState;

  @override
  void initState() {
    _focusNode = widget.focusNode ?? FocusNode();
    _focusNode.addListener(_reportFocusChange);
    _controller = widget.controller ?? TerminalController();
    _scrollController = widget.scrollController ?? ScrollController();
    _shortcutManager = ShortcutManager(
      shortcuts: widget.shortcuts ?? defaultTerminalShortcuts,
    );
    _installColorQuery(widget.terminal);
    _installColorSchemeQuery(widget.terminal);
    _installClipboardHandlers(widget.terminal);
    HardwareKeyboard.instance.addHandler(_handleGlobalKeyEvent);
    super.initState();
  }

  @override
  void didUpdateWidget(TerminalView oldWidget) {
    if (oldWidget.terminal != widget.terminal) {
      _removeColorQuery(oldWidget.terminal);
      _removeColorSchemeQuery(oldWidget.terminal);
      _removeClipboardHandlers(oldWidget.terminal);
      _installColorQuery(widget.terminal);
      _installColorSchemeQuery(widget.terminal);
      _installClipboardHandlers(widget.terminal);
    }
    if (oldWidget.focusNode != widget.focusNode) {
      _focusNode.removeListener(_reportFocusChange);
      if (oldWidget.focusNode == null) {
        _focusNode.dispose();
      }
      _focusNode = widget.focusNode ?? FocusNode();
      _focusNode.addListener(_reportFocusChange);
    }
    if (oldWidget.controller != widget.controller) {
      if (oldWidget.controller == null) {
        _controller.dispose();
      }
      _controller = widget.controller ?? TerminalController();
    }
    if (oldWidget.scrollController != widget.scrollController) {
      if (oldWidget.scrollController == null) {
        _scrollController.dispose();
      }
      _scrollController = widget.scrollController ?? ScrollController();
    }
    if (oldWidget.theme != widget.theme) {
      widget.terminal.reportColorSchemeChange();
    }
    _shortcutManager.shortcuts = widget.shortcuts ?? defaultTerminalShortcuts;
    super.didUpdateWidget(oldWidget);
  }

  @override
  void dispose() {
    _removeColorQuery(widget.terminal);
    _removeColorSchemeQuery(widget.terminal);
    _removeClipboardHandlers(widget.terminal);
    HardwareKeyboard.instance.removeHandler(_handleGlobalKeyEvent);
    _focusNode.removeListener(_reportFocusChange);
    if (widget.focusNode == null) {
      _focusNode.dispose();
    }
    if (widget.controller == null) {
      _controller.dispose();
    }
    if (widget.scrollController == null) {
      _scrollController.dispose();
    }
    _shortcutManager.dispose();
    super.dispose();
  }

  void _installColorQuery(Terminal terminal) {
    terminal.onColorQuery ??= _colorQuery;
  }

  void _removeColorQuery(Terminal terminal) {
    if (terminal.onColorQuery == _colorQuery) {
      terminal.onColorQuery = null;
    }
  }

  void _installColorSchemeQuery(Terminal terminal) {
    terminal.onColorSchemeQuery ??= _resolveColorSchemeQuery;
  }

  void _removeColorSchemeQuery(Terminal terminal) {
    if (terminal.onColorSchemeQuery == _resolveColorSchemeQuery) {
      terminal.onColorSchemeQuery = null;
    }
  }

  // An OSC 52 query is not answered from the clipboard by default: any output
  // the program prints may ask, a file shown with cat included, and the answer
  // goes back to the program. A host that wants to answer sets
  // Terminal.onClipboardQuery itself.
  void _installClipboardHandlers(Terminal terminal) {
    terminal.onClipboardStore ??= _clipboardStore;
  }

  void _removeClipboardHandlers(Terminal terminal) {
    if (terminal.onClipboardStore == _clipboardStore) {
      terminal.onClipboardStore = null;
    }
  }

  void _storeClipboard(String selector, String text) {
    if (!_focusNode.hasFocus) return;
    unawaited(Clipboard.setData(ClipboardData(text: text)));
  }

  int? _resolveColorQuery(int code, int? index) {
    if (code == 4) {
      if (index == null) return null;
      return PaletteBuilder(widget.theme).paletteColor(index).toARGB32() &
          0x00ffffff;
    }
    final color = switch (code) {
      10 => widget.theme.foreground,
      11 => widget.theme.background,
      12 => widget.theme.cursor,
      13 => widget.theme.foreground,
      14 => widget.theme.background,
      15 => widget.theme.foreground,
      16 => widget.theme.background,
      17 => widget.theme.selection,
      18 => widget.theme.cursor,
      19 => widget.theme.foreground,
      _ => null,
    };
    if (color == null) return null;
    return color.toARGB32() & 0x00ffffff;
  }

  TerminalColorScheme _resolveColorSchemeQuery() {
    final luminance = widget.theme.background.computeLuminance();
    final isDark = luminance < 0.5;
    return switch (isDark) {
      true => TerminalColorScheme.dark,
      false => TerminalColorScheme.light,
    };
  }

  void _reportFocusChange() {
    widget.terminal.focusInput(_focusNode.hasFocus);
  }

  @override
  Widget build(BuildContext context) {
    Widget child = Scrollable(
      key: _scrollableKey,
      controller: _scrollController,
      viewportBuilder: (context, offset) {
        return _TerminalView(
          key: _viewportKey,
          terminal: widget.terminal,
          controller: _controller,
          offset: offset,
          padding: MediaQuery.of(context).padding,
          autoResize: widget.autoResize,
          backgroundOpacity: widget.backgroundOpacity,
          textStyle: widget.textStyle,
          textScaler: widget.textScaler ?? MediaQuery.textScalerOf(context),
          devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
          theme: widget.theme,
          focusNode: _focusNode,
          cursorType: widget.cursorType,
          cursorBlink: widget.cursorBlink,
          alwaysShowCursor: widget.alwaysShowCursor,
          paintExtension: widget.paintExtension,
          activeHyperlinkId: _activeHyperlinkId,
          onEditableRect: _onEditableRect,
          composingText: _composingText,
        );
      },
    );

    child = TerminalScrollGestureHandler(
      terminal: widget.terminal,
      terminalController: _controller,
      simulateScroll: widget.simulateScroll,
      mouseWheelSensitivity: widget.mouseWheelSensitivity,
      shiftOverridesMouseReporting: widget.shiftOverridesMouseReporting,
      touchScrollLinesPerWheelEvent: widget.touchScrollLinesPerWheelEvent,
      sendMouseEvent: (button, state, offset, {required modifiers}) {
        return renderTerminal.mouseEvent(
          button,
          state,
          offset,
          modifiers: modifiers,
        );
      },
      getScrollPosition: () => _scrollableKey.currentState?.position,
      getLineHeight: () => renderTerminal.lineHeight,
      getCellWidth: () => renderTerminal.cellSize.width,
      child: child,
    );

    if (!widget.hardwareKeyboardOnly) {
      child = CustomTextEdit(
        key: _customTextEditKey,
        focusNode: _focusNode,
        autofocus: widget.autofocus,
        inputType: widget.keyboardType,
        keyboardAppearance: widget.keyboardAppearance,
        deleteDetection: widget.deleteDetection,
        enableSuggestions: widget.enableSuggestions,
        onInsert: _onInsert,
        onDelete: () {
          _scrollToBottom();
          widget.terminal.keyInput(TerminalKey.backspace);
        },
        onComposing: _onComposing,
        onAction: (action) {
          _scrollToBottom();
          // Android sends TextInputAction.newline when the user presses the virtual keyboard's enter key.
          if (action == TextInputAction.done ||
              action == TextInputAction.newline) {
            widget.terminal.keyInput(TerminalKey.enter);
          }
        },
        onKeyEvent: _handleKeyEvent,
        onSelector: _onSelector,
        readOnly: widget.readOnly,
        child: child,
      );
    } else if (!widget.readOnly) {
      // Only listen for key input from a hardware keyboard.
      child = CustomKeyboardListener(
        child: child,
        focusNode: _focusNode,
        autofocus: widget.autofocus,
        onInsert: _onInsert,
        onComposing: _onComposing,
        onKeyEvent: _handleKeyEvent,
      );
    }

    child = TerminalActions(
      onPaste: widget.onPaste,
      onCopy: widget.onCopy,
      terminal: widget.terminal,
      controller: _controller,
      getScrollPosition: () => _scrollableKey.currentState?.position,
      getLineHeight: () => renderTerminal.lineHeight,
      child: child,
    );

    child = KeyboardVisibilty(onKeyboardShow: _onKeyboardShow, child: child);

    child = TerminalGestureHandler(
      terminalView: this,
      terminalController: _controller,
      onTapUp: _onTapUp,
      onTapDown: _onTapDown,
      onFingerTapUp: _onFingerTapUp,
      onLongPressStart:
          widget.onLongPressStart != null ? _onLongPressStart : null,
      onSecondaryTapDown:
          widget.onSecondaryTapDown != null ? _onSecondaryTapDown : null,
      onSecondaryTapUp:
          widget.onSecondaryTapUp != null ? _onSecondaryTapUp : null,
      readOnly: widget.readOnly,
      child: child,
    );

    child = MouseRegion(
      cursor: switch (_activeHyperlinkId) {
        null => widget.mouseCursor,
        _ => SystemMouseCursors.click,
      },
      onHover: _onPointerHover,
      onExit: _onPointerExit,
      child: child,
    );

    child = Container(
      color: widget.theme.background.withValues(
        alpha: widget.backgroundOpacity,
      ),
      padding: widget.padding,
      child: child,
    );

    return child;
  }

  void requestKeyboard() {
    _customTextEditKey.currentState?.requestKeyboard();
  }

  void closeKeyboard() {
    _customTextEditKey.currentState?.closeKeyboard();
  }

  /// Sends the word the keyboard is still composing to the terminal as it is
  /// now, if there is one, and has the keyboard start a new word.
  ///
  /// Call it before sending a key that didn't come from the keyboard, such as
  /// Tab from a button, so the word arrives first.
  void commitComposing() {
    _customTextEditKey.currentState?.commitComposing();
  }

  Rect get cursorRect {
    return renderTerminal.cursorOffset & renderTerminal.cursorSize;
  }

  Rect get globalCursorRect {
    return renderTerminal.localToGlobal(renderTerminal.cursorOffset) &
        renderTerminal.cursorSize;
  }

  void _onTapUp(TapUpDetails details) {
    _updateHyperlinkModifierState();
    final offset = renderTerminal.getCellOffset(details.localPosition);
    final hyperlink = switch (_hyperlinkModifierPressed) {
      true => widget.terminal.hyperlinkAt(offset),
      false => null,
    };
    if (hyperlink != null) widget.onHyperlinkTap?.call(hyperlink);
    widget.onTapUp?.call(details, offset);
  }

  int? get _activeHyperlinkId {
    if (!_hyperlinkModifierPressed) return null;
    return _hoveredHyperlinkId;
  }

  void _onPointerHover(PointerHoverEvent event) {
    _updateHyperlinkModifierState();
    final offset = renderTerminal.getCellOffset(event.localPosition);
    final hyperlinkId = widget.terminal.hyperlinkIdAt(offset);
    _setHoveredHyperlinkId(switch (hyperlinkId) {
      0 => null,
      _ => hyperlinkId,
    });
    widget.onHover?.call(event, offset);
  }

  void _onPointerExit(PointerExitEvent event) {
    _setHoveredHyperlinkId(null);
    widget.onExit?.call(event);
  }

  void _setHoveredHyperlinkId(int? hyperlinkId) {
    if (_hoveredHyperlinkId == hyperlinkId) return;
    setState(() => _hoveredHyperlinkId = hyperlinkId);
  }

  void _updateHyperlinkModifierState() {
    final pressed = switch (defaultTargetPlatform) {
      TargetPlatform.macOS => HardwareKeyboard.instance.isMetaPressed,
      _ => HardwareKeyboard.instance.isControlPressed,
    };
    if (_hyperlinkModifierPressed == pressed) return;
    setState(() => _hyperlinkModifierPressed = pressed);
  }

  bool _handleGlobalKeyEvent(KeyEvent event) {
    _updateHyperlinkModifierState();
    return false;
  }

  /// A mouse acts on the press; a finger waits for the tap to lift, so a
  /// finger that scrolls or holds for a menu neither clears the selection nor
  /// brings up the keyboard.
  void _onTapDown(TapDownDetails details) {
    if (isFingerPointer(details.kind)) return;
    _activate();
  }

  void _onFingerTapUp(TapUpDetails details) {
    _activate();
  }

  void _onLongPressStart(LongPressStartDetails details) {
    final offset = renderTerminal.getCellOffset(details.localPosition);
    widget.onLongPressStart?.call(details, offset);
  }

  /// Clears the selection, or else asks for the keyboard.
  void _activate() {
    if (_controller.selection != null) {
      _controller.clearSelection();
    } else {
      if (!widget.hardwareKeyboardOnly) {
        _customTextEditKey.currentState?.requestKeyboard();
      } else {
        _focusNode.requestFocus();
      }
    }
  }

  void _onSecondaryTapDown(TapDownDetails details) {
    final offset = renderTerminal.getCellOffset(details.localPosition);
    widget.onSecondaryTapDown?.call(details, offset);
  }

  void _onSecondaryTapUp(TapUpDetails details) {
    final offset = renderTerminal.getCellOffset(details.localPosition);
    widget.onSecondaryTapUp?.call(details, offset);
  }

  bool get hasInputConnection {
    return _customTextEditKey.currentState?.hasInputConnection == true;
  }

  void _onInsert(String text) {
    if (isKittyModifierKeyCharacter(text)) {
      return;
    }
    final mappedKey = charToTerminalKey(text);
    if (mappedKey == null && text.runes.length != 1) {
      widget.terminal.textInput(text);
      _scrollToBottom();
      return;
    }
    final key = mappedKey ?? TerminalKey.none;

    // On mobile platforms there is no guarantee that virtual keyboard will
    // generate hardware key events. So we need first try to send the key
    // as a hardware key event. If it fails, then we send it as a text input.
    final consumed = widget.terminal.keyInput(key, text: text);

    if (!consumed) {
      widget.terminal.textInput(text);
    }

    _scrollToBottom();
  }

  void _onComposing(String? text) {
    if (!mounted || text == _composingText) {
      return;
    }

    setState(() => _composingText = text);
  }

  KeyEventResult _handleKeyEvent(FocusNode focusNode, KeyEvent event) {
    _updateHyperlinkModifierState();

    final resultOverride = widget.onKeyEvent?.call(focusNode, event);
    if (resultOverride != null && resultOverride != KeyEventResult.ignored) {
      return resultOverride;
    }

    if (_shouldCopySelectionWithControlC(event)) {
      Actions.invoke(focusNode.context!, CopySelectionTextIntent.copy);
      return KeyEventResult.handled;
    }
    final context = focusNode.context;
    if (context == null) {
      return KeyEventResult.ignored;
    }

    // ignore: invalid_use_of_protected_member
    final shortcutResult = _shortcutManager.handleKeypress(context, event);

    if (shortcutResult != KeyEventResult.ignored) {
      return shortcutResult;
    }

    final key = keyToTerminalKey(event.logicalKey);
    var text = _printableTextForKeyEvent(event);
    if (text != null && isKittyModifierKeyCharacter(text)) {
      text = null;
    }
    if (key == null && text == null) {
      return KeyEventResult.ignored;
    }

    final eventType = switch (event) {
      KeyRepeatEvent() => TerminalKeyEventType.repeat,
      KeyUpEvent() => TerminalKeyEventType.release,
      _ => TerminalKeyEventType.press,
    };
    final terminalKey = key ?? TerminalKey.none;
    final hardwareKeyboard = HardwareKeyboard.instance;
    final lockModes = hardwareKeyboard.lockModesEnabled;
    final altGraphActive = _isAltGraphActive(event, hardwareKeyboard);

    final output = widget.terminal.keyOutput(
      terminalKey,
      ctrl: hardwareKeyboard.isControlPressed && !altGraphActive,
      alt: hardwareKeyboard.isAltPressed && !altGraphActive,
      shift: hardwareKeyboard.isShiftPressed,
      superKey: hardwareKeyboard.isMetaPressed,
      capsLock: lockModes.contains(KeyboardLockMode.capsLock),
      numLock: lockModes.contains(KeyboardLockMode.numLock),
      type: eventType,
      text: switch (eventType) {
        TerminalKeyEventType.release => null,
        _ => text,
      },
    );
    final insertsFallback = output == null &&
        text != null &&
        _shouldInsertTextFallback(
          text,
          eventType,
          altGraphActive: altGraphActive,
        );

    // A key that only types its character is the input method's to type:
    // it may compose it with the keys around it first, as Korean, Japanese
    // and Chinese input do. Other handlers stay out of it.
    // Keys with Option, Control, Command or AltGr, and a held ASCII key's
    // repeats, stay on the terminal's own path.
    final typesItsCharacter = event.character == text &&
        (output == text || insertsFallback) &&
        eventType != TerminalKeyEventType.release;
    final hasOtherModifiers = hardwareKeyboard.isControlPressed ||
        hardwareKeyboard.isAltPressed ||
        hardwareKeyboard.isMetaPressed ||
        altGraphActive;
    final repeatsAscii = eventType == TerminalKeyEventType.repeat &&
        text != null &&
        text.codeUnits.every((unit) => unit < 0x80);
    if (typesItsCharacter &&
        !hasOtherModifiers &&
        !repeatsAscii &&
        _isPrintable(text) &&
        _composesTypedText) {
      return KeyEventResult.skipRemainingHandlers;
    }

    if (output != null) {
      widget.terminal.onOutput?.call(output);
      _scrollToBottom();
      return KeyEventResult.handled;
    }

    if (insertsFallback) {
      widget.terminal.textInput(text);
      _scrollToBottom();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  /// Whether keys left unhandled go on to the system's input method, which
  /// types them through the text input connection: on desktop systems.
  bool get _composesTypedText {
    if (kIsWeb || !hasInputConnection) {
      return false;
    }

    return switch (defaultTargetPlatform) {
      TargetPlatform.macOS ||
      TargetPlatform.windows ||
      TargetPlatform.linux =>
        true,
      _ => false,
    };
  }

  bool _isPrintable(String? text) {
    if (text == null || text.isEmpty) {
      return false;
    }

    final unit = text.codeUnitAt(0);
    return unit >= 0x20 && unit != 0x7F;
  }

  /// What macOS asks for when a key ended a composition and still has its
  /// own job to do: the input method took the key itself.
  static const _selectorKeys = {
    'moveLeft:': TerminalKey.arrowLeft,
    'moveRight:': TerminalKey.arrowRight,
    'moveUp:': TerminalKey.arrowUp,
    'moveDown:': TerminalKey.arrowDown,
    'deleteBackward:': TerminalKey.backspace,
    'deleteForward:': TerminalKey.delete,
    'insertTab:': TerminalKey.tab,
    'cancelOperation:': TerminalKey.escape,
  };

  void _onSelector(String selector) {
    final key = _selectorKeys[selector];
    if (key == null) {
      return;
    }

    if (widget.terminal.keyInput(key)) {
      _scrollToBottom();
    }
  }

  bool _shouldInsertTextFallback(
    String text,
    TerminalKeyEventType eventType, {
    required bool altGraphActive,
  }) {
    if (eventType == TerminalKeyEventType.release) {
      return false;
    }
    if (!altGraphActive && HardwareKeyboard.instance.isControlPressed) {
      return false;
    }
    if (!altGraphActive && HardwareKeyboard.instance.isAltPressed) {
      final terminal = widget.terminal;
      final altPrefixesEscape = switch (terminal.platform) {
        TerminalTargetPlatform.macos => terminal.altSendsEscapeMode,
        _ => terminal.altEscPrefixMode,
      };
      if (altPrefixesEscape) return false;
    }
    if (HardwareKeyboard.instance.isMetaPressed) {
      return false;
    }
    return true;
  }

  bool _isAltGraphActive(KeyEvent event, HardwareKeyboard hardwareKeyboard) {
    if (widget.terminal.platform == TerminalTargetPlatform.macos) return false;
    if (hardwareKeyboard.isLogicalKeyPressed(LogicalKeyboardKey.altGraph)) {
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.altGraph) return true;
    if (!hardwareKeyboard.isControlPressed) return false;
    if (hardwareKeyboard.isPhysicalKeyPressed(PhysicalKeyboardKey.altRight)) {
      return true;
    }
    return event is KeyUpEvent &&
        event.physicalKey == PhysicalKeyboardKey.altRight;
  }

  String? _printableTextForKeyEvent(KeyEvent event) {
    final character = event.character;
    if (character != null && character.isNotEmpty) {
      return character;
    }

    if (HardwareKeyboard.instance.isControlPressed) {
      return null;
    }
    if (HardwareKeyboard.instance.isAltPressed) {
      return null;
    }
    if (HardwareKeyboard.instance.isMetaPressed) {
      return null;
    }

    if (HardwareKeyboard.instance.isShiftPressed) {
      final shifted = _shiftedPrintablePhysicalFallbacks[event.physicalKey] ??
          _shiftedPrintableLogicalFallbacks[event.logicalKey];
      if (shifted != null) {
        return shifted;
      }
    }

    final fallback = _printablePhysicalFallbacks[event.physicalKey] ??
        _printableLogicalFallbacks[event.logicalKey];
    if (fallback != null) {
      return fallback;
    }

    final keyLabel = event.logicalKey.keyLabel;
    if (keyLabel.runes.length != 1) {
      return null;
    }
    if (keyToTerminalKey(event.logicalKey) != null) {
      return null;
    }
    return keyLabel;
  }

  bool _shouldCopySelectionWithControlC(KeyEvent event) {
    if (event is! KeyDownEvent ||
        _controller.selectionFor(widget.terminal.buffer) == null) {
      return false;
    }
    if (defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      return false;
    }
    return event.logicalKey == LogicalKeyboardKey.keyC &&
        HardwareKeyboard.instance.isControlPressed &&
        !HardwareKeyboard.instance.isShiftPressed &&
        !HardwareKeyboard.instance.isAltPressed &&
        !HardwareKeyboard.instance.isMetaPressed;
  }

  void _onKeyboardShow() {
    if (_focusNode.hasFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToBottom();
      });
    }
  }

  void _onEditableRect(Rect rect, Rect caretRect) {
    _customTextEditKey.currentState?.setEditableRect(rect, caretRect);
  }

  void _scrollToBottom() {
    final position = _scrollableKey.currentState?.position;
    if (position != null) {
      position.jumpTo(position.maxScrollExtent);
    }
  }
}

class _TerminalView extends LeafRenderObjectWidget {
  const _TerminalView({
    super.key,
    required this.terminal,
    required this.controller,
    required this.offset,
    required this.padding,
    required this.autoResize,
    required this.backgroundOpacity,
    required this.textStyle,
    required this.textScaler,
    required this.devicePixelRatio,
    required this.theme,
    required this.focusNode,
    required this.cursorType,
    this.cursorBlink,
    required this.alwaysShowCursor,
    this.paintExtension,
    this.activeHyperlinkId,
    this.onEditableRect,
    this.composingText,
  });

  final Terminal terminal;

  final TerminalController controller;

  final ViewportOffset offset;

  final EdgeInsets padding;

  final bool autoResize;

  final double backgroundOpacity;

  final TerminalStyle textStyle;

  final TextScaler textScaler;

  final double devicePixelRatio;

  final TerminalTheme theme;

  final FocusNode focusNode;

  final TerminalCursorType cursorType;

  final bool? cursorBlink;

  final bool alwaysShowCursor;

  final TerminalPaintExtension? paintExtension;

  final int? activeHyperlinkId;

  final EditableRectCallback? onEditableRect;

  final String? composingText;

  @override
  RenderTerminal createRenderObject(BuildContext context) {
    return RenderTerminal(
      terminal: terminal,
      controller: controller,
      offset: offset,
      padding: padding,
      autoResize: autoResize,
      backgroundOpacity: backgroundOpacity,
      textStyle: textStyle,
      textScaler: textScaler,
      devicePixelRatio: devicePixelRatio,
      theme: theme,
      focusNode: focusNode,
      cursorType: cursorType,
      cursorBlink: cursorBlink,
      alwaysShowCursor: alwaysShowCursor,
      paintExtension: paintExtension,
      activeHyperlinkId: activeHyperlinkId,
      onEditableRect: onEditableRect,
      composingText: composingText,
    );
  }

  @override
  void updateRenderObject(BuildContext context, RenderTerminal renderObject) {
    renderObject
      ..terminal = terminal
      ..controller = controller
      ..offset = offset
      ..padding = padding
      ..autoResize = autoResize
      ..backgroundOpacity = backgroundOpacity
      ..textStyle = textStyle
      ..textScaler = textScaler
      ..devicePixelRatio = devicePixelRatio
      ..theme = theme
      ..focusNode = focusNode
      ..cursorType = cursorType
      ..cursorBlink = cursorBlink
      ..alwaysShowCursor = alwaysShowCursor
      ..paintExtension = paintExtension
      ..activeHyperlinkId = activeHyperlinkId
      ..onEditableRect = onEditableRect
      ..composingText = composingText;
  }
}
