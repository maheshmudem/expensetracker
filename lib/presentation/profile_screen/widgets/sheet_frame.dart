import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:flutter/material.dart';

/// The rounded container every bottom sheet of the settings screens uses:
/// drag handle, title, then [children]. Scrolls when the keyboard or a long
/// form leaves too little room.
class SheetFrame extends StatelessWidget {
  /// Creates the frame.
  const SheetFrame({required this.title, required this.children, super.key});

  /// Heading of the sheet.
  final String title;

  /// Content below the heading.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final media = MediaQuery.of(context);
    return Container(
      constraints: BoxConstraints(
        maxHeight: media.size.height - media.padding.top - 24,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 16, 24, media.viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              style: AppFonts.ibmPlexSans(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 20),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Full-width green button at the bottom of a sheet; shows a spinner while
/// [busy].
class SheetPrimaryButton extends StatelessWidget {
  /// Creates the button.
  const SheetPrimaryButton({
    required this.label,
    required this.onPressed,
    this.busy = false,
    super.key,
  });

  /// Button text.
  final String label;

  /// Called on tap; ignored while [busy].
  final VoidCallback onPressed;

  /// Whether the action is running.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: busy ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: colors.brandStrong,
          foregroundColor: colors.onBrand,
          elevation: 0,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: busy
            ? SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: colors.onBrand,
                ),
              )
            : Text(
                label,
                style: AppFonts.ibmPlexSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
      ),
    );
  }
}

/// Danger error line inside a sheet; takes no space when [message] is `null`.
class SheetError extends StatelessWidget {
  /// Creates the error line.
  const SheetError(this.message, {super.key});

  /// Text to show, or `null` for nothing.
  final String? message;

  @override
  Widget build(BuildContext context) {
    final text = message;
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Text(
        text,
        style: AppFonts.ibmPlexSans(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: context.colors.danger,
        ),
      ),
    );
  }
}

/// Small section caption inside a sheet ("Icon", "Colour", "Type").
class SheetLabel extends StatelessWidget {
  /// Creates the caption.
  const SheetLabel(this.text, {super.key});

  /// Caption text.
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: AppFonts.ibmPlexSans(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: context.colors.textSecondary,
        ),
      ),
    );
  }
}

/// Shows [message] in a [SnackBar], replacing the current one.
void showSnack(ScaffoldMessengerState messenger, String message) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
