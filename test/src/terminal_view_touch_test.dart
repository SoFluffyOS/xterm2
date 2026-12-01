import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xterm2/xterm.dart';

void main() {
  Future<({Terminal terminal, TerminalController controller, FocusNode focus})>
      pumpTerminal(
    WidgetTester tester, {
    void Function(LongPressStartDetails, CellOffset)? onLongPressStart,
  }) async {
    final terminal = Terminal()..write('hello world\r\nsecond line');
    final controller = TerminalController();
    final focus = FocusNode();
    addTearDown(focus.dispose);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TerminalView(
          terminal,
          controller: controller,
          focusNode: focus,
          onLongPressStart: onLongPressStart,
        ),
      ),
    ));
    return (terminal: terminal, controller: controller, focus: focus);
  }

  Offset cell(WidgetTester tester, int column, int row) {
    final render = tester
        .state<TerminalViewState>(find.byType(TerminalView))
        .renderTerminal;
    final topLeft = render.getOffset(CellOffset(column, row));
    final size = render.cellSize;
    return render.localToGlobal(
      topLeft + Offset(size.width / 2, size.height / 2),
    );
  }

  testWidgets('a finger brings up the keyboard when it lifts, not before', (
    tester,
  ) async {
    final view = await pumpTerminal(tester);

    final finger = await tester.startGesture(
      cell(tester, 2, 0),
      kind: PointerDeviceKind.touch,
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(view.focus.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);

    await finger.up();
    await tester.pump();

    expect(view.focus.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('a finger that scrolls neither focuses nor clears', (
    tester,
  ) async {
    final view = await pumpTerminal(tester);
    view.controller.setSelection(
      view.terminal.buffer.createAnchor(0, 0),
      view.terminal.buffer.createAnchor(5, 0),
    );

    final finger = await tester.startGesture(
      cell(tester, 2, 0),
      kind: PointerDeviceKind.touch,
    );
    await tester.pump(const Duration(milliseconds: 200));
    await finger.moveBy(const Offset(0, 40));
    await finger.moveBy(const Offset(0, 40));
    await finger.up();
    await tester.pumpAndSettle();

    expect(view.focus.hasFocus, isFalse);
    expect(view.controller.selection, isNotNull);
  });

  testWidgets('a finger tap clears a selection when it lifts', (tester) async {
    final view = await pumpTerminal(tester);
    view.controller.setSelection(
      view.terminal.buffer.createAnchor(0, 0),
      view.terminal.buffer.createAnchor(5, 0),
    );

    final finger = await tester.startGesture(
      cell(tester, 8, 1),
      kind: PointerDeviceKind.touch,
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(view.controller.selection, isNotNull);

    await finger.up();
    await tester.pump();

    expect(view.controller.selection, isNull);
  });

  testWidgets('a double tap selects the word and keeps it', (tester) async {
    final view = await pumpTerminal(tester);

    await tester.tapAt(cell(tester, 8, 0), kind: PointerDeviceKind.touch);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(cell(tester, 8, 0), kind: PointerDeviceKind.touch);
    await tester.pump(const Duration(milliseconds: 400));

    final selection = view.controller.selection;
    expect(selection, isNotNull);
    expect(view.terminal.buffer.getText(selection), 'world');
  });

  testWidgets('a long press goes to onLongPressStart, not to a selection', (
    tester,
  ) async {
    final presses = <CellOffset>[];
    final view = await pumpTerminal(
      tester,
      onLongPressStart: (_, offset) => presses.add(offset),
    );

    await tester.longPressAt(
      cell(tester, 8, 0),
      kind: PointerDeviceKind.touch,
    );
    await tester.pump();

    expect(presses, [const CellOffset(8, 0)]);
    expect(view.controller.selection, isNull);
  });

  testWidgets('without onLongPressStart, a long press selects the word', (
    tester,
  ) async {
    final view = await pumpTerminal(tester);

    await tester.longPressAt(
      cell(tester, 8, 0),
      kind: PointerDeviceKind.touch,
    );
    await tester.pump();

    final selection = view.controller.selection;
    expect(selection, isNotNull);
    expect(view.terminal.buffer.getText(selection), 'world');
  });

  testWidgets('a mouse press still focuses at once', (tester) async {
    final view = await pumpTerminal(tester);

    final mouse = await tester.startGesture(
      cell(tester, 2, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(view.focus.hasFocus, isTrue);
    await mouse.up();
  });
}
