part of 'calculator_page.dart';

class _OptionalSectionTile extends StatefulWidget {
  const _OptionalSectionTile({
    super.key,
    this.controller,
    this.initiallyExpanded = false,
    required this.title,
    this.activeSummary,
    this.onClear,
    this.clearKey,
    this.enabled = true,
    this.onExpansionChanged,
    this.childrenPadding = const EdgeInsets.fromLTRB(14, 6, 14, 14),
    required this.child,
  });

  final ExpansibleController? controller;
  final bool initiallyExpanded;
  final Widget title;
  final String? activeSummary;
  final VoidCallback? onClear;
  final Key? clearKey;
  final bool enabled;
  final ValueChanged<bool>? onExpansionChanged;
  final EdgeInsetsGeometry childrenPadding;
  final Widget child;

  @override
  State<_OptionalSectionTile> createState() => _OptionalSectionTileState();
}

class _OptionalSectionTileState extends State<_OptionalSectionTile> {
  late bool _expanded =
      widget.controller?.isExpanded ?? widget.initiallyExpanded;

  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant _OptionalSectionTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onControllerChanged);
      widget.controller?.addListener(_onControllerChanged);
      _expanded = widget.controller?.isExpanded ?? widget.initiallyExpanded;
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    final next = widget.controller?.isExpanded ?? _expanded;
    if (next == _expanded || !mounted) return;
    setState(() => _expanded = next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final showBadge = !_expanded && widget.activeSummary != null;
    return MiningSurface(
      child: ExpansionTile(
        controller: widget.controller,
        initiallyExpanded: widget.initiallyExpanded,
        onExpansionChanged: (expanded) {
          setState(() => _expanded = expanded);
          widget.onExpansionChanged?.call(expanded);
        },
        shape: const Border(),
        collapsedShape: const Border(),
        title: Row(
          children: [
            Flexible(child: widget.title),
            if (showBadge) ...[
              const SizedBox(width: 8),
              Container(
                constraints: const BoxConstraints(maxWidth: 165),
                padding: const EdgeInsets.fromLTRB(8, 2, 4, 2),
                decoration: BoxDecoration(
                  color: colors.tertiaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        widget.activeSummary!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onTertiaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (widget.onClear != null) ...[
                      const SizedBox(width: 2),
                      Tooltip(
                        message: '清除已设值',
                        child: InkWell(
                          key: widget.clearKey,
                          borderRadius: BorderRadius.circular(999),
                          onTap: widget.enabled ? widget.onClear : null,
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(
                              Icons.close_rounded,
                              size: 14,
                              color: colors.onTertiaryContainer,
                            ),
                          ),
                        ),
                      ),
                    ] else
                      const SizedBox(width: 4),
                  ],
                ),
              ),
            ],
          ],
        ),
        tilePadding: const EdgeInsets.symmetric(horizontal: 14),
        childrenPadding: widget.childrenPadding,
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [widget.child],
      ),
    );
  }
}
