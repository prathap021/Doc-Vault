import 'package:open_filex/open_filex.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/constants/supported_formats.dart';
import '../../../core/errors/document_failure.dart';

class ExternalOpenerService {
  const ExternalOpenerService();

  Future<void> openWithSystemApp(
    String filePath, {
    DocumentFormat? format,
  }) async {
    final result = await OpenFilex.open(
      filePath,
      type: format?.mimeType,
    );

    if (result.type != ResultType.done) {
      throw ExternalOpenFailure(
        result.message.isNotEmpty
            ? result.message
            : AppStrings.noSystemViewerFound,
      );
    }
  }
}
