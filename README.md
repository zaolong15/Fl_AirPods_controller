# PodsBridge（Flutter + Dart 迁移版）

本仓库正在把 legacy Android/Kotlin 应用（AirPods 控制工具 PodsBridge v2）迁移到 Flutter + Dart。

- `legacy/` — 原始 Kotlin/Android 工程，**只读行为基准，禁止修改**。
- `lib/` — Flutter/Dart 实现（纯 Dart core + 平台端口 + Material 3 / 液态玻璃卡片仪表盘 UI + 个性化页）。
- `android/` — Flutter Android 宿主（薄平台通道、固定 release 签名配置、桌面图标变体）。
- `test/`、`test/fixtures/` — 单测/组件测试与旧代码采集的黄金夹具。
- `tool/legacy_harness/` — 只读编译旧 Kotlin 源文件的 JVM 采集器（黄金用例生成与校验）。
- `tool/diff_runner.dart` — 差分回放运行器（Dart 实现 vs 黄金用例）。
- `tool/corpus/gen_aap_fixtures.py` — 确定性语料生成脚本。

文档：`MIGRATION.md`（行为契约与迁移方案）、`OPEN_QUESTIONS.md`（待确认清单）、`PROGRESS.md`（进度与决策记录）、`SIGNING.md`（版本号规则与固定发布签名配置）。

## 常用命令（CI / 本地有 SDK 时）

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
flutter build apk --release   # 需先配置签名，见 SIGNING.md

# 校验版本号已递增（相对上次提交）
python3 tool/check_version_bump.py --base HEAD~1

# 校验黄金夹具仍与 legacy 行为一致（需 JDK 17+）
gradle -p tool/legacy_harness installDist
tool/legacy_harness/build/install/legacy-harness/bin/legacy-harness \
  --verify test/fixtures/aap/aap_core.json

# Dart 侧差分回放
dart run tool/diff_runner.dart --check-fixtures --fixtures test/fixtures
dart run tool/diff_runner.dart --allow-pending --fixtures test/fixtures
```

CI 配置见 `.github/workflows/ci.yml`（Flutter 3.29.3 / Java 17 / Gradle 8.10.2）。push / workflow_dispatch 会校验版本号、构建固定 release 签名 APK 并上传 artifact `PodsBridge-release-apk`（详见 `SIGNING.md`）；PR 只跑检查与测试。
