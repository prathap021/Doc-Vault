import 'dart:io';

import 'package:path/path.dart' as p;

import 'default_document_handler_service.dart';

typedef ProcessRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

/// Linux desktop integration via the freedesktop.org standards: a `.desktop`
/// entry in the user's applications folder plus `xdg-mime` for defaults.
///
/// Documents opened through the desktop arrive as command-line arguments (see
/// [documentPathFromLaunchArguments]), so there is no native channel here.
class LinuxDefaultDocumentHandlerService extends DefaultDocumentHandlerService {
  LinuxDefaultDocumentHandlerService({
    ProcessRunner? runProcess,
    String? executablePath,
    Map<String, String>? environment,
  })  : _run = runProcess ?? Process.run,
        _executablePath = executablePath ?? Platform.resolvedExecutable,
        _env = environment ?? Platform.environment;

  static const desktopFileId = 'com.docvault.DocVault.desktop';

  /// Must match APPLICATION_ID in linux/CMakeLists.txt so docks group the
  /// window with this launcher entry.
  static const windowClass = 'com.example.doc_viewer_app';

  final ProcessRunner _run;
  final String _executablePath;
  final Map<String, String> _env;

  @override
  bool get appliesAllAtOnce => true;

  @override
  void listenForIncomingDocuments(void Function(String path) onDocumentPath) {}

  @override
  void clearListener() {}

  @override
  Future<String?> getInitialDocumentPath() async => null;

  @override
  Future<bool> openDefaultAppSettings() async => false;

  String get _home => _env['HOME'] ?? '';

  String get _userDataDir {
    final xdg = _env['XDG_DATA_HOME'];
    return xdg != null && xdg.isNotEmpty
        ? xdg
        : p.join(_home, '.local', 'share');
  }

  List<String> get _dataDirs {
    final xdg = _env['XDG_DATA_DIRS'];
    final system = (xdg != null && xdg.isNotEmpty)
        ? xdg.split(':').where((d) => d.isNotEmpty)
        : const ['/usr/local/share', '/usr/share'];
    return [_userDataDir, ...system];
  }

  String get applicationsDir => p.join(_userDataDir, 'applications');

  @override
  Future<Map<String, DefaultAppInfo>> queryDefaultApps(
    List<String> mimeTypes,
  ) async {
    final results = <String, DefaultAppInfo>{};
    for (final mime in mimeTypes) {
      try {
        final result = await _run('xdg-mime', ['query', 'default', mime]);
        if (result.exitCode != 0) {
          results[mime] = const DefaultAppInfo.unknown();
          continue;
        }
        final id = '${result.stdout}'.trim();
        if (id.isEmpty) {
          results[mime] = const DefaultAppInfo(DefaultAppStatus.notSet);
        } else if (id == desktopFileId) {
          results[mime] = const DefaultAppInfo(DefaultAppStatus.thisApp);
        } else {
          results[mime] = DefaultAppInfo(
            DefaultAppStatus.otherApp,
            appName: await _resolveAppName(id),
          );
        }
      } on ProcessException {
        // xdg-utils is not installed: nothing can be detected.
        return {
          for (final m in mimeTypes) m: const DefaultAppInfo.unknown(),
        };
      }
    }
    return results;
  }

  @override
  Future<SetDefaultOutcome> setAsDefault(List<String> mimeTypes) async {
    if (mimeTypes.isEmpty) return SetDefaultOutcome.alreadyDefault;
    try {
      await installDesktopEntry(mimeTypes);
      final result =
          await _run('xdg-mime', ['default', desktopFileId, ...mimeTypes]);
      if (result.exitCode != 0) return SetDefaultOutcome.manual;
      try {
        // Refreshes the "Open with" menus; optional on most desktops.
        await _run('update-desktop-database', [applicationsDir]);
      } on ProcessException {
        // Not installed; xdg-mime already wrote mimeapps.list.
      }
      return SetDefaultOutcome.applied;
    } on ProcessException {
      return SetDefaultOutcome.manual;
    } on FileSystemException {
      return SetDefaultOutcome.manual;
    }
  }

  /// Writes (or refreshes) the launcher entry that points at this build.
  /// Every supported type is always listed, so the entry also shows up under
  /// "Open with" for types the user has not made default yet.
  Future<File> installDesktopEntry(List<String> mimeTypes) async {
    final dir = Directory(applicationsDir);
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, desktopFileId));
    await file.writeAsString(buildDesktopEntry(mimeTypes));
    return file;
  }

  String buildDesktopEntry(List<String> mimeTypes) {
    final icon = p.join(
      p.dirname(_executablePath),
      'data',
      'flutter_assets',
      'assets',
      'images',
      'docvault_logo.png',
    );
    return [
      '[Desktop Entry]',
      'Type=Application',
      'Version=1.0',
      'Name=Doc Vault',
      'GenericName=Document Viewer',
      'Comment=View PDF, Word, Excel, PowerPoint and text documents offline',
      'Exec=${quoteExecArgument(_executablePath)} %f',
      'Icon=$icon',
      'Terminal=false',
      'Categories=Office;Viewer;',
      'StartupWMClass=$windowClass',
      'MimeType=${mimeTypes.join(';')};',
      '',
    ].join('\n');
  }

  /// Quotes a path for a desktop entry `Exec` key, per the Desktop Entry
  /// Specification: quote-escape reserved characters, double `%`, then apply
  /// the string-level backslash escape.
  static String quoteExecArgument(String value) {
    final quoted = value
        .replaceAll(r'\', r'\\')
        .replaceAll('"', r'\"')
        .replaceAll('`', r'\`')
        .replaceAll(r'$', r'\$');
    return '"${quoted.replaceAll(r'\', r'\\').replaceAll('%', '%%')}"';
  }

  Future<String> _resolveAppName(String desktopId) async {
    for (final dir in _dataDirs) {
      final file = File(p.join(dir, 'applications', desktopId));
      try {
        if (!await file.exists()) continue;
        var inMainGroup = false;
        for (final line in await file.readAsLines()) {
          final trimmed = line.trim();
          if (trimmed.startsWith('[')) {
            inMainGroup = trimmed == '[Desktop Entry]';
            continue;
          }
          if (inMainGroup && trimmed.startsWith('Name=')) {
            final name = trimmed.substring(5).trim();
            if (name.isNotEmpty) return name;
          }
        }
      } on FileSystemException {
        continue;
      }
    }
    return prettifyDesktopId(desktopId);
  }

  /// "org.gnome.Evince.desktop" -> "Evince"; "libreoffice-writer.desktop" ->
  /// "Libreoffice Writer".
  static String prettifyDesktopId(String desktopId) {
    var id = desktopId.endsWith('.desktop')
        ? desktopId.substring(0, desktopId.length - '.desktop'.length)
        : desktopId;
    if (id.contains('.')) id = id.split('.').last;
    final words = id
        .split(RegExp(r'[-_]'))
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1));
    final pretty = words.join(' ');
    return pretty.isEmpty ? desktopId : pretty;
  }
}
