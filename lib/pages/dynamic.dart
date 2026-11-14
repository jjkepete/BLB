import 'dart:async';

import 'package:blt/apis/bilibili/dynamic.dart';
import 'package:blt/apis/bilibili/space.dart';
import 'package:blt/apis/bilibili/toview.dart';
import 'package:blt/apis/bilibili/user.dart' show UserInfo;
import 'package:blt/consts/assets.dart';
import 'package:blt/models/video.dart' show MediaCardInfo;
import 'package:blt/pages/video_detail.dart';
import 'package:blt/storages/auth.dart';
import 'package:blt/storages/kid.dart';
import 'package:blt/utils/ui_scale.dart';
import 'package:blt/widgets/bilibili_image.dart';
import 'package:blt/widgets/loading.dart';
import 'package:blt/widgets/side_panel.dart';
import 'package:blt/widgets/tooltip.dart';
import 'package:blt/widgets/video_grid_view.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class DynamicPage extends StatefulWidget {
  final ValueNotifier<int> _tappedListener;

  const DynamicPage(this._tappedListener, {super.key});

  @override
  State<DynamicPage> createState() => _DynamicPageState();
}

final _dynamicAvatarMockUp = UserInfo(mid: -1, name: '全部动态', avatar: '');

class _DynamicPageState extends State<DynamicPage> {
  int _offset = 0;
  int _page = 1; // 儿童模式：UP 投稿列表的当前页
  int? _selectedMid;
  int _loadSeq = 0;
  final List<UserInfo> _ups = [];
  late final VideoGridViewProvider _provider;
  final _upListScrollCtl = ScrollController();

  @override
  void initState() {
    super.initState();
    _provider = VideoGridViewProvider(onLoad: _onLoad);
    widget._tappedListener.addListener(_onRefresh);
    _fetchUpList();
  }

  @override
  void dispose() {
    widget._tappedListener.removeListener(_onRefresh);
    _provider.dispose();
    _upListScrollCtl.dispose();
    super.dispose();
  }

  Future<void> _fetchUpList() async {
    final kid = kidNotifier.value;
    // 儿童模式：直接把白名单当作频道列表。
    // 不用 portal —— 它只返回"最近发过动态的 UP"，白名单里没发动态的 UP 会被漏掉，
    // 表现就是右侧频道栏空白、点了也拿不到内容。
    if (kid.enable) {
      setState(() {
        _ups.clear();
        for (final c in kid.channels) {
          _ups.add(UserInfo(mid: c.mid, name: c.name, avatar: c.avatar));
        }
        _selectedMid = _ups.isEmpty ? null : _ups.first.mid;
        _page = 1;
      });
      if (_ups.isNotEmpty) {
        await _refreshVideos();
      }
      return;
    }
    try {
      final portal = await getDynamicPortal();
      if (!mounted) return;
      setState(() {
        _ups.clear();
        _ups.add(_dynamicAvatarMockUp);
        _ups.addAll(portal.ups);
      });
    } catch (e) {
      if (!mounted) return;
      showAppError(context, e);
    }
  }

