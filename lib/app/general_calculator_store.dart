part of 'providers.dart';

const generalCalculatorId = 'general_calculator';
const generalCalculatorTitle = '通用计算器';

const _continuationKeys = {'+', '−', '-', '×', '*', '÷', '/', '^', '%'};
const _binaryKeys = {'+', '−', '-', '×', '*', '÷', '/', '^'};

String _joinGeneralTokens(List<String> tokens) => tokens
    .map((token) {
      if (_binaryKeys.contains(token) || token == 'e') return ' $token ';
      return token;
    })
    .join()
    .replaceAll(_repeatedSpaces, ' ')
    .trim();

final _repeatedSpaces = RegExp(' {2,}');
final _decimalTrailingZeros = RegExp(r'\.?0+$');

String formatGeneralCalculatorNumber(double value, {String? exactDecimal}) {
  if (exactDecimal != null) return exactDecimal;
  if (value == 0) return '0';
  final parts = value.toStringAsPrecision(14).split('e');
  final mantissa = parts.first;
  final normalized = mantissa.contains('.')
      ? mantissa.replaceFirst(_decimalTrailingZeros, '')
      : mantissa;
  return parts.length == 1 ? normalized : '${normalized}e${parts.last}';
}

String _displayGeneralValue(ExpressionValue value) =>
    formatGeneralCalculatorNumber(
      value.value,
      exactDecimal: value.exactDecimal,
    );

final class GeneralCalculation {
  const GeneralCalculation(this.ast, this.value, this.referencedAns);

  final ExprNode ast;
  final ExpressionValue value;
  final ExpressionValue? referencedAns;

  String get display => _displayGeneralValue(value);
}

typedef GeneralSessionEntry = ({
  String expression,
  String result,
  List<String> tokens,
  ExpressionValue? referencedAns,
});

final class GeneralCalculatorState {
  const GeneralCalculatorState._({
    this.tokens = const [],
    this.ans,
    this.lastEquation,
    this._inputAns,
    this.calculation,
    this.error,
    this.confirmed = false,
    this.memo = '',
    this.savedRecordId,
    this.writing = false,
    this.sessionHistory = const [],
  });

  final List<String> tokens;
  final ExpressionValue? ans;
  final String? lastEquation;
  final ExpressionValue? _inputAns;
  final GeneralCalculation? calculation;
  final String? error;
  final bool confirmed;
  final String memo;
  final int? savedRecordId;
  final bool writing;
  final List<GeneralSessionEntry> sessionHistory;

  String get expressionText => _joinGeneralTokens(tokens);
  String? get ansDisplay => ans == null ? null : _displayGeneralValue(ans!);

  // A recalled expression may reference a different Ans from the latest
  // result. Keep the live Ans unchanged for the next independent calculation.
  String get answerContext {
    final input = _inputAns;
    if (!confirmed &&
        input != null &&
        !identical(input, ans) &&
        tokens.contains('Ans')) {
      return '本式引用 ${_displayGeneralValue(input)}';
    }
    return lastEquation ?? ansDisplay ?? '—';
  }

  GeneralCalculatorState _withWrite({
    required bool writing,
    int? savedRecordId,
    String? memo,
  }) => GeneralCalculatorState._(
    tokens: tokens,
    ans: ans,
    lastEquation: lastEquation,
    inputAns: _inputAns,
    calculation: calculation,
    error: error,
    confirmed: confirmed,
    memo: memo ?? this.memo,
    savedRecordId: savedRecordId ?? this.savedRecordId,
    writing: writing,
    sessionHistory: sessionHistory,
  );
}

class GeneralCalculatorStore extends Notifier<GeneralCalculatorState> {
  int _revision = 0;

  int get revision => _revision;

  @override
  GeneralCalculatorState build() => const GeneralCalculatorState._();

  void enter(String token) {
    if (state.confirmed) {
      _replace([
        if (_continuationKeys.contains(token)) 'Ans',
        token,
      ], inputAns: state.ans);
    } else {
      _replace([...state.tokens, token], inputAns: state._inputAns);
    }
  }

  void backspace() {
    if (state.tokens.isEmpty) return;
    _replace(
      state.tokens.sublist(0, state.tokens.length - 1),
      inputAns: state._inputAns,
    );
  }

  void clear() => _replace(const [], inputAns: state.ans);

  void reset() {
    _revision++;
    state = GeneralCalculatorState._(sessionHistory: state.sessionHistory);
  }

  void clearSessionHistory() {
    if (state.sessionHistory.isEmpty) return;
    state = GeneralCalculatorState._(
      tokens: state.tokens,
      ans: state.ans,
      lastEquation: state.lastEquation,
      inputAns: state._inputAns,
      calculation: state.calculation,
      error: state.error,
      confirmed: state.confirmed,
      memo: state.memo,
      savedRecordId: state.savedRecordId,
      writing: state.writing,
    );
  }

