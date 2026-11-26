import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'features/home/presentation/providers/default_viewer_provider.dart';
import 'features/home/presentation/providers/home_providers.dart';

/// [args] carries the document path when a desktop OS launches Doc Vault via
/// "Open with". Mobile platforms deliver documents over a platform channel.
Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  await pdfrxFlutterInitialize();
  final prefs = await SharedPreferences.getInstance();

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        launchArgumentsProvider.overrideWithValue(args),
      ],
      child: const DocVaultApp(),
    ),
  );
}
