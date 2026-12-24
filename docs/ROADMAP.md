# 路线

## 目标

在 Mac 刘海处用最小的空间显示 Apple Music 歌词, 做事时能瞄一眼, 跟着唱几句.

## 现在在哪

2026-12-24: 第一版已写好并安装到 `/Applications/LyricBar.app`, 代码在 `main`. 72 个自动测试通过, 独立审查发现的重要问题已修. 用户确认动画流畅.

## 下一步

1. 用户日常使用, 记下对不准或找不到歌词的歌.

资料: [设计](plans/2026-12-24-lyric-island-design.md), [计划](plans/2026-12-24-lyric-island-plan.md), [问题和决定](notes.md).

## 路线状态

| 路线 | 状态 |
|---|---|
| 第一版歌词岛 | 已完成, 试用中 |
| 小问题 (见 notes 14, 24) | 已修 |
| 全屏歌词 (可配合黑胶): 左封面右歌词, 背景跟封面变色, 歌词动效按曲风变化 | [设计](plans/2026-12-24-fullscreen-lyrics-design.md)已同意, [实现计划](plans/2026-12-24-fullscreen-lyrics-plan.md)待用户确认. 加进 LyricBar. 先做 Apple Music, 黑胶部分等用户有唱机再做. 动效见[样稿](plans/2026-12-24-fullscreen-lyrics-mockups/motion.html) |
| 逐字点亮 | 暂缓, 第一版只做逐句, 见 [notes](notes.md) 2 |
| 歌词翻译, 其他播放器, 上架 | 不做 |

## 待定问题

- 能不能读到 "音乐" 播放的声音来听鼓点. 放在全屏歌词的最后做, 做之前先实测.
- 黑胶: 真实唱片一面要微调几次, 麦克风能不能听准鼓点. 等有唱机后实测.
- 是否要降低 CPU 占用, 见 [notes](notes.md) 25.
