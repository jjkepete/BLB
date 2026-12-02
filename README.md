# BLB
面向 Android TV 的第三方哔哩哔哩客户端（非官方），kkkunny/blt v0.12.2 的个人定制分支。
是我给家里斐讯 N1（Android 7.1.2 / 1080p）改的：加了一个能限制观看范围的「儿童模式」，顺手补了纪录片频道、修了播放链路上的几个坑、让桌面端也能编译。改造清单见 README-FORK.md。
这个仓库是个人学习 Flutter 和 Android TV 开发的产物，仅供技术交流与学习，不是产品，也不是给谁提供的看片工具。
- 不提供任何内容。仓库里没有视频、音频、字幕、弹幕，不托管、不代理、不缓存任何资源。所有内容都来自哔哩哔哩官方接口，播放时客户端直连平台。
- 不绕过任何限制。不做去广告、不破解会员、不规避付费或地区限制、不伪造会员身份。非大会员就是非大会员，付费片源该看不了还是看不了。
- 与平台方无关。本项目非官方，与哔哩哔哩及其关联公司、关联商标无任何隶属、授权、合作或背书关系。BLB 只是本分支的项目代号。
- 不分发成品。仓库只放源码，不提供安装包、不提供下载站、不提供任何形式的二进制分发。想用得自己编译。
- 不商用。改过的代码请勿用于商业用途、二次分发或上架应用商店。
二、接口随时会变，这不是一句免责套话
这是重点，也是我把话写细的原因。
本项目没有官方 API 授权，全部数据来自平台方的非公开接口：app.bilibili.com 的 App 端接口、api.bilibili.com 的 web 接口，依赖 appkey 签名、wbi 签名、buvid、设备指纹这一整套参数。这些接口从未承诺对第三方开放，平台方也没有义务保留它们的字段、路径和签名规则。
所以下面这些一定会发生，只是时间问题：
可能的变化
直接后果
接口路径、字段改名，返回结构变动
列表空白、搜索无结果、详情页报错
增加或调整签名规则（appkey / wbi / 新参数）
请求被拒，代码里那套签名失效
风控升级，要求登录、设备指纹或验证码
未登录直接用不了，登录态也随时被清
限频、封 IP、按地区拒绝
时好时坏，或者干脆连不上
播放地址（playurl）换 CDN、加防盗链、缩短有效期
能出列表但点开黑屏、加载失败
接口直接下线
整个项目作废
几个已经踩到的实例：
- web 端 x/space/wbi/arc/search 从 2024 年起对未登录请求一律返回 -352 风控校验失败，加 wbi 签名、buvid3、dm_img 指纹也一样过不去。本分支改用 App 端 x/v2/space/archive（appkey 签名）才绕开——这只是当前可用，不代表以后可用。
- 未登录时 x/web-interface/nav 返回 code=-101，但 wbi_img 照样下发；早期按 code 判失败就直接拿不到 mixinKey，搜索静默返回空列表。
- 付费/会员片源在 playurl 一步就返回 -404，这不是 bug，是本来就没有播放权限。
结论：能用是运气，不能用了是常态。
- 接口挂了，请自己按 lib/api/ 和 lib/utils/appsign.dart 里的实现去调，欢迎提 issue 讨论，但不承诺修复，也不保证跟进上游改版。
- 本项目按"自己家能用就行"维护，没有稳定性、兼容性、可用性承诺；不承担因接口变更、账号异常、数据丢失造成的任何损失。
- 如果你的诉求是"稳定看片"，请用官方客户端。这个项目解决不了这件事。
三、改造了什么
详见 README-FORK.md。一句话概括：
- 儿童模式：从"关注动态流"改成"白名单 UP 投稿流"，侧栏只留频道，推荐位和「全部动态」入口在儿童模式下收掉，白名单为空就不请求内容；
- 频道选择器：搜索支持汉字 / 全拼 / 拼音首字母，可按关注分组筛，未登录也能搜 UP；
- 纪录片频道：取分区 rid=177 最新投稿（儿童模式下隐藏，避免混进求生、枪械这类内容）；
- 播放链路：条目补 cid、aid 取流失败回退 bvid；
- 桌面可编译：加平台判断，方便在 Windows 上调 UI。
四、构建
flutter pub get
flutter analyze

