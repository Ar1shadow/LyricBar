# LyricBar

在 Mac 刘海处显示 Apple Music 当前歌词. 平时两行, 鼠标停在刘海上会展开, 可以看歌曲信息, 切歌, 暂停, 调歌词快慢.

需要带刘海的 Mac, macOS 26 或更高.

## 安装

需要 Xcode, 并在 Xcode 的设置里登录过 Apple 账号 (用来签名).

```bash
scripts/build-app.sh --install
```

软件会装到 `/Applications/LyricBar.app`. 第一次运行时, 系统会询问是否允许控制 "音乐", 请点允许. 软件不会开机自启动.

## 使用

- **菜单**: 展开后点右上角的 "...", 或点菜单栏的音符图标. 可以换风格 (默认, 像素, 花体), 暂时隐藏, 清除歌词缓存, 退出.
- **所有歌都慢半拍或快半拍** (常见于 AirPlay 和蓝牙): 在菜单的 "所有歌的快慢" 里选. 换回电脑扬声器后记得选回 "正常".
- **某一首歌词对不准**: 展开后点 "慢 0.5" 或 "快 0.5", 每首歌单独记住. 点中间的数字归零.

## 卸载

把软件拖到废纸篓不会删除它的数据. 想删干净:

1. 在菜单里点 "清除歌词缓存", 再退出软件.
2. 把 `/Applications/LyricBar.app` 拖到废纸篓.
3. 删除设置 (字体风格和每首歌的快慢):

```bash
defaults delete local.lyricbar.app
```

## 开发

```bash
swift test
```

- `LyricBar --demo`: 用自编歌曲演示, 不需要 "音乐".
- `LyricBar --snapshot <目录>`: 把各种风格和状态画成图片.
- `LyricBar --probe`: 打印从 "音乐" 读到的内容.

设计, 计划和问题记录在 [docs](docs/ROADMAP.md).

## 来源

- 歌词来自 [LRCLIB](https://lrclib.net). 只发送歌名, 歌手, 专辑和时长. 找到的歌词缓存在 `~/Library/Application Support/LyricBar/lyrics`.
- 像素字体是 [Fusion Pixel](https://github.com/TakWolf/fusion-pixel-font), SIL OFL 1.1, 许可证见 `Support/Fonts/OFL.txt`.
- 判断全屏用了未公开的系统接口, macOS 更新后可能失效.
