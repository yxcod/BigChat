# vivo 离线消息接入

1. 在 vivo 开放平台为 com.yxcod.bigchat 申请推送权限，检查正式签名、消息分类和通知渠道。按[极光厂商参数指南](https://docs.jiguang.cn/jpush/client/Android/android_3rd_param)将服务端参数配置到极光对应应用的 vivo 厂商通道。不要把 AppSecret 或 Master Secret 写入 App。
2. Mac 构建机在已有的 ~/BigChatKeys/android-sdk.properties 中设置 official.vivo.appId 和 official.vivo.appKey。保留原有 official.jpush。仅配置一项会中止构建。两项都未配置时继续使用原来的极光通道。
3. 沿用 tool/android_release/build.sh 的正式签名流程。仅 official 版本加入 vivo 组件。升级 jpush_flutter 时同步检查其 Android 依赖版本和厂商插件版本。
4. 先部署配套服务端，安装正式签名包后登录并允许通知。核查极光设备注册和 vivo 厂商通道状态。锁屏后用好友账号发普通私聊、群聊，检查厂商回执、通知展示和点击跳转。请勿使用系统强制停止来模拟正常退后台。

厂商接入文档见[极光 SDK 集成指南](https://docs.jiguang.cn/jpush/client/Android/android_3rd_guide)。
