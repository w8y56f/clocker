# Clocker

简体中文 · [English](README.en.md)

Clocker 是一款 macOS 菜单栏世界时钟。你可以保存常用地点，随时查看当地时间、日期和时差，也可以拖动时间滚轮，看看某个会议时间对应各地的几点。

## 主要功能

- **世界时钟**：按城市、国家或时区搜索地点，自定义名称和备注。常用时区支持离线搜索。
- **菜单栏和浮动窗口**：点击菜单栏图标查看地点卡片，也可置顶或切换到浮动窗口。
- **时间换算**：用时间滚轮查看其他时刻，可显示 UTC 偏移和相对 Mac 当前时区的时差。
- **桌面小组件**：无需打开面板即可查看常用地点时间。小号显示第一个地点，中号最多显示三个。
- **日历和提醒**：授权后可在面板中查看接下来的日历事项，也可以为地点设置提醒。

## 关于这个分支

本项目 fork 自 Abhishek Banthia 创建的 [Clocker](https://github.com/n0shake/Clocker)。感谢原作者和上游贡献者。

这个分支保留了原项目的世界时钟功能，并打磨了日常使用的细节。加入简体中文界面和本地化日期，改进地点卡片的排版、长日期的换行、拖动排序和浮动窗口交互。首选项里的排序可以先预览，点击「应用排序」后才更新面板。复制全部时间时，输出也会遵循卡片从上到下的顺序。

## 下载与开发

- 到本分支的 [GitHub Releases](https://github.com/w8y56f/clocker/releases) 查看可用版本。
- 从源码开发时，用 Xcode 打开 `Clocker/Clocker.xcodeproj`，选择 `Clocker` scheme。运行小组件需要为应用和小组件配置同一开发团队及共享 App Group，然后先启动应用并添加地点，再从 macOS 小组件图库添加 Clocker Time Zones。
- 打包和 Sparkle 更新流程见[发布说明](docs/updates.md)。

## 许可证

MIT。Copyright © 2015–2026 Adrak Studio LLC.
