part of 'expression.dart';

final class CustomFormulaVariable {
  const CustomFormulaVariable({
    required this.varId,
    required this.label,
    this.unit = '',
    this.defaultValue = '',
  });

  factory CustomFormulaVariable.fromJson(Object? json) => switch (json) {
    final Map<Object?, Object?> fields &&
            {
              'varId': final String id,
              'label': final String label,
              'unit': final String unit,
            }
        when !fields.containsKey('defaultValue') ||
            fields['defaultValue'] is String =>
      CustomFormulaVariable(
        varId: id,
        label: label,
        unit: unit,
        defaultValue: fields['defaultValue'] as String? ?? '',
      ),
    _ => throw const FormatException('公式变量的字段无效。'),
  };

  final String varId;
  final String label;
  final String unit;
  final String defaultValue;

  Map<String, Object?> toJson() => {
    'varId': varId,
    'label': label,
    'unit': unit,
    'defaultValue': defaultValue,
  };
}

final class CustomFormulaSpec {
  CustomFormulaSpec({
    required this.id,
    required this.name,
    this.description = '',
    required this.ast,
    List<CustomFormulaVariable> variables = const [],
    required this.resultLabel,
    this.resultUnit = '',
    this.defaultDecimalPlaces = 3,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) : variables = List.unmodifiable(variables),
       createdAt = createdAt.toUtc(),
       updatedAt = updatedAt.toUtc();

  factory CustomFormulaSpec.fromJson(Object? json) {
    if (json case {
      'id': final String id,
      'name': final String name,
      'description': final String description,
      'ast': final ast,
      'variables': final List<Object?> variables,
      'resultLabel': final String resultLabel,
      'resultUnit': final String resultUnit,
      'defaultDecimalPlaces': final int places,
      'createdAt': final String createdAt,
      'updatedAt': final String updatedAt,
    }) {
      if (variables.length > 12) {
        throw const FormatException('每条公式最多定义 12 个变量。');
      }
      return CustomFormulaSpec(
        id: id,
        name: name,
        description: description,
        ast: ExprNode.fromJson(ast),
        variables: variables.map(CustomFormulaVariable.fromJson).toList(),
        resultLabel: resultLabel,
        resultUnit: resultUnit,
        defaultDecimalPlaces: places,
        createdAt: _utcDate(createdAt),
        updatedAt: _utcDate(updatedAt),
      )..validate();
    }
    throw const FormatException('自定义公式字段无效。');
  }

  final String id;
  final String name;
  final String description;
  final ExprNode ast;
  final List<CustomFormulaVariable> variables;
  final String resultLabel;
  final String resultUnit;
  final int defaultDecimalPlaces;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Validates a formula before storage, export or evaluation.
  void validate() => validateExpression(ast, variableIds: _validateFields());

  Set<String> _validateFields() {
    if (id.trim().isEmpty ||
        name.trim().isEmpty ||
        resultLabel.trim().isEmpty) {
      throw const FormatException('公式标识、名称和结果名称不能为空。');
    }
    if (defaultDecimalPlaces < 0 || defaultDecimalPlaces > 6) {
      throw const FormatException('默认小数位数必须是 0 到 6 的整数。');
    }
    if (variables.length > 12) {
      throw const FormatException('每条公式最多定义 12 个变量。');
    }
    final ids = <String>{};
    for (final variable in variables) {
      if (variable.varId.trim().isEmpty || !ids.add(variable.varId)) {
        throw const FormatException('变量标识不能为空或重复。');
      }
      if (variable.label.trim().isEmpty) {
        throw const FormatException('变量显示名不能为空。');
      }
      if (variable.defaultValue.trim().isNotEmpty) {
        _decimalMatch(variable.defaultValue);
      }
    }
    return ids;
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'ast': ast.toJson(),
    'variables': variables.map((variable) => variable.toJson()).toList(),
    'resultLabel': resultLabel,
    'resultUnit': resultUnit,
    'defaultDecimalPlaces': defaultDecimalPlaces,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };
}

final class CustomFormulaResult {
  CustomFormulaResult._(
    this.result,
    this.resultLabel,
    this.resultUnit,
    List<String> steps,
    List<({double value, String unit})> stepQuantities,
  ) : steps = List.unmodifiable(steps),
      stepQuantities = List.unmodifiable(stepQuantities);

  final ExpressionValue result;
  final String resultLabel;
  final String resultUnit;
  final List<String> steps;
  final List<({double value, String unit})> stepQuantities;

