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
import 'package:flutter/services.dart';
import 'package:get/get.dart';

// 儿童模式：挑选允许观看的频道
//
// 两条来源：
//   1. 我的关注   —— 直接读 B 站的关注列表，可按关注分组筛
//   2. 搜索 UP 主 —— 关键字联网搜索，不需要登录，也能加没关注的 UP
// 两条都支持汉字 / 全拼 / 首字母过滤，选择状态跨来源、跨分组保留。

class KidChannelsPage extends StatefulWidget {
  final List<KidChannel> selected;

  const KidChannelsPage({super.key, required this.selected});

  @override
  State<KidChannelsPage> createState() => _KidChannelsPageState();
}

// 全部关注用 -1 占位，避免和 tagid=0（默认分组）冲突
const _tagAll = -1;

// 搜索为空时给的快捷入口：都是 B 站上真实存在的科普/自然纪录片向大号，
// 一键加入白名单，省得用遥控器一个字母一个字母敲。
//
// 特意避开了「哔哩哔哩纪录片」这类官方号：它家的稿件绝大多数是付费纪录片，
// 未开通会员时取不到播放地址（playurl -404），点进去只会黑屏。
const _suggested = <KidChannel>[
  KidChannel(
    mid: 326427334,
    name: '星球研究所',
    avatar: 'https://i1.hdslb.com/bfs/face/'
        '9840d62117e6d9508da58db8796fc7f443ca8fb5.jpg',
  ),
  KidChannel(
    mid: 2000819931,
    name: '中国国家地理',
    avatar: 'https://i0.hdslb.com/bfs/face/'
        '225b6e8829d6c60d6846dca00a220b377b7a0d74.jpg',
  ),
  KidChannel(
    mid: 348403132,
    name: 'Discovery探索频道',
    avatar: 'https://i1.hdslb.com/bfs/face/'
        'c29dfa8fd1c9dc585d2b8767c5a54707d218a2c4.jpg',
  ),
  KidChannel(
    mid: 14804670,
    name: '无穷小亮的科普日常',
    avatar: 'https://i0.hdslb.com/bfs/face/'
        '6de12181ed59518fc7beff2046fb3218d50206cc.jpg',
  ),
];

class _KidChannelsPageState extends State<KidChannelsPage> {
  bool _loadingUps = true;
  String? _error;

  // 关注来源
  List<FollowTag> _tags = const [];
  List<UserInfo> _ups = const [];
  int _selectedTag = _tagAll;

  // 搜索来源
  bool _searchMode = false;
  bool _searching = false;
  List<UserInfo> _found = const [];
  String? _searchError;

  late final Set<int> _selected;
  // mid -> 频道信息，切分组/切来源后仍能拼回完整白名单
  final Map<int, KidChannel> _picked = {};

  final _searchCtl = TextEditingController();
  final _searchFocus = FocusNode();
  final _scrollCtl = ScrollController();
  String _keyword = '';
  String _lastQuery = '';

  // 拼音检索键缓存，避免每次输入重算
  final Map<int, SearchKey> _searchKeys = {};

  @override
  void initState() {
    super.initState();
    _selected = widget.selected.map((e) => e.mid).toSet();
    for (final c in widget.selected) {
      _picked[c.mid] = c;
    }
    // 没登录就没什么关注列表可用，直接落到搜索模式
    _searchMode = (loginInfoNotifier.value.mid ?? 0) <= 0;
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
        _error = null;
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
    final pool = _searchMode ? _found : _ups;
    if (_keyword.trim().isEmpty || _searchMode) return pool;
    return pool.where((u) => _keyOf(u).matches(_keyword)).toList();
  }

