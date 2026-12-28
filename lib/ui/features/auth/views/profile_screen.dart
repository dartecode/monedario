import 'package:flutter/material.dart';

import 'package:monedario/domain/models/access_policy.dart';
import 'package:monedario/ui/core/finance_widgets.dart';
import 'package:monedario/ui/core/user_avatar.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    required this.role,
    required this.onSignOut,
    this.displayName,
    this.email,
    this.photoUrl,
    this.sessionError,
  });

  final UserRole role;
  final VoidCallback? onSignOut;
  final String? displayName;
  final String? email;
  final String? photoUrl;
  final String? sessionError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 48),
          children: [
            const PageHeading(
              title: 'Tu espacio',
              subtitle: 'Las finanzas del hogar, juntos.',
            ),
            const SizedBox(height: 24),
            Card.filled(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Semantics(
                      container: true,
                      excludeSemantics: true,
                      image: true,
                      label: 'Foto de perfil',
                      child: UserAvatar(
                        size: 96,
                        photoUrl: photoUrl,
                        displayName: displayName,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      displayName?.trim().isNotEmpty == true
                          ? displayName!
                          : 'Mi perfil',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (email != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        email!,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Chip(
                      avatar: Icon(
                        Icons.verified_user_outlined,
                        size: 20,
                        color: theme.colorScheme.primary,
                      ),
                      label: Text(role.label),
                      side: BorderSide.none,
                      backgroundColor: theme.colorScheme.primaryContainer,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: onSignOut,
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Cerrar sesión'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 56),
                foregroundColor: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (sessionError != null) ...[
              const SizedBox(height: 16),
              Text(
                sessionError!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
