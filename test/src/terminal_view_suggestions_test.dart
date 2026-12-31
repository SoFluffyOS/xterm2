import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xterm2/xterm.dart';

void main() {
  final phone = TargetPlatformVariant.only(TargetPlatform.android);
  final output = <String>[];
  final view = GlobalKey<TerminalViewState>();
  late Terminal terminal;

  setUp(() {
    output.clear();
    terminal = Terminal(onOutput: output.add);
  });

  Future<void> show(
    WidgetTester tester, {
    bool? suggestions,
    TextInputType keyboardType = TextInputType.text,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: switch (suggestions) {
            null => TerminalView(terminal, key: view, autofocus: true),
            final suggestions => TerminalView(
                terminal,
                key: view,
                autofocus: true,
                deleteDetection: true,
                keyboardType: keyboardType,
                enableSuggestions: suggestions,
              ),
          },
        ),
      ),
    );
    await tester.pump();
  }

  Map<String, dynamic> asked(WidgetTester tester) =>
      tester.testTextInput.setClientArgs!;

  /// The keyboard composes [word], after the two spaces of
  /// [TerminalView.deleteDetection].
  Future<void> compose(WidgetTester tester, String word) async {
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: '  $word',
        selection: TextSelection.collapsed(offset: 2 + word.length),
        composing: TextRange(start: 2, end: 2 + word.length),
      ),
    );
    await tester.pump();
  }

  testWidgets('the keyboard may not suggest unless asked for', (tester) async {
    await show(tester);
    expect(asked(tester)['enableSuggestions'], isFalse);
  }, variant: phone);

  testWidgets('the keyboard may suggest, never correct or learn', (
    tester,
  ) async {
    await show(tester, suggestions: true);
    expect(asked(tester)['enableSuggestions'], isTrue);
    expect(asked(tester)['autocorrect'], isFalse);
    expect(asked(tester)['enableIMEPersonalizedLearning'], isFalse);
  }, variant: phone);

  testWidgets('a word is sent once it is finished', (tester) async {
    await show(tester, suggestions: true);
    for (final word in ['c', 'ch', 'chu', 'chú']) {
      await compose(tester, word);
    }
    expect(output, isEmpty);
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '  chú ',
        selection: TextSelection.collapsed(offset: 6),
      ),
    );
    await tester.pump();
    expect(output.join(), 'chú ');
  }, variant: phone);

  /// The keyboard's text becomes [text] with nothing composing, as newer
  /// versions of Gboard have it.
  Future<void> write(WidgetTester tester, String text) async {
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      ),
    );
    await tester.pump();
  }

  const backspace = '\x7f';

  testWidgets('a word the keyboard changes is changed in the terminal', (
    tester,
  ) async {
    await show(tester, suggestions: true);
    for (final word in ['d', 'de', 'dep', 'dép', 'dép ']) {
      await write(tester, '  $word');
    }
    expect(output, ['d', 'e', 'p', backspace, backspace, 'ép', ' ']);
  }, variant: phone);

  testWidgets('a finished word the keyboard takes up again is sent anew', (
    tester,
  ) async {
    await show(tester, suggestions: true);
    await compose(tester, 'ban');
    await write(tester, '  ban ');
    expect(output.join(), 'ban ');
    output.clear();
    await compose(tester, 'ban');
    expect(output, List.filled(4, backspace));
    output.clear();
    await compose(tester, 'bang');
    await write(tester, '  bang ');
    expect(output, ['bang ']);
  }, variant: phone);

  testWidgets('Backspace goes on past what was typed', (tester) async {
    await show(tester, suggestions: true);
    await write(tester, '  a');
    await write(tester, '  ');
    await write(tester, ' ');
    expect(output, ['a', backspace, backspace]);
    expect(tester.testTextInput.editingState!['text'], '  ');
    await write(tester, ' ');
    expect(output, ['a', backspace, backspace, backspace]);
  }, variant: phone);

  testWidgets('a key from elsewhere starts a new word', (tester) async {
    await show(tester, suggestions: true);
    await write(tester, '  de');
    view.currentState!.commitComposing();
    expect(tester.testTextInput.editingState!['text'], '  ');
    await write(tester, '  s');
    expect(output, ['de', 's']);
  }, variant: phone);

  testWidgets('Enter starts a new word', (tester) async {
    await show(tester, suggestions: true);
    await write(tester, '  ls');
    await tester.testTextInput.receiveAction(TextInputAction.newline);
    await tester.pump();
    expect(output, ['ls', '\r']);
    expect(tester.testTextInput.editingState!['text'], '  ');
  }, variant: phone);

  testWidgets('it changes while the keyboard is open, and sends the word', (
    tester,
  ) async {
    await show(tester, suggestions: false);
    expect(asked(tester)['enableSuggestions'], isFalse);

    await show(tester, suggestions: true);
    expect(asked(tester)['enableSuggestions'], isTrue);
    expect(tester.testTextInput.isVisible, isTrue);

    await compose(tester, 'chú');
    await show(tester, suggestions: false);
    expect(asked(tester)['enableSuggestions'], isFalse);
    expect(tester.testTextInput.isVisible, isTrue);
    expect(output, ['chú']);
  }, variant: phone);

  testWidgets('another kind of keyboard is asked for at once', (tester) async {
    await show(tester, suggestions: false);
    await show(tester, suggestions: false, keyboardType: TextInputType.url);
    expect((asked(tester)['inputType'] as Map)['name'], 'TextInputType.url');
  }, variant: phone);

  testWidgets('commitComposing sends the word before a key', (tester) async {
    await show(tester, suggestions: true);
    view.currentState!.commitComposing();
    expect(output, isEmpty);

    await compose(tester, 'ghi');
    view.currentState!.commitComposing();
    terminal.keyInput(TerminalKey.tab);
    await tester.pump();
    expect(output, ['ghi', '\t']);
    expect(tester.testTextInput.editingState!['text'], '  ');

    view.currentState!.commitComposing();
    expect(output, ['ghi', '\t'], reason: 'it is sent once');
  }, variant: phone);
}
