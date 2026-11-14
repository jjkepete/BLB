import 'package:blt/consts/settings.dart';
import 'package:blt/icons/iconfont.dart';
import 'package:blt/pages/kid_channels.dart';
import 'package:blt/pages/qr_login.dart';
import 'package:blt/storages/auth.dart';
import 'package:blt/storages/kid.dart';
import 'package:blt/storages/settings.dart';
import 'package:blt/utils/ui_scale.dart';
import 'package:blt/widgets/cache_future_builder.dart';
import 'package:blt/widgets/custom_setting_tiles.dart';
import 'package:blt/widgets/pin_dialog.dart';
import 'package:blt/widgets/tooltip.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

class SettingPage extends StatefulWidget {
  const SettingPage({super.key});

  @override
  State<StatefulWidget> createState() => _SettingPageState();
}

class _SettingPageState extends State<SettingPage> {
  late bool _danmu;
  late int _danmuBlockWeight;
  late int _danmuFontSize;
  late bool _ha;
  late VideoOutputDrivers _vo;
  late HardwareVideoDecoder _hwdec;
  late String _version;

  // 儿童模式
  late bool _kidEnable;
  late List<KidChannel> _kidChannels;
  late bool _kidHasPin;

  Future<void> _loadSettings() async {
    try {
      _danmu = await Settings.getBool(Settings.pathDanmuSwitch) ?? true;
      _danmuBlockWeight =
          await Settings.getInt(Settings.pathDanmuBlockWeightSwitch) ?? 6;
      _danmuFontSize = await Settings.getInt(Settings.pathDanmuFontSize) ?? 20;
      _ha = await Settings.getBool(Settings.pathHASwitch) ?? true;
      _vo =
          VideoOutputDrivers.parse(
            await Settings.getString(Settings.pathVOSwitch) ??
                VideoOutputDrivers.gpu.value,
          ) ??
          VideoOutputDrivers.gpu;
      _hwdec =
          HardwareVideoDecoder.parse(
            await Settings.getString(Settings.pathHwdecSwitch) ??
                HardwareVideoDecoder.autoSafe.value,
          ) ??
          HardwareVideoDecoder.autoSafe;
      await loadKidState();
      _kidEnable = kidNotifier.value.enable;
      _kidChannels = kidNotifier.value.channels;
      _kidHasPin = kidNotifier.value.hasPin;
      final pi = await PackageInfo.fromPlatform();
      _version = pi.version;
    } catch (_) {
      // 读取失败时使用默认值，避免页面因late字段未初始化而崩溃
      _danmu = true;
      _danmuBlockWeight = 6;
      _danmuFontSize = 20;
      _ha = true;
      _vo = VideoOutputDrivers.gpu;
      _hwdec = HardwareVideoDecoder.autoSafe;
      _kidEnable = false;
      _kidChannels = const [];
      _kidHasPin = false;
      _version = '';
    }
  }

  // 连续输入两次新 PIN，一致才保存；取消返回 null
  Future<String?> _askNewPin(String title, {String? subtitle}) async {
    final first = await showPinDialog(context, title: title, subtitle: subtitle);
    if (first == null || !mounted) return null;
    final second = await showPinDialog(context, title: '再输入一次确认');
    if (second == null || !mounted) return null;
    if (first != second) {
      pushTooltipInfo(
        context,
        '两次输入不一致，请重新设置',
        duration: const Duration(seconds: 2),
      );
      return null;
    }
    await saveKidPin(first);
    if (!mounted) return null;
    setState(() => _kidHasPin = kidNotifier.value.hasPin);
    return first;
  }

  Future<bool> _verifyPin(String purpose) async {
    final pin = await showPinDialog(
      context,
      title: '请输入儿童模式 PIN',
      subtitle: '验证通过后才能$purpose',
    );
    if (pin == null) return false;
    final ok = await verifyKidPin(pin);
    if (!ok && mounted) {
      pushTooltipInfo(context, 'PIN 不正确', duration: const Duration(seconds: 2));
    }
    return ok;
  }

  // 打开频道选择页并保存，取消时返回 null
  Future<List<KidChannel>?> _pickChannelsInner() async {
    final result = await pickKidChannels(_kidChannels);
    if (result == null) return null;
    await saveKidChannels(result);
    if (mounted) setState(() => _kidChannels = result);
    return result;
  }

  Future<void> _onKidSwitch(bool value) async {
    if (value) {
      if (!_kidHasPin) {
        final pin = await _askNewPin(
          '设置儿童模式 PIN',
          subtitle: '之后关闭儿童模式需要输入这个 PIN',
        );
        if (pin == null) return;
      }
      if (_kidChannels.isEmpty) {
        // 空白名单等于什么都看不了，先让家长挑频道
        if (!mounted) return;
        pushTooltipInfo(
          context,
          '请先选择允许观看的频道',
          duration: const Duration(seconds: 2),
        );
        final picked = await _pickChannelsInner();
        if (picked == null || picked.isEmpty) return;
      }
      await setKidEnabled(true);
    } else {
      if (!await _verifyPin('关闭儿童模式')) return;
      await setKidEnabled(false);
    }
    if (!mounted) return;
    setState(() {
      _kidEnable = kidNotifier.value.enable;
      _kidChannels = kidNotifier.value.channels;
      _kidHasPin = kidNotifier.value.hasPin;
    });
  }

