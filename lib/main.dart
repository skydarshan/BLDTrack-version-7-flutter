import 'package:flutter/material.dart';

import 'app.dart';
import 'core/config/staging_api_resolver.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (StagingApiResolver.isStagingBuild) {
    for (var i = 0; i < 4; i++) {
      if (await StagingApiResolver.ensureResolved()) break;
      if (i < 3) await Future<void>.delayed(const Duration(seconds: 2));
    }
  }
  runApp(const AvidusApp());
}