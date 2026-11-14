import 'package:blt/apis/bilibili/user.dart';
import 'package:blt/consts/color.dart';
import 'package:blt/storages/auth.dart';
import 'package:blt/storages/kid.dart';
import 'package:blt/utils/pinyin.dart';
import 'package:blt/utils/ui_scale.dart';
import 'package:blt/widgets/bilibili_image.dart';
import 'package:blt/widgets/loading.dart';
import 'package:blt/widgets/pink_style.dart';
import 'package:dpad/dpad.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

// 儿童模式：挑选允许观看的频道
//
// 相比第一版只平铺一个关注列表，这里补了三件事：
//   1. 搜索框：支持汉字、全拼、拼音首字母
//   2. 关注分组：直接按 B 站的分组筛，几百个关注也能快速定位
//   3. 已选状态跨分组保留（不会因为切分组丢选择）
class KidChannelsPage extends StatefulWidget {
  final List<KidChannel> selected;

  const KidChannelsPage({super.key, required this.selected});

  @override
  State<KidChannelsPage> createState() => _KidChannelsPageState();
}

// 全部关注用 -1 占位，避免和 tagid=0（默认分组）冲突
const _tagAll = -1;

class _KidChannelsPageState extends State<KidChannelsPage> {
  bool _loadingUps = true;
  String? _error;

  List<FollowTag> _tags = const [];
  List<UserInfo> _ups = const [];
  int _selectedTag = _tagAll;

  late final Set<int> _selected;
  // mid -> 频道信息，切分组后仍能拼回完整白名单
  final Map<int, KidChannel> _picked = {};

  final _searchCtl = TextEditingController();
  final _searchFocus = FocusNode();
  final _scrollCtl = ScrollController();
  String _keyword = '';

  // 拼音检索键缓存，避免每次输入重算
  final Map<int, SearchKey> _searchKeys = {};

  @override
  void initState() {
    super.initState();
    _selected = widget.selected.map((e) => e.mid).toSet();
    for (final c in widget.selected) {
      _picked[c.mid] = c;
    }
    _loadTags();
    _loadUps();
  }

  @override
  void dispose() {
    _searchCtl.dispose();
    _searchFocus.dispose();
    _scrollCtl.dispose();
    super.dispose();
  }

  int get _selfMid => loginInfoNotifier.value.mid ?? 0;

  Future<void> _loadTags() async {
    if (_selfMid <= 0) return;
    try {
      final tags = await getFollowTags();
      if (!mounted) return;
      setState(() => _tags = tags);
    } catch (_) {
      // 分组拿不到不影响主流程，静默降级为"全部关注"
    }
  }

  Future<void> _loadUps() async {
    if (_selfMid <= 0) {
      setState(() {
        _loadingUps = false;
        _error = '请先登录账号，再设置允许观看的频道';
      });
      return;
    }
    setState(() {
      _loadingUps = true;
      _error = null;
    });
    try {
      final List<UserInfo> ups;
      if (_selectedTag == _tagAll) {
        ups = await getFollowings(mid: _selfMid);
      } else {
        // 分组内通常几十到几百人，逐页拉到不满页为止
        final all = <UserInfo>[];
        for (var pn = 1; pn <= 20; pn++) {
          final page = await getFollowingsByTag(_selectedTag, pn: pn, ps: 50);
          if (page.isEmpty) break;
          all.addAll(page);
          if (page.length < 50) break;
        }
        ups = all;
      }
      if (!mounted) return;
      setState(() {
        _ups = ups;
        _loadingUps = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingUps = false;
        _error = '读取关注列表失败，请检查网络后重试';
      });
    }
  }

  SearchKey _keyOf(UserInfo u) {
    return _searchKeys.putIfAbsent(u.mid, () => SearchKey.of(u.name));
  }

  List<UserInfo> get _visibleUps {
    if (_keyword.trim().isEmpty) return _ups;
    return _ups.where((u) => _keyOf(u).matches(_keyword)).toList();
  }

  void _toggle(UserInfo up) {
    setState(() {
      if (_selected.contains(up.mid)) {
        _selected.remove(up.mid);
        _picked.remove(up.mid);
      } else {
        _selected.add(up.mid);
        _picked[up.mid] = KidChannel(
          mid: up.mid,
          name: up.name,
          avatar: up.avatar,
        );
      }
    });
  }

  void _selectAllVisible(bool all) {
    setState(() {
      for (final u in _visibleUps) {
        if (all) {
          _selected.add(u.mid);
          _picked[u.mid] = KidChannel(
            mid: u.mid,
            name: u.name,
            avatar: u.avatar,
          );
        } else {
          _selected.remove(u.mid);
          _picked.remove(u.mid);
        }
      }
    });
  }

  void _save() {
    // 按 mid 升序输出，保证结果稳定
    final mids = _selected.toList()..sort();
    final result = <KidChannel>[];
    for (final mid in mids) {
      final c = _picked[mid];
      if (c != null) result.add(c);
    }
    Navigator.of(context).pop(result);
  }

