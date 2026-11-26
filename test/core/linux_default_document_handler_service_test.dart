import 'dart:io';

import 'package:doc_viewer_app/core/services/default_document_handler_service.dart';
import 'package:doc_viewer_app/core/services/linux_default_document_handler_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory home;
  late List<List<String>> calls;
  late Map<String, String> xdgDefaults;

  Future<ProcessResult> fakeRun(String exe, List<String> args) async {
    calls.add([exe, ...args]);
    if (exe == 'xdg-mime' && args.first == 'query') {
      return ProcessResult(0, 0, '${xdgDefaults[args[2]] ?? ''}\n', '');
    }
    if (exe == 'xdg-mime' && args.first == 'default') {
      for (final mime in args.skip(2)) {
        xdgDefaults[mime] = args[1];
      }
    }
    return ProcessResult(0, 0, '', '');
  }

  setUp(() {
    home = Directory.systemTemp.createTempSync('linux_default_');
    calls = [];
    xdgDefaults = {};
  });
  tearDown(() => home.deleteSync(recursive: true));

  LinuxDefaultDocumentHandlerService service() =>
      LinuxDefaultDocumentHandlerService(
        runProcess: fakeRun,
        executablePath: '/opt/doc vault/doc_viewer_app',
        environment: {
          'HOME': home.path,
          'XDG_DATA_DIRS': p.join(home.path, 'system'),
        },
      );

  test('queries xdg-mime and resolves the other app name from its desktop file', () async {
    final sysApps = Directory(p.join(home.path, 'system', 'applications'))
      ..createSync(recursive: true);
    File(p.join(sysApps.path, 'org.gnome.Evince.desktop')).writeAsStringSync(
      '[Desktop Entry]\nName=Document Viewer\n[Desktop Action new]\nName=New\n',
    );
    xdgDefaults['application/pdf'] = 'org.gnome.Evince.desktop';
    xdgDefaults['text/plain'] = LinuxDefaultDocumentHandlerService.desktopFileId;

    final result = await service().queryDefaultApps(
      ['application/pdf', 'text/plain', 'text/csv'],
    );

    expect(result['application/pdf'],
        const DefaultAppInfo(DefaultAppStatus.otherApp, appName: 'Document Viewer'));
    expect(result['text/plain'], const DefaultAppInfo(DefaultAppStatus.thisApp));
    expect(result['text/csv'], const DefaultAppInfo(DefaultAppStatus.notSet));
  });

  test('setAsDefault installs a desktop entry and registers every MIME type at once', () async {
    final svc = service();
    final outcome = await svc.setAsDefault(['application/pdf', 'text/plain']);

    expect(outcome, SetDefaultOutcome.applied);
    final entry = File(p.join(
      home.path,
      '.local',
      'share',
      'applications',
      LinuxDefaultDocumentHandlerService.desktopFileId,
    ));
    final content = entry.readAsStringSync();
    expect(content, contains('Exec="/opt/doc vault/doc_viewer_app" %f'));
    expect(content, contains('MimeType=application/pdf;text/plain;'));
    expect(calls, anyElement(equals([
      'xdg-mime',
      'default',
      LinuxDefaultDocumentHandlerService.desktopFileId,
      'application/pdf',
      'text/plain',
    ])));
    expect(xdgDefaults['application/pdf'],
        LinuxDefaultDocumentHandlerService.desktopFileId);
  });

  test('reports unknown/manual when xdg-utils is missing', () async {
    final svc = LinuxDefaultDocumentHandlerService(
      runProcess: (exe, args) async => throw const ProcessException('xdg-mime', []),
      executablePath: '/opt/app',
      environment: {'HOME': home.path},
    );
    final result = await svc.queryDefaultApps(['application/pdf']);
    expect(result['application/pdf']!.status, DefaultAppStatus.unknown);
    expect(await svc.setAsDefault(['application/pdf']), SetDefaultOutcome.manual);
  });

  test('quotes Exec arguments and prettifies desktop ids', () {
    expect(
      LinuxDefaultDocumentHandlerService.quoteExecArgument(r'/a b/$x"%'),
      r'"/a b/\\$x\\"%%"',
    );
    expect(
      LinuxDefaultDocumentHandlerService.prettifyDesktopId(
        'org.gnome.Evince.desktop',
      ),
      'Evince',
    );
    expect(
      LinuxDefaultDocumentHandlerService.prettifyDesktopId(
        'libreoffice-writer.desktop',
      ),
      'Libreoffice Writer',
    );
  });
}
