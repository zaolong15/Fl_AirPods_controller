package app.podsbridge.harness

import android.content.Context
import android.content.SharedPreferences
import app.podsbridge.Prefs
import app.podsbridge.aap.Aap
import app.podsbridge.aap.AapCtl
import app.podsbridge.aap.AapEvent
import app.podsbridge.aap.HeadCodec
import app.podsbridge.aap.HeadSample
import app.podsbridge.aap.NoiseMode
import app.podsbridge.aap.ProtoReader
import com.google.gson.Gson
import com.google.gson.GsonBuilder
import com.google.gson.JsonArray
import com.google.gson.JsonElement
import com.google.gson.JsonNull
import com.google.gson.JsonObject
import com.google.gson.JsonParser
import java.io.File
import kotlin.system.exitProcess

/**
 * Read-only golden-case collector for the legacy Kotlin implementation.
 *
 * Usage:
 *   --cases  <cases.json>    execute {cases:[{id,command,input}]} and print {results:[...]}
 *   --verify <fixture.json>  re-execute fixture cases and compare with embedded "expected"
 *
 * The legacy sources selected by build.gradle.kts are compiled verbatim; only the
 * Android storage boundary (Prefs) is backed by an in-memory fake.
 */

private val gson: Gson = GsonBuilder().serializeNulls().disableHtmlEscaping().create()
private val prefsBacking = LinkedHashMap<String, Any>()

private class FakeSharedPreferences(private val values: MutableMap<String, Any>) : SharedPreferences {
    override fun getBoolean(key: String, defValue: Boolean): Boolean =
        values[key] as? Boolean ?: defValue

    override fun getInt(key: String, defValue: Int): Int =
        values[key] as? Int ?: defValue

    override fun getString(key: String, defValue: String?): String? =
        values[key] as? String ?: defValue

    override fun edit(): SharedPreferences.Editor = object : SharedPreferences.Editor {
        override fun putBoolean(key: String, value: Boolean): SharedPreferences.Editor {
            values[key] = value
            return this
        }

        override fun putInt(key: String, value: Int): SharedPreferences.Editor {
            values[key] = value
            return this
        }

        override fun putString(key: String, value: String?): SharedPreferences.Editor {
            if (value == null) values.remove(key) else values[key] = value
            return this
        }

        override fun apply() = Unit

        override fun commit(): Boolean = true
    }
}

private class FakeContext(private val prefs: SharedPreferences) : Context() {
    override val applicationContext: Context
        get() = this

    override fun getSharedPreferences(name: String, mode: Int): SharedPreferences = prefs
}

private fun initPrefs() {
    Prefs.init(FakeContext(FakeSharedPreferences(prefsBacking)))
}

fun main(args: Array<String>) {
    // Force UTF-8 regardless of the host JVM default charset (e.g. GBK on zh-CN Windows).
    System.setOut(java.io.PrintStream(java.io.FileOutputStream(java.io.FileDescriptor.out), true, "UTF-8"))
    System.setErr(java.io.PrintStream(java.io.FileOutputStream(java.io.FileDescriptor.err), true, "UTF-8"))
    initPrefs()
    when {
        args.size == 2 && args[0] == "--cases" -> runCases(File(args[1]))
        args.size == 2 && args[0] == "--verify" -> runVerify(File(args[1]))
        else -> {
            System.err.println("usage: --cases <cases.json> | --verify <fixture.json>")
            exitProcess(2)
        }
    }
}

private fun runCases(file: File) {
    val root = JsonParser.parseString(file.readText(Charsets.UTF_8)).asJsonObject
    val cases = root.getAsJsonArray("cases") ?: JsonArray()
    val results = JsonArray()
    for (el in cases) {
        val case = el.asJsonObject
        val id = case.req("id").asString
        val envelope = evaluateCase(case)
        val item = JsonObject()
        item.addProperty("id", id)
        for ((k, v) in envelope.entrySet()) item.add(k, v)
        results.add(item)
    }
    val out = JsonObject()
    out.add("results", results)
    println(gson.toJson(out))
}

