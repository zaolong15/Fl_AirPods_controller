# 版本号与固定发布签名（SIGNING）

## 规则

1. **每次更新必须递增版本号**：修改 `pubspec.yaml` 的 `version: X.Y.Z+N`，其中 `X.Y.Z`（versionName）与 `N`（versionCode）都必须比上一次更新严格变大。CI 通过 `tool/check_version_bump.py` 对比推送前提交（push）或 PR base 强制检查；仅修改 `.github/`、`tool/`、`.md` 文档等非应用文件时自动跳过（不要求为 CI/文档改动额外递增版本）。
2. **禁止提交签名材料**：keystore（`.p12`/`.jks`/`.keystore`）、口令、`android/key.properties` 与 base64 副本都只保存在仓库外（本机路径：`D:\Games\deepseek\PodsBridge_signing\`）和 GitHub Actions Secrets 中。
3. **CI 只产出固定 release key 签名的 APK**：`push` / `workflow_dispatch` 构建 `flutter build apk --release`，用 `apksigner` 校验签名并比对证书 SHA-256 后上传 artifact `PodsBridge-release-apk`。缺少签名配置时 CI 明确失败，不回退 debug key。PR 只跑版本检查、analyze、test、format，不接触密钥、不产出 APK。
4. **不手动传 `--build-name/--build-number`**：版本由 `pubspec.yaml` 决定，Flutter 会写入 `android/local.properties` 供 Gradle 使用。
5. 旧的 debug 签名安装包与新的固定 release 签名不一致，首次切换必须先卸载旧版再安装新版；之后同一 keystore 签名的 APK 可以直接覆盖升级。

## 密钥规格（当前）

| 项 | 值 |
|---|---|
| 格式 | PKCS12 |
| 密钥 | RSA 4096，`SHA256withRSA`，有效期 10000 天 |
| 别名 | `podsbridge` |
| 本机文件 | `D:\Games\deepseek\PodsBridge_signing\podsbridge-release.p12` |
| base64 副本 | `D:\Games\deepseek\PodsBridge_signing\podsbridge-release.b64`（单行，用于粘贴到 secret） |
| 口令 / 证书指纹 | 见 `D:\Games\deepseek\PodsBridge_signing\signing-info.txt` |

请离线备份整个 `PodsBridge_signing` 目录。**丢失 keystore 后，已安装用户将无法直接升级**（只能卸载重装或换 applicationId）。

## GitHub 配置（网页操作）

仓库：<https://github.com/zaolong15/Fl_AirPods_controller>

1. 打开 **Settings → Secrets and variables → Actions → Secrets**，依次新建：
   - `ANDROID_KEYSTORE_BASE64`：粘贴 `podsbridge-release.b64` 的全部内容（单行，不要换行/空格）
   - `ANDROID_KEYSTORE_PASSWORD`：粘贴 `signing-info.txt` 中的 `Store/key pass`
   - `ANDROID_KEY_ALIAS`：`podsbridge`
2. 切到同页 **Variables** 标签，新建：
   - `ANDROID_CERT_SHA256`：粘贴 `signing-info.txt` 中的 `Cert SHA-256`（64 位小写十六进制，无冒号）
3. 若需要重新生成密钥（例如丢失），按下方命令生成后更新以上 4 项即可；但更换密钥后老用户同样需要卸载重装。

## 本地生成密钥的命令（备查）

```bash
mkdir -p /d/keys
read -rsp "Keystore password: " KEYSTORE_PASSWORD; echo
export KEYSTORE_PASSWORD
"/d/Program Files/Java/jdk-22/bin/keytool.exe" -genkeypair -v \
  -keystore "D:/keys/podsbridge-release.p12" -storetype PKCS12 \
  -alias podsbridge -keyalg RSA -keysize 4096 -sigalg SHA256withRSA \
  -validity 10000 \
  -dname "CN=PodsBridge, OU=Android, O=PodsBridge, L=Beijing, ST=Beijing, C=CN" \
  -storepass:env KEYSTORE_PASSWORD -keypass:env KEYSTORE_PASSWORD
base64 -w0 "D:/keys/podsbridge-release.p12" > "D:/keys/podsbridge-release.p12.b64"
"/d/Program Files/Java/jdk-22/bin/keytool.exe" -J-Duser.language=en -list -v \
  -keystore "D:/keys/podsbridge-release.p12" -storetype PKCS12 \
  -alias podsbridge -storepass:env KEYSTORE_PASSWORD | grep 'SHA256:'
```

## 本地 release 构建（可选）

新建被忽略的 `android/key.properties`：

```properties
storeFile=D:/keys/podsbridge-release.p12
storePassword=你的口令
keyAlias=podsbridge
keyPassword=你的口令
```

或设置环境变量 `ANDROID_KEYSTORE_PATH` / `ANDROID_KEYSTORE_PASSWORD` / `ANDROID_KEY_ALIAS`，然后：

```bash
flutter build apk --release
```

未配置签名时 release 构建会给出明确错误，不会产出未签名或 debug 签名的 release 包。

## CI 行为

- `push`（含 GitHub 网页上传提交）与 `workflow_dispatch`：
  1. `tool/check_version_bump.py` 校验版本递增（`workflow_dispatch`、初始 push、tag、分支删除跳过）；
  2. analyze / test；
  3. 校验 secrets → 解码临时 keystore → `keytool` 校验别名/口令 → `flutter build apk --release --no-pub`；
  4. `apksigner verify --verbose --print-certs` 并比对 `ANDROID_CERT_SHA256`；
  5. 上传 `PodsBridge-release-apk`（压缩包内文件名 `PodsBridge-<version>.apk`，如 `PodsBridge-2.4.2+7.apk`）；
  6. 清理临时 keystore，最后做 `dart format` 检查。
- `pull_request`：只跑版本检查、analyze、test、format；不构建/上传 APK，也不需要 secrets。
- **一次更新请尽量用一次提交/一次网页上传完成**（包含 `pubspec.yaml` 版本修改）：GitHub 网页分多次上传会触发多次 push，每次 push 都会要求相对上一次提交递增版本号。

## 版本递增脚本

```bash
python3 tool/check_version_bump.py --base HEAD~1   # 本地检查
```
