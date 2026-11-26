import 'package:doc_viewer_app/core/services/default_document_handler_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DefaultDocumentHandlerService', () {
    const channel = MethodChannel(DefaultDocumentHandlerService.channelName);

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('getInitialDocumentPath and openDefaultAppSettings handle native responses and errors', () async {
      const service = DefaultDocumentHandlerService();

      // Without mock handler (MissingPluginException), returns safe defaults.
      expect(await service.getInitialDocumentPath(), isNull);
      expect(await service.openDefaultAppSettings(), isFalse);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'getInitialDocumentPath':
            return '/tmp/incoming.pdf';
          case 'openDefaultAppSettings':
            return true;
          default:
            throw PlatformException(code: 'UNSUPPORTED');
        }
      });

      expect(await service.getInitialDocumentPath(), '/tmp/incoming.pdf');
      expect(await service.openDefaultAppSettings(), isTrue);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'ERR');
      });

      expect(await service.getInitialDocumentPath(), isNull);
      expect(await service.openDefaultAppSettings(), isFalse);
    });

    test('listenForIncomingDocuments invokes callback on onDocumentOpened and clears cleanly', () async {
      const service = DefaultDocumentHandlerService();
      final received = <String>[];
      service.listenForIncomingDocuments(received.add);

      const codec = StandardMethodCodec();
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        channel.name,
        codec.encodeMethodCall(
          const MethodCall('onDocumentOpened', '/tmp/shared_doc.docx'),
        ),
        (_) {},
      );
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        channel.name,
        codec.encodeMethodCall(const MethodCall('onDocumentOpened', '')),
        (_) {},
      );

      expect(received, ['/tmp/shared_doc.docx']);

      service.clearListener();
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        channel.name,
        codec.encodeMethodCall(
          const MethodCall('onDocumentOpened', '/tmp/after_clear.pdf'),
        ),
        (_) {},
      );
      expect(received, ['/tmp/shared_doc.docx']);
    });
  });
}