面向 Android TV 的第三方哔哩哔哩客户端（**非官方**），[kkkunny/blt](https://github.com/kkkunny/blt) v0.12.2 的个人定制分支。

是我给家里斐讯 N1（Android 7.1.2 / 1080p）改的：加了一个能限制观看范围的「儿童模式」，顺手补了纪录片频道、修了播放链路上的几个坑、让桌面端也能编译。改造清单见 [README-FORK.md](README-FORK.md)。

![首页](doc/screenshot.webp)

---

## 一、先说清楚：这是技术交流项目

这个仓库是个人学习 Flutter 和 Android TV 开发的产物，**仅供技术交流与学习**，不是产品，也不是给谁提供的看片工具。

- **不提供任何内容**。仓库里没有视频、音频、字幕、弹幕，不托管、不代理、不缓存任何资源。所有内容都来自哔哩哔哩官方接口，播放时客户端直连平台。
- **不绕过任何限制**。不做去广告、不破解会员、不规避付费或地区限制、不伪造会员身份。非大会员就是非大会员，付费片源该看不了还是看不了。
- **与平台方无关**。本项目非官方，与哔哩哔哩及其关联公司、关联商标无任何隶属、授权、合作或背书关系。`BLB` 只是本分支的项目代号。
- **不分发成品**。仓库只放源码，不提供安装包、不提供下载站、不提供任何形式的二进制分发。想用得自己编译。
- **不商用**。改过的代码请勿用于商业用途、二次分发或上架应用商店。

## 二、接口随时会变，这不是一句免责套话

这是重点，也是我把话写细的原因。

本项目**没有官方 API 授权**，全部数据来自平台方的非公开接口：`app.bilibili.com` 的 App 端接口、`api.bilibili.com` 的 web 接口，依赖 appkey 签名、wbi 签名、`buvid`、设备指纹这一整套参数。这些接口从未承诺对第三方开放，平台方也没有义务保留它们的字段、路径和签名规则。

所以下面这些**一定会发生，只是时间问题**：

| 可能的变化 | 直接后果 |
| --- | --- |
| 接口路径、字段改名，返回结构变动 | 列表空白、搜索无结果、详情页报错 |
| 增加或调整签名规则（appkey / wbi / 新参数） | 请求被拒，代码里那套签名失效 |
| 风控升级，要求登录、设备指纹或验证码 | 未登录直接用不了，登录态也随时被清 |
| 限频、封 IP、按地区拒绝 | 时好时坏，或者干脆连不上 |
| 播放地址（`playurl`）换 CDN、加防盗链、缩短有效期 | 能出列表但点开黑屏、加载失败 |
| 接口直接下线 | 整个项目作废 |

几个已经踩到的实例：

- web 端 `x/space/wbi/arc/search` 从 2024 年起对**未登录**请求一律返回 `-352 风控校验失败`，加 wbi 签名、`buvid3`、`dm_img` 指纹也一样过不去。本分支改用 App 端 `x/v2/space/archive`（appkey 签名）才绕开——这只是当前可用，不代表以后可用。
- 未登录时 `x/web-interface/nav` 返回 `code=-101`，但 `wbi_img` 照样下发；早期按 `code` 判失败就直接拿不到 mixinKey，搜索静默返回空列表。
- 付费/会员片源在 `playurl` 一步就返回 `-404`，这不是 bug，是本来就没有播放权限。

**结论：能用是运气，不能用了是常态。**

- 接口挂了，请自己按 `lib/api/` 和 `lib/utils/appsign.dart` 里的实现去调，欢迎提 issue 讨论，但**不承诺修复**，也不保证跟进上游改版。
- 本项目按"自己家能用就行"维护，**没有稳定性、兼容性、可用性承诺**；不承担因接口变更、账号异常、数据丢失造成的任何损失。
- 如果你的诉求是"稳定看片"，请用官方客户端。这个项目解决不了这件事。

## 三、改造了什么

详见 [README-FORK.md](README-FORK.md)。一句话概括：

- **儿童模式**：从"关注动态流"改成"白名单 UP 投稿流"，侧栏只留频道，推荐位和「全部动态」入口在儿童模式下收掉，白名单为空就不请求内容；
- **频道选择器**：搜索支持汉字 / 全拼 / 拼音首字母，可按关注分组筛，未登录也能搜 UP；
- **纪录片频道**：取分区 `rid=177` 最新投稿（儿童模式下隐藏，避免混进求生、枪械这类内容）；
- **播放链路**：条目补 `cid`、`aid` 取流失败回退 `bvid`；
- **桌面可编译**：加平台判断，方便在 Windows 上调 UI。

## 四、构建

```bash
flutter pub get
flutter analyze

# 盒子（arm64）
flutter build apk --release --target-platform arm64

# x86_64 模拟器
flutter build apk --release --target-platform android-x64
```

国内网络建议先设镜像：

```bash
export PUB_HOSTED_URL=https://pub.flutter-io.cn
export FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn
```

**构建坑**：`media_kit_libs_android_video` 在 gradle 配置阶段会从 GitHub Releases 下载 4 个 libmpv jar（arm64-v8a / armeabi-v7a / x86 / x86_64），国内直连会超时。可以预先下载后放到：

```
<PUB_CACHE>/hosted/pub.flutter-io.cn/media_kit_libs_android_video-1.3.8/android/build/v1.1.7/
```

文件名分别为 `default-<abi>.jar`，脚本会校验 MD5，对得上就不再联网。

## 五、已知限制

- **付费/会员内容取不到流**。抽样官方纪录片号 12 条，只有 2 条能拿到播放地址，其余 `playurl` 返回 `-404`，界面上就是黑屏加"视频加载失败"。
- **PGC 正片不支持**（会员纪录片、番剧）。要做完整支持得补剧集页和会员判断，本分支不做。
- **儿童模式不是安全边界**。它防的是小孩拿到遥控器乱点，防不了会刷机、会装第三方桌面的人。真要管住，还得配合系统层应用锁。
- 只在斐讯 N1 / Android 7.1.2 / 1080p 上验证过，其它盒子和系统版本不做保证。
- 输入层没改，遥控器和手柄的按键映射靠系统或后续 autoconfig 处理。

## 六、来源、许可与致谢

- 上游：[kkkunny/blt](https://github.com/kkkunny/blt) v0.12.2。上游根目录**没有 LICENSE / COPYING**，按默认著作权规则属于"保留所有权利"，本仓库不声明开源许可证，也不代表上游授予任何人许可。细节与合规边界见 [NOTICE.md](NOTICE.md)。
- 灵感与接口参考：[BBLL](https://github.com/xiaye13579/BBLL)、[BilibiliTv](https://github.com/peacefulprogram/BilibiliTv)、[bilibili-API-collect](https://github.com/SocialSisterYi/bilibili-API-collect)。
- 第三方组件许可（Dart / Flutter 依赖、`media_kit` 的 libmpv 等）以 `pubspec.lock` 和各依赖包自带的许可文件为准。

## 七、国内访问

GitHub 在国内经常连不上，留两条路：

- **Gitee 镜像**：<https://gitee.com/jjkepete/BLB>
  由 GitHub 手动同步，可能滞后，**以 GitHub 为准**。镜像不保证长期存活，若打不开请回到 GitHub。
- **代理前缀**（只取源码用）：
  整包 zip `https://gh-proxy.com/https://github.com/jjkepete/BLB/archive/refs/heads/main.zip`
  单文件 `https://gh-proxy.com/https://raw.githubusercontent.com/jjkepete/BLB/main/README.md`
  用法就是在原地址前面加 `https://gh-proxy.com/`，图片、raw、zip 都能过。

clone 建议用 SSH（HTTPS 在国内更容易断）：

```bash
git clone git@github.com:jjkepete/BLB.git
# 或镜像
git clone https://gitee.com/jjkepete/BLB.git
```

---

**使用即表示你已读完上面两节，并自行承担由此产生的一切后果。**
