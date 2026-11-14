import 'dart:convert';

import 'package:blt/storages/settings.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;

// 儿童模式下允许观看的频道（即关注的 UP）
class KidChannel {
  final int mid;
  final String name;
  final String avatar;

  const KidChannel({required this.mid, required this.name, this.avatar = ''});

  Map<String, dynamic> toJson() => {'mid': mid, 'name': name, 'avatar': avatar};

  static KidChannel? fromJson(dynamic json) {
    if (json is! Map) return null;
    final mid = json['mid'];
    final name = json['name'];
    if (mid is! int || mid <= 0) return null;
    final avatar = json['avatar'];
    return KidChannel(
      mid: mid,
      name: name is String ? name : '',
      avatar: avatar is String ? avatar : '',
    );
  }
}

class KidState {
  final bool enable; // 是否开启儿童模式
  final List<KidChannel> channels; // 白名单，空表示无可观看内容
  final bool hasPin; // 是否已设置 PIN

  const KidState({
    required this.enable,
    required this.channels,
    required this.hasPin,
  });

  static const initial = KidState(
    enable: false,
    channels: <KidChannel>[],
    hasPin: false,
  );

  Set<int> get channelMids => channels.map((e) => e.mid).toSet();

  // 未开启儿童模式时一律放行；开启后只放行白名单内的 UP
  bool allows(int mid) => !enable || channelMids.contains(mid);
}

final kidNotifier = ValueNotifier<KidState>(KidState.initial);

// 业务代码里的高频判断入口
bool get kidModeEnabled => kidNotifier.value.enable;

// 启动时从本地读取，读失败按“已开启且空白名单”处理，宁可什么都不给看
Future<void> loadKidState() async {
  var enable = false;
  var pin = '';
  final channels = <KidChannel>[];
  try {
    enable = await Settings.getBool(Settings.pathKidEnable) ?? false;
    pin = await Settings.getString(Settings.pathKidPin) ?? '';
    final raw = await Settings.getString(Settings.pathKidChannels) ?? '';
    if (raw.isNotEmpty) {
      final list = jsonDecode(raw);
      if (list is List) {
        for (final e in list) {
          final c = KidChannel.fromJson(e);
          if (c != null) channels.add(c);
        }
      }
    }
  } catch (_) {
    // 数据损坏时保持默认：空白名单
  }
  kidNotifier.value = KidState(
    enable: enable,
    channels: channels,
    hasPin: pin.isNotEmpty,
  );
}

Future<void> setKidEnabled(bool enable) async {
  await Settings.setBool(Settings.pathKidEnable, enable);
  final s = kidNotifier.value;
  kidNotifier.value = KidState(
    enable: enable,
    channels: s.channels,
    hasPin: s.hasPin,
  );
}

Future<void> saveKidPin(String pin) async {
  await Settings.setString(Settings.pathKidPin, pin);
  final s = kidNotifier.value;
  kidNotifier.value = KidState(
    enable: s.enable,
    channels: s.channels,
    hasPin: pin.isNotEmpty,
  );
}

Future<bool> verifyKidPin(String pin) async {
  final saved = await Settings.getString(Settings.pathKidPin) ?? '';
  return saved.isNotEmpty && saved == pin;
}

Future<void> saveKidChannels(List<KidChannel> channels) async {
  await Settings.setString(
    Settings.pathKidChannels,
    jsonEncode(channels.map((e) => e.toJson()).toList()),
  );
  final s = kidNotifier.value;
  kidNotifier.value = KidState(
    enable: s.enable,
    channels: List<KidChannel>.unmodifiable(channels),
    hasPin: s.hasPin,
  );
}

// 按白名单过滤视频列表，儿童模式未开启时原样返回
List<T> filterByKid<T>(List<T> items, int Function(T) midOf) {
  final state = kidNotifier.value;
  if (!state.enable) return items;
  return items
      .where((e) => state.allows(midOf(e)))
      .toList(growable: false);
}
