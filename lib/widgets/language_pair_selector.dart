import 'package:material_ui/material_ui.dart';

import '../models/language_pair.dart';

/// Compact dropdown chip to switch between the 3 supported language pairs.
class LanguagePairSelector extends StatelessWidget {
  const LanguagePairSelector({
    super.key,
    required this.selectedPair,
    required this.onChanged,
    this.compact = false,
  });

  final LanguagePair selectedPair;
  final ValueChanged<LanguagePair> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 12,
        vertical: compact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.25),
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<LanguagePair>(
          value: selectedPair,
          isDense: true,
          borderRadius: BorderRadius.circular(14),
          icon: Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 18,
            color: theme.colorScheme.primary,
          ),
          style: TextStyle(
            color: theme.colorScheme.primary,
            fontWeight: FontWeight.w600,
            fontSize: compact ? 12.5 : 13.5,
          ),
          items: LanguagePair.values
              .map(
                (pair) => DropdownMenuItem<LanguagePair>(
                  value: pair,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.translate_rounded, size: 15),
                      const SizedBox(width: 6),
                      Text(pair.displayLabel),
                    ],
                  ),
                ),
              )
              .toList(),
          onChanged: (value) {
            if (value != null) onChanged(value);
          },
        ),
      ),
    );
  }
}
