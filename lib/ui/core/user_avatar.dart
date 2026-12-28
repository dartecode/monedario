import 'package:flutter/material.dart';

class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.size,
    this.photoUrl,
    this.displayName,
  });
  final double size;
  final String? photoUrl;
  final String? displayName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final words = (displayName ?? '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .take(2);
    final initials = words
        .map((word) => word.characters.first.toUpperCase())
        .join();
    final fallback = Center(
      child: initials.isEmpty
          ? Icon(
              Icons.person_rounded,
              size: size * 0.5,
              color: theme.colorScheme.primary,
            )
          : Text(
              initials,
              style:
                  (size > 48
                          ? theme.textTheme.headlineLarge
                          : theme.textTheme.labelSmall)
                      ?.copyWith(color: theme.colorScheme.primary),
            ),
    );
    return ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: ColoredBox(
          color: theme.colorScheme.primaryContainer,
          child: photoUrl?.isNotEmpty == true
              ? Image.network(
                  photoUrl!,
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                  errorBuilder: (context, error, stackTrace) => fallback,
                  loadingBuilder: (context, child, progress) =>
                      progress == null ? child : fallback,
                )
              : fallback,
        ),
      ),
    );
  }
}
