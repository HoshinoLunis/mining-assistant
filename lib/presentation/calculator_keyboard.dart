import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// EditableText attaches its focus node to a descendant Focus widget.
/// A page-level hardware handler must leave editing keys to the text field.
bool get isEditingText {
  final context = FocusManager.instance.primaryFocus?.context;
  return context != null &&
      (context.widget is EditableText ||
          context.findAncestorWidgetOfExactType<EditableText>() != null);
}

/// Prefer the character delivered by the active input method. Fall back to
/// logical keys for numpads and events without text. Each consumer decides
/// which symbols and function shortcuts it supports.
bool dispatchCalculatorKey(KeyEvent event, bool Function(String) apply) {
  final key = event.logicalKey;
  final shift = HardwareKeyboard.instance.isShiftPressed;
  final char = event.character;
  if (char != null && char.length == 1) {
    final normalized = switch (char) {
      '。' || '．' => '.',
      '（' => '(',
      '）' => ')',
      '＋' => '+',
      '－' || '−' => '-',
      '×' || '＊' => '*',
      '÷' || '／' => '/',
      '％' => '%',
      _ => char,
    };
    if (apply(normalized)) return true;
  }

  if (shift) {
    final shifted = switch (key) {
      LogicalKeyboardKey.equal => '+',
      LogicalKeyboardKey.digit8 => '*',
      LogicalKeyboardKey.digit6 => '^',
      LogicalKeyboardKey.digit5 => '%',
      LogicalKeyboardKey.digit9 => '(',
      LogicalKeyboardKey.digit0 => ')',
      _ => null,
    };
    if (shifted != null) return apply(shifted);
  }

  // Fallback by LogicalKeyboardKey (covers synthetic events without character).
  final mapped = switch (key) {
    LogicalKeyboardKey.digit0 || LogicalKeyboardKey.numpad0 => '0',
    LogicalKeyboardKey.digit1 || LogicalKeyboardKey.numpad1 => '1',
    LogicalKeyboardKey.digit2 || LogicalKeyboardKey.numpad2 => '2',
    LogicalKeyboardKey.digit3 || LogicalKeyboardKey.numpad3 => '3',
    LogicalKeyboardKey.digit4 || LogicalKeyboardKey.numpad4 => '4',
    LogicalKeyboardKey.digit5 || LogicalKeyboardKey.numpad5 => '5',
    LogicalKeyboardKey.digit6 || LogicalKeyboardKey.numpad6 => '6',
    LogicalKeyboardKey.digit7 || LogicalKeyboardKey.numpad7 => '7',
    LogicalKeyboardKey.digit8 || LogicalKeyboardKey.numpad8 => '8',
    LogicalKeyboardKey.digit9 || LogicalKeyboardKey.numpad9 => '9',
    LogicalKeyboardKey.period || LogicalKeyboardKey.numpadDecimal => '.',
    LogicalKeyboardKey.add || LogicalKeyboardKey.numpadAdd => '+',
    LogicalKeyboardKey.minus || LogicalKeyboardKey.numpadSubtract => '-',
    LogicalKeyboardKey.asterisk || LogicalKeyboardKey.numpadMultiply => '*',
    LogicalKeyboardKey.slash || LogicalKeyboardKey.numpadDivide => '/',
    LogicalKeyboardKey.percent => '%',
    LogicalKeyboardKey.caret => '^',
    LogicalKeyboardKey.parenthesisLeft => '(',
    LogicalKeyboardKey.parenthesisRight => ')',
    LogicalKeyboardKey.equal || LogicalKeyboardKey.numpadEqual => '=',
    LogicalKeyboardKey.keyS when !shift => 's',
    LogicalKeyboardKey.keyC when !shift => 'c',
    LogicalKeyboardKey.keyT when !shift => 't',
    LogicalKeyboardKey.keyR when !shift => 'r',
    LogicalKeyboardKey.keyL when !shift => 'l',
    LogicalKeyboardKey.keyG when !shift => 'g',
    LogicalKeyboardKey.keyX when !shift => 'x',
    LogicalKeyboardKey.keyB when !shift => 'b',
    LogicalKeyboardKey.keyP when !shift => 'p',
    LogicalKeyboardKey.keyE when !shift => 'e',
    LogicalKeyboardKey.keyA when !shift => 'a',
    _ => null,
  };
  if (mapped != null) return apply(mapped);
  return false;
}
