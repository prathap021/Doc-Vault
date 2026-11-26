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

  /// Shown on the field itself so it stays visible above the keyboard;
  /// cleared as soon as the user starts typing again.
  late bool _showIncorrectError = widget.isRetry;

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
    final scheme = theme.colorScheme;
    return AlertDialog(
      // Scrolls when the keyboard and large font sizes leave little room.
      scrollable: true,
      icon: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: widget.isRetry ? scheme.errorContainer : scheme.primaryContainer,
          shape: BoxShape.circle,
        ),
        child: Icon(
          widget.isRetry ? Icons.lock_reset_rounded : Icons.lock_rounded,
          size: 28,
          color: widget.isRetry
              ? scheme.onErrorContainer
              : scheme.onPrimaryContainer,
        ),
      ),
      title: const Text(
        AppStrings.passwordRequiredTitle,
        textAlign: TextAlign.center,
      ),
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
      actionsPadding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      actionsOverflowDirection: VerticalDirection.down,
      actionsOverflowButtonSpacing: 4,
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                AppStrings.enterPasswordPrompt(widget.fileName),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _controller,
                autofocus: true,
                obscureText: _obscurePassword,
                enableSuggestions: false,
                autocorrect: false,
                keyboardType: TextInputType.visiblePassword,
                autofillHints: const [AutofillHints.password],
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                onChanged: (_) {
                  if (_showIncorrectError) {
                    setState(() => _showIncorrectError = false);
                  }
                },
                decoration: InputDecoration(
                  labelText: AppStrings.passwordFieldLabel,
                  hintText: AppStrings.passwordFieldHint,
                  errorText: _showIncorrectError
                      ? AppStrings.incorrectPasswordMessage
                      : null,
                  prefixIcon: const Icon(Icons.key_rounded),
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
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.shield_outlined,
                    size: 14,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      AppStrings.passwordNeverStoredNote,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      // Stacked full-width buttons stay readable at large font scales.
      actions: [
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _submit,
            icon: const Icon(Icons.lock_open_rounded, size: 18),
            label: const Text(AppStrings.unlockDocumentAction),
          ),
        ),
        SizedBox(
          width: double.infinity,
          child: TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text(AppStrings.cancelAction),
          ),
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
    final scheme = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 104,
                height: 104,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [scheme.primaryContainer, scheme.tertiaryContainer],
                  ),
                ),
                child: isUnlocking
                    ? Padding(
                        padding: const EdgeInsets.all(30),
                        child: CircularProgressIndicator(
                          strokeWidth: 3,
                          color: scheme.onPrimaryContainer,
                        ),
                      )
                    : Icon(
                        Icons.lock_rounded,
                        size: 46,
                        color: scheme.onPrimaryContainer,
                      ),
              ),
              const SizedBox(height: 24),
              Text(
                AppStrings.documentLockedTitle,
                style: theme.textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              if (isUnlocking)
                Text(
                  AppStrings.decryptingDocumentLabel,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                )
              else ...[
                Text(
                  message ?? AppStrings.documentLockedSubtitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
                if (hasIncorrectAttempt) ...[
                  const SizedBox(height: 12),
                  Text(
                    AppStrings.incorrectPasswordMessage,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 28),
                if (onEnterPassword != null)
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: onEnterPassword,
                      icon: const Icon(Icons.key_rounded),
                      label: const Text(AppStrings.enterPasswordAction),
                    ),
                  ),
                if (onOpenExternally != null) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: onOpenExternally,
                      icon: const Icon(Icons.open_in_new_rounded),
                      label: const Text(AppStrings.openInSystemAppLabel),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
