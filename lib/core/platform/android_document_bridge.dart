import 'dart:async';

import 'package:flutter/services.dart';

import '../constants/app_constants.dart';

/// Typed bridge over Kotlin platform channels for Android native storage,
/// direct messaging app sharing, external file intents, and legacy .doc parsing.
class AndroidDocumentBridge {
  AndroidDocumentBridge({
    MethodChannel? methodChannel,
    EventChannel? incomingEventChannel,
  })  : _methodChannel =
            methodChannel ?? const MethodChannel(AppConstants.methodChannelName),
        _incomingEventChannel = incomingEventChannel ??
            const EventChannel(AppConstants.incomingEventChannelName);

  final MethodChannel _methodChannel;
  final EventChannel _incomingEventChannel;

  Future<List<Map<String, dynamic>>> scanDeviceDocuments() async {
    final result =
        await _methodChannel.invokeListMethod<dynamic>('scanDeviceDocuments');
    if (result == null) return const [];
    return result
        .whereType<Map<dynamic, dynamic>>()
        .map((raw) => Map<String, dynamic>.from(raw))
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> getStoragePermissionState() async {
    final result = await _methodChannel
        .invokeMapMethod<String, dynamic>('getStoragePermissionState');
    return result ?? const {'granted': false, 'requiresAllFilesPermission': true};
  }

  Future<bool> requestStoragePermission() async {
    final granted =
        await _methodChannel.invokeMethod<bool>('requestStoragePermission');
    return granted ?? false;
  }

  Future<Map<String, bool>> getAvailableShareTargets() async {
    final result = await _methodChannel
        .invokeMapMethod<String, dynamic>('getAvailableShareTargets');
    if (result == null) return const {};
    return result.map((k, v) => MapEntry(k, v == true));
  }

  Future<Map<String, dynamic>> shareDocument({
    required String filePath,
    required String targetId,
    bool fallbackToChooser = false,
  }) async {
    final result = await _methodChannel.invokeMapMethod<String, dynamic>(
      'shareDocument',
      <String, dynamic>{
        'filePath': filePath,
        'target': targetId,
        'fallbackToChooser': fallbackToChooser,
      },
    );
    return result ?? const {'status': 'failed'};
  }

  Future<Map<String, dynamic>?> getInitialIncomingDocument() async {
    final result = await _methodChannel
        .invokeMapMethod<String, dynamic>('getInitialIncomingDocument');
    return result;
  }

  Future<Map<String, dynamic>?> resolveUri(String uri) async {
    final result = await _methodChannel.invokeMapMethod<String, dynamic>(
      'resolveUri',
      <String, dynamic>{'uri': uri},
    );
    return result;
  }

  Future<Map<String, dynamic>> extractLegacyDoc(
    String filePath, {
    bool forceFallback = false,
  }) async {
    final result = await _methodChannel.invokeMapMethod<String, dynamic>(
      'extractLegacyDoc',
      <String, dynamic>{
        'filePath': filePath,
        'forceFallback': forceFallback,
      },
    );
    return result ?? const {'format': 'doc', 'paragraphs': <String>[]};
  }

  Stream<Map<String, dynamic>> watchIncomingDocuments() {
    return _incomingEventChannel
        .receiveBroadcastStream()
        .where((event) => event is Map)
        .map((event) => Map<String, dynamic>.from(event as Map));
  }
}

