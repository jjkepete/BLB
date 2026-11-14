// 分区视频流
//
// 目前只用于「纪录片」：B 站纪录片分区 rid=177。
// x/web-interface/newlist 未登录也可用，不需要 wbi 签名，返回的是可直接播的普通稿件，
// 因此可以复用现有的视频详情/播放链路（PGC 正片要走 season/ep 另一套接口，
// 非大会员只能拿到 3 分钟试看，故不在此列）。

import '../../models/video.dart';
import '../../utils/json.dart';
import 'client.dart';

// 常用分区，名称仅用于界面展示
class VideoRegion {
  final int rid;
  final String name;

  const VideoRegion(this.rid, this.name);

  static const documentary = VideoRegion(177, '纪录片');
}

class RegionVideosResponse {
  final List<MediaCardInfo> videos;
  final int page;
  final bool hasMore;

  RegionVideosResponse({
    required this.videos,
    required this.page,
    required this.hasMore,
  });
}

Future<RegionVideosResponse> listRegionVideos(
  VideoRegion region, {
  int page = 1,
  int pageSize = 20,
}) async {
  final data = await bilibiliRequest(
    'GET',
    'https://api.bilibili.com/x/web-interface/newlist',
    queries: {'rid': region.rid, 'ps': pageSize, 'pn': page},
  );
  final root = jsonMap(data) ?? const <String, dynamic>{};
  final videos = (jsonList(root['archives']) ?? const <dynamic>[])
      .map((e) => jsonMap(e))
      .whereType<Map<String, dynamic>>()
      .map(MediaCardInfo.fromRegionJson)
      .whereType<MediaCardInfo>()
      .toList();
  // 该接口的 page.count 不可靠（常年为 0），只能靠"本页是否满页"判断还有没有下一页
  return RegionVideosResponse(
    videos: videos,
    page: page,
    hasMore: videos.length >= pageSize,
  );
}
