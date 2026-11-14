// UP 主空间投稿视频
//
// 儿童模式的核心数据源：直接取白名单 UP 的投稿，而不是"关注动态流"。
// 动态流里 UP 没发动态就没有条目，而且 portal 只会返回最近活跃的 UP，
// 用投稿列表才能稳定拿到"这个 UP 有哪些视频"。
//
// 数据源用 App 端 x/v2/space/archive（appkey 签名）：
// web 端 space/wbi/arc/search 现在对未登录请求一律 -352，盒子未登录时整页都会空。

import '../../models/video.dart';
import '../../utils/appsign.dart';
import '../../utils/json.dart';
import 'client.dart';

class SpaceVideosResponse {
  final List<MediaCardInfo> videos;
  final int total;
  final int page;
  final int pageSize;
  final bool hasMore;

  SpaceVideosResponse({
    required this.videos,
    required this.total,
    required this.page,
    required this.pageSize,
    required this.hasMore,
  });
}

// 拉取某个 UP 的投稿视频
// order: pubdate=最新发布 / click=最多播放 / stow=最多收藏
Future<SpaceVideosResponse> listSpaceVideos({
  required int mid,
  int page = 1,
  int pageSize = 30,
  String order = 'pubdate',
}) async {
  final data = await bilibiliRequest(
    'GET',
    'https://app.bilibili.com/x/v2/space/archive',
    queries: appSign({
      'vmid': mid,
      'ps': pageSize,
      'pn': page,
      'order': order,
    }),
    headers: {'User-Agent': appUserAgent},
  );
  final root = jsonMap(data) ?? const <String, dynamic>{};
  final total = jsonInt(root['count']);
  final videos = (jsonList(root['item']) ?? const <dynamic>[])
      .map((e) => jsonMap(e))
      .whereType<Map<String, dynamic>>()
      .map(MediaCardInfo.fromSpaceAppJson)
      .whereType<MediaCardInfo>()
      .toList();
  return SpaceVideosResponse(
    videos: videos,
    total: total,
    page: page,
    pageSize: pageSize,
    // 拿不到准确总页数时，以"本页是否满页"判断还有没有下一页
    hasMore: videos.isNotEmpty &&
        (total > 0 ? page * pageSize < total : videos.length >= pageSize),
  );
}
