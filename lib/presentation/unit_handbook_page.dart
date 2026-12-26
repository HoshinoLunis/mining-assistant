import 'package:material_ui/material_ui.dart';
import 'package:mining_core/mining_core.dart';

import 'calculator_guides.dart';
import 'mining_widgets.dart';
import 'tool_directory.dart';
import 'tool_favorite_button.dart';

class UnitHandbookPage extends StatelessWidget {
  const UnitHandbookPage({super.key});

  @override
  Widget build(BuildContext context) {
    final example = calculatorGuides[unitHandbookTool.id]!;
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(unitHandbookTool.title),
        actions: const [
          ToolFavoriteButton(
            key: ValueKey('handbook-favorite'),
            identifier: 'unit_handbook',
            title: '单位手册',
          ),
          SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            const MiningHeading('物理量与单位'),
            const SizedBox(height: 4),
            Text(
              '${QuantityKind.values.length} 类物理量 · ${MiningUnit.values.length} 个单位',
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            MiningSurface(
              color: colors.tertiaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '算例／用法',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: colors.onTertiaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      example.inputs,
                      style: TextStyle(color: colors.onTertiaryContainer),
                    ),
                    Text(
                      example.result,
                      style: TextStyle(
                        color: colors.onTertiaryContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            MiningToolList(
              children: [
                for (final kind in QuantityKind.values)
                  ListTile(
                    key: ValueKey('handbook-${kind.name}'),
                    title: Text(kind.label),
                    subtitle: Text(
                      [
                        for (final unit in MiningUnit.values.where(
                          (unit) => unit.kind == kind,
                        ))
                          unit == MiningUnit.gradeGramsPerTonne
                              ? '${unit.symbol}（仅品位）'
                              : unit.symbol,
                      ].join('  ·  '),
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _showDefinition(context, kind),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

void _showDefinition(BuildContext context, QuantityKind kind) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MiningHeading(kind.label, section: true),
            const SizedBox(height: 12),
            Text(kind.definition),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('关闭'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