  void replay(GeneralSessionEntry entry) {
    _replace(entry.tokens, inputAns: entry.referencedAns);
  }

  bool pasteExpression(String raw) {
    final cleaned = raw
        .trim()
        .replaceAll(',', '')
        .replaceAll('，', '')
        .replaceAll('。', '.')
        .replaceAll('（', '(')
        .replaceAll('）', ')')
        .replaceAll('＋', '+')
        .replaceAll('－', '−')
        .replaceAll('×', '×')
        .replaceAll('÷', '÷')
        .replaceAll('*', '×')
        .replaceAll('/', '÷')
        .replaceAll('-', '−');
    if (cleaned.isEmpty) return false;
    try {
      final parsed = tokenizeGeneralExpression(cleaned);
      if (parsed.isEmpty) return false;
      final next = state.confirmed || state.tokens.isEmpty
          ? parsed
          : [...state.tokens, ...parsed];
      _replace(next, inputAns: state.confirmed ? state.ans : state._inputAns);
      return true;
    } on ExpressionException {
      return false;
    }
  }

  void toggleSign() {
    if (state.confirmed) {
      _replace(['−', 'Ans'], inputAns: state.ans);
      return;
    }
    final tokens = [...state.tokens];
    final start = _lastEntryStart(tokens);
    if (start > 0 &&
        const {'−', '-'}.contains(tokens[start - 1]) &&
        (start == 1 ||
            _binaryKeys.contains(tokens[start - 2]) ||
            tokens[start - 2].endsWith('('))) {
      tokens.removeAt(start - 1);
    } else {
      tokens.insert(start, '−');
    }
    _replace(tokens, inputAns: state._inputAns);
  }

  void _replace(
    List<String> tokens, {
    required ExpressionValue? inputAns,
    String memo = '',
    GeneralCalculation? restored,
  }) {
    _revision++;
    final effectiveAns = inputAns ?? state.ans;
    var result = restored;
    if (result == null && tokens.isNotEmpty) {
      try {
        result = _evaluate(tokens, effectiveAns);
      } on ExpressionException {
        // Preview stays quiet until the user explicitly asks for a result.
      }
    }
    state = GeneralCalculatorState._(
      tokens: List.unmodifiable(tokens),
      ans: state.ans,
      lastEquation: state.lastEquation,
      inputAns: effectiveAns,
      calculation: result,
      memo: memo,
      sessionHistory: state.sessionHistory,
    );
  }

  GeneralCalculation _evaluate(List<String> tokens, ExpressionValue? inputAns) {
    final ast = parseGeneralExpression(
      _joinGeneralTokens(tokens),
      autoCloseParens: true,
    );
    return GeneralCalculation(
      ast,
      evaluateExpression(ast, ans: inputAns),
      tokens.any((token) => token.contains('Ans')) ? inputAns : null,
    );
  }

  void confirm() {
    if (state.tokens.isEmpty || state.confirmed) return;
    _revision++;
    try {
      final result =
          state.calculation ?? _evaluate(state.tokens, state._inputAns);
      final entry = (
        expression: state.expressionText,
        result: result.display,
        tokens: state.tokens,
        referencedAns: result.referencedAns,
      );
      final nextHistory = List<GeneralSessionEntry>.unmodifiable(
        [entry, ...state.sessionHistory].take(30),
      );
      state = GeneralCalculatorState._(
        tokens: state.tokens,
        ans: result.value,
        lastEquation: '${state.expressionText} = ${result.display}',
        inputAns: state._inputAns,
        calculation: result,
        confirmed: true,
        memo: state.memo,
        sessionHistory: nextHistory,
      );
    } on ExpressionException catch (error) {
      state = GeneralCalculatorState._(
        tokens: state.tokens,
        ans: state.ans,
        lastEquation: state.lastEquation,
        inputAns: state._inputAns,
        error: error.message,
        memo: state.memo,
        sessionHistory: state.sessionHistory,
      );
    }
  }

  bool restore(CalculationSnapshot snapshot) {
    final metadata = _generalMetadata(snapshot);
    final inputAns = _restoreGeneralAns(metadata?['ansValue'], snapshot);

    bool restoreTokens(List<String> tokens) {
      try {
        final result = _evaluate(tokens, inputAns);
        _replace(
          tokens,
          inputAns: inputAns,
          memo: snapshot.memo ?? '',
          restored: result,
        );
        return true;
      } on ExpressionException {
        return false;
      }
    }

    final savedTokens = metadata?['tokens'];
    if (savedTokens is List<Object?> &&
        savedTokens.isNotEmpty &&
        savedTokens.every((token) => token is String && token.isNotEmpty) &&
        restoreTokens(savedTokens.cast<String>())) {
      return true;
    }
    final raw = snapshot.inputs['expression']?.raw;
    if (raw == null || raw.trim().isEmpty) return false;
    try {
      parseGeneralExpression(raw, autoCloseParens: true);
      return restoreTokens(tokenizeGeneralExpression(raw));
    } on ExpressionException {
      return false;
    }
  }