private fun runVerify(file: File) {
    val root = JsonParser.parseString(file.readText(Charsets.UTF_8)).asJsonObject
    val cases = root.getAsJsonArray("cases") ?: JsonArray()
    var failed = 0
    for (el in cases) {
        val case = el.asJsonObject
        val id = case.req("id").asString
        val expected = case.get("expected")
        val actual = evaluateCase(case)
        if (!jsonEquals(expected, actual)) {
            failed++
            System.err.println("MISMATCH $id")
            System.err.println("  expected: ${gson.toJson(expected)}")
            System.err.println("  actual:   ${gson.toJson(actual)}")
        }
    }
    println("verified ${cases.size()} case(s), $failed mismatch(es) in ${file.path}")
    if (failed > 0) exitProcess(1)
}

private fun evaluateCase(case: JsonObject): JsonObject {
    prefsBacking.clear()
    val prefs = case.getAsJsonObject("prefs")
    if (prefs != null) {
        for ((k, v) in prefs.entrySet()) {
            val p = v.asJsonPrimitive
            prefsBacking[k] = when {
                p.isBoolean -> p.asBoolean
                p.isNumber -> p.asInt
                else -> p.asString
            }
        }
    }
    val command = case.req("command").asString
    val input = case.getAsJsonObject("input") ?: JsonObject()
    return try {
        val output = dispatch(command, input)
        JsonObject().apply {
            addProperty("ok", true)
            add("output", output)
        }
    } catch (t: Throwable) {
        JsonObject().apply {
            addProperty("ok", false)
            addProperty("error", "${t.javaClass.name}: ${t.message}")
        }
    }
}

private fun dispatch(command: String, input: JsonObject): JsonObject = when (command) {
    "proto.readAll" -> cmdProtoReadAll(input)
    "head.parseMap" -> cmdHeadParseMap(input)
    "head.encodeMap" -> cmdHeadEncodeMap(input)
    "head.numbers" -> cmdHeadNumbers(input)
    "head.decode" -> cmdHeadDecode(input)
    "head.describe" -> cmdHeadDescribe(input)
    "head.calibrate" -> cmdHeadCalibrate(input)
    "head.loadMap" -> JsonObject().apply { add("map", fieldMapToJson(HeadCodec.loadMap())) }
    "aap.parse" -> JsonObject().apply { add("event", aapEventToJson(Aap.parse(jsonToBytes(input.req("bytes").asJsonArray)))) }
    "aap.parseAll" -> cmdAapParseAll(input)
    "aap.parseHeadFields" -> cmdAapParseHeadFields(input)
    "aap.hex" -> JsonObject().apply { addProperty("text", Aap.hex(jsonToBytes(input.req("bytes").asJsonArray))) }
    "aap.unhex" -> JsonObject().apply { add("bytes", bytesToJson(Aap.unhex(input.req("text").asString))) }
    "aap.constants" -> cmdAapConstants()
    "aap.command" -> cmdAapCommand(input)
    else -> throw IllegalArgumentException("unknown command: $command")
}

private fun cmdProtoReadAll(input: JsonObject): JsonObject {
    val bytes = jsonToBytes(input.req("bytes").asJsonArray)
    val pos = input.get("pos")?.asInt ?: 0
    val end = input.get("end")?.asInt ?: bytes.size
    val reader = ProtoReader(bytes, pos, end)
    val fields = reader.readAll()
    val arr = JsonArray()
    for (f in fields) arr.add(fieldToJson(f))
    return JsonObject().apply { add("fields", arr) }
}

private fun cmdHeadParseMap(input: JsonObject): JsonObject =
    JsonObject().apply { add("map", fieldMapToJson(HeadCodec.FieldMap.parse(input.req("text").asString))) }

private fun cmdHeadEncodeMap(input: JsonObject): JsonObject {
    val o = input.req("map").asJsonObject
    val m = HeadCodec.FieldMap(o.req("o1").asInt, o.req("o2").asInt, o.req("o3").asInt, o.req("ax").asInt, o.req("ay").asInt)
    return JsonObject().apply { addProperty("text", m.encode()) }
}

private fun cmdHeadNumbers(input: JsonObject): JsonObject {
    val fields = parseFields(input.req("fields").asJsonArray)
    val numbers = HeadCodec.numbers(fields)
    val entries = JsonArray()
    for ((k, v) in numbers) {
        entries.add(JsonObject().apply {
            addProperty("field", k)
            addProperty("bits", bitsHex(v))
        })
    }
    return JsonObject().apply { add("entries", entries) }
}

