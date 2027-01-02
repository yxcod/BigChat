# 全信 iOS 推送构建

普通本地构建仍可使用未开通 APNs 的个人签名。需要收远程推送时，使用以下专用构建流程。

1. 使用支持 Push Notifications 的 Apple 开发团队，为 com.yxcod.bigchat 开通推送并更新描述文件。在 Xcode 的 Runner 中选择该团队。
2. 在 Windows 服务端现用极光应用下配置对应 Bundle ID 和 APNs 开发、生产凭据。只将该应用公开的 AppKey 提供给构建命令。禁止把 Master Secret、苹果私钥放入客户端。
3. 先部署支持 ios 和 ios_dev 的 ChatServer。在独立客户端工作区设置 QX_JPUSH_APP_KEY 环境变量，然后运行下方命令之一。构建期间不要同时在同一目录启动其他 iOS 构建。
4. 安装后登录，允许系统通知，检查全信通知开关。接收手机退至桌面，另一账号分别发送普通私聊和群聊。检查通知、点击跳转、返回前台后无重复提醒。再测试断网、锁屏、切换账号、关闭横幅。后台在线状态按真实心跳计算。

```sh
bash tool/ios_push/build.sh development
bash tool/ios_push/build.sh production
```

前者用于开发签名实机，后者用于发布 IPA。脚本会验证实际签名权限。没有相应权限、推送证书或设备注册时，不能以构建成功代替送达验证。
