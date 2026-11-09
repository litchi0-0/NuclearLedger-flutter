import 'package:flutter/services.dart';

import 'walnut_pet.dart';

class WalnutLiveActivityStatus {
  const WalnutLiveActivityStatus({
    this.supported = false,
    this.enabled = false,
    this.active = false,
  });

  final bool supported;
  final bool enabled;
  final bool active;
}

class WalnutLiveActivity {
  static const channel = MethodChannel('nuclearledger/walnut_live_activity');

  Future<WalnutLiveActivityStatus> status() async {
    try {
      final result = await channel.invokeMapMethod<String, Object?>('status');
      return WalnutLiveActivityStatus(
        supported: result?['supported'] == true,
        enabled: result?['enabled'] == true,
        active: result?['active'] == true,
      );
    } on MissingPluginException {
      return const WalnutLiveActivityStatus();
    }
  }

  Future<void> start({
    required WalnutStage stage,
    required int growth,
    required int count,
  }) => channel.invokeMethod<void>('start', {
    'stage': stage.name,
    'growth': growth,
    'count': count,
  });

  Future<void> sync({
    required bool active,
    required WalnutStage stage,
    required int growth,
    required int count,
  }) => active
      ? channel.invokeMethod<void>('update', {
          'stage': stage.name,
          'growth': growth,
          'count': count,
        })
      : end();

  Future<void> end() => channel.invokeMethod<void>('end');

  Future<bool> takeQuickEntry() async =>
      await channel.invokeMethod<bool>('takeQuickEntry') ?? false;
}