private fun cmdHeadDecode(input: JsonObject): JsonObject {
    val fields = parseFields(input.req("fields").asJsonArray)
    val sample = if (input.has("map")) {
        HeadCodec.decode(fields, jsonToFieldMap(input.get("map")))
    } else {
        HeadCodec.decode(fields)
    }
    return JsonObject().apply {
        if (sample == null) add("sample", JsonNull.INSTANCE) else add("sample", headSampleToJson(sample))
    }
}

private fun cmdHeadDescribe(input: JsonObject): JsonObject {
    val fields = parseFields(input.req("fields").asJsonArray)
    return JsonObject().apply { addProperty("text", HeadCodec.describe(fields)) }
}

private fun cmdHeadCalibrate(input: JsonObject): JsonObject {
    val fields = parseFields(input.req("fields").asJsonArray)
    val map = HeadCodec.calibrate(fields)
    return JsonObject().apply {
        add("map", fieldMapToJson(map))
        add("prefs", snapshotPrefs())
    }
}

private fun cmdAapParseAll(input: JsonObject): JsonObject {
    val bytes = jsonToBytes(input.req("bytes").asJsonArray)
    val events = JsonArray()
    for (e in Aap.parseAll(bytes)) events.add(aapEventToJson(e))
    return JsonObject().apply { add("events", events) }
}

private fun cmdAapParseHeadFields(input: JsonObject): JsonObject {
    val fields = Aap.parseHeadFields(input.req("text").asString)
    if (fields == null) {
        return JsonObject().apply { add("fields", JsonNull.INSTANCE) }
    }
    val arr = JsonArray()
    for (f in fields) arr.add(fieldToJson(f))
    return JsonObject().apply { add("fields", arr) }
}

private fun cmdAapConstants(): JsonObject {
    val frames = JsonObject()
    frames.addProperty("HANDSHAKE", Aap.hex(Aap.HANDSHAKE))
    frames.addProperty("ENABLE_FEATURES", Aap.hex(Aap.ENABLE_FEATURES))
    frames.addProperty("REQUEST_NOTIFICATIONS", Aap.hex(Aap.REQUEST_NOTIFICATIONS))
    frames.addProperty("START_HEAD_TRACKING", Aap.hex(Aap.START_HEAD_TRACKING))
    frames.addProperty("STOP_HEAD_TRACKING", Aap.hex(Aap.STOP_HEAD_TRACKING))
    val modes = JsonArray()
    for (m in NoiseMode.entries) {
        modes.add(JsonObject().apply {
            addProperty("code", m.code)
            addProperty("label", m.label)
        })
    }
    val labels = JsonArray()
    for (l in AapCtl.CLICK_HOLD_LABELS) labels.add(l)
    val ctl = JsonObject().apply {
        addProperty("NOISE", AapCtl.NOISE)
        addProperty("RENAME", AapCtl.RENAME)
        addProperty("CONV_AWARE", AapCtl.CONV_AWARE)
        addProperty("ADAPTIVE", AapCtl.ADAPTIVE)
        addProperty("CLICK_HOLD", AapCtl.CLICK_HOLD)
        addProperty("STEM_CONFIG", AapCtl.STEM_CONFIG)
        addProperty("HEARING_ASSIST", AapCtl.HEARING_ASSIST)
        addProperty("PPE_TOGGLE", AapCtl.PPE_TOGGLE)
        addProperty("PPE_CAP", AapCtl.PPE_CAP)
        addProperty("HRM", AapCtl.HRM)
    }
    return JsonObject().apply {
        addProperty("PSM", Aap.PSM)
        add("frames", frames)
        add("noiseModes", modes)
        add("clickHoldLabels", labels)
        add("ctlIds", ctl)
    }
}

