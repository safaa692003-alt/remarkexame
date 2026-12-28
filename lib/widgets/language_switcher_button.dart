import 'package:flutter/material.dart';
import '../services/locale_service.dart';

/// Prominent AR | EN pill toggle designed for the top navigation bar / AppBar.
class LanguageSwitcherButton extends StatelessWidget {
  final bool compact;

  const LanguageSwitcherButton({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Locale>(
      valueListenable: LocaleService.instance.notifier,
      builder: (context, locale, _) {
        final isEn = locale.languageCode == 'en';
        return Directionality(
          textDirection: TextDirection.ltr,
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: const Color(0xFF1D4ED8).withValues(alpha: 0.35),
                width: 1.2,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!compact) ...[
                  const Padding(
                    padding: EdgeInsets.only(left: 8, right: 4),
                    child: Icon(
                      Icons.language_rounded,
                      size: 16,
                      color: Color(0xFF1D4ED8),
                    ),
                  ),
                ],
                _Segment(
                  label: 'عربي',
                  selected: !isEn,
                  compact: compact,
                  onTap: () => LocaleService.instance.setLanguageCode('ar'),
                ),
                const SizedBox(width: 2),
                _Segment(
                  label: 'EN',
                  selected: isEn,
                  compact: compact,
                  onTap: () => LocaleService.instance.setLanguageCode('en'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Segment extends StatelessWidget {
  final String label;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  const _Segment({
    required this.label,
    required this.selected,
    required this.compact,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 7 : 10,
          vertical: compact ? 4 : 5,
        ),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF1D4ED8) : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: compact ? 11 : 12,
            fontWeight: FontWeight.bold,
            color: selected ? Colors.white : const Color(0xFF1E3A8A),
          ),
        ),
      ),
    );
  }
}
