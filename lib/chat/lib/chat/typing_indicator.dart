
import 'package:flutter/material.dart';

class TypingIndicator extends StatefulWidget {
  final String name;

  const TypingIndicator({
    super.key,
    this.name = 'Typing',
  });

  @override
  State<TypingIndicator> createState() =>
      _TypingIndicatorState();
}

class _TypingIndicatorState extends State<TypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController controller;

  @override
  void initState() {
    super.initState();

    controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark =
        Theme.of(context).brightness == Brightness.dark;

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(
          left: 10,
          top: 5,
          bottom: 8,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: 13,
          vertical: 9,
        ),
        decoration: BoxDecoration(
          color: dark
              ? const Color(0xFF202C33)
              : Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: controller,
              builder: (context, child) {
                return Row(
                  children: List.generate(3, (index) {
                    final phase =
                        (controller.value * 3 - index)
                            .clamp(0.0, 1.0);

                    final opacity =
                        0.35 + (phase * 0.65);

                    return Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsets.symmetric(
                        horizontal: 2,
                      ),
                      decoration: BoxDecoration(
                        color: (dark
                                ? Colors.white
                                : Colors.black54)
                            .withValues(alpha: opacity),
                        shape: BoxShape.circle,
                      ),
                    );
                  }),
                );
              },
            ),
            const SizedBox(width: 7),
            Text(
              '${widget.name}...',
              style: TextStyle(
                fontSize: 12,
                color: dark
                    ? Colors.white70
                    : Colors.black54,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