private fun cmdAapCommand(input: JsonObject): JsonObject {
    val kind = input.req("kind").asString
    val bytes = when (kind) {
        "setNoiseMode" -> Aap.setNoiseMode(NoiseMode.valueOf(input.req("mode").asString))
        "setConversationAwareness" -> Aap.setConversationAwareness(input.req("on").asBoolean)
        "setAdaptiveLevel" -> Aap.setAdaptiveLevel(input.req("level").asInt)
        "rename" -> Aap.rename(input.req("name").asString)
        "ctlPkt" -> {
            val id = input.req("id").asInt
            val values = input.req("values").asJsonArray.map { it.asInt }.toIntArray()
            AapCtl.pkt(id, *values)
        }
        "ctlOnOff" -> AapCtl.onOff(input.req("id").asInt, input.req("on").asBoolean)
        "ctlCustomEq" -> AapCtl.customEq(
            input.req("on").asBoolean,
            input.req("low").asInt,
            input.req("mid").asInt,
            input.req("high").asInt,
        )
        else -> throw IllegalArgumentException("unknown aap.command kind: $kind")
    }
    return JsonObject().apply {
        add("bytes", bytesToJson(bytes))
        addProperty("hex", Aap.hex(bytes))
    }
}

// ---------- JSON helpers ----------

private fun JsonObject.req(name: String): JsonElement =
    get(name) ?: throw IllegalArgumentException("missing field: $name")

private fun jsonToBytes(arr: JsonArray): ByteArray =
    ByteArray(arr.size()) { arr[it].asInt.toByte() }

private fun bytesToJson(b: ByteArray): JsonArray =
    JsonArray().apply { for (x in b) add(x.toInt() and 0xFF) }

private fun parseField(obj: JsonObject): ProtoReader.Field {
    val number = obj.req("number").asInt
    val valueObj = obj.req("value").asJsonObject
    val type = valueObj.req("type").asString
    val raw = valueObj.req("value")
    val value = when (type) {
        "varint" -> ProtoReader.Value.Varint(raw.asLong)
        "fixed32" -> ProtoReader.Value.Fixed32(raw.asInt)
        "fixed64" -> ProtoReader.Value.Fixed64(raw.asLong)
        "bytes" -> ProtoReader.Value.Bytes(jsonToBytes(raw.asJsonArray))
        else -> throw IllegalArgumentException("unknown field value type: $type")
    }
    return ProtoReader.Field(number, value)
}

private fun parseFields(arr: JsonArray): List<ProtoReader.Field> = arr.map { parseField(it.asJsonObject) }

private fun fieldToJson(f: ProtoReader.Field): JsonObject {
    val value = JsonObject()
    when (val v = f.value) {
        is ProtoReader.Value.Varint -> {
            value.addProperty("type", "varint")
            value.addProperty("value", v.v.toString())
        }

        is ProtoReader.Value.Fixed32 -> {
            value.addProperty("type", "fixed32")
            value.addProperty("value", v.v)
        }

        is ProtoReader.Value.Fixed64 -> {
            value.addProperty("type", "fixed64")
            value.addProperty("value", v.v.toString())
        }

        is ProtoReader.Value.Bytes -> {
            value.addProperty("type", "bytes")
            value.add("value", bytesToJson(v.v))
        }
    }
    return JsonObject().apply {
        addProperty("number", f.number)
        add("value", value)
    }
}

private fun fieldMapToJson(m: HeadCodec.FieldMap?): JsonElement {
    if (m == null) return JsonNull.INSTANCE
    return JsonObject().apply {
        addProperty("o1", m.o1)
        addProperty("o2", m.o2)
        addProperty("o3", m.o3)
        addProperty("ax", m.ax)
        addProperty("ay", m.ay)
    }
}

private fun jsonToFieldMap(el: JsonElement?): HeadCodec.FieldMap? {
    if (el == null || el.isJsonNull) return null
    val o = el.asJsonObject
    return HeadCodec.FieldMap(o.req("o1").asInt, o.req("o2").asInt, o.req("o3").asInt, o.req("ax").asInt, o.req("ay").asInt)
}

private fun headSampleToJson(s: HeadSample): JsonObject = JsonObject().apply {
    addProperty("o1", s.o1)
    addProperty("o2", s.o2)
    addProperty("o3", s.o3)
    addProperty("ax", s.ax)
    addProperty("ay", s.ay)
}

