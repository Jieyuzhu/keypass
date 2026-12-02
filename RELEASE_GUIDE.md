# keypass 上架 Google Play 与 Apple App Store 指南

本工程已完成正式包名（`io.github.jieyuzhu.keypass`）、品牌图标、R8 混淆、iOS 加密合规声明、应用内永久注销账号（`DELETE /api/v1/account`）及隐私政策页（`https://jieyuzhu.github.io/keypass/privacy.html`）的改造。

---

## 一、Google Play 上架步骤（个人开发者，一次性 \$25）

1. **生成 Android 正式签名证书（`.jks`）**：
   在任意装有 JDK 的终端运行（妥善保管 `.jks` 与密码，丢失后无法更新已上架应用）：
   ```bash
   keytool -genkey -v -keystore keypass-release.jks -alias keypass \
     -keyalg RSA -keysize 2048 -validity 10000
   ```
2. **配置 GitHub Repository Secrets**（仓库 `Settings → Secrets and variables → Actions`）：
   - `ANDROID_KEYSTORE_BASE64`：`base64 -w 0 keypass-release.jks` 的输出
   - `ANDROID_KEYSTORE_PASSWORD`：Keystore 密码
   - `ANDROID_KEY_ALIAS`：`keypass`
   - `ANDROID_KEY_PASSWORD`：Key 密码
3. **触发云端打包**：
   推送代码或打 Tag（`git tag v1.0.0 && git push origin v1.0.0`），在 GitHub Actions 的 `keypass-android-release` Artifact 中下载已签名的 `app-release.aab`。
4. **Google Play Console 提交流程**：
   - 创建应用，隐私政策填写：`https://jieyuzhu.github.io/keypass/privacy.html`
   - **Data Safety（数据安全表）**：
     - 声明“仅当用户主动开启同步时，才收集邮箱用于账号管理；应用不收集生物识别数据，无广告与追踪”。
     - 勾选“提供应用内账号删除路径”（对应「设置 → 永久注销云端账号」）。
   - 上传 `app-release.aab` 至**封闭测试（Closed Testing）**，邀请至少 12 名测试人员连续测试满 14 天后即可申请发布正式版。

---

## 二、Apple App Store 上架步骤（个人开发者，\$99/年）

由于您当前没有本地 Mac，已配置 **GitHub Actions `macos-latest` 云端打包与 TestFlight 直传**：

1. **在 Apple Developer 后台准备**：
   - 创建 App ID：`io.github.jieyuzhu.keypass`（确保开启关联能力默认即可）。
   - 申请 **Apple Distribution** 证书并导出 `.p12`；创建对应的 **App Store Provisioning Profile**（`.mobileprovision`）。
   - 在 App Store Connect → 用户和访问 → 密钥 中生成 **App Store Connect API Key**（`.p8`），记录 `Key ID` 与 `Issuer ID`。
2. **配置 GitHub Repository Secrets**：
   - `APPLE_P12_BASE64`：`.p12` 证书的 Base64
   - `APPLE_P12_PASSWORD`：`.p12` 密码
   - `APPLE_PROVISION_PROFILE_BASE64`：`.mobileprovision` 的 Base64
   - `APP_STORE_CONNECT_API_KEY_ID`、`APP_STORE_CONNECT_API_ISSUER_ID`、`APP_STORE_CONNECT_API_KEY_BASE64`
3. **云端编译并上传 TestFlight**：
   - 在 GitHub Actions 手动运行 `keypass CI & Multi-Platform Release`（或推送 `v*` Tag），`ios-build` 任务会自动编译 `.ipa` 并通过 `xcrun altool` 推送至 TestFlight。
4. **App Store Connect 提审注意项**：
   - **加密出口合规**：`Info.plist` 已配置 `ITSAppUsesNonExemptEncryption = YES`。因为 keypass 使用标准公开加密算法（`AES-256-GCM`、`Argon2id`）用于个人数据保护，在 App Store Connect 后台填写加密合规问卷时按实际加密用途如实申报即可。
   - **App 隐私标签**：与 Google Play 一致，隐私政策 URL 填写 `https://jieyuzhu.github.io/keypass/privacy.html`。
