part of 'calculator_page.dart';

final _batchRowPattern = RegExp(
  r'^batch(?:Name|Mass|MainGrade|SubGrade|Selected)(\d+)$',
);

extension _CalculatorBatchBalance on _CalculatorPageState {
  bool get _hasTare => _entry('uniformTare').number.text.trim().isNotEmpty;
  bool get _hasSubComponent => _lab.subComponent.text.trim().isNotEmpty;

  Widget _batchForm(List<Widget> intro, List<Widget> footer) {
    final rows = _lab.products;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 712),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 2),
                    ...intro,
                    ..._batchHeader(),
                  ],
                ),
              ),
              SliverList.builder(
                itemCount: rows.length,
                findChildIndexCallback: (key) {
                  final index = rows.indexOf(
                    (key as ObjectKey).value! as _BalanceProductRow,
                  );
                  return index < 0 ? null : index;
                },
                itemBuilder: (context, index) =>
                    _batchProduct(rows[index], index),
              ),
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _labAddButton('添加产品', () => _lab.addProduct()),
                    const SizedBox(height: 12),
                    ...footer,
                    const SizedBox(height: 28),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _batchHeader() => [
    _batchText('mainComponent', '主元素名称', _lab.mainComponent, hint: '例如 S'),
    const SizedBox(height: 12),
    _batchOption(
      '副/杂质元素名称',
      _hasSubComponent,
      _batchText('subComponent', '副/杂质元素', _lab.subComponent, hint: '例如 Zn'),
      activeSummary: _hasSubComponent
          ? '已设 ${_lab.subComponent.text.trim()}'
          : null,
      clearKey: const ValueKey('clear-optional-subComponent'),
      onClear: () => _edit(() {
        _lab.subComponent.clear();
        for (final row in _lab.products) {
          row.subGrade.reset();
        }
      }),
    ),
    const SizedBox(height: 12),
    _batchOption(
      '统一皮重',
      _entry('uniformTare').hasInput,
      _inputField(_entry('uniformTare')),
      activeSummary: _entrySummary(_entry('uniformTare')),
      clearKey: const ValueKey('clear-optional-uniformTare'),
      onClear: () => _edit(() => _entry('uniformTare').reset()),
    ),
    const SizedBox(height: 12),
  ];

  Widget _batchProduct(_BalanceProductRow row, int index) {
    // Text controllers update their own fields. Only rebuild the card when
    // its labels, units or actions change.
    final configuration = (
      index,
      _lab.products.length == 1,
      _saving,
      _hasTare,
      _lab.mainComponent.text,
      _lab.subComponent.text,
      row.selected,
      row.mass.unit,
      row.mainGrade.unit,
      row.subGrade.unit,
      Theme.of(context),
    );
    final cached = row.card;
    if (cached != null && cached.configuration == configuration) {
      return cached.widget;
    }
    final widget = Padding(
      key: ObjectKey(row),
      padding: const EdgeInsets.only(bottom: 12),
      child: _labCard(
        id: row.id,
        title: '产品 ${index + 1}',
        remove: _lab.products.length == 1
            ? null
            : () => _removeRow(() => _lab.products.remove(row), row.dispose),
        fields: [
          _batchText(
            'batchName${row.id}',
            '产品名称（选填）',
            row.name,
            hint: '例如 粗Ⅰk',
          ),
          CheckboxListTile(
            key: ValueKey('select-batch-product-${row.id}'),
            title: const Text('计入精矿合并'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: row.selected,
            onChanged: _saving
                ? null
                : (selected) => _edit(() => row.selected = selected!),
          ),
          _inputField(
            row.mass,
            label: '产品 ${index + 1} ${_hasTare ? '毛重' : '干质量'}',
          ),
          _inputField(
            row.mainGrade,
            label: _gradeLabel(_lab.mainComponent, '主元素'),
          ),
          if (_hasSubComponent)
            _inputField(
              row.subGrade,
              label: _gradeLabel(_lab.subComponent, '副元素'),
            ),
        ],
      ),
    );
    row.card = (configuration: configuration, widget: widget);
    return widget;
  }

  String _gradeLabel(TextEditingController controller, String fallback) {
    final name = controller.text.trim();
    return '${name.isEmpty ? fallback : name} 品位';
  }

  Widget _batchText(
    String id,
    String label,
    TextEditingController controller, {
    String? hint,
  }) => TextField(
    key: ValueKey('text-$id'),
    controller: controller,
    enabled: !_saving,
    decoration: calculatorFieldDecoration(context, label, hint: hint),
    onChanged: (_) => _edit(),
  );

  Widget _batchOption(
    String label,
    bool expanded,
    Widget input, {
    String? activeSummary,
    VoidCallback? onClear,
    Key? clearKey,
  }) => _OptionalSectionTile(
    key: ValueKey((label, _lab.generation)),
    initiallyExpanded: expanded,
    title: Text('$label（选填）', overflow: TextOverflow.ellipsis),
    activeSummary: activeSummary,
    onClear: onClear,
    clearKey: clearKey,
    enabled: !_saving,
    childrenPadding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
    child: input,
  );

  _Evaluation _calculateBatch(Map<String, RecordedInput> inputs) {
    final main = _lab.mainComponent.text;
    final sub = _lab.subComponent.text;
    if (main.trim().isEmpty) {
      throw const CalculatorInputException('请填写主元素名称。', incomplete: true);
    }
    inputs['mainComponent'] = _textInput(main);
    if (sub.isNotEmpty) inputs['subComponent'] = _textInput(sub);
    final tare = _readOptionalQuantity(inputs, 'uniformTare');
    final products = <BatchTestProduct>[];
    final selected = <int>{};
    for (final (index, row) in _lab.products.indexed) {
      final position = index + 1;
      final name = row.name.text;
      inputs['batchName$position'] = _textInput(name);
      inputs['batchSelected$position'] = _textInput(row.selected ? '是' : '否');
      if (row.selected) selected.add(index);
      products.add((
        name: name,
        mass: row.mass.read(
          inputs,
          id: 'batchMass$position',
          label: '产品 $position ${tare == null ? '干质量' : '毛重'}',
          basisOverride: tare == null ? null : '',
        ),
        mainGrade: row.mainGrade.read(
          inputs,
          id: 'batchMainGrade$position',
          label: '产品 $position ${main.trim()} 品位',
          basisOverride: main.trim(),
        ),
        subGrade: _hasSubComponent
            ? row.subGrade.read(
                inputs,
                id: 'batchSubGrade$position',
                label: '产品 $position ${sub.trim()} 品位',
                basisOverride: sub.trim(),
              )
            : null,
      ));
    }
    return _Evaluation(
      calculateBatchTestBalance(
        mainComponent: main,
        subComponent: sub,
        uniformTare: tare,
        products: products,
        selectedIndices: selected,
      ),
    );
  }

  void _restoreBatch(Map<String, RecordedInput> inputs) {
    _lab.mainComponent.text = inputs['mainComponent']?.raw ?? '';
    _lab.subComponent.text = inputs['subComponent']?.raw ?? '';
    if (inputs['uniformTare'] case final tare?) {
      _restoreEntry(_entry('uniformTare'), tare);
    }
    final indexes = _rowIndexes(inputs, _batchRowPattern);
    if (indexes.isEmpty) {
      _restoreWarnings.add('历史记录缺少产品行，请重新录入。');
      _addInitialRows();
    }
    for (final index in indexes) {
      final rawSelection = inputs['batchSelected$index']?.raw;
      final row = _lab.addProduct(selected: rawSelection == '是');
      if (rawSelection != '是' && rawSelection != '否') {
        _restoreWarnings.add('请核对产品 $index 是否计入精矿合并。');
      }
      row.name.text = inputs['batchName$index']?.raw ?? '';
      _restoreEntry(
        row.mass,
        inputs['batchMass$index'],
        label: '产品 $index ${_hasTare ? '毛重' : '干质量'}',
        basisOverride: _hasTare ? '' : null,
      );
      _restoreEntry(
        row.mainGrade,
        inputs['batchMainGrade$index'],
        label: '产品 $index 主元素品位',
      );
      if (_hasSubComponent) {
        _restoreEntry(
          row.subGrade,
          inputs['batchSubGrade$index'],
          label: '产品 $index 副元素品位',
        );
      }
    }
  }
}
