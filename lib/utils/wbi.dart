// B 站 wbi 签名
//
// 2023 年起 B 站对 space/arc/search、wbi/search/type 等接口启用 wbi 签名校验，
// 未签名会直接返回风控页（HTML）或 -352。
//
// 算法：
//   1. GET /x/web-interface/nav 取 wbi_img.img_url / sub_url
//   2. 取两段 URL 的文件名（去掉扩展名）拼成 64 字符 orig
//   3. 按固定置换表重排，取前 32 位得到 mixinKey
//   4. 参数按键名升序排列、过滤 !'()* ，追加 wts
//   5. w_rid = md5(querystring + mixinKey)
//
// mixinKey 每天轮换，这里缓存 1 小时。

import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../apis/bilibili/client.dart';
import 'log.dart';
import 'json.dart';

final _log = log('wbi');

const _mixinKeyEncTab = <int>[
  46, 47, 18, 2, 53, 8, 23, 32, 15, 50, 10, 31, 58, 3, 45, 35, //
  27, 43, 5, 49, 33, 9, 42, 19, 29, 28, 14, 39, 12, 38, 41, 13, //
  37, 48, 7, 16, 24, 55, 40, 61, 26, 17, 0, 1, 60, 51, 30, 4, //
  22, 25, 54, 21, 56, 59, 6, 63, 57, 62, 11, 36, 20, 34, 44, 52, //
];

String? _mixinKey;
DateTime? _mixinKeyAt;

String _fileNameOf(String url) {
  final name = url.split('/').last;
  final dot = name.indexOf('.');
  return dot < 0 ? name : name.substring(0, dot);
}

Future<String?> _loadMixinKey() async {
  final now = DateTime.now();
  if (_mixinKey != null &&
      _mixinKeyAt != null &&
      now.difference(_mixinKeyAt!) < const Duration(hours: 1)) {
    return _mixinKey;
  }
  try {
    // 未登录时 nav 也会返回 code=-101，但 wbi_img 照样下发，
    // 所以这里直接取 body.data，不理会 code，否则拿不到 mixinKey 就签不了名。
    final data = await bilibiliRequest(
      'GET',
      'https://api.bilibili.com/x/web-interface/nav',
      respHandler: (resp) {
        final body = jsonMap(resp.data);
        if (body == null) return (false, null);
        return (true, body['data']);
      },
    );
    final wbiImg = jsonMap(jsonMap(data)?['wbi_img']);
    if (wbiImg == null) {
      _log.w('nav 响应里没有 wbi_img: ${data.runtimeType}');
      return _mixinKey;
    }
    final img = _fileNameOf(jsonString(wbiImg['img_url']));
    final sub = _fileNameOf(jsonString(wbiImg['sub_url']));
    final orig = '$img$sub';
    if (orig.length < 64) {
      _log.w('wbi 原始串长度不足: $orig (len=${orig.length})');
      return _mixinKey;
    }
    final key = _mixinKeyEncTab.map((i) => orig[i]).take(32).join();
    _mixinKey = key;
    _mixinKeyAt = now;
    return key;
  } catch (e) {
    // 拿不到就沿用旧 key，实在没有则不签名（接口会报错，由上层提示）
    _log.w('获取 mixinKey 失败: $e');
    return _mixinKey;
  }
}

// 对参数做 wbi 签名，返回可直接作为 queryParameters 的 Map
Future<Map<String, dynamic>> wbiSign(Map<String, dynamic> params) async {
  final key = await _loadMixinKey();
  final signed = <String, dynamic>{
    ...params,
    'wts': DateTime.now().millisecondsSinceEpoch ~/ 1000,
  };
  if (key == null) return signed;
  final keys = signed.keys.toList()..sort();
  final parts = <String>[];
  for (final k in keys) {
    final raw = '${signed[k]}';
    // 官方要求过滤这几个字符
    final value = raw.replaceAll(RegExp(r"[!'()*]"), '');
    parts.add('${Uri.encodeQueryComponent(k)}=${Uri.encodeQueryComponent(value)}');
  }
  final query = parts.join('&');
  final digest = md5.convert(utf8.encode('$query$key'));
  signed['w_rid'] = digest.toString();
  return signed;
}
