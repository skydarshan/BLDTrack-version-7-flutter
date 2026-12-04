import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_client.dart';
import '../../app/app_services.dart';
import '../../platform/app_config_store.dart';
import '../widgets/media_widgets.dart';

/// Upload pending bytes via direct upload when enabled (§5, §9.3).
Future<List<String>> uploadPendingAsDirect({
  required BuildContext context,
  required List<PendingFile> files,
  required String purpose,
  Map<String, dynamic>? links,
}) async {
  final config = context.read<AppConfigStore>();
  if (!config.directUploads || files.isEmpty) return const [];
  final app = context.read<AppServices>();
  final ids = <String>[];
  for (final file in files) {
    final mime = file.contentType ?? 'application/octet-stream';
    final result = await app.directUpload.uploadBytes(
      purpose: purpose,
      bytes: file.bytes,
      fileName: file.filename,
      contentType: mime,
      links: links,
    );
    ids.add(result.uploadId);
  }
  return ids;
}

List<MultipartFileEntry> pendingMultipart(List<PendingFile> files) =>
    files.map((f) => f.toEntry()).toList();