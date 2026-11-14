import 'package:blt/apis/bilibili/client.dart';
import 'package:blt/apis/bilibili/error.dart';
import 'package:blt/storages/auth.dart' show loadCookie;
import 'package:blt/utils/json.dart';
import 'package:blt/utils/log.dart';
import 'package:blt/utils/wbi.dart';
import 'package:dio/dio.dart' show Headers;

final _log = log('user');

class UserInfo {
  final int mid;
  final String name;
  final String avatar;

  UserInfo({required this.mid, required this.name, required this.avatar});

  // 核心字段（mid）缺失时返回 null，调用方丢弃该项
  static UserInfo? fromJson(Map<String, dynamic> json) {
    final mid = jsonInt(json['mid']);
    if (mid <= 0) return null;
    return UserInfo(
      mid: mid,
      name: jsonString(json['uname']),
      avatar: jsonString(json['face']),
    );
  }
}

class MySelf extends UserInfo {
  final int level;
  final int money;

  MySelf({
    required super.mid,
    required super.name,
    required super.avatar,
    required this.level,
    required this.money,
  });

  // 核心字段（mid）缺失时返回 null，由调用方转为可读错误
  static MySelf? fromJson(Map<String, dynamic> json) {
    final mid = jsonInt(json['mid']);
    if (mid <= 0) return null;
    final levelInfo = jsonMap(json['level_info']) ?? const <String, dynamic>{};
    return MySelf(
      mid: mid,
      name: jsonString(json['uname']),
      avatar: jsonString(json['face']),
      level: jsonInt(levelInfo['current_level']),
      money: jsonInt(json['money']),
    );
  }
}

Future<MySelf> getMySelfInfo() async {
  final data = await bilibiliRequest(
    'GET',
    'https://api.bilibili.com/x/web-interface/nav',
  );
  final info = MySelf.fromJson(jsonMap(data) ?? const {});
  if (info == null) {
    throw const BilibiliError(-2, '用户信息不完整');
  }
  return info;
}

// 用户关系属性
class UserRelation {
  final int attribute; // 0：未关注 2：已关注 6：已互粉 128：已拉黑

  const UserRelation({this.attribute = 0});

  factory UserRelation.fromJson(Map<String, dynamic> json) {
    return UserRelation(attribute: jsonInt(json['attribute']));
  }

  // 是否已关注
  bool get following => attribute == 2 || attribute == 6;
}

// 查询用户与自己关系（需要登陆）
Future<UserRelation> getUserRelation(int mid) async {
  final data = await bilibiliRequest(
    'GET',
    'https://api.bilibili.com/x/relation',
    queries: {'fid': mid},
  );
  final map = jsonMap(data);
  if (map == null) return const UserRelation();
  return UserRelation.fromJson(map);
}

// 查询用户粉丝数
Future<int> getUserFollowerCount(int mid) async {
  final data = await bilibiliRequest(
    'GET',
    'https://api.bilibili.com/x/relation/stat',
    queries: {'vmid': mid},
  );
  return jsonInt(jsonMap(data)?['follower']);
}

// 分页拉取关注列表（儿童模式挑选允许观看的频道时使用）
Future<List<UserInfo>> getFollowings({required int mid, int ps = 50}) async {
  final result = <UserInfo>[];
  var pn = 1;
  var total = 0;
  while (pn <= 20) {
    final data = await bilibiliRequest(
      'GET',
      'https://api.bilibili.com/x/relation/followings',
      queries: {'vmid': mid, 'pn': pn, 'ps': ps, 'order': 'desc'},
    );
    final map = jsonMap(data);
    final list = jsonList(map?['list']) ?? const <dynamic>[];
    if (list.isEmpty) break;
    for (final e in list) {
      final m = jsonMap(e);
      if (m == null) continue;
      final user = UserInfo.fromJson(m);
      if (user != null) result.add(user);
    }
    total = jsonInt(map?['total']);
    if (result.length >= total) break;
    pn++;
  }
  return result;
}

// 关注分组
class FollowTag {
  final int tagId;
  final String name;
  final int count;

  FollowTag({required this.tagId, required this.name, required this.count});

  static FollowTag? fromJson(Map<String, dynamic> json) {
    final id = jsonInt(json['tagid'], fallback: -1);
    if (id < 0) return null;
    return FollowTag(
      tagId: id,
      name: jsonString(json['name']),
      count: jsonInt(json['count']),
    );
  }
}

// 拉取关注分组列表（tagid=0 即默认分组）
Future<List<FollowTag>> getFollowTags() async {
  final data = await bilibiliRequest(
    'GET',
    'https://api.bilibili.com/x/relation/tags',
  );
  return (jsonList(data) ?? const <dynamic>[])
      .map((e) => jsonMap(e))
      .whereType<Map<String, dynamic>>()
      .map(FollowTag.fromJson)
      .whereType<FollowTag>()
      .toList();
}

