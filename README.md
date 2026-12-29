# flutter_base

[全信 AI 接手、维护与发布手册](docs/AI_HANDOFF.md) · 包含客户端、官网、管理中心、服务端、测试和回滚步骤。

## 全信多人合作游戏

新项目沿用[多人合作游戏联网架构决策](https://github.com/yxcod/chatServer/blob/main/docs/multiplayer-host.zh-CN.md)。
同级检出两个仓库时，文档位于 `../chatServer/docs/multiplayer-host.zh-CN.md`。
默认动态选举玩家手机担任主机，队友优先直连，无法直连的玩家单独走 UDP 中转。

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
