import 'package:blt/apis/bilibili/region.dart';
import 'package:blt/models/video.dart' show MediaCardInfo;
import 'package:blt/pages/video_detail.dart';
import 'package:blt/utils/ui_scale.dart';
import 'package:blt/widgets/loading.dart';
import 'package:blt/widgets/video_grid_view.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

// 纪录片频道
//
// 取 B 站纪录片分区（rid=177）的最新稿件。这条流不需要登录、不需要 wbi 签名，
// 拿到的就是普通稿件，可以直接走现有的详情/播放链路。
class DocumentaryPage extends StatefulWidget {
  final ValueNotifier<int> _tappedListener;

  const DocumentaryPage(this._tappedListener, {super.key});

  @override
  State<DocumentaryPage> createState() => _DocumentaryPageState();
}

class _DocumentaryPageState extends State<DocumentaryPage> {
  final _pageSize = 20;
  int _page = 1;
  late final VideoGridViewProvider _provider;

  @override
  void initState() {
    super.initState();
    _provider = VideoGridViewProvider(onLoad: _onLoad);
    widget._tappedListener.addListener(_onRefresh);
  }

  @override
  void dispose() {
    widget._tappedListener.removeListener(_onRefresh);
    _provider.dispose();
    super.dispose();
  }

  Future<void> _onRefresh() async {
    _page = 1;
    await _provider.refresh();
  }

  Future<(List<MediaCardInfo>, bool)> _onLoad({
    bool isFetchMore = false,
  }) async {
    final wantPage = isFetchMore ? _page + 1 : 1;
    final resp = await listRegionVideos(
      VideoRegion.documentary,
      page: wantPage,
      pageSize: _pageSize,
    );
    _page = resp.page;
    return (resp.videos, resp.hasMore);
  }

  void _onVideoTapped(_, MediaCardInfo video) {
    Get.to(() => VideoDetailPageWrap(avid: video.avid, cid: video.cid));
  }

  @override
  Widget build(BuildContext context) {
    return VideoGridView(
      provider: _provider,
      onItemTap: _onVideoTapped,
      refreshWidget: buildLoadingStyle1(),
      noItemsWidget: Center(
        child: Text(
          '纪录片频道暂时没有内容',
          style: TextStyle(fontSize: 22 * context.ui, color: Colors.grey.shade600),
        ),
      ),
    );
  }
}
