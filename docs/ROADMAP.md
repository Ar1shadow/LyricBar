# 路线

## 目标

在 Mac 刘海处用最小的空间显示 Apple Music 歌词, 做事时能瞄一眼, 跟着唱几句.

## 现在在哪

2026-12-25: 全屏歌词和黑胶都写好了 (1.1), 已推送到 GitHub. 1.2 把控制条收成小球, 加了专辑曲目, 在分支 `feat/rolling-bar`, 等试用. 228 个自动测试通过.

## 下一步

1. 用户试用 1.2, 然后合并.
2. 有唱机后用真唱片放一面, 看要微调几次.

资料: [设计](plans/2026-12-24-lyric-island-design.md), [计划](plans/2026-12-24-lyric-island-plan.md), [问题和决定](notes.md).

## 路线状态

| 路线 | 状态 |
|---|---|
| 第一版歌词岛 | 已完成, 试用中 |
| 小问题 (见 notes 14, 24) | 已修 |
| 全屏歌词: 左封面右歌词, 背景跟封面变色, 动效按曲风变化, 可跟着鼓点 | 已完成, 等试用. [设计](plans/2026-12-24-fullscreen-lyrics-design.md), [计划](plans/2026-12-24-fullscreen-lyrics-plan.md), [样稿](plans/2026-12-24-fullscreen-lyrics-mockups/motion.html) |
| 黑胶: 手动选专辑, 落针按一次空格 | 已完成, 没有用真唱机试过. [计划](plans/2026-12-25-vinyl-plan.md) |
| 控制条收成小球, 看专辑曲目 | 已完成, 等试用. 见 [notes](notes.md) 62, 63 |
| 逐字点亮 | 暂缓, 第一版只做逐句, 见 [notes](notes.md) 2 |
| 歌词翻译, 其他播放器, 上架 | 不做 |

## 待定问题

- 黑胶: 真唱片一面要微调几次, 有唱机后再确认.
- 是否要降低 CPU 占用, 见 [notes](notes.md) 25.