private fun aapEventToJson(e: AapEvent?): JsonElement {
    if (e == null) return JsonNull.INSTANCE
    return when (e) {
        is AapEvent.Batt -> JsonObject().apply {
            addProperty("type", "Batt")
            val parts = JsonArray()
            for ((part, battery) in e.parts) {
                parts.add(JsonArray().apply {
                    add(part.name)
                    add(JsonObject().apply {
                        addProperty("level", battery.level)
                        addProperty("charge", battery.charge.name)
                    })
                })
            }
            add("parts", parts)
        }

        is AapEvent.Noise -> JsonObject().apply {
            addProperty("type", "Noise")
            addProperty("mode", e.mode?.name)
            addProperty("raw", e.raw)
        }

        is AapEvent.EarDet -> JsonObject().apply {
            addProperty("type", "EarDet")
            addProperty("primary", e.primary.name)
            addProperty("secondary", e.secondary.name)
        }

        is AapEvent.CaLevel -> JsonObject().apply {
            addProperty("type", "CaLevel")
            addProperty("level", e.level)
        }

        is AapEvent.CaEnabled -> JsonObject().apply {
            addProperty("type", "CaEnabled")
            addProperty("on", e.on)
        }

        is AapEvent.AdaptiveLvl -> JsonObject().apply {
            addProperty("type", "AdaptiveLvl")
            addProperty("level", e.level)
        }

        is AapEvent.Metadata -> JsonObject().apply {
            addProperty("type", "Metadata")
            add("meta", JsonObject().apply {
                addProperty("name", e.meta.name)
                addProperty("model", e.meta.model)
                addProperty("manufacturer", e.meta.manufacturer)
                addProperty("serial", e.meta.serial)
                addProperty("firmware", e.meta.firmware)
            })
        }

        is AapEvent.Head -> JsonObject().apply {
            addProperty("type", "Head")
            add("sample", headSampleToJson(e.sample))
            addProperty("raw", e.raw)
        }

        is AapEvent.HeadRaw -> JsonObject().apply {
            addProperty("type", "HeadRaw")
            addProperty("hex", e.hex)
        }

        is AapEvent.Ctl -> JsonObject().apply {
            addProperty("type", "Ctl")
            addProperty("id", e.id)
            add("values", JsonArray().apply { for (v in e.values) add(v) })
        }

        is AapEvent.CustomEq -> JsonObject().apply {
            addProperty("type", "CustomEq")
            addProperty("on", e.on)
            addProperty("low", e.low)
            addProperty("mid", e.mid)
            addProperty("high", e.high)
        }

        is AapEvent.Other -> JsonObject().apply {
            addProperty("type", "Other")
            addProperty("opcode", e.opcode)
            addProperty("hex", e.hex)
        }
    }
}

private fun bitsHex(d: Double): String =
    String.format("%016x", java.lang.Double.doubleToRawLongBits(d))

private fun snapshotPrefs(): JsonObject = JsonObject().apply {
    for ((k, v) in prefsBacking) {
        when (v) {
            is Boolean -> addProperty(k, v)
            is Int -> addProperty(k, v)
            is String -> addProperty(k, v)
            else -> addProperty(k, v.toString())
        }
    }
}

private fun jsonEquals(a: JsonElement?, b: JsonElement?): Boolean {
    if (a == null || b == null) return a == b
    if (a.isJsonNull || b.isJsonNull) return a.isJsonNull && b.isJsonNull
    if (a.isJsonPrimitive && b.isJsonPrimitive) {
        val pa = a.asJsonPrimitive
        val pb = b.asJsonPrimitive
        if (pa.isBoolean || pb.isBoolean) {
            return pa.isBoolean && pb.isBoolean && pa.asBoolean == pb.asBoolean
        }
        if (pa.isNumber && pb.isNumber) {
            return pa.asBigDecimal.compareTo(pb.asBigDecimal) == 0
        }
        return pa.isString && pb.isString && pa.asString == pb.asString
    }
    if (a.isJsonArray && b.isJsonArray) {
        val aa = a.asJsonArray
        val bb = b.asJsonArray
        if (aa.size() != bb.size()) return false
        for (i in 0 until aa.size()) {
            if (!jsonEquals(aa[i], bb[i])) return false
        }
        return true
    }
    if (a.isJsonObject && b.isJsonObject) {
        val ao = a.asJsonObject
        val bo = b.asJsonObject
        if (ao.size() != bo.size()) return false
        for ((k, v) in ao.entrySet()) {
            if (!bo.has(k)) return false
            if (!jsonEquals(v, bo.get(k))) return false
        }
        return true
    }
    return false
}
