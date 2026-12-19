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

命令列表：`proto.readAll`、`head.parseMap/encodeMap/numbers/decode/describe/calibrate/loadMap`、`aap.parse/parseAll/parseHeadFields/hex/unhex/constants/command`（M1–M3）。后续模块按需在 `build.gradle.kts` 的 `include(...)` 中追加旧文件并扩展命令。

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
dart run tool/diff_runner.dart --fixtures test/fixtures                 # 有 pending 则失败
dart run tool/diff_runner.dart --allow-pending --fixtures test/fixtures # 迁移期间允许 pending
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