  Future<void> _onPickChannels() async {
    // 已开启儿童模式时，改白名单也要 PIN，防止孩子自己往里加频道
    if (_kidEnable && !await _verifyPin('修改允许观看的频道')) return;
    await _pickChannelsInner();
  }

  Future<void> _onChangePin() async {
    if (_kidHasPin && !await _verifyPin('修改 PIN')) return;
    await _askNewPin('设置新的儿童模式 PIN');
  }

  // 设置项右侧的摘要：已选 N 个：名字1、名字2…
  String _kidChannelsSummary() {
    final names = _kidChannels.take(3).map((e) => e.name).join('、');
    final more = _kidChannels.length > 3 ? '…' : '';
    return '已选 ${_kidChannels.length} 个：$names$more';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: CacheFutureBuilder(
        future: _loadSettings,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const SizedBox();
          }
          if (snapshot.hasError) {
            return const Center(child: Text('加载失败，请稍后重试'));
          }
          final ui = context.ui;
          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: EdgeInsets.all(24 * ui),
                  children: [
                    CustomSettingsPanel(
                      children: [
                        CustomSettingsSwitchTile(
                          leading: const Icon(Icons.child_care_rounded),
                          title: '儿童模式（只看允许的频道）',
                          value: _kidEnable,
                          onChanged: _onKidSwitch,
                        ),
                        CustomSettingsActionTile(
                          leading: const Icon(Icons.playlist_play_rounded),
                          title: '允许观看的频道',
                          value: _kidChannels.isEmpty
                              ? '未选择'
                              : _kidChannelsSummary(),
                          onSelect: _onPickChannels,
                        ),
                        CustomSettingsActionTile(
                          leading: const Icon(Icons.password_rounded),
                          title: _kidHasPin ? '修改儿童模式 PIN' : '设置儿童模式 PIN',
                          onSelect: _onChangePin,
                        ),
                      ],
                    ),
                    SizedBox(height: 18 * ui),
                    CustomSettingsPanel(
                      children: [
                        CustomSettingsSwitchTile(
                          leading: const Icon(IconFont.danmushezhi),
                          title: '弹幕设置-是否开启弹幕',
                          value: _danmu,
                          autofocus: true,
                          onChanged: (value) => setState(() {
                            Settings.setBool(Settings.pathDanmuSwitch, value);
                            _danmu = value;
                          }),
                        ),
                        CustomSettingsDropdownTile<int>(
                          leading: const Icon(IconFont.danmushezhi),
                          title: '弹幕屏蔽权重：值越大弹幕越少',
                          value: _danmuBlockWeight,
                          items: List<int>.generate(
                            11,
                            (int index) => index,
                            growable: false,
                          ),
                          onChanged: (value) => setState(() {
                            Settings.setInt(
                              Settings.pathDanmuBlockWeightSwitch,
                              value,
                            );
                            _danmuBlockWeight = value;
                          }),
                        ),
                        CustomSettingsDropdownTile<int>(
                          leading: const Icon(IconFont.danmushezhi),
                          title: '弹幕字体大小',
                          value: _danmuFontSize,
                          items: const [16, 18, 20, 22, 25, 28, 30, 36],
                          onChanged: (value) => setState(() {
                            Settings.setInt(Settings.pathDanmuFontSize, value);
                            _danmuFontSize = value;
                          }),
                        ),
                        CustomSettingsSwitchTile(
                          leading: const Icon(IconFont.ha),
                          title: '播放设置-是否开启硬解',
                          value: _ha,
                          onChanged: (value) => setState(() {
                            Settings.setBool(Settings.pathHASwitch, value);
                            _ha = value;
                          }),
                        ),
                        CustomSettingsDropdownTile<VideoOutputDrivers>(
                          leading: const Icon(Icons.video_settings_rounded),
                          title: '播放设置-输出驱动',
                          value: _vo,
                          items: VideoOutputDrivers.values,
                          onChanged: (value) => setState(() {
                            Settings.setString(
                              Settings.pathVOSwitch,
                              value.value,
                            );
                            _vo = value;
                          }),
                        ),
                        CustomSettingsDropdownTile<HardwareVideoDecoder>(
                          leading: const Icon(Icons.video_stable_rounded),
                          title: '播放设置-硬解方式',
                          value: _hwdec,
                          items: HardwareVideoDecoder.values,
                          onChanged: (value) => setState(() {
                            Settings.setString(
                              Settings.pathHwdecSwitch,
                              value.value,
                            );
                            _hwdec = value;
                          }),
                        ),
                      ],
                    ),
                    SizedBox(height: 18 * ui),
                    CustomSettingsPanel(
                      children: [
                        CustomSettingsActionTile(
                          leading: const Icon(Icons.account_circle_rounded),
                          title: '哔哩哔哩账号',
                          value: loginInfoNotifier.value.nickname ?? '未登录',
                          onSelect: () {
                            showQrLoginDialog(context);
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.only(bottom: 20 * ui),
                child: Text(
                  'v$_version',
                  style: TextStyle(
                    fontSize: 12 * ui,
                    color: Colors.grey.shade500,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
