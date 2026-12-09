import 'package:flutter/material.dart';

/// One choice of an option sheet.
class SheetOption<T> {
  const SheetOption({
    required this.value,
    required this.icon,
    required this.label,
    required this.description,
  });

  final T value;
  final IconData icon;
  final String label;
  final String description;
}

/// A bottom sheet to pick one of a few options, each shown as a tonal card
/// with an icon, a label and what it does. Returns the chosen value, or null
/// when dismissed.
Future<T?> showOptionSheet<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  required List<SheetOption<T>> options,
  required T selected,
}) {
  return showModalBottomSheet<T>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => SheetBody(
      title: title,
      subtitle: subtitle,
      children: [
        for (final option in options)
          OptionCard(
            icon: option.icon,
            label: option.label,
            description: option.description,
            selected: option.value == selected,
            onTap: () => Navigator.of(sheetContext).pop(option.value),
          ),
      ],
    ),
  );
}

/// The layout shared by the app's bottom sheets: a title, an optional line
/// of explanation, then the content.
class SheetBody extends StatelessWidget {
  const SheetBody({
    super.key,
    required this.title,
    this.subtitle,
    required this.children,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(title: title, subtitle: subtitle),
          ...children,
        ],
      ),
    );
  }
}

class SheetHeader extends StatelessWidget {
  const SheetHeader({super.key, required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtitle = this.subtitle;

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleLarge),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A small section title inside a sheet.
class SheetSectionTitle extends StatelessWidget {
  const SheetSectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Text(
        text,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

/// A tonal card: highlighted when [selected], with a check unless another
/// [trailing] is given.
class OptionCard extends StatelessWidget {
  const OptionCard({
    super.key,
    required this.icon,
    required this.label,
    this.description,
    this.selected = false,
    this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final String? description;
  final bool selected;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final description = this.description;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? colors.secondaryContainer : colors.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          onTap: onTap,
          selected: selected,
          selectedColor: colors.onSecondaryContainer,
          leading: Icon(icon),
          title: Text(label),
          subtitle: description == null ? null : Text(description),
          trailing:
              trailing ?? (selected ? const Icon(Icons.check_circle) : null),
        ),
      ),
    );
  }
}

/// A panel that slides in from the right edge, for content that sits beside
/// the screen it was opened from (the people of a room). Closes on a tap
/// outside, a swipe back or its close button.
Future<void> showSideSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  required Widget Function(BuildContext context) builder,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierLabel: title,
    barrierDismissible: true,
    barrierColor: Theme.of(context).colorScheme.scrim.withValues(alpha: 0.32),
    transitionDuration: const Duration(milliseconds: 250),
    pageBuilder: (sheetContext, _, _) {
      final colors = Theme.of(sheetContext).colorScheme;
      final width = MediaQuery.sizeOf(sheetContext).width;

      return Align(
        alignment: Alignment.centerRight,
        child: Material(
          color: colors.surfaceContainerLow,
          elevation: 1,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.horizontal(left: Radius.circular(28)),
          ),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: width < 480 ? width * 0.88 : 400,
            height: double.infinity,
            child: SafeArea(
              left: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: SheetHeader(
                              title: title,
                              subtitle: subtitle,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.of(sheetContext).pop(),
                        ),
                      ],
                    ),
                  ),
                  Expanded(child: builder(sheetContext)),
                ],
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (_, animation, _, child) => SlideTransition(
      position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(
        CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        ),
      ),
      child: child,
    ),
  );
}

/// The round initial of a user.
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.name, this.highlighted = false});

  final String name;

  /// Uses the tertiary colours (the owner of a room...).
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final initial = name.trim().isEmpty
        ? '?'
        : name.trim().characters.first.toUpperCase();

    return CircleAvatar(
      backgroundColor: highlighted
          ? colors.tertiaryContainer
          : colors.primaryContainer,
      foregroundColor: highlighted
          ? colors.onTertiaryContainer
          : colors.onPrimaryContainer,
      child: Text(initial),
    );
  }
}

/// The rounded, filled look of the text fields of the sheets.
InputDecoration sheetFieldDecoration(
  BuildContext context, {
  required String label,
  required IconData icon,
  String? hint,
  Widget? suffix,
}) {
  final colors = Theme.of(context).colorScheme;
  return InputDecoration(
    labelText: label,
    hintText: hint,
    prefixIcon: Icon(icon),
    suffixIcon: suffix,
    filled: true,
    fillColor: colors.surfaceContainerHighest,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide.none,
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: colors.primary, width: 2),
    ),
  );
}
