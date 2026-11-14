import 'package:blt/apis/bilibili/user.dart';
import 'package:blt/consts/color.dart';
import 'package:blt/storages/auth.dart';
import 'package:blt/storages/kid.dart';
import 'package:blt/utils/ui_scale.dart';
import 'package:blt/widgets/bilibili_image.dart';
import 'package:blt/widgets/loading.dart';
import 'package:blt/widgets/pink_style.dart';
import 'package:dpad/dpad.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

// 儿童模式：挑选允许观看的频道（来源于关注列表）
// 关闭时返回 null，保存时返回新的白名单
class KidChannelsPage extends StatefulWidget {
  final List<KidChannel> selected;

  const KidChannelsPage({super.key, required this.selected});

  @override
  State<KidChannelsPage> createState() => _KidChannelsPageState();
}

class _KidChannelsPageState extends State<KidChannelsPage> {
  bool _loading = true;
  String? _error;
  List<UserInfo> _ups = const [];
  late final Set<int> _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.selected.map((e) => e.mid).toSet();
    _load();
  }

  Future<void> _load() async {
    final mid = loginInfoNotifier.value.mid;
    if (mid == null || mid <= 0) {
      setState(() {
        _loading = false;
        _error = '请先登录账号，再设置允许观看的频道';
      });
      return;
    }
    try {
      final ups = await getFollowings(mid: mid);
      if (!mounted) return;
      setState(() {
        _ups = ups;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '读取关注列表失败，请检查网络后重试';
      });
    }
  }

  void _toggle(int mid) {
    setState(() {
      if (_selected.contains(mid)) {
        _selected.remove(mid);
      } else {
        _selected.add(mid);
      }
    });
  }

  void _save() {
    final result = _ups
        .where((u) => _selected.contains(u.mid))
        .map((u) => KidChannel(mid: u.mid, name: u.name))
        .toList();
    Navigator.of(context).pop(result);
  }

  void _selectAll(bool all) {
    setState(() {
      _selected.clear();
      if (all) {
        _selected.addAll(_ups.map((e) => e.mid));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: pageBackgroundGradient),
        padding: EdgeInsets.fromLTRB(30 * ui, 24 * ui, 30 * ui, 20 * ui),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                DpadFocusable(
                  autofocus: true,
                  onSelect: () => Navigator.of(context).pop(),
                  builder: pinkFocusEffect(ui: ui, radius: 30 * ui),
                  child: Container(
                    width: 60 * ui,
                    height: 60 * ui,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.72),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.arrow_back_rounded,
                      size: 32 * ui,
                      color: Colors.black87,
                    ),
                  ),
                ),
                SizedBox(width: 18 * ui),
                Expanded(
                  child: Text(
                    '允许观看的频道（已选 ${_selected.length}）',
                    style: TextStyle(
                      fontSize: 28 * ui,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                ),
                _buildAction(ui, '全选', () => _selectAll(true)),
                SizedBox(width: 12 * ui),
                _buildAction(ui, '全不选', () => _selectAll(false)),
                SizedBox(width: 12 * ui),
                _buildAction(ui, '保存', _save, primary: true),
              ],
            ),
            SizedBox(height: 16 * ui),
            Expanded(child: _buildBody(ui)),
          ],
        ),
      ),
    );
  }

  Widget _buildAction(
    double ui,
    String label,
    VoidCallback onTap, {
    bool primary = false,
  }) {
    return DpadFocusable(
      onSelect: onTap,
      builder: pinkFocusEffect(
        ui: ui,
        radius: 28 * ui,
        backgroundColor: primary ? null : Colors.white.withValues(alpha: 0.72),
        focusedBackgroundColor: primary ? null : Colors.white,
      ),
      child: Container(
        height: 56 * ui,
        padding: EdgeInsets.symmetric(horizontal: 26 * ui),
        decoration: BoxDecoration(
          gradient: primary ? pinkGradient : null,
          color: primary ? null : Colors.white.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(28 * ui),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 22 * ui,
              fontWeight: primary ? FontWeight.bold : FontWeight.w500,
              color: primary ? Colors.white : Colors.black87,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(double ui) {
    if (_loading) {
      return Center(child: buildLoadingStyle1());
    }
    if (_error != null) {
      return Center(
        child: Text(
          _error!,
          style: TextStyle(fontSize: 22 * ui, color: Colors.grey.shade600),
        ),
      );
    }
    if (_ups.isEmpty) {
      return Center(
        child: Text(
          '关注列表为空，请先在哔哩哔哩客户端关注要允许的 UP 主',
          style: TextStyle(fontSize: 22 * ui, color: Colors.grey.shade600),
        ),
      );
    }
    return ListView.builder(
      itemCount: _ups.length,
      itemBuilder: (context, index) => _buildRow(ui, _ups[index]),
    );
  }

  Widget _buildRow(double ui, UserInfo up) {
    final checked = _selected.contains(up.mid);
    return Padding(
      padding: EdgeInsets.only(bottom: 10 * ui),
      child: DpadFocusable(
        onSelect: () => _toggle(up.mid),
        builder: pinkFocusEffect(
          ui: ui,
          radius: 18 * ui,
          backgroundColor: Colors.white.withValues(alpha: 0.72),
          focusedBackgroundColor: Colors.white,
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 20 * ui, vertical: 12 * ui),
          child: Row(
            children: [
              BilibiliAvatar(up.avatar, radius: 28 * ui),
              SizedBox(width: 16 * ui),
              Expanded(
                child: Text(
                  up.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 24 * ui, color: Colors.black87),
                ),
              ),
              Icon(
                checked
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked,
                size: 34 * ui,
                color: checked ? biliPink : Colors.grey.shade400,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// 打开频道选择页并返回新的白名单
Future<List<KidChannel>?> pickKidChannels(List<KidChannel> selected) async {
  final result = await Get.to<List<KidChannel>>(
    () => KidChannelsPage(selected: selected),
  );
  return result;
}
