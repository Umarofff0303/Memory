import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

class GameStatPill extends StatelessWidget {
  const GameStatPill({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.color = AppTheme.primary,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.outlineVariant),
        ),
        child: Row(
          children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: AppTheme.onSurface,
                    ),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: AppTheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class GameProgressHeader extends StatelessWidget {
  const GameProgressHeader({
    super.key,
    required this.label,
    required this.progress,
    required this.value,
    this.color = AppTheme.primary,
  });

  final String label;
  final double progress;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.onSurface,
                ),
              ),
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: LinearProgressIndicator(
            value: progress.clamp(0.0, 1.0).toDouble(),
            minHeight: 8,
            backgroundColor: AppTheme.surfaceContainer,
            color: color,
          ),
        ),
      ],
    );
  }
}

class GamePromptCard extends StatelessWidget {
  const GamePromptCard({
    super.key,
    required this.prompt,
    this.note,
    this.eyebrow = 'TARJIMASINI TOPING',
  });

  final String prompt;
  final String? note;
  final String eyebrow;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppTheme.primary, Color(0xFF14748B)],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withValues(alpha: 0.18),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.auto_awesome_rounded,
                size: 16,
                color: Color(0xFFBDE9E7),
              ),
              const SizedBox(width: 7),
              Text(
                eyebrow,
                style: const TextStyle(
                  color: Color(0xFFBDE9E7),
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w800,
                  fontSize: 10,
                ),
              ),
            ],
          ),
          if (note != null && note!.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                note!,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Text(
            prompt,
            textAlign: TextAlign.start,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 26,
              height: 1.18,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
        ],
      ),
    );
  }
}

class GameAnswerOption extends StatelessWidget {
  const GameAnswerOption({
    super.key,
    required this.text,
    required this.index,
    required this.onTap,
    this.locked = false,
    this.correct = false,
    this.chosen = false,
  });

  final String text;
  final int index;
  final VoidCallback? onTap;
  final bool locked;
  final bool correct;
  final bool chosen;

  @override
  Widget build(BuildContext context) {
    final isRight = locked && correct;
    final isWrong = locked && chosen && !correct;
    final color = isRight
        ? AppTheme.secondary
        : isWrong
        ? const Color(0xFFB42318)
        : AppTheme.primary;
    final background = isRight
        ? const Color(0xFFE8F3EE)
        : isWrong
        ? const Color(0xFFFEF0EE)
        : Colors.white;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: (isRight || isWrong) ? color : AppTheme.outlineVariant,
          width: (isRight || isWrong) ? 1.6 : 1,
        ),
        boxShadow: [
          if (!locked)
            const BoxShadow(
              color: Color(0x080B424F),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: locked ? null : onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: (isRight || isWrong)
                        ? color.withValues(alpha: 0.12)
                        : AppTheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: locked && (isRight || isWrong)
                      ? Icon(
                          isRight ? Icons.check_rounded : Icons.close_rounded,
                          color: color,
                          size: 19,
                        )
                      : Text(
                          String.fromCharCode(65 + index),
                          style: const TextStyle(
                            color: AppTheme.onSurfaceVariant,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(
                      fontSize: 14.5,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                      color: (isRight || isWrong) ? color : AppTheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  isRight
                      ? Icons.check_circle_rounded
                      : isWrong
                      ? Icons.cancel_rounded
                      : Icons.arrow_forward_ios_rounded,
                  size: isRight || isWrong ? 19 : 14,
                  color: (isRight || isWrong) ? color : AppTheme.outline,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
