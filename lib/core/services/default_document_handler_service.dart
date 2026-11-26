import 'dart:io';

import 'package:flutter/services.dart';

/// Which app the operating system uses to open a given document MIME type.
enum DefaultAppStatus {
  /// Doc Vault opens this type.
  thisApp,

  /// Another app is the default; see [DefaultAppInfo.appName].
  otherApp,

  /// No default chosen yet; the OS asks the user every time.
  notSet,

  /// The platform cannot report defaults (iOS, macOS, Windows, tests).
  unknown,
}

class DefaultAppInfo {
  const DefaultAppInfo(this.status, {this.appName});

  const DefaultAppInfo.unknown()
      : status = DefaultAppStatus.unknown,
        appName = null;

  final DefaultAppStatus status;
  final String? appName;

  @override
  bool operator ==(Object other) =>
      other is DefaultAppInfo &&
      other.status == status &&
      other.appName == appName;

  @override
  int get hashCode => Object.hash(status, appName);

  @override
  String toString() => 'DefaultAppInfo($status, $appName)';
}

/// What happened after asking the platform to make Doc Vault the default.
enum SetDefaultOutcome {
  /// Android showed its "Open with" sheet. The user must pick Doc Vault and
  /// tap "Always"; the result is visible after the app resumes.
  chooserShown,

  /// Another app is the default. Its App info page was opened so the user can
  /// clear that default first.
  otherAppSettingsOpened,

  /// The default was changed directly (Linux desktop).
  applied,

  /// Every requested type already opens with Doc Vault.
  alreadyDefault,

  /// Nothing could be automated; the UI shows manual steps.
  manual,
}

/// Bridges OS "open with" integration: documents handed to Doc Vault by other
/// apps, and default-app status and setup.
///
/// The base class talks to native code over a [MethodChannel] (Android, iOS,
/// macOS). Platforms without a native side report [DefaultAppStatus.unknown]
/// and [SetDefaultOutcome.manual].
class DefaultDocumentHandlerService {
  const DefaultDocumentHandlerService([
    MethodChannel? channel,
  ]) : _channel = channel ?? const MethodChannel(channelName);

  static const channelName = 'com.docvault/default_handler';

  final MethodChannel _channel;

  /// Whether [setAsDefault] can register every MIME type in one call. When
  /// false (Android) each type needs its own confirmation from the user.
  bool get appliesAllAtOnce => false;

  void listenForIncomingDocuments(void Function(String path) onDocumentPath) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onDocumentOpened') {
        final path = call.arguments;
        if (path is String && path.isNotEmpty) {
          onDocumentPath(path);
        }
      }
    });
  }

  void clearListener() {
    _channel.setMethodCallHandler(null);
  }

  Future<String?> getInitialDocumentPath() async {
    try {
      final path = await _channel.invokeMethod<String>('getInitialDocumentPath');
      if (path == null || path.isEmpty) return null;
      return path;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<bool> openDefaultAppSettings() async {
    try {
      final opened =
          await _channel.invokeMethod<bool>('openDefaultAppSettings');
      return opened ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Reports, for each MIME type, which app currently opens it.
  Future<Map<String, DefaultAppInfo>> queryDefaultApps(
    List<String> mimeTypes,
  ) async {
    final unknown = {
      for (final mime in mimeTypes) mime: const DefaultAppInfo.unknown(),
    };
    try {
      final raw = await _channel.invokeMapMethod<String, Object?>(
        'queryDefaultApps',
        {'mimeTypes': mimeTypes},
      );
      if (raw == null) return unknown;
      return {
        for (final mime in mimeTypes) mime: _parseInfo(raw[mime]),
      };
    } on PlatformException {
      return unknown;
    } on MissingPluginException {
      return unknown;
    }
  }

  /// Asks the platform to make Doc Vault the default for [mimeTypes].
  Future<SetDefaultOutcome> setAsDefault(List<String> mimeTypes) async {
    try {
      final raw = await _channel.invokeMethod<String>(
        'setAsDefault',
        {'mimeTypes': mimeTypes},
      );
      return SetDefaultOutcome.values.firstWhere(
        (o) => o.name == raw,
        orElse: () => SetDefaultOutcome.manual,
      );
    } on PlatformException {
      return SetDefaultOutcome.manual;
    } on MissingPluginException {
      return SetDefaultOutcome.manual;
    }
  }

  static DefaultAppInfo _parseInfo(Object? value) {
    if (value is! Map) return const DefaultAppInfo.unknown();
    final appName = value['appName'];
    final name = appName is String && appName.isNotEmpty ? appName : null;
    return switch (value['status']) {
      'self' => const DefaultAppInfo(DefaultAppStatus.thisApp),
      'other' => DefaultAppInfo(DefaultAppStatus.otherApp, appName: name),
      'none' => const DefaultAppInfo(DefaultAppStatus.notSet),
      _ => const DefaultAppInfo.unknown(),
    };
  }
}

/// Returns the document path a desktop OS passed on the command line when the
/// user chose "Open with Doc Vault" (Linux and Windows pass it as an argument).
String? documentPathFromLaunchArguments(List<String> arguments) {
  for (final arg in arguments) {
    if (arg.isEmpty || arg.startsWith('-')) continue;
    String path = arg;
    if (arg.startsWith('file://')) {
      final uri = Uri.tryParse(arg);
      if (uri == null) continue;
      try {
        path = uri.toFilePath();
      } on UnsupportedError {
        continue;
      }
    }
    if (File(path).existsSync()) return path;
  }
  return null;
}
