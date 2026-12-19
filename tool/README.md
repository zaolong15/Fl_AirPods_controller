# 工具说明

## `legacy_harness/`（Kotlin/JVM）

只读编译选定的 `legacy/` 源文件（`syncLegacySources` 复制到 `build/legacy-src`，不改动 `legacy/`），用最小 `android.content.SharedPreferences/Context` 假实现驱动 `Prefs.kt`。输出规范化的 JSON 结果，供黄金夹具生成与校验。

```bash
# 构建（本机 JDK 22 + 缓存 Gradle 8.9 时）
gradle -p tool/legacy_harness installDist

# 批量执行
legacy-harness --cases <cases.json>     # {cases:[{id,command,input,prefs?}]} -> {results:[...]}

# 校验夹具（逐条重新执行并与 expected 比较）
legacy-harness --verify test/fixtures/aap/aap_core.json
```

命令列表：
- M1–M3（`test/fixtures/aap/aap_core.json`，749 条）：`proto.readAll`、`head.parseMap/encodeMap/numbers/decode/describe/calibrate/loadMap`、`aap.parse/parseAll/parseHeadFields/hex/unhex/constants/command`
- M4–M7（`test/fixtures/{gestures,effects,ble,media}/*.json`，276 条）：`gestures.scenario`、`effects.scenario`、`ble.scenario`、`media.eval`、`media.scenario`

生成器：`tool/corpus/gen_aap_fixtures.py`（M1–M3）、`tool/corpus/gen_core_fixtures.py`（M4–M7，支持 `--module` 与 `--out-dir`，固定随机种子）。

## `corpus/gen_aap_fixtures.py`

确定性生成 M1–M3 边界 + 随机语料，调用 harness 产出 `test/fixtures/aap/aap_core.json`。

```bash
python tool/corpus/gen_aap_fixtures.py --java "<path-to-java.exe>"
```

在 Windows 上 JVM 标准输出默认 GBK，harness 自身已强制 UTF-8；脚本也传入 `-Dfile.encoding=UTF-8`。

## `diff_runner.dart`

读取夹具文件/目录并运行 `tool/diff/adapters.dart` 中注册的 Dart 适配器：

```bash
dart run tool/diff_runner.dart --check-fixtures --fixtures test/fixtures
dart run tool/diff_runner.dart --fixtures test/fixtures                 # 严格：有 pending 或差异则失败
dart run tool/diff_runner.dart --allow-pending --fixtures test/fixtures # 迁移期间允许 pending
```

无 Flutter SDK 时可运行纯 Dart 校验（自动复制 `lib/core`、`tool/diff*`、核心测试与夹具到 scratch 包，替换 `flutter_test`→`test`，再执行 analyze/test/diff）：

```bash
python tool/local_pure_check.py --dart <path-to-dart.exe> --strict-diff
# 可选：--exclude lib/core/service（跳过正在开发中的目录）
```

夹具格式（schema 1）：

```json
{
  "schema": 1,
  "module": "aap_core",
  "cases": [
    {
      "id": "aap/parse-noise",
      "command": "aap.parse",
      "input": {"bytes": [4, 0, 4, 0, 9, 0, 13, 2, 0, 0, 0]},
      "prefs": {"head_map": "1,2,3,4,5"},
      "expected": {"ok": true, "output": {"event": {"type": "Noise", "mode": "ANC", "raw": 2}}}
    }
  ]
}
```

约定：字节数组统一用无符号整数 `0..255`；64 位整数在 JSON 中以十进制字符串表示；Double 以 IEEE-754 位模式十六进制字符串表示（`%016x`）；Map 保序场景用数组表示；错误用例为 `{"ok": false, "error": "..."}`。

## `check_version_bump.py`

校验 `pubspec.yaml` 的 `X.Y.Z+N` 相对基准提交严格递增（versionName 与 versionCode 都要变大）。CI 中由 `EVENT_NAME` / `PUSH_BEFORE_SHA` / `PR_BASE_SHA` / `REF` 等 GitHub 环境变量驱动；`workflow_dispatch`、初始 push、tag、分支删除会跳过。本地可指定基准：

```bash
python3 tool/check_version_bump.py --base HEAD~1
```
