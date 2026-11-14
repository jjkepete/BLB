# BLT · 儿童模式 / 纪录片定制分支

本仓库是 [kkkunny/blt](https://github.com/kkkunny/blt)（v0.12.2）的**个人定制分支**，用于家里 Android TV 盒子（斐讯 N1 / Android 7.1.2 / 1080p）。

上游原版请见 [kkkunny/blt](https://github.com/kkkunny/blt)。本分支只做增量改造，不改变原有交互与视觉基调。

## 相对上游的改动

### 1. 儿童模式：从"关注动态流"改成"UP 投稿流"

原版儿童模式筛的是 B 站关注动态（`feed/all`），有两个硬伤：

- UP 没发图文动态就没有条目，白名单里 3 个 UP 的投稿再多也可能一条不显示；
- 频道栏取的是 `portal.up_list`（只含最近活跃的 UP），白名单里的 UP 不在其中时右侧就是空白。

现改为：

- 频道列表直接来自白名单（不再依赖 portal）；
- 选中频道后拉该 UP 的**投稿视频**，支持翻页；
- 儿童模式下"动态"改名为"频道"，语义与内容对齐。

数据源用 **App 端** `app.bilibili.com/x/v2/space/archive`（appkey 签名，见 `lib/utils/appsign.dart`），而不是 web 端 `x/space/wbi/arc/search`：

> web 端那个接口从 2024 年起对**未登录**请求一律返回 `-352 风控校验失败`，加上 wbi 签名、buvid3、dm_img 指纹也一样过不去。App 端只要 appkey 签名即可，不要求登录，风控也宽松得多。

连带一个必须改的地方：`dynamic.dart` 原来在 `_onLoad` 开头就 `if (!isLogin) return 空`，导致**未登录时儿童模式永远空白**。现在这个登录拦截只对"关注动态流"生效，儿童模式的投稿流不拦。

### 2. 频道选择器重做

原版是一个平铺的关注列表，关注多了基本没法找。现在有两路来源：

**我的关注**（需要登录）

- 搜索：支持汉字、全拼、拼音首字母（`"纪录片"` / `"jilupian"` / `"jlp"` 都能搜到）；
- 关注分组：按 B 站自己的关注分组筛，分组名后面带人数。

**搜索 UP 主**（不需要登录）

- 关键字联网搜索（`x/web-interface/wbi/search/type?search_type=bili_user`）；
- 搜索框为空时给 4 个科普/自然纪录片向的频道快捷入口，遥控器不用打字也能选；
- 未登录时自动落到这一路。

其余：已选状态跨来源、跨分组保留；设置页直接显示已选频道名前几个。

依赖 `lpinyin` 做汉字转拼音。

两个踩过的坑：

- 未登录时 `x/web-interface/nav` 返回 `code=-101`，但 `wbi_img` 照样下发 —— 早期实现按 code 判失败，导致拿不到 mixinKey、签名失效，搜索静默返回空列表。现在 nav 只取 `data`，不看 code。
- 搜索接口的 `upic` 是完整的 `//iX.hdslb.com/bfs/face/xxx.jpg`，别自己截断或补后缀。

### 3. 新增「纪录片」频道

取 B 站纪录片分区（`rid=177`）的最新投稿，走 `x/web-interface/newlist`。

- 这条流不需要登录、不需要 wbi 签名，拿到的是普通稿件，复用现有详情/播放链路；
- **儿童模式下这一页是隐藏的**：分区流是"全站最新"，不按白名单过滤，里面混着求生、狩猎、枪械这类内容。孩子看纪录片走白名单里的科普频道；
- 没有接 PGC 正片（`season_type=3`）：非大会员只能拿到 `is_preview=1` 的 3 分钟试看，要完整支持得再做剧集页 + 会员判断，暂不做。

### 4. 播放链路的两处修补

- 投稿列表的条目补上 `cid`（App 接口的 `first_cid`），并一路带到播放器；缺 `cid` 时 `playurl` 直接 `-404`。
- `getVideoPlayURL` 用 `aid` 取不到流时回退用 `bvid` 再试一次。

### 5. 桌面端可编译

`flutter_displaymode` 是 Android 专属插件，`main.dart` 里加了平台判断，避免桌面/其他平台初始化时报错。同时引入 `media_kit_libs_windows_video`，方便在 Windows 上调试 UI。

## 构建

```bash
flutter pub get
flutter analyze
flutter build apk --release --target-platform arm64            # 盒子（arm64）
flutter build apk --release --target-platform android-x64      # x86_64 模拟器
```

国内网络下建议：

```bash
export PUB_HOSTED_URL=https://pub.flutter-io.cn
export FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn
```

**已知构建坑**：`media_kit_libs_android_video` 在 gradle 配置阶段会从 GitHub Releases 下载 4 个 libmpv jar（arm64-v8a / armeabi-v7a / x86 / x86_64），国内直连会超时。可以预先下载后放到：

```
<PUB_CACHE>/hosted/pub.flutter-io.cn/media_kit_libs_android_video-1.3.8/android/build/v1.1.7/
```

文件名分别为 `default-<abi>.jar`，脚本会校验 MD5，对得上就不会再联网。

## 已知限制

- **付费/会员纪录片取不到流**。以「哔哩哔哩纪录片」官方号为例，抽样 12 条只有 2 条能拿到播放地址，其余 `playurl` 返回 `-404`；未开通大会员时点进去就是黑屏 + "视频加载失败"提示。所以内置推荐里避开了这类官方号，改用可播率 100% 的科普 UP（星球研究所、中国国家地理、Discovery探索频道、无穷小亮的科普日常）。
- 遥控器按键有限：本分支不改输入层，手柄/遥控器映射靠 RetroArch 那套 autoconfig 处理。
- 儿童模式下"设置"入口仍可见，但修改儿童模式本身（关开关、改白名单、改 PIN）都需要 PIN。
- PGC 正片（会员纪录片/番剧）不支持。

## 致谢

- 上游：[kkkunny/blt](https://github.com/kkkunny/blt)
- 接口参考：[SocialSisterYi/bilibili-API-collect](https://github.com/SocialSisterYi/bilibili-API-collect)
