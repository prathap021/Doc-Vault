import 'package:flutter/material.dart';

import '../../../../core/constants/app_strings.dart';

/// Prompts the user to enter a password for a protected document.
///
/// Returns the non-empty password string on submit, or `null` if cancelled.
Future<String?> showDocumentPasswordDialog(
  BuildContext context, {
  required String fileName,
  bool isRetry = false,
}) {
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => _DocumentPasswordDialog(
      fileName: fileName,
      isRetry: isRetry,
    ),
  );
}

class _DocumentPasswordDialog extends StatefulWidget {
  const _DocumentPasswordDialog({
    required this.fileName,
    required this.isRetry,
  });

  final String fileName;
  final bool isRetry;

  @override
  State<_DocumentPasswordDialog> createState() =>
      _DocumentPasswordDialogState();
}

class _DocumentPasswordDialogState extends State<_DocumentPasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _controller = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState?.validate() ?? false) {
      Navigator.of(context).pop(_controller.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      icon: Icon(
        Icons.lock_outline_rounded,
        size: 32,
        color: theme.colorScheme.primary,
      ),
      title: const Text(AppStrings.passwordRequiredTitle),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppStrings.enterPasswordPrompt(widget.fileName),
              style: theme.textTheme.bodyMedium,
            ),
            if (widget.isRetry) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 18,
                      color: theme.colorScheme.onErrorContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        AppStrings.incorrectPasswordMessage,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onErrorContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            TextFormField(
              controller: _controller,
              autofocus: true,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: AppStrings.passwordFieldLabel,
                hintText: AppStrings.passwordFieldHint,
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: _obscurePassword
                      ? AppStrings.showPasswordTooltip
                      : AppStrings.hidePasswordTooltip,
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () {
                    setState(() => _obscurePassword = !_obscurePassword);
                  },
                ),
              ),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return AppStrings.emptyPasswordMessage;
                }
                return null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(AppStrings.cancelAction),
        ),
        FilledButton.icon(
          onPressed: _submit,
          icon: const Icon(Icons.lock_open_rounded, size: 18),
          label: const Text(AppStrings.unlockDocumentAction),
        ),
      ],
    );
  }
}

/// Placeholder / gate view shown when a document is password-protected or while
/// decryption is in progress.
class LockedDocumentView extends StatelessWidget {
  const LockedDocumentView({
    super.key,
    required this.fileName,
    this.isUnlocking = false,
    this.hasIncorrectAttempt = false,
    this.message,
    this.onEnterPassword,
    this.onOpenExternally,
  });

  final String fileName;
  final bool isUnlocking;
  final bool hasIncorrectAttempt;
  final String? message;
  final VoidCallback? onEnterPassword;
  final VoidCallback? onOpenExternally;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isUnlocking
                        ? Icons.enhanced_encryption_outlined
                        : Icons.lock_outline_rounded,
                    size: 52,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    AppStrings.documentLockedTitle,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    fileName,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 10),
                  if (isUnlocking) ...[
                    const CircularProgressIndicator(),
                    const SizedBox(height: 12),
                    const Text(
                      AppStrings.decryptingDocumentLabel,
                      textAlign: TextAlign.center,
                    ),
                  ] else ...[
                    Text(
                      message ?? AppStrings.documentLockedSubtitle,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (hasIncorrectAttempt) ...[
                      const SizedBox(height: 12),
                      Text(
                        AppStrings.incorrectPasswordMessage,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    if (onEnterPassword != null)
                      FilledButton.icon(
                        onPressed: onEnterPassword,
                        icon: const Icon(Icons.key_rounded),
                        label: const Text(AppStrings.enterPasswordAction),
                      ),
                    if (onOpenExternally != null) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: onOpenExternally,
                        icon: const Icon(Icons.open_in_new_rounded),
                        label: const Text(AppStrings.openInSystemAppLabel),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
