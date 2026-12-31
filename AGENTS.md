## 全信共享开发记忆

开工先读 [共享开发记忆](../全信-AI共享开发记忆.md) 末尾的任务记录。修改前登记范围，完成或暂停时按同一编号追加结果。只读咨询无需登记。独立检出时优先使用原工作区 `/Users/mac/code/全信-AI共享开发记忆.md`。无法访问时说明情况并提供可追加的交接记录。

# 全信弹窗规范

Flutter 应用内的弹窗统一使用 `lib/shared/widgets/app_modal.dart`，沿用「清晰分区」和「底部引导」两种样式。

- 普通提示、简短确认、危险操作确认使用 `showAppDialog` 和 `AppDialog`。需要例子的说明单独分区，保留安全提示。
- 长说明、多步操作、版本更新使用 `showAppSheet` 和 `AppSheet`。分项说明使用 `AppGuide`，长列表使用 `AppSheet.list` 参数按需构建。
- 选项与长按菜单使用 `showAppMenu` 或 `AppMenuButton`。带独立滚动或输入区的面板可在 `showAppSheet` 内构建，外层已处理安全区和软键盘。
- `AppModalAction` 的主操作放在列表末尾，危险操作指定 `destructive: true`。保留原有的关闭限制、操作回调和返回值。
- WebView 游戏弹窗复用 `assets/games/shared/app-modal.css`。有导出模板时同步修改模板，避免下次导出丢失样式。
- 修改后运行 `flutter test --no-pub test/shared/widgets/app_modal_test.dart` 和相关业务测试，检查窄屏、大字号、深色和键盘弹出时的布局。

## 全信主题套装约定

今后新增、改造的所有功能模块，包含设置入口、子菜单、子页面、弹窗、操作面板、空状态和错误状态，都须跟随用户当前主题套装及明暗模式。复用 ShopSkin、JadeGlassPalette、JadeGlassPageScaffold、主题图标与统一 AppModal 组件，避免写死默认套装颜色。交付前覆盖各套装、窄屏、大字号及键盘场景。