  void _toggleMid(int mid, String name, String avatar) {
    setState(() {
      if (_selected.contains(mid)) {
        _selected.remove(mid);
        _picked.remove(mid);
      } else {
        _selected.add(mid);
        _picked[mid] = KidChannel(mid: mid, name: name, avatar: avatar);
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
    setState(() {
      _keyword = value;
      // 搜索模式下改了关键字就丢掉上一轮结果，避免"词变了列表还是旧的"
      if (_searchMode && value.trim() != _lastQuery) {
        _found = const [];
        _searchError = null;
      }
    });
    if (_scrollCtl.hasClients) {
      _scrollCtl.jumpTo(0);
    }
  }

  // 搜索 UP 主：已登录时先在关注列表里找，本地没有才联网
  Future<void> _doSearch() async {
    final kw = _keyword.trim();
    if (kw.isEmpty) {
      setState(() {
        _found = const [];
        _searchError = null;
      });
      return;
    }
    setState(() {
      _searching = true;
      _searchError = null;
      _searchMode = true;
      _lastQuery = kw;
      _found = const [];
    });
    try {
      final users = await searchUsers(kw);
      if (!mounted) return;
      setState(() {
        _found = users;
        _searching = false;
        _searchError = users.isEmpty ? '没搜到「$kw」，换个关键字试试' : null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _searchError = '搜索失败，请检查网络后重试';
      });
    }
  }

  void _switchSource(bool searchMode) {
    if (_searchMode == searchMode) return;
    setState(() {
      _searchMode = searchMode;
      _searchError = null;
      _found = const [];
      _keyword = '';
      _searchCtl.clear();
    });
    if (!searchMode && _ups.isEmpty && _selfMid > 0) {
      _loadUps();
    }
  }

  // 电视上 TextField 会把方向键当成"移动光标"吃掉，焦点再也跳不出去。
  // 这里在上下两个方向主动放行：交给几何方向找相邻的可聚焦控件（下方就是结果列表）。
  KeyEventResult _onSearchKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final dir = key == LogicalKeyboardKey.arrowDown
        ? TraversalDirection.down
        : key == LogicalKeyboardKey.arrowUp
            ? TraversalDirection.up
            : null;
    if (dir == null) return KeyEventResult.ignored;
    _moveFocusFromSearch(dir);
    return KeyEventResult.handled;
  }

  // 把焦点从搜索框移出去；失焦的同时软键盘会收起，不挡列表
  void _moveFocusFromSearch(TraversalDirection dir) {
    if (!_searchFocus.hasFocus) return;
    final moved = _searchFocus.focusInDirection(dir);
    if (moved) return;
    // 几何方向找不到（比如列表为空只剩提示文字）就退回顺序遍历
    final scope = FocusScope.of(context);
    if (dir == TraversalDirection.down) {
      scope.nextFocus();
    } else {
      scope.previousFocus();
    }
  }

  // 搜索有结果时把焦点送到第一条，并强制收起软键盘。
  // 系统输入法（盒子上是搜狗 TV 版）会一直霸占输入焦点，方向键根本到不了列表，
  // 只靠焦点转移不一定能让它收起来，所以这里再显式 hide 一次。
  void _focusFirstResult() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_searchFocus.hasFocus && _visibleUps.isNotEmpty) {
        _moveFocusFromSearch(TraversalDirection.down);
      }
      SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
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
            _buildHeader(ui),
            SizedBox(height: 12 * ui),
            _buildSourceRow(ui),
            SizedBox(height: 12 * ui),
            _buildSearchRow(ui),
            if (!_searchMode && _tags.isNotEmpty) ...[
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

  // 来源切换：我的关注 / 搜索 UP 主
  Widget _buildSourceRow(double ui) {
    return Row(
      children: [
        _buildSourceChip(ui, '我的关注', false),
        SizedBox(width: 10 * ui),
        _buildSourceChip(ui, '搜索 UP 主', true),
        SizedBox(width: 16 * ui),
        Expanded(
          child: Text(
            _searchMode
                ? '搜索不需要登录，能加没关注的 UP；搜索框里按确定开始搜'
                : (_selfMid > 0 ? '按关注分组快速定位' : '未登录，关注列表不可用，请用右边的搜索'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 18 * ui, color: Colors.grey.shade600),
          ),
        ),
      ],
    );
  }

  Widget _buildSourceChip(double ui, String label, bool forSearch) {
    final active = _searchMode == forSearch;
    return DpadFocusable(
      onSelect: () => _switchSource(forSearch),
      builder: pinkFocusEffect(
        ui: ui,
        radius: 24 * ui,
        backgroundColor: active
            ? biliPink.withValues(alpha: 0.9)
            : Colors.white.withValues(alpha: 0.72),
        focusedBackgroundColor: active ? biliPink : Colors.white,
        // 选中态的 chip 底色本身就是粉色，光靠描边看不出焦点；
        // 再放大一点，遥控器一扫就知道焦点在哪
        scale: 1.04,
      ),
      child: Container(
        height: 48 * ui,
        padding: EdgeInsets.symmetric(horizontal: 24 * ui),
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

  Widget _buildSearchRow(double ui) {
    return ListenableBuilder(
      listenable: _searchFocus,
      builder: (context, _) => Row(
        children: [
          Expanded(
            child: buildPinkFocusEffect(
              ui: ui,
              radius: 30 * ui,
              isFocused: _searchFocus.hasFocus,
              backgroundColor: Colors.white.withValues(alpha: 0.92),
              focusedBackgroundColor: Colors.white,
              scale: 1.01,
              child: SizedBox(
                height: 68 * ui,
                // 占位文字手工画在 Stack 里：交给 TextField 的 hint 会被
                // prefixIcon + 固定高度挤到框外（在电视上很明显）
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    if (_keyword.isEmpty)
                      Padding(
                        padding: EdgeInsets.only(
                          left: 64 * ui,
                          right: 24 * ui,
                        ),
                        child: Text(
                          _searchMode
                              ? '输入 UP 名称，按确定搜索'
                              : '搜索频道（汉字 / 拼音 / 首字母）',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 20 * ui,
                            color: Colors.grey.shade500,
                          ),
                        ),
                      ),
                    Row(
                      children: [
                        SizedBox(width: 24 * ui),
                        Icon(
                          Icons.search_rounded,
                          size: 28 * ui,
                          color: biliPink,
                        ),
                        SizedBox(width: 12 * ui),
                        Expanded(
                          // canRequestFocus:false——只是挂在冒泡链上拦方向键，
                          // 不参与焦点竞争，实际编辑焦点仍归下面的 TextField
                          child: Focus(
                            canRequestFocus: false,
                            skipTraversal: true,
                            onKeyEvent: _onSearchKey,
                            child: TextField(
                              controller: _searchCtl,
                              focusNode: _searchFocus,
                              textAlignVertical: TextAlignVertical.center,
                              cursorColor: biliPink,
                              style: TextStyle(
                                fontSize: 22 * ui,
                                color: Colors.black87,
                              ),
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: EdgeInsets.zero,
                              ),
                              textInputAction: TextInputAction.search,
                              onChanged: _onSearchChanged,
                              onSubmitted: (_) {
                                // 「我的关注」是本地过滤，词一变列表就已经刷新了，
                                // 直接把焦点交给结果；搜索模式还要等接口回来
                                if (!_searchMode) {
                                  _focusFirstResult();
                                  return;
                                }
                                _doSearch().then((_) {
                                  if (!mounted) return;
                                  _focusFirstResult();
                                });
                              },
                            ),
                          ),
                        ),
                        if (_keyword.isNotEmpty)
                          IconButton(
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
                        SizedBox(width: 16 * ui),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_searchMode) ...[
            SizedBox(width: 12 * ui),
            _buildAction(
              ui,
              '搜索',
              _doSearch,
              primary: _keyword.trim().isNotEmpty,
            ),
          ],
        ],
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
        // 选中态的 chip 底色本身就是粉色，光靠描边看不出焦点；
        // 再放大一点，遥控器一扫就知道焦点在哪
        scale: 1.04,
      ),
      child: Container(
        height: 48 * ui,
        padding: EdgeInsets.symmetric(horizontal: 20 * ui),
        decoration: BoxDecoration(
          color: active ? biliPink : Colors.white.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(24 * ui),
        ),
        // widthFactor:1——Wrap 给的是"最多占满一行"，不加这个每个分组会被
        // Center 撑成通栏长条
        child: Center(
          widthFactor: 1,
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
    if (_searchMode) return _buildSearchBody(ui);
    if (_loadingUps) {
      return Center(child: buildLoadingStyle1());
    }
    if (_selfMid <= 0) {
      return _hint(ui, '还没登录哔哩哔哩账号\n切到「搜索 UP 主」可以直接按名字加频道');
    }
    if (_error != null) {
      return _hint(ui, _error!);
    }
    final list = _visibleUps;
    if (list.isEmpty) {
      return _hint(
        ui,
        _keyword.trim().isEmpty
            ? '这个分组没有关注任何人'
            : '没搜到匹配「$_keyword」的频道\n可以试试拼音首字母，比如“ysjf”',
      );
    }
    return ListView.builder(
      controller: _scrollCtl,
      itemCount: list.length,
      itemBuilder: (context, index) => _buildRow(ui, list[index]),
    );
  }

  Widget _buildSearchBody(double ui) {
    if (_searching) {
      return Center(child: buildLoadingStyle1());
    }
    if (_searchError != null) {
      return _hint(ui, _searchError!);
    }
    if (_keyword.trim().isEmpty) {
      return _buildSuggest(ui);
    }
    final list = _visibleUps;
    if (list.isEmpty) {
      return _hint(ui, '输完按键盘上的「搜索」，或按返回键收起键盘\n再按方向键下就能挑结果了');
    }
    return ListView.builder(
      controller: _scrollCtl,
      itemCount: list.length,
      itemBuilder: (context, index) => _buildRow(ui, list[index]),
    );
  }

  Widget _hint(double ui, String text) {
    return Center(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 22 * ui,
          height: 1.6,
          color: Colors.grey.shade600,
        ),
      ),
    );
  }

  // 关键词为空时的快捷入口
  Widget _buildSuggest(double ui) {
    return ListView(
      controller: _scrollCtl,
      children: [
        Padding(
          padding: EdgeInsets.only(bottom: 12 * ui),
          child: Text(
            '纪录片 / 科普热门频道（直接点选，不用打字）',
            style: TextStyle(
              fontSize: 20 * ui,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade700,
            ),
          ),
        ),
        for (final c in _suggested)
          Padding(
            padding: EdgeInsets.only(bottom: 10 * ui),
            child: _buildChannelRow(ui, c.mid, c.name, c.avatar),
          ),
      ],
    );
  }

  Widget _buildRow(double ui, UserInfo up) {
    return Padding(
      padding: EdgeInsets.only(bottom: 10 * ui),
      child: _buildChannelRow(ui, up.mid, up.name, up.avatar),
    );
  }

  Widget _buildChannelRow(double ui, int mid, String name, String avatar) {
    final checked = _selected.contains(mid);
    return DpadFocusable(
      onSelect: () => _toggleMid(mid, name, avatar),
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
            BilibiliAvatar(avatar, radius: 28 * ui),
            SizedBox(width: 16 * ui),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 24 * ui, color: Colors.black87),
              ),
            ),
            Icon(
              checked ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
              size: 34 * ui,
              color: checked ? biliPink : Colors.grey.shade400,
            ),
          ],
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