  Future<void> _onRefresh() async {
    // 儿童模式没有"全部动态"入口，刷新时保持当前频道不变
    if (!kidNotifier.value.enable && _selectedMid != null) {
      setState(() {
        _selectedMid = null;
      });
    }
    if (_upListScrollCtl.hasClients && _upListScrollCtl.offset != 0) {
      _upListScrollCtl.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.linear,
      );
    }
    await Future.wait([_fetchUpList(), _refreshVideos()]);
  }

  Future<(List<MediaCardInfo>, bool)> _onLoad({
    bool isFetchMore = false,
  }) async {
    final kid = kidNotifier.value;

    // 儿童模式拉的是公开的 UP 投稿列表，不需要登录也能看，
    // 所以这个登录拦截只对"关注动态流"生效。
    if (!loginInfoNotifier.value.isLogin && !kid.enable) {
      return (List<MediaCardInfo>.empty(growable: false), false);
    }

    // 儿童模式：拉的是该 UP 的投稿视频，而不是"关注动态流"。
    // 动态流里 UP 没发图文动态就没有条目，这也是之前"选了频道却什么都没有"的根因。
    if (kid.enable) {
      final mid = _selectedMid;
      if (mid == null || mid <= 0) {
        return (List<MediaCardInfo>.empty(growable: false), false);
      }
      final seq = ++_loadSeq;
      final wantPage = isFetchMore ? _page + 1 : 1;
      final resp = await listSpaceVideos(mid: mid, page: wantPage);
      if (seq != _loadSeq) {
        return (List<MediaCardInfo>.empty(growable: false), false);
      }
      _page = resp.page;
      return (resp.videos, resp.hasMore);
    }

    // 儿童模式未选频道时不发请求，直接空列表
    if (kid.enable && kid.channels.isEmpty) {
      return (List<MediaCardInfo>.empty(growable: false), false);
    }

    // 丢弃过期请求：仅最新一次请求可以提交offset与数据
    final seq = ++_loadSeq;
    final resp = await listDynamic(offset: _offset, mid: _selectedMid);
    if (seq != _loadSeq) {
      return (List<MediaCardInfo>.empty(growable: false), false);
    }
    _offset = resp.offset;
    // 儿童模式下按白名单再过滤一遍，防止"全部动态"混入其他 UP
    return (filterByKid(resp.medias, (m) => m.userMid), resp.hasMore);
  }

  void _onUpSelected(int? mid) {
    // “全部动态”用-1占位，实际请求时不传host_mid
    final selectedMid = (mid ?? 0) <= 0 ? null : mid;
    if (_selectedMid == selectedMid) {
      // 刷新视频
      _refreshVideos();
      return;
    }
    // 更换up主并刷新
    setState(() {
      _selectedMid = selectedMid;
      _page = 1;
    });
    _refreshVideos();
  }

  Future<void> _refreshVideos() async {
    _offset = 0;
    await _provider.refresh();
  }

  void _onVideoTapped(_, MediaCardInfo video) {
    // cid 一并带上：投稿列表里的稿件不少是纪录片/番剧正片，
    // 只给 avid 时详情页要再查一次 view 才能拿到 cid，播放地址容易 404
    Get.to(
      () => VideoDetailPageWrap(
        avid: video.avid > 0 ? video.avid : null,
        bvid: video.bvid.isEmpty ? null : video.bvid,
        cid: video.cid,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _buildUpSidebar(),
        Expanded(child: _buildVideoGrid()),
      ],
    );
  }

  // UP 选择列：与主侧边栏共用面板规格，上下 28ui 留白对齐成一列组
  Widget _buildUpSidebar() {
    final ui = context.ui;
    return SidePanel(
      margin: EdgeInsets.fromLTRB(20 * ui, 28 * ui, 0, 28 * ui),
      child: _buildUpListView(),
    );
  }

  Widget _buildUpListView() {
    final ui = context.ui;
    if (_ups.isEmpty) {
      return const Center(child: SizedBox());
    }
    return ListView.builder(
      controller: _upListScrollCtl,
      itemCount: _ups.length,
      itemBuilder: (context, index) {
        final up = _ups[index];
        final avatar = up.mid <= 0
            ? CircleAvatar(
                radius: 28 * ui,
                child: Image.asset(Images.dynamicAvatar),
              )
            : BilibiliAvatar(up.avatar, radius: 28 * ui);
        return Padding(
          padding: EdgeInsets.symmetric(vertical: 4 * ui),
          child: Center(
            child: SidePanelTile(
              leading: avatar,
              label: up.name,
              selected:
                  (up.mid <= 0 && _selectedMid == null) ||
                  _selectedMid == up.mid,
              onTap: () => _onUpSelected(up.mid),
              height: 112,
              radius: 28,
              fontSize: 22,
            ),
          ),
        );
      },
    );
  }

  Widget _buildVideoGrid() {
    return VideoGridView(
      provider: _provider,
      onItemTap: _onVideoTapped,
      itemMenuActions: [
        ItemMenuAction(
          title: '稍后再看',
          icon: Icons.playlist_add_rounded,
          action: (media) {
            if (!loginInfoNotifier.value.isLogin) return;

            requestWithTooltip(
              context,
              request: () => addToView(avid: media.avid),
              successText: '已加入稍后再看：${media.title}',
            );
          },
        ),
      ],
      refreshWidget: buildLoadingStyle1(),
      noItemsWidget: kidNotifier.value.enable
          ? Center(
              child: Text(
                kidNotifier.value.channels.isEmpty
                    ? '还没有选择可观看的频道\n请让家长在“设置 - 儿童模式”里选择'
                    : '这个频道还没有投稿视频',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 22 * context.ui,
                  height: 1.6,
                  color: Colors.grey.shade600,
                ),
              ),
            )
          : FractionallySizedBox(
              widthFactor: 0.2,
              child: Image.asset(Images.empty, fit: BoxFit.contain),
            ),
    );
  }
}

