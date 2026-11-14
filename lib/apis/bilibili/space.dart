// UP 主空间投稿视频
//
// 儿童模式的核心数据源：直接取白名单 UP 的投稿，而不是"关注动态流"。
// 动态流里 UP 没发动态就没有条目，而且 portal 只会返回最近活跃的 UP，
// 用投稿列表才能稳定拿到"这个 UP 有哪些视频"。

import '../../models/video.dart';
import '../../utils/json.dart';
import '../../utils/wbi.dart';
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
  final params = await wbiSign({
    'mid': mid,
    'ps': pageSize,
    'pn': page,
    'order': order,
    'tid': 0,
    'platform': 'web',
    'web_location': 1550101,
  });
  final data = await bilibiliRequest(
    'GET',
    'https://api.bilibili.com/x/space/wbi/arc/search',
    queries: params,
  );
  final root = jsonMap(data) ?? const <String, dynamic>{};
  final list = jsonMap(root['list']) ?? const <String, dynamic>{};
  final pageInfo = jsonMap(root['page']) ?? const <String, dynamic>{};
  final total = jsonInt(pageInfo['count']);
  final pn = jsonInt(pageInfo['pn'], fallback: page);
  final ps = jsonInt(pageInfo['ps'], fallback: pageSize);
  final videos = (jsonList(list['vlist']) ?? const <dynamic>[])
      .map((e) => jsonMap(e))
      .whereType<Map<String, dynamic>>()
      .map(MediaCardInfo.fromSpaceJson)
      .whereType<MediaCardInfo>()
      .toList();
  return SpaceVideosResponse(
    videos: videos,
    total: total,
    page: pn,
    pageSize: ps,
    hasMore: videos.isNotEmpty && pn * ps < total,
  );
}
