# 迁移进度（PROGRESS）

## 已确认决策（2026-12-19）

| 编号 | 决策 |
|---|---|
| Q1 | 仅 Android；Dart/Flutter 承担全部状态、协议、算法与 UI；Android 侧保留薄的原生平台通道（Kotlin）。Palette 取色优先原生通道，若不可行再走纯 Dart（M13 前定）。 |
| Q2 | `git init`；旧工程原样移动到 `legacy/`（40 个文件哈希核对一致）；Flutter 工程位于仓库根目录；旧 CI 留在 `legacy/.github/workflows/build.yml`。 |
| Q3 | 构建/测试/差分校验由 GitHub Actions 执行（`.github/workflows/ci.yml`）；本机不安装 Flutter/Dart/Android SDK。旧代码黄金采集器用本机 JDK 22 + 缓存 Gradle 8.9 可运行（生成黄金值时使用）。 |
| Q4 | UI 按新设计重构：现代简约、轻量化、Material Design 3、卡片式仪表盘（不做 Compose 像素级复刻）。数值/文案差分口径：字节/整数/字符串逐位一致；Float/颜色允许在 fixture 注明容差；lint = `flutter analyze` 零告警，`dart format` 检查。 |
| Q5（默认） | 保留 `app.podsbridge`、`2.3.0+4`、应用名 `PodsBridge`、通知渠道 `pods_status`；兼容读取旧 `podsbridge` SharedPreferences（一次性迁移，M13 实现）。 |
| Q6（默认） | 中文文案硬编码；时间用设备本地时区；数字/十六进制格式固定 ASCII/点号（不复刻 Locale 逗号小数点）。 |
| Q7（默认） | 不迁移旧死代码/半成品 API（`ShizukuBridge.hardenStandby`、`AapCtl.STEM_CONFIG`、`Ringer.ringing`），在模块记录中说明。 |

其余未特别确认的 Q8–Q39 按 `OPEN_QUESTIONS.md` 的「建议」执行（原样保留旧行为），进入对应模块前在 `PROGRESS.md` 记录。

## 阶段状态

| 阶段 | 状态 | 说明 |
|---|---|---|
| 阶段 1：只读摸底 | 完成 | 产出 `MIGRATION.md`、`OPEN_QUESTIONS.md`；未改动旧代码。 |
| 阶段 2：骨架 + 黄金用例 + 差分基建 | 进行中（本地可验证部分已验证，CI 待首次触发） | 见下。 |
| 阶段 3：逐模块迁移 | 进行中（M1 已实现，待 CI 验证） | 顺序：M1 ProtoReader → M2 HeadCodec → M3 AAP protocol → … |

## 阶段 2 交付清单

- [x] git 基线提交 `089e635`：原 Kotlin/Android 工程移入 `legacy/`（只移动不改内容），迁移文档与 `.claude/skills` 一并入库；`.gitattributes` 关闭换行规范化以保留旧字节。
- [x] Flutter 工程骨架（根目录）：`pubspec.yaml`（`2.3.0+4`，Flutter 3.29.3 / Dart ^3.6.0）、`analysis_options.yaml`（`flutter_lints`）、`lib/main.dart`、MD3 卡片仪表盘主题与四 Tab 壳、`android/` 宿主（AGP 8.7.3 / Kotlin 2.0.21 / Gradle wrapper 8.10.2 / compileSdk 35 / minSdk 29，权限与旧 Manifest 一致）。
- [x] M0 基础端口：`lib/core/storage/key_value_store.dart`（`KeyValueStore` + `InMemoryKeyValueStore`）、`lib/core/clock.dart`、`lib/core/diagnostics/log_sink.dart`，配套单测。
- [x] 只读旧代码采集器 `tool/legacy_harness/`（Kotlin/JVM + Gson）：Gradle 构建时把选定的旧源文件复制到 `build/legacy-src` 编译（不改 `legacy/`），仅用最小 `android.content.SharedPreferences/Context` 假实现支撑 `Prefs.kt`。支持 `--cases` 批量执行与 `--verify` 校验夹具。
- [x] 黄金夹具 `test/fixtures/aap/aap_core.json`：M1–M3 语料 **749 条**（边界 + 固定种子随机），由真实 legacy Kotlin 执行生成；本地 `--verify` 结果：`verified 749 case(s), 0 mismatch(es)`。
- [x] 确定性语料生成脚本 `tool/corpus/gen_aap_fixtures.py`（可重现生成上述夹具）。
- [x] 差分运行器 `tool/diff_runner.dart` + 适配器注册表 `tool/diff/adapters.dart`（当前无模块适配器，749 条显示为 pending；M1 起逐个接入）+ 自测 `test/tool/diff_runner_test.dart`。
- [x] GitHub Actions `.github/workflows/ci.yml`：`flutter`（analyze / test / debug APK / format）、`legacy-harness`（重新编译旧代码并逐条校验夹具）、`diff`（夹具 schema 校验 + 适配器回放）。

