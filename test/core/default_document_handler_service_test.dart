import 'dart:io';

import 'package:doc_viewer_app/core/services/default_document_handler_service.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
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

    test('queryDefaultApps parses native statuses and falls back to unknown', () async {
      const service = DefaultDocumentHandlerService();
      const mimes = ['application/pdf', 'text/plain', 'text/csv'];

      final missing = await service.queryDefaultApps(mimes);
      expect(missing.values.every((i) => i.status == DefaultAppStatus.unknown),
          isTrue);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'queryDefaultApps');
        expect((call.arguments as Map)['mimeTypes'], mimes);
        return {
          'application/pdf': {'status': 'self'},
          'text/plain': {'status': 'other', 'appName': 'Drive', 'packageName': 'x'},
          'text/csv': {'status': 'none'},
        };
      });

      final result = await service.queryDefaultApps(mimes);
      expect(result['application/pdf'],
          const DefaultAppInfo(DefaultAppStatus.thisApp));
      expect(result['text/plain'],
          const DefaultAppInfo(DefaultAppStatus.otherApp, appName: 'Drive'));
      expect(result['text/csv'], const DefaultAppInfo(DefaultAppStatus.notSet));
    });

    test('setAsDefault maps native outcomes and degrades to manual', () async {
      const service = DefaultDocumentHandlerService();
      expect(await service.setAsDefault(['application/pdf']),
          SetDefaultOutcome.manual);

      var reply = 'chooserShown';
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async => reply);

      expect(await service.setAsDefault(['application/pdf']),
          SetDefaultOutcome.chooserShown);
      reply = 'otherAppSettingsOpened';
      expect(await service.setAsDefault(['application/pdf']),
          SetDefaultOutcome.otherAppSettingsOpened);
      reply = 'something-new';
      expect(await service.setAsDefault(['application/pdf']),
          SetDefaultOutcome.manual);
    });
  });

  group('documentPathFromLaunchArguments', () {
    test('returns the first existing file path or file URI and skips flags', () {
      final dir = Directory.systemTemp.createTempSync('launch_args_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File(p.join(dir.path, 'my report.pdf'))..writeAsStringSync('x');

      expect(documentPathFromLaunchArguments(const []), isNull);
      expect(
        documentPathFromLaunchArguments(['--verbose', '/does/not/exist.pdf']),
        isNull,
      );
      expect(documentPathFromLaunchArguments(['-x', file.path]), file.path);
      expect(
        documentPathFromLaunchArguments([Uri.file(file.path).toString()]),
        file.path,
      );
    });
  });
}
