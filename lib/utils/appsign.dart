// B 站移动端接口签名
//
// 为什么不用 web 接口：
//   x/space/wbi/arc/search 自 2024 年起对**未登录**请求一律返回 -352（风控校验失败），
//   即使带上 wbi 签名 + buvid3 + dm_img 指纹也过不去。
//   而 App 端 x/v2/space/archive 只要 appkey 签名即可，不要求登录，风控也宽松得多。
//
// appkey / appsecret 取自 B 站 Android 客户端，是公开的固定值（全网上千个开源项目在用），
// 不是用户凭证，不涉及任何账号信息。
//
// 算法：参数按键名升序 urlencode → sign = md5(querystring + appsecret)

import 'dart:convert';

import 'package:crypto/crypto.dart';

const _appKey = '1d8b6e7d45233436';
const _appSecret = '560c52ccd288fed045859ed18bffd973';

const appUserAgent =
    'Mozilla/5.0 BiliDroid/6.8.0 (bbcallen@gmail.com) os/android '
    'model/M2012K11AC mobi_app/android build/6800300 channel/master '
    'innerVer/6800300 osVer/12 network/2';

// 给参数补上 appkey/ts/设备信息与 sign，返回可直接作为 query 的 Map
Map<String, dynamic> appSign(Map<String, dynamic> params) {
  final p = <String, dynamic>{
    ...params,
    'appkey': _appKey,
    'ts': DateTime.now().millisecondsSinceEpoch ~/ 1000,
    'mobi_app': 'android',
    'platform': 'android',
    'build': '6800300',
    'c_locale': 'zh_CN',
    's_locale': 'zh_CN',
    'device': 'phone',
  };
  final keys = p.keys.toList()..sort();
  final query = keys
      .map((k) => '${Uri.encodeQueryComponent(k)}='
          '${Uri.encodeQueryComponent('${p[k]}')}')
      .join('&');
  p['sign'] = md5.convert(utf8.encode('$query$_appSecret')).toString();
  return p;
}