## 验证状态（如实记录）

- **已在本地实际运行**：
  - `git` 基线提交与 legacy 文件哈希校验；
  - `tool/legacy_harness` 编译（JDK 22 + Gradle 8.9，需 `-Dhttp.nonProxyHosts="*" -Dhttps.nonProxyHosts="*"` 绕过用户目录里失效的 127.0.0.1:12000 代理）；
  - `gen_aap_fixtures.py` 生成 749 条夹具，`--verify` 0 mismatch。
- **尚未实际运行（缺少 Flutter/Dart SDK；按 Q3 由 CI 执行）**：
  - `flutter pub get` / `flutter analyze` / `flutter test` / `flutter build apk --debug`；
  - `dart run tool/diff_runner.dart --check-fixtures` 与回放（待首次推送触发 CI 验证）；
  - `dart format` 检查（首次 CI 若报格式差异，按输出运行 `dart format lib test tool` 即可）。

## 模块迁移记录

### M1 `aap/proto` — ProtoReader

- 状态：**已实现并提交；CI 尚未实际运行**（本机无 Flutter/Dart，按 Q3 由 GitHub Actions 验证）。
- 实现：
  - `lib/core/aap/proto_reader.dart`：sealed `ProtoValue`（`ProtoVarint`/`ProtoFixed32`/`ProtoFixed64`/`ProtoBytes`）、`ProtoField`、`ProtoReader`。
  - 对应契约 `MIGRATION.md` §5.1：畸形/截断输入返回已解析部分；varint 最多 10 字节、第 10 字节只保留 bit0 到 bit63、带延续位时消耗后失败；field number 经 `>>> 3` 后按 Int32 截断、`<= 0` 停止；fixed32/fixed64 小端且有符号；bytes 长度须在 `[0, Int32.MAX]` 且不越界，切片为 `Uint8List`。
- 差分接入：`tool/diff/proto_adapter.dart` 注册 `proto.readAll`；`tool/diff/registry.dart` 拆分出注册表类型；`tool/diff/adapters.dart` 汇总注册。
- 测试：
  - `test/core/aap/proto_reader_test.dart`：手写边界单测（varint 边界/负值/10 字节/固定宽度/bytes/畸形截断/pos 与 end）。
  - `test/core/aap/proto_golden_test.dart`：回放夹具中全部 199 条 `proto.readAll` 黄金用例。
- 本地已做校验：用 Python 镜像逐条运行 199 条 `proto.readAll` 黄金用例 → 0 差异；仅验证算法逻辑，**不等同于 Dart 编译/analyze/test 通过**。dart format 也未在本地执行。
- 已知待 CI 确认：`flutter analyze` 零告警、`flutter test`、`diff_runner` 回放（199 executed / 550 pending）与格式检查。

## 下一模块

- **M2：`aap/head_codec`（HeadCodec）**
  - 输入契约：`MIGRATION.md` §5.2；黄金用例：`aap_core.json` 中 `head.*` 共 76 条；
  - 新增 `lib/core/aap/head_codec.dart`（依赖 `KeyValueStore`），`tool/diff/head_codec_adapter.dart` 注册 `head.parseMap/encodeMap/numbers/decode/describe/calibrate/loadMap`；
  - 注意：`numbers` 与 Double 输出用 IEEE-754 位模式字符串比对；`q` 的 .5 向 +∞ 舍入（`-0.5 → 0`）；已保存映射缺字段时回退到位置值。
  - 完成门槛：CI 三 job 全绿 + `PROGRESS.md` 更新 + 单独 commit。