// 分页拉取某个分组内的关注者
Future<List<UserInfo>> getFollowingsByTag(
  int tagId, {
  int pn = 1,
  int ps = 50,
}) async {
  final data = await bilibiliRequest(
    'GET',
    'https://api.bilibili.com/x/relation/tag',
    queries: {'tagid': tagId, 'pn': pn, 'ps': ps, 'order': 'desc'},
  );
  return (jsonList(jsonMap(data)?['list']) ?? const <dynamic>[])
      .map((e) => jsonMap(e))
      .whereType<Map<String, dynamic>>()
      .map(UserInfo.fromJson)
      .whereType<UserInfo>()
      .toList();
}

// 分组内关注者总数
Future<int> getFollowTagCount(int tagId) async {
  final data = await bilibiliRequest(
    'GET',
    'https://api.bilibili.com/x/relation/tag',
    queries: {'tagid': tagId, 'pn': 1, 'ps': 1, 'order': 'desc'},
  );
  return jsonInt(jsonMap(data)?['count']);
}

// 关注/取关（需要登陆）
Future<void> modifyUserRelation(int mid, {required bool follow}) async {
  final csrf = (await loadCookie())
      .firstWhere((c) => c.name == 'bili_jct')
      .value;
  await bilibiliRequest(
    'POST',
    'https://api.bilibili.com/x/relation/modify',
    contentType: Headers.formUrlEncodedContentType,
    body: {'fid': mid, 'act': follow ? 1 : 2, 're_src': 14, 'csrf': csrf},
  );
}

// 搜索 UP 主（不要求登录）
//
// x/web-interface/wbi/search/type 需要 wbi 签名 + 设备指纹 cookie，
// 缺 buvid3 会被 aba 风控页挡掉；未登录时现场取一份临时 buvid 带上即可。
String? _buvidCookie;

Future<String> _ensureBuvid() async {
  final cached = _buvidCookie;
  if (cached != null && cached.isNotEmpty) return cached;
  try {
    final data = await bilibiliRequest(
      'GET',
      'https://api.bilibili.com/x/frontend/finger/spi',
    );
    final map = jsonMap(data) ?? const <String, dynamic>{};
    final b3 = jsonString(map['b_3']);
    final b4 = jsonString(map['b_4']);
    if (b3.isNotEmpty) {
      final nut = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      _buvidCookie = 'buvid3=$b3; buvid4=$b4; b_nut=$nut';
    }
  } catch (_) {
    // 拿不到指纹时按无 cookie 请求，能在部分网络下仍然成功
  }
  return _buvidCookie ?? '';
}

// 关键字搜索 UP 主
//
// 这个接口 B 站会做无感风控：一旦判定异常，HTTP 200 但 data 里只有一个
// {"v_voucher": "..."}，看起来"搜不到"，实际是被拦了。
// 实测带上设备指纹 cookie 反而更容易被拦，所以先裸请求，拿不到结果再补指纹重试。
Future<List<UserInfo>> searchUsers(
  String keyword, {
  int page = 1,
  int pageSize = 20,
}) async {
  final kw = keyword.trim();
  if (kw.isEmpty) return const [];

  final params = await wbiSign({
    'search_type': 'bili_user',
    'keyword': kw,
    'page': page,
    'page_size': pageSize,
    'platform': 'web',
  });

  Future<Map<String, dynamic>> attempt(String cookie) async {
    final data = await bilibiliRequest(
      'GET',
      'https://api.bilibili.com/x/web-interface/wbi/search/type',
      queries: params,
      headers: const {
        'Origin': 'https://www.bilibili.com',
        'Accept': 'application/json, text/plain, */*',
      },
      extraCookie: cookie.isEmpty ? null : cookie,
    );
    return jsonMap(data) ?? const <String, dynamic>{};
  }

  var map = await attempt('');
  if ((jsonList(map['result']) ?? const <dynamic>[]).isEmpty &&
      map.containsKey('v_voucher')) {
    // 被无感验证拦住了，补设备指纹再试一次
    final cookie = await _ensureBuvid();
    if (cookie.isNotEmpty) map = await attempt(cookie);
  }

  final raw = (jsonList(map['result']) ?? const <dynamic>[])
      .map((e) => jsonMap(e))
      .whereType<Map<String, dynamic>>()
      .map((json) {
        final mid = jsonInt(json['mid']);
        if (mid <= 0) return null;
        var name = jsonString(json['uname']);
        name = name
            .replaceAll('<em class="keyword">', '')
            .replaceAll('</em>', '');
        var avatar = jsonString(json['upic']);
        if (avatar.startsWith('//')) avatar = 'https:$avatar';
        return UserInfo(mid: mid, name: name, avatar: avatar);
      })
      .whereType<UserInfo>()
      .toList();
  return raw;
}