  double get value => result.value;
  String? get exactDecimal => result.exactDecimal;
}

/// Variable and result units are display labels; inputs use raw decimal values.
CustomFormulaResult evaluateCustomFormula(
  CustomFormulaSpec formula, {
  required Map<String, String> variables,
}) {
  final ids = formula._validateFields();
  final labels = {
    for (final variable in formula.variables)
      variable.varId: variable.label.isEmpty ? variable.varId : variable.label,
  };
  String substitute(ExprNode node) =>
      _display(node, (id) => '(${variables[id]!.trim()})');
  final intermediateSteps = <String>[];
  final quantities = <({double value, String unit})>[];
  final result = _evaluateExpression(
    formula.ast,
    variables,
    null,
    declaredVariables: ids,
    onIntermediate: (node, result) {
      final double value;
      try {
        value = result.value;
      } on ExpressionException {
        // Exact intermediates may lie outside double range and cancel later.
        return;
      }
      quantities.add((value: value, unit: ''));
      intermediateSteps.add(_equation(substitute(node), result, ''));
    },
  );
  return CustomFormulaResult._(
    result,
    formula.resultLabel,
    formula.resultUnit,
    [
      '公式：${formula.resultLabel} = ${_display(formula.ast, (id) => labels[id]!)}。',
      '代入：${substitute(formula.ast)}。',
      ...intermediateSteps,
      _equation(formula.resultLabel, result, formula.resultUnit),
    ],
    [...quantities, (value: result.value, unit: formula.resultUnit)],
  );
}

String _equation(String left, ExpressionValue result, String unit) {
  final exact = result.exactDecimal;
  final relation = exact == null ? '≈' : '=';
  final suffix = unit.isEmpty ? '' : ' $unit';
  return '$left $relation ${exact ?? result.value}$suffix。';
}

// Render explicit parentheses so a substituted negative value or nested
// operator cannot change the interpretation of the original tree.
String _display(ExprNode node, String Function(String) variable) {
  String render(ExprNode child) => _display(child, variable);
  return switch (node) {
    NumberLiteralNode(:final raw) =>
      raw.trim().startsWith('-') ? '(${raw.trim()})' : raw.trim(),
    VariableRefNode(:final varId) => variable(varId),
    ConstantNode(:final constant) => constant.label,
    UnaryNode(op: UnaryOp.negate, :final operand) => '−(${render(operand)})',
    UnaryNode(op: UnaryOp.percent, :final operand) => '(${render(operand)})%',
    BinaryNode(:final op, :final left, :final right) =>
      '(${render(left)} ${op.label} ${render(right)})',
    GroupNode(:final inner) => '(${render(inner)})',
    FunctionCallNode(:final fn, :final args) =>
      '${fn.label}(${args.map(render).join(', ')})',
    PlaceholderNode() => '□',
  };
}

typedef CustomFormulaBundle = ({
  DateTime exportedAt,
  String appVersion,
  List<CustomFormulaSpec> formulas,
});

/// UTF-8 JSON interchange for .miningformula files.
abstract final class CustomFormulaCodec {
  static const schema = 'mining_assistant.custom_formula';
  static const schemaVersion = 1;
  static const _maxFileBytes = 16 * 1024 * 1024;

  static List<int> encode(
    List<CustomFormulaSpec> formulas, {
    required String appVersion,
    required DateTime exportedAt,
  }) {
    _checkHeader(appVersion, formulas.length);
    for (final formula in formulas) {
      formula.validate();
    }
    final bytes = utf8.encode(
      jsonEncode({
        'schema': schema,
        'schemaVersion': schemaVersion,
        'exportedAt': exportedAt.toUtc().toIso8601String(),
        'appVersion': appVersion,
        'formulas': formulas.map((formula) => formula.toJson()).toList(),
      }),
    );
    _checkFileSize(bytes.length);
    return bytes;
  }

  static CustomFormulaBundle decode(List<int> bytes) {
    _checkFileSize(bytes.length);
    final Object? decoded;
    try {
      final source = utf8.decode(bytes);
      _checkJsonDepth(source);
      decoded = jsonDecode(source);
    } on FormatException {
      throw const FormatException('公式文件必须是有效的 UTF-8 JSON，且嵌套层级不能过深。');
    }
    if (decoded
        case {
          'schema': schema,
          'schemaVersion': final int version,
          'exportedAt': final String exportedAt,
          'appVersion': final String appVersion,
          'formulas': final List<Object?> formulas,
        }
        when version == schemaVersion) {
      _checkHeader(appVersion, formulas.length);
      return (
        exportedAt: _utcDate(exportedAt),
        appVersion: appVersion,
        formulas: List.unmodifiable(formulas.map(CustomFormulaSpec.fromJson)),
      );
    }
    throw const FormatException('公式文件格式或协议版本不受支持。');
  }

  static void _checkHeader(String appVersion, int count) {
    if (appVersion.trim().isEmpty) throw const FormatException('应用版本不能为空。');
    if (count < 1 || count > 100) {
      throw const FormatException('每个公式文件须包含 1 到 100 条公式。');
    }
  }

  static void _checkFileSize(int length) {
    if (length > _maxFileBytes) throw const FormatException('公式文件不能超过 16 MiB。');
  }

  // Guard the JSON parser itself before applying the stricter AST budget.
  // Function nodes add a JSON array level as well as an object level.
  static void _checkJsonDepth(String source) {
    var depth = 0;
    var inString = false;
    var escaped = false;
    for (var i = 0; i < source.length; i++) {
      final code = source.codeUnitAt(i);
      if (inString) {
        if (escaped) {
          escaped = false;
        } else if (code == 0x5c) {
          escaped = true;
        } else if (code == 0x22) {
          inString = false;
        }
      } else if (code == 0x22) {
        inString = true;
      } else if (code == 0x5b || code == 0x7b) {
        if (++depth > 80) throw const FormatException();
      } else if (code == 0x5d || code == 0x7d) {
        if (--depth < 0) throw const FormatException();
      }
    }
  }
}

final _utcDatePattern = RegExp(
  r'^([+-]?\d{4,6})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.\d+)?(?:Z|\+00:00)$',
);

DateTime _utcDate(String raw) {
  final parts = _utcDatePattern.firstMatch(raw);
  final date = parts == null ? null : DateTime.tryParse(raw);
  if (date == null ||
      !date.isUtc ||
      date.year != int.parse(parts![1]!) ||
      date.month != int.parse(parts[2]!) ||
      date.day != int.parse(parts[3]!) ||
      date.hour != int.parse(parts[4]!) ||
      date.minute != int.parse(parts[5]!) ||
      date.second != int.parse(parts[6]!)) {
    throw const FormatException('公式日期必须使用 ISO-8601 UTC 时间。');
  }
  return date;
}
