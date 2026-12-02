import 'package:material_ui/material_ui.dart';

import '../../core/crypto/password_strength.dart';
import '../../core/l10n/app_strings.dart';

class PasswordStrengthMeter extends StatelessWidget {
  final String password;
  final AppStrings strings;

  const PasswordStrengthMeter({
    super.key,
    required this.password,
    required this.strings,
  });

  Color _colorForLevel(PasswordStrengthLevel level, ColorScheme scheme) {
    return switch (level) {
      PasswordStrengthLevel.weak => scheme.error,
      PasswordStrengthLevel.fair => Colors.orange.shade700,
      PasswordStrengthLevel.strong => Colors.teal.shade600,
      PasswordStrengthLevel.veryStrong => Colors.green.shade700,
    };
  }

  @override
  Widget build(BuildContext context) {
    final result = PasswordStrengthEvaluator.evaluate(password);
    final scheme = Theme.of(context).colorScheme;
    final color = _colorForLevel(result.level, scheme);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: password.isEmpty ? 0 : result.level.progress,
                  minHeight: 7,
                  backgroundColor: scheme.surfaceContainerHighest,
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              password.isEmpty
                  ? strings.strengthEmpty
                  : strings.strengthLabel(result.level.name, result.score),
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: password.isEmpty ? scheme.onSurfaceVariant : color,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ],
        ),
        if (password.isNotEmpty &&
            result.suggestions.isNotEmpty &&
            strings.localeCode.startsWith('zh')) ...[
          const SizedBox(height: 4),
          Text(
            strings.suggestionPrefix(result.suggestions.take(2).join('；')),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
          ),
        ],
      ],
    );
  }
}
