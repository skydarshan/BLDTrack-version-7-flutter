import 'dart:async';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';

import '../models/ai_model_choice.dart';

enum AiModelStatus {
  checking,
  unsupported,
  notInstalled,
  downloading,
  installed,
  loading,
  ready,
  error,
}

/// Owns the on-device model: device check, download, activation and the
/// loaded runtime. One instance for the app; the runtime is released when the
/// user logs out or deletes the model.
class AiModelManager extends ChangeNotifier {
  AiModelStatus _status = AiModelStatus.checking;
  AiModelChoice? _choice;
  int? _ramMb;
  int _progress = 0;
  String? _error;
  CancelToken? _cancelToken;
  InferenceModel? _runtime;
  Future<void>? _initFuture;
  static bool _engineReady = false;

  AiModelStatus get status => _status;
  AiModelChoice? get choice => _choice;
  int? get ramMb => _ramMb;
  int get progress => _progress;
  String? get error => _error;
  InferenceModel? get runtime => _runtime;
  bool get isReady => _status == AiModelStatus.ready && _runtime != null;

  Future<void> ensureInitialized() => _initFuture ??= _init();

  Future<void> _init() async {
    _set(AiModelStatus.checking);
    try {
      if (!(Platform.isIOS || Platform.isAndroid)) {
        _error = 'The assistant runs on iPhone and Android phones only.';
        _set(AiModelStatus.unsupported);
        return;
      }
      if (!_engineReady) {
        await FlutterEdgeAi.initialize(inferenceEngines: [LiteRtLmEngine()]);
        _engineReady = true;
      }
      _ramMb = await _readRamMb();

      for (final model in AiModels.all) {
        if (await FlutterEdgeAi.isModelInstalled(model.fileName)) {
          _choice = model;
          _set(AiModelStatus.installed);
          return;
        }
      }

      _choice = AiModels.bestFor(_ramMb);
      if (_choice == null) {
        _error = 'This phone does not have enough memory to run the '
            'assistant on-device (needs about 3 GB of RAM).';
        _set(AiModelStatus.unsupported);
        return;
      }
      _set(AiModelStatus.notInstalled);
    } catch (e) {
      _initFuture = null;
      _error = _describe(e);
      _set(AiModelStatus.error);
    }
  }

  /// Downloads (or re-activates) [choice]. Safe to call again after an error.
  Future<void> download() async {
    final model = _choice;
    if (model == null || _status == AiModelStatus.downloading) return;
    final token = CancelToken();
    _cancelToken = token;
    _progress = 0;
    _error = null;
    _set(AiModelStatus.downloading);
    try {
      await _install(model, token: token, onProgress: (p) {
        if (p == _progress) return;
        _progress = p;
        notifyListeners();
      });
      _set(AiModelStatus.installed);
    } on DownloadCancelledException {
      _set(AiModelStatus.notInstalled);
    } catch (e) {
      _error = _describe(e);
      _set(AiModelStatus.error);
    } finally {
      _cancelToken = null;
    }
  }

  void cancelDownload() => _cancelToken?.cancel('Cancelled by user');

  /// Loads the installed model into memory. Returns null on failure, with
  /// [error] set.
  Future<InferenceModel?> load() async {
    if (_runtime != null) return _runtime;
    final model = _choice;
    if (model == null) return null;
    _error = null;
    _set(AiModelStatus.loading);
    try {
      await _install(model);
      InferenceModel? runtime;
      try {
        runtime = await FlutterEdgeAi.getActiveModel(
          maxTokens: model.contextTokens,
          preferredBackend: PreferredBackend.gpu,
        );
      } catch (_) {
        runtime = await FlutterEdgeAi.getActiveModel(
          maxTokens: model.contextTokens,
          preferredBackend: PreferredBackend.cpu,
        );
      }
      _runtime = runtime;
      _set(AiModelStatus.ready);
      return runtime;
    } catch (e) {
      _error = _describe(e);
      _set(AiModelStatus.error);
      return null;
    }
  }

  /// Frees the model's memory; the downloaded file stays.
  Future<void> unload() async {
    final runtime = _runtime;
    _runtime = null;
    if (runtime != null) {
      try {
        await runtime.close();
      } catch (_) {}
    }
    if (_status == AiModelStatus.ready || _status == AiModelStatus.loading) {
      _set(AiModelStatus.installed);
    }
  }

  /// Deletes the downloaded model file to free storage.
  Future<void> deleteModel() async {
    final model = _choice;
    await unload();
    if (model == null) return;
    try {
      await FlutterEdgeAi.uninstallModel(model.fileName);
    } catch (_) {}
    _choice = AiModels.bestFor(_ramMb);
    _set(_choice == null ? AiModelStatus.unsupported : AiModelStatus.notInstalled);
  }

  Future<void> _install(
    AiModelChoice model, {
    CancelToken? token,
    void Function(int)? onProgress,
  }) {
    var builder = FlutterEdgeAi.installModel(
      modelType: model.modelType,
      fileType: ModelFileType.litertlm,
    ).fromNetwork(model.url, expectedSize: model.sizeBytes);
    if (onProgress != null) builder = builder.withProgress(onProgress);
    if (token != null) builder = builder.withCancelToken(token);
    return builder.install();
  }

  Future<int?> _readRamMb() async {
    try {
      final info = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        return (await info.androidInfo).physicalRamSize;
      }
      if (Platform.isIOS) {
        return (await info.iosInfo).physicalRamSize;
      }
    } catch (_) {}
    return null;
  }

  String _describe(Object e) {
    if (e is DownloadException) {
      return switch (e.error) {
        NetworkError() => 'Network problem while downloading. Check your '
            'connection and try again.',
        _ => e.error.toUserMessage(),
      };
    }
    final text = e.toString();
    if (text.contains('memory') || text.contains('OOM')) {
      return 'Not enough free memory to start the assistant. Close other '
          'apps and try again.';
    }
    return text.replaceFirst('Exception: ', '');
  }

  void _set(AiModelStatus next) {
    _status = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _cancelToken?.cancel();
    _runtime?.close().catchError((Object _) {});
    super.dispose();
  }
}
