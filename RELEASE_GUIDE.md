# keypass 上架指南

Android 包名和 iOS Bundle ID 均为 `io.github.jieyuzhu.keypass`。填写商店表单时使用 [隐私政策网址](https://jieyuzhu.github.io/keypass/privacy.html) 和 [同步账号注销网址](https://jieyuzhu.github.io/keypass/privacy.html#account-deletion)。

## Google Play

### 生成并配置上传密钥

若 Play Console 已绑定上传证书，继续使用对应的密钥库。首次上架且使用 Play App Signing 时，在自己控制的电脑上用 JDK 生成上传密钥，并保存好密钥库与密码。Google Play 使用独立的应用签名密钥给分发版本签名。 [Android 签名文档](https://developer.android.com/studio/publish/app-signing)

```bash
keytool -genkeypair -keystore keypass-release.jks -storetype JKS \
  -alias keypass -keyalg RSA -keysize 2048 -validity 10000
keytool -list -v -keystore keypass-release.jks -alias keypass
```

在本机登录自己的 GitHub CLI 后，运行以下命令。两个密码在 CLI 提示时输入。也可在仓库的 Actions Secrets 页面配置这四项。 [Actions Secrets](https://github.com/Jieyuzhu/keypass/settings/secrets/actions) · [GitHub 配置文档](https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/use-secrets)

```bash
base64 < keypass-release.jks | tr -d '\r\n' | gh secret set ANDROID_KEYSTORE_BASE64 -R Jieyuzhu/keypass
gh secret set ANDROID_KEYSTORE_PASSWORD -R Jieyuzhu/keypass
printf '%s' keypass | gh secret set ANDROID_KEY_ALIAS -R Jieyuzhu/keypass
gh secret set ANDROID_KEY_PASSWORD -R Jieyuzhu/keypass
```

在 Actions 手动运行 `keypass CI & Multi-Platform Release`，从 `keypass-android-release` 下载 `app-release.aab`。在本机用 `keytool -printcert -jarfile app-release.aab` 核对证书 SHA-256 与上传密钥一致。缺少签名配置时，CI 会使用调试证书完成构建验证。

### 填写表单和上传

| Play Console 字段 | keypass 的填写依据 |
| --- | --- |
| 隐私政策 | 填写本页开头的隐私政策链接。 |
| App access | 审核员可直接创建本地密码库，无须账号、邮箱或服务器。若提供自建同步的审核示例，在审核说明中提供可访问的 HTTPS 测试服务器和专用测试账号。 |
| Data safety | 默认离线。主动使用同步时，邮箱发送至用户指定的服务器，用于创建和识别同步账号。该路径属于可选的账号管理功能。同步还会发送派生认证凭据和端到端加密的记录。依 Google 的定义核对端到端加密豁免，以及实际服务器运营方、数据处理和传输方式。生物识别由操作系统处理，项目无广告和追踪 SDK。 |
| Data deletion | 应用内路径为「设置 → 永久注销云端账号」。将本页开头的账号注销网址填入表单，并通过浏览器用测试账号走完注销流程。 |

[Data safety 说明](https://support.google.com/googleplay/android-developer/answer/10787469) · [账号注销要求](https://support.google.com/googleplay/android-developer/answer/13327111)

启用 Play App Signing，上传已核对证书的 AAB 至测试轨道。适用 Google 新个人开发者测试要求时，至少 12 名测试者须连续加入封闭测试 14 天，再申请正式发布资格。 [封闭测试要求](https://support.google.com/googleplay/android-developer/answer/14151465)

## Apple App Store

### 签名和 TestFlight

1. 在 Apple Developer 注册 Bundle ID `io.github.jieyuzhu.keypass`，为该 ID 创建 Apple Distribution 证书及 App Store 分发描述文件。在 App Store Connect 创建同 Bundle ID 的应用记录。
2. 将含私钥的 `.p12`、其密码及 `.mobileprovision` 分别配置到 `APPLE_P12_BASE64`、`APPLE_P12_PASSWORD`、`APPLE_PROVISION_PROFILE_BASE64`。二进制文件使用单行 Base64。CI 也支持设置 `MACOS_KEYCHAIN_PASSWORD` 作为临时签名钥匙串密码。
3. 若要由 CI 上传 TestFlight，在 App Store Connect 创建有上传权限的 API 密钥，将 Key ID、Issuer ID 和 `.p8` 的单行 Base64 分别写入 `APP_STORE_CONNECT_API_KEY_ID`、`APP_STORE_CONNECT_API_ISSUER_ID`、`APP_STORE_CONNECT_API_KEY_BASE64`。
4. 手动运行发布工作流。核对 iOS 日志是否走了签名 IPA 分支、`keypass-ios-ipa` 是否存在，以及对应构建是否在 TestFlight 完成处理。证书和描述文件缺失时，CI 会执行 `--no-codesign` 编译验证。

[App Store Connect 上传指南](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds)

### 填写审核与合规信息

- **App Privacy**。填写隐私政策网址。核对实际发布版本中开发者或合作方可访问的离端数据。如果运营同步服务器并保存邮箱，则按「Contact Info → Email Address」「App Functionality」「Linked to the User」核对申报。同时核对账号标识与其他实际留存字段。设备上的主密码、明文条目及系统生物特征由本地处理。 [Apple 隐私标签说明](https://developer.apple.com/app-store/app-privacy-details/)
- **Encryption Export Compliance**。当前 `Info.plist` 中 `ITSAppUsesNonExemptEncryption` 为 `YES`。应用使用客户端实现的 Argon2id、HKDF-SHA256 和 AES-256-GCM 来保护密码库。按 App Store Connect 问卷、分发地区及实际实现确定是否适用豁免、是否需要文件，以及是否应调整该字段。 [Apple 加密出口流程](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance)
- **App Review Information**。填写可联系的审核联系人。若提供审核用同步环境，使用可访问的 HTTPS 测试服务器和专用测试账号。 [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)

可用于审核说明的英文文案：

> keypass opens in local mode. On first launch, set and confirm a master password, then tap Create Encrypted Vault. Biometric unlock is optional when available. The vault can be used without an account or a network connection. To test optional self-hosted sync, select “Restore from a self-hosted server” on the first screen. To delete a sync account, open Settings and select “Delete Cloud Account Permanently.”