  Future<bool> save() async {
    final result = state.calculation;
    if (!state.confirmed ||
        result == null ||
        state.writing ||
        state.savedRecordId != null) {
      return false;
    }
    final revision = _revision;
    final ans = result.referencedAns;
    final snapshot = CalculationSnapshot(
      formulaId: generalCalculatorId,
      formulaVersion: '1',
      calculatedAt: DateTime.now(),
      inputs: {
        'expression': (raw: state.expressionText, unit: '', basis: ''),
        if (ans != null)
          'ans': (raw: _displayGeneralValue(ans), unit: '', basis: ''),
      },
      results: {'value': (value: result.value.value, unit: '', basis: '')},
      memo: state.memo,
      metadataJson: jsonEncode({
        'type': generalCalculatorId,
        'tokens': state.tokens,
        'ast': result.ast.toJson(),
        'exactDecimal': result.value.exactDecimal,
        if (ans != null)
          'ansValue': switch (ans.exact) {
            final exact? => {
              'numerator': exact.numerator.toString(),
              'denominator': exact.denominator.toString(),
            },
            null => ans.value,
          },
      }),
    );
    state = state._withWrite(writing: true);
    try {
      final id = await ref.read(recordRepositoryProvider).append(snapshot);
      if (ref.mounted && _revision == revision) {
        state = state._withWrite(writing: false, savedRecordId: id);
      }
      return true;
    } finally {
      if (ref.mounted && _revision == revision && state.writing) {
        state = state._withWrite(writing: false);
      }
    }
  }

  Future<bool> updateMemo(String memo, {required int revision}) async {
    if (_revision != revision || state.writing || state.memo == memo) {
      return false;
    }
    final id = state.savedRecordId;
    if (id == null) {
      state = state._withWrite(writing: false, memo: memo);
      return true;
    }
    state = state._withWrite(writing: true);
    try {
      await ref.read(recordRepositoryProvider).updateMemo(id, memo);
      if (ref.mounted && _revision == revision) {
        state = state._withWrite(writing: false, memo: memo);
      }
      return true;
    } finally {
      if (ref.mounted && _revision == revision && state.writing) {
        state = state._withWrite(writing: false);
      }
    }
  }
}

int _lastEntryStart(List<String> tokens) {
  var start = tokens.length;
  while (start > 0) {
    final last = tokens[start - 1];
    if (_binaryKeys.contains(last) || last.endsWith('(')) break;
    start--;
    if (last != ')') continue;
    var unmatched = 1;
    while (start > 0 && unmatched > 0) {
      final token = tokens[--start];
      if (token == ')') unmatched++;
      if (token.endsWith('(')) unmatched--;
    }
  }
  return start;
}

Map<String, Object?>? _generalMetadata(CalculationSnapshot snapshot) {
  final raw = snapshot.metadataJson;
  if (raw == null) return null;
  try {
    return switch (jsonDecode(raw)) {
      final Map<String, Object?> metadata && {'type': generalCalculatorId} =>
        metadata,
      _ => null,
    };
  } on FormatException {
    return null;
  }
}

String? generalCalculatorExactDecimal(CalculationSnapshot snapshot) {
  final exact = _generalMetadata(snapshot)?['exactDecimal'];
  return exact is String && exact.isNotEmpty ? exact : null;
}

ExpressionValue? _restoreGeneralAns(
  Object? encoded,
  CalculationSnapshot snapshot,
) {
  try {
    if (encoded case final num value when value.isFinite) {
      return ExpressionValue.fromDouble(value.toDouble());
    }
    if (encoded case {
      'numerator': final String numerator,
      'denominator': final String denominator,
    }) {
      return evaluateExpression(
        BinaryNode(
          BinaryOp.div,
          NumberLiteralNode(numerator),
          NumberLiteralNode(denominator),
        ),
      );
    }
  } on ExpressionException {
    // Older or incomplete snapshots can still use the visible Ans value.
  }
  if (snapshot.inputs['ans']?.raw case final raw? when raw.trim().isNotEmpty) {
    try {
      return evaluateExpression(NumberLiteralNode(raw));
    } on ExpressionException {
      return null;
    }
  }
  return null;
}
