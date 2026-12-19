package app.podsbridge.platform

import android.Manifest
import android.annotation.SuppressLint
import android.annotation.TargetApi
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.telecom.TelecomManager
import android.telephony.TelephonyCallback
import android.telephony.TelephonyManager
import android.view.KeyEvent

/**
 * 媒体键、音量、通话接听/挂断与来电监听（Telecom/Telephony 的原生端口）。
 * 自动暂停、对话压低音量、手势接听等业务策略由 Dart 决定。
 */
@SuppressLint("MissingPermission")
object AudioController {
    @Volatile
    private var appContext: Context? = null

    private var telephonyCallback: Any? = null

    fun init(ctx: Context) {
        appContext = ctx.applicationContext
    }

    fun dispatchMediaKey(key: String?, keyCode: Int?): Boolean {
        val ctx = appContext ?: return false
        val am = ctx.getSystemService(AudioManager::class.java) ?: return false
        val code = keyCode ?: keyCodeFor(key) ?: return false
        return try {
            am.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, code))
            am.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_UP, code))
            true
        } catch (t: Throwable) {
            NativeLog.log("媒体键派发失败: ${t.message}")
            false
        }
    }

    private fun keyCodeFor(key: String?): Int? = when (key?.lowercase()) {
        "pause" -> KeyEvent.KEYCODE_MEDIA_PAUSE
        "play" -> KeyEvent.KEYCODE_MEDIA_PLAY
        "next" -> KeyEvent.KEYCODE_MEDIA_NEXT
        "prev", "previous" -> KeyEvent.KEYCODE_MEDIA_PREVIOUS
        "toggle", "play_pause" -> KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE
        "stop" -> KeyEvent.KEYCODE_MEDIA_STOP
        else -> null
    }

    fun isMusicActive(): Boolean = try {
        appContext?.getSystemService(AudioManager::class.java)?.isMusicActive ?: false
    } catch (_: Throwable) {
        false
    }

    fun getMusicVolume(): Int = try {
        appContext?.getSystemService(AudioManager::class.java)
            ?.getStreamVolume(AudioManager.STREAM_MUSIC) ?: 0
    } catch (_: Throwable) {
        0
    }

    fun getMusicVolumeMax(): Int = try {
        appContext?.getSystemService(AudioManager::class.java)
            ?.getStreamMaxVolume(AudioManager.STREAM_MUSIC) ?: 15
    } catch (_: Throwable) {
        15
    }

    fun getMusicVolumeInfo(): Map<String, Any> {
        val fallback = mapOf<String, Any>(
            "ok" to false,
            "volume" to 0,
            "min" to 0,
            "max" to 15,
            "fixed" to false,
        )
        val ctx = appContext ?: return fallback
        val am = ctx.getSystemService(AudioManager::class.java) ?: return fallback
        return try {
            val min = am.getStreamMinVolume(AudioManager.STREAM_MUSIC)
            val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
            if (min > max) {
                fallback
            } else {
                mapOf(
                    "ok" to true,
                    "volume" to am.getStreamVolume(AudioManager.STREAM_MUSIC),
                    "min" to min,
                    "max" to max,
                    "fixed" to am.isVolumeFixed,
                )
            }
        } catch (t: Throwable) {
            NativeLog.log("读取媒体音量失败: ${t.message}")
            fallback
        }
    }

    fun setMusicVolume(volume: Int) {
        val ctx = appContext ?: return
        val am = ctx.getSystemService(AudioManager::class.java) ?: return
        runCatching {
            val min = am.getStreamMinVolume(AudioManager.STREAM_MUSIC)
            val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
            am.setStreamVolume(AudioManager.STREAM_MUSIC, volume.coerceIn(min, max), 0)
        }.onFailure { NativeLog.log("设置媒体音量失败: ${it.message}") }
    }

    fun callAccept(): Boolean {
        val ctx = appContext ?: return false
        if (ctx.checkSelfPermission(Manifest.permission.ANSWER_PHONE_CALLS) != PackageManager.PERMISSION_GRANTED) {
            NativeLog.log("通话操作失败: 缺少 ANSWER_PHONE_CALLS 权限")
            return false
        }
        return try {
            val tm = ctx.getSystemService(TelecomManager::class.java)
            if (tm == null) {
                NativeLog.log("通话操作失败: TelecomManager 不可用")
                false
            } else {
                tm.acceptRingingCall()
                true
            }
        } catch (t: Throwable) {
            NativeLog.log("通话操作失败: ${t.message}")
            false
        }
    }

    @Suppress("DEPRECATION")
    fun callEnd(): Boolean {
        val ctx = appContext ?: return false
        if (ctx.checkSelfPermission(Manifest.permission.ANSWER_PHONE_CALLS) != PackageManager.PERMISSION_GRANTED) {
            NativeLog.log("通话操作失败: 缺少 ANSWER_PHONE_CALLS 权限")
            return false
        }
        return try {
            val tm = ctx.getSystemService(TelecomManager::class.java)
            if (tm == null) {
                NativeLog.log("通话操作失败: TelecomManager 不可用")
                false
            } else {
                tm.endCall()
                true
            }
        } catch (t: Throwable) {
            NativeLog.log("通话操作失败: ${t.message}")
            false
        }
    }

    fun telephonyStart(): Boolean {
        val ctx = appContext ?: return false
        if (telephonyCallback != null) return true
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return false
        if (ctx.checkSelfPermission(Manifest.permission.READ_PHONE_STATE) != PackageManager.PERMISSION_GRANTED) {
            return false
        }
        return telephonyStart31(ctx)
    }

    @TargetApi(Build.VERSION_CODES.S)
    private fun telephonyStart31(ctx: Context): Boolean {
        val tm = ctx.getSystemService(TelephonyManager::class.java) ?: return false
        val cb = object : TelephonyCallback(), TelephonyCallback.CallStateListener {
            override fun onCallStateChanged(state: Int) {
                val ringing = state == TelephonyManager.CALL_STATE_RINGING
                PlatformEvents.emit("callState", mapOf("ringing" to ringing))
            }
        }
        telephonyCallback = cb
        return runCatching {
            tm.registerTelephonyCallback(ctx.mainExecutor, cb)
            true
        }.getOrElse {
            NativeLog.log("来电监听失败: ${it.message}")
            telephonyCallback = null
            false
        }
    }

    fun telephonyStop(): Boolean {
        val cb = telephonyCallback
        if (cb == null) return true
        val ctx = appContext
        val ok = if (ctx != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            telephonyStop31(ctx, cb)
        } else {
            true
        }
        telephonyCallback = null
        return ok
    }

    @TargetApi(Build.VERSION_CODES.S)
    private fun telephonyStop31(ctx: Context, cb: Any): Boolean = runCatching {
        ctx.getSystemService(TelephonyManager::class.java)?.unregisterTelephonyCallback(cb as TelephonyCallback)
    }.isSuccess

    /** 待命模式进入时 legacy 用它判断耳机是否已经与系统 A2DP 连接。 */
    fun isSystemConnected(ctx: Context, addr: String): Boolean {
        if (addr.isEmpty()) return false
        return try {
            val am = ctx.getSystemService(AudioManager::class.java) ?: return false
            am.getDevices(AudioManager.GET_DEVICES_OUTPUTS).any {
                it.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP && it.address.equals(addr, true)
            }
        } catch (_: Throwable) {
            false
        }
    }
}
