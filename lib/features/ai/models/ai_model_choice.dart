import 'package:flutter_edge_ai/flutter_edge_ai.dart';

/// An on-device model the assistant can download and run.
///
/// URLs are pinned to a Hugging Face revision so a re-upload upstream can't
/// change the bytes the app installs; [sizeBytes] is checked after download.
class AiModelChoice {
  const AiModelChoice({
    required this.id,
    required this.label,
    required this.url,
    required this.fileName,
    required this.modelType,
    required this.sizeBytes,
    required this.minRamMb,
    required this.contextTokens,
  });

  final String id;
  final String label;
  final String url;

  /// Doubles as the install id for [FlutterEdgeAi.isModelInstalled].
  final String fileName;
  final ModelType modelType;
  final int sizeBytes;
  final int minRamMb;
  final int contextTokens;

  String get sizeLabel {
    final gb = sizeBytes / (1024 * 1024 * 1024);
    if (gb >= 1) return '${gb.toStringAsFixed(1)} GB';
    return '${(sizeBytes / (1024 * 1024)).round()} MB';
  }
}

abstract final class AiModels {
  static const gemma4E2b = AiModelChoice(
    id: 'gemma-4-e2b-it',
    label: 'Gemma 4 E2B',
    url: 'https://huggingface.co/litert-community/gemma-4-E2B-it-litert-lm/'
        'resolve/b3ca0d2f076785a8f4b2219ddbd2bdb99954eae1/gemma-4-E2B-it.litertlm',
    fileName: 'gemma-4-E2B-it.litertlm',
    modelType: ModelType.gemma4,
    sizeBytes: 2588147712,
    minRamMb: 5500,
    contextTokens: 8192,
  );

  static const qwen3Small = AiModelChoice(
    id: 'qwen3-0.6b',
    label: 'Qwen3 0.6B',
    url: 'https://huggingface.co/litert-community/Qwen3-0.6B/'
        'resolve/e6687177e00897731e7716267eebd4eba0dde7c2/'
        'Qwen3-0.6B_dynamic_wi4b32_afp32.litertlm',
    fileName: 'Qwen3-0.6B_dynamic_wi4b32_afp32.litertlm',
    modelType: ModelType.qwen3,
    sizeBytes: 344671744,
    minRamMb: 2800,
    contextTokens: 4096,
  );

  static const all = [gemma4E2b, qwen3Small];

  /// Largest model the device can hold, or null when even the small one won't fit.
  static AiModelChoice? bestFor(int? ramMb) {
    if (ramMb == null) return qwen3Small;
    for (final model in all) {
      if (ramMb >= model.minRamMb) return model;
    }
    return null;
  }

  static AiModelChoice? byFileName(String fileName) {
    for (final model in all) {
      if (model.fileName == fileName) return model;
    }
    return null;
  }
}
