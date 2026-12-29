# Android 发版

日常发版请按 [增量发布维护](安卓增量发布维护.md) 执行。优先上传生成的「增量上传」子目录内容，服务器自动合成 APK。

旧包 com.example.flutter_base 保持独立。新正式版 com.yxcod.bigchat，测试版 com.yxcod.bigchat.dev。各包登录和本地数据独立。不要卸载旧版来解决签名冲突。

正式证书 SHA-1 为 23:25:F6:27:54:19:E0:1C:FA:B6:87:C3:08:66:FF:31:8B:99:CE:78。当前 Mac 测试证书 SHA-1 为 20:EF:CE:03:28:41:53:82:F5:45:21:44:3D:06:4B:4F:5D:DB:0C:C7。换机器后需复核测试证书。

在百度开放平台分别绑定包名与 SHA-1，在极光分别注册 Android 应用。将客户端 AK、AppKey 填入 ~/BigChatKeys/android-sdk.properties 的 official.baidu、official.jpush、dev.baidu、dev.jpush。不要填入服务端密钥。服务端推送凭据需要与目标应用匹配，单应用服务端应优先正式版，测试版不要混用注册 ID。缺省配置将跳过相应功能。请在公开发布前验证定位、地图及前后台推送。

加密离线备份 ~/BigChatKeys/bigchat-official.jks 和密码，别名 bigchat。现有 Mac 已配置签名助手。仅在迁移环境时使用 swiftc tool/android_release/keychain.swift -o ~/BigChatKeys/bigchat-sign 编译助手并执行 ~/BigChatKeys/bigchat-sign setup，密码通过本机弹窗输入。仅在可信项目中运行签名助手。

在 flutter_base 根目录执行。每次发布都显式增加构建号，以下为下一版示例。签名打包会使用本地依赖，确认已完成 flutter pub get。

```sh
flutter run --flavor dev
sh tool/android_release/build.sh 1.0.2 3
python3 tool/android_release/package.py ../全信安卓发布/1.0.2-2003 '填写真实更新说明'
```

发布工具从生成的 APK 读取实际 versionCode，校验包名、ABI 和签名。只将新目录传到 Windows，按随附部署说明操作。版本记录来自 /version，每次发布递增，日期采用打包日。自动检查间隔 12 小时，手动检查不受限制。下载需用户点击，安装需系统确认。不要将测试签名包发布到下载站。

## 双栈入口与内部测试

正式构建使用 https://app.quanxinapp.com 与 wss://app.quanxinapp.com，更新及发布历史使用 https://www.quanxinapp.com 。均为默认 443，系统选择 IP 协议。历史域名用于识别旧链接及复用本地缓存。不要为正式包指定 API_BASE_URL 或 WS_BASE_URL。

内部测试执行 build.sh 并核对 APK 中的包名、签名及实际版本号，单独存放测试包。不要将未发布版本加入全信安卓发布历史。发布前核对 /version、/download、完整 APK 和补丁 Range 206，验证纯 IPv4、IPv6 和切网重连。不要覆盖服务器的 Caddy 配置。
