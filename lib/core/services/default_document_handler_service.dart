import 'package:flutter/services.dart';

class DefaultDocumentHandlerService {
  const DefaultDocumentHandlerService([
    MethodChannel? channel,
  ]) : _channel = channel ?? const MethodChannel(channelName);

  static const channelName = 'com.docvault/default_handler';

  final MethodChannel _channel;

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
}