  void _onSearchChanged(String value) {
    setState(() => _keyword = value);
    if (_scrollCtl.hasClients) {
      _scrollCtl.jumpTo(0);
    }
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
            _buildHeader(ui),
            SizedBox(height: 14 * ui),
            _buildSearchRow(ui),
            if (_tags.isNotEmpty) ...[
              SizedBox(height: 12 * ui),
              _buildTagRow(ui),
            ],
            SizedBox(height: 12 * ui),
            Expanded(child: _buildBody(ui)),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(double ui) {
    return Row(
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
        _buildAction(ui, '全选本页', () => _selectAllVisible(true)),
        SizedBox(width: 10 * ui),
        _buildAction(ui, '清空本页', () => _selectAllVisible(false)),
        SizedBox(width: 10 * ui),
        _buildAction(ui, '保存', _save, primary: true),
      ],
    );
  }

  Widget _buildSearchRow(double ui) {
    return ListenableBuilder(
      listenable: _searchFocus,
      builder: (context, _) => buildPinkFocusEffect(
        ui: ui,
        radius: 30 * ui,
        isFocused: _searchFocus.hasFocus,
        backgroundColor: Colors.white.withValues(alpha: 0.92),
        focusedBackgroundColor: Colors.white,
        scale: 1.01,
        child: SizedBox(
          height: 60 * ui,
          child: TextField(
            controller: _searchCtl,
            focusNode: _searchFocus,
            textAlignVertical: TextAlignVertical.center,
            cursorColor: biliPink,
            style: TextStyle(fontSize: 22 * ui, color: Colors.black87),
            decoration: InputDecoration(
              border: InputBorder.none,
              prefixIcon: Icon(
                Icons.search_rounded,
                size: 28 * ui,
                color: biliPink,
              ),
              hintText: '搜索频道：汉字 / 全拼 / 首字母，如“纪录片”或“jlp”',
              hintStyle: TextStyle(
                fontSize: 20 * ui,
                color: Colors.grey.shade500,
              ),
              contentPadding: EdgeInsets.zero,
              suffixIcon: _keyword.isEmpty
                  ? null
                  : IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        size: 26 * ui,
                        color: Colors.grey.shade500,
                      ),
                      onPressed: () {
                        _searchCtl.clear();
                        _onSearchChanged('');
                      },
                    ),
            ),
            onChanged: _onSearchChanged,
          ),
        ),
      ),
    );
  }

  Widget _buildTagRow(double ui) {
    return Wrap(
      spacing: 10 * ui,
      runSpacing: 10 * ui,
      children: [
        _buildTagChip(ui, '全部关注', _tagAll),
        for (final tag in _tags)
          _buildTagChip(
            ui,
            tag.count > 0 ? '${tag.name}（${tag.count}）' : tag.name,
            tag.tagId,
          ),
      ],
    );
  }

  Widget _buildTagChip(double ui, String label, int tagId) {
    final active = _selectedTag == tagId;
    return DpadFocusable(
      onSelect: () {
        if (_selectedTag == tagId) return;
        setState(() {
          _selectedTag = tagId;
          _ups = const [];
          _keyword = '';
          _searchCtl.clear();
        });
        _loadUps();
      },
      builder: pinkFocusEffect(
        ui: ui,
        radius: 24 * ui,
        backgroundColor: active
            ? biliPink.withValues(alpha: 0.9)
            : Colors.white.withValues(alpha: 0.72),
        focusedBackgroundColor: active ? biliPink : Colors.white,
      ),
      child: Container(
        height: 48 * ui,
        padding: EdgeInsets.symmetric(horizontal: 20 * ui),
        decoration: BoxDecoration(
          color: active ? biliPink : Colors.white.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(24 * ui),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 20 * ui,
              fontWeight: active ? FontWeight.bold : FontWeight.w500,
              color: active ? Colors.white : Colors.black87,
            ),
          ),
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
        padding: EdgeInsets.symmetric(horizontal: 22 * ui),
        decoration: BoxDecoration(
          gradient: primary ? pinkGradient : null,
          color: primary ? null : Colors.white.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(28 * ui),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 21 * ui,
              fontWeight: primary ? FontWeight.bold : FontWeight.w500,
              color: primary ? Colors.white : Colors.black87,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(double ui) {
    if (_loadingUps) {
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
    final list = _visibleUps;
    if (list.isEmpty) {
      return Center(
        child: Text(
          _keyword.trim().isEmpty
              ? '这个分组没有关注任何人'
              : '没搜到匹配「$_keyword」的频道\n可以试试拼音首字母，比如“ysjf”',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 22 * ui,
            height: 1.6,
            color: Colors.grey.shade600,
          ),
        ),
      );
    }
    return ListView.builder(
      controller: _scrollCtl,
      itemCount: list.length,
      itemBuilder: (context, index) => _buildRow(ui, list[index]),
    );
  }

  Widget _buildRow(double ui, UserInfo up) {
    final checked = _selected.contains(up.mid);
    return Padding(
      padding: EdgeInsets.only(bottom: 10 * ui),
      child: DpadFocusable(
        onSelect: () => _toggle(up),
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
