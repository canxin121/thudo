# THUdo 全平台 Release CI/CD 指南

本仓库采用**模块化、各平台独立可测、顶层 `release.yml` 汇总发版**的 GitHub Actions 构建体系。

## 架构总览

| Workflow | 作用 | 触发方式 |
| --- | --- | --- |
| `.github/workflows/build-android.yml` | 构建 Android 分 ABI APK、通用 APK 与 AAB | `workflow_call` / `workflow_dispatch` |
| `.github/workflows/build-linux.yml` | 构建 Linux 全主流发行版包（deb / rpm / pkg.tar.zst / AppImage / tar.gz） | `workflow_call` / `workflow_dispatch` |
| `.github/workflows/build-macos.yml` | 构建 macOS `.dmg` 与便携 `.zip` | `workflow_call` / `workflow_dispatch` |
| `.github/workflows/build-windows.yml` | 构建 Windows Inno Setup 安装包与便携 `.zip` | `workflow_call` / `workflow_dispatch` |
| `.github/workflows/build-ios.yml` | 构建 iOS 未签名 `.ipa`（支持可选签名分支） | `workflow_call` / `workflow_dispatch` |
| `.github/workflows/release.yml` | 运行 `prepare` 检查、并行调用 5 平台构建、生成 `SHA256SUMS.txt` 并发布 GitHub Release | `push` (`tags: ['v*']`) / `workflow_dispatch` |

## 产物命名规范

统一格式：`THUdo-<version>-<platform>-<arch>.<ext>`

- **Android**：
  - `THUdo-<version>-android-arm64-v8a.apk`
  - `THUdo-<version>-android-armeabi-v7a.apk`
  - `THUdo-<version>-android-x86_64.apk`
  - `THUdo-<version>-android-universal.apk`
  - `THUdo-<version>-android.aab`
- **Linux（`x64` & `arm64`）**：
  - `THUdo-<version>-linux-<arch>.deb`
  - `THUdo-<version>-linux-<arch>.rpm`
  - `THUdo-<version>-linux-<arch>.pkg.tar.zst`
  - `THUdo-<version>-linux-<arch>.AppImage`
  - `THUdo-<version>-linux-<arch>.tar.gz`
- **macOS（`arm64` Apple Silicon & `x64` Intel）**：
  - `THUdo-<version>-macos-<arch>.dmg`
  - `THUdo-<version>-macos-<arch>.zip`
- **Windows（`x64` & `arm64`）**：
  - `THUdo-<version>-windows-<arch>-setup.exe`
  - `THUdo-<version>-windows-<arch>-portable.zip`
- **iOS**：
  - `THUdo-<version>-ios-arm64-unsigned.ipa`（配置签名 Secrets 时产出 `THUdo-<version>-ios-arm64.ipa`）

## 单平台独立触发测试

每个平台均支持零参数直接通过 GitHub 页面或 `gh` CLI 独立运行：

```bash
gh workflow run build-android.yml
gh workflow run build-linux.yml
gh workflow run build-macos.yml
gh workflow run build-windows.yml
gh workflow run build-ios.yml
```

如需指定 `thukit` 分支或版本号：

```bash
gh workflow run build-linux.yml -f version=0.1.0 -f thukit_ref=main
```

## 正式发版流程

1. 确认 `pubspec.yaml` 版本号已更新并合并到 `main`。
2. 打标签并推送，自动触发 `.github/workflows/release.yml`：

```bash
git tag v0.1.0
git push origin v0.1.0
```

如需 Dry-Run 演练（不创建 GitHub Release，仅汇总产物并生成 `SHA256SUMS.txt`）：

```bash
gh workflow run release.yml -f version=0.1.0-rc.1 -f create_release=false
```

## 可选 GitHub Secrets 清单

所有 Secrets 均已做优雅降级，**零配置即可跑通全平台构建与发版**；配置后自动启用对应签名/公证或私有依赖访问能力：

| Secret 名称 | 适用平台 | 说明 |
| --- | --- | --- |
| `THUKIT_TOKEN` | 全平台 | 拉取 `canxin121/thukit` 用的 PAT（未配置时自动回退到 `github.token`） |
| `ANDROID_KEYSTORE_BASE64` | Android | Base64 编码的 `.jks` / `.keystore` 文件 |
| `ANDROID_KEYSTORE_PASSWORD` | Android | Keystore 密码 |
| `ANDROID_KEY_ALIAS` | Android | Key Alias |
| `ANDROID_KEY_PASSWORD` | Android | Key 密码 |
| `MACOS_CERT_BASE64` | macOS | Base64 编码的 Developer ID Application `.p12` 证书 |
| `MACOS_CERT_PASSWORD` | macOS | `.p12` 证书密码 |
| `MACOS_SIGNING_IDENTITY` | macOS | 签名身份（如 `Developer ID Application: ...`） |
| `APPLE_ID` | macOS | Apple Developer 账号（用于公证） |
| `APPLE_APP_SPECIFIC_PASSWORD` | macOS | App 专用密码（用于公证） |
| `APPLE_TEAM_ID` | macOS | Apple Team ID（用于公证） |
| `IOS_CERT_BASE64` | iOS | Base64 编码的 iOS 分发证书 `.p12` |
| `IOS_CERT_PASSWORD` | iOS | `.p12` 证书密码 |
| `IOS_PROVISIONING_PROFILE_BASE64` | iOS | Base64 编码的 `.mobileprovision` |
| `IOS_EXPORT_OPTIONS_PLIST_BASE64` | iOS | Base64 编码的 `ExportOptions.plist` |
