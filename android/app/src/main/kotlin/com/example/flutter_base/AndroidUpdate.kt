package com.example.flutter_base

import android.app.*
import android.content.*
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.net.URL
import java.security.MessageDigest
import javax.net.ssl.HttpsURLConnection
import kotlin.concurrent.thread

// Internal files only. No storage permission or externally supplied URLs.
@Suppress("DEPRECATION")
class AndroidUpdate : Service() {
    companion object {
        const val CHANNEL = "com.yxcod.bigchat/update"
        private const val ID = 7321
        private const val NOTIFICATIONS = "android_updates"
        @Volatile private var running = 0
        @Volatile private var pause = false
        @Volatile private var failure = ""
        @Volatile private var stage = ""
        @Volatile private var discard = false
        private fun patch(c: Context, code: Int) = File(folder(c), "$code.patch")
        private fun fallback(c: Context, code: Int) = File(folder(c), "$code.full")
        private fun eligible(c: Context, code: Int, size: Long, bytes: Long, hash: String): Boolean {
            val app = c.applicationInfo
            val mem = ActivityManager.MemoryInfo()
            val am = c.getSystemService(ActivityManager::class.java)
            am.getMemoryInfo(mem)
            val signer = c.packageManager.getPackageInfo(c.packageName,PackageManager.GET_SIGNATURES)
                .signatures?.singleOrNull() ?: return false
            return !fallback(c,code).exists() && !partial(c,code).exists() &&
                app.splitSourceDirs.isNullOrEmpty() && !am.isLowRamDevice && !mem.lowMemory &&
                mem.availMem > mem.threshold + 32L*1024*1024 &&
                bytes > 0 && bytes*5 <= size*4 && c.cacheDir.usableSpace > size*2+bytes+67108864 &&
                MessageDigest.getInstance("SHA-256").digest(signer.toByteArray()).joinToString("") { "%02x".format(it) } ==
                    "f7ddc1e422898e50c735ac0cbc9621b4c18c4ebc0b19b47bec01f6a5375dd163" &&
                matches(File(app.sourceDir),hash)
        }
        private fun folder(c: Context) = File(c.cacheDir,"official_updates")
        private fun archive(c: Context, code: Int) = File(folder(c),"$code.apk")
        private fun partial(c: Context, code: Int) = File(folder(c),"$code.pending.apk")
        private fun current(c: Context) = c.packageManager.getPackageInfo(c.packageName,0).versionCode
        fun attach(a: Activity, channel: MethodChannel) {
            if (a.packageName != "com.yxcod.bigchat") return
            val installed = current(a)
            folder(a).listFiles()?.filter { (it.name.substringBefore('.').toIntOrNull() ?: Int.MAX_VALUE) <= installed }
                ?.forEach { it.delete() }
            channel.setMethodCallHandler { call, result ->
                try {
                    val code = requireNotNull(call.argument<Int>("code"))
                    require(code > installed)
                    val apk = archive(a,code)
                    when (call.method) {
                        "probe" -> thread {
                            val ok = runCatching {
                                !apk.exists() && call.argument<Int>("from") == installed &&
                                    eligible(a,code,call.argument<Number>("size")!!.toLong(),
                                        call.argument<Number>("bytes")!!.toLong(),call.argument<String>("base")!!)
                            }.getOrDefault(false)
                            a.runOnUiThread { result.success(ok) }
                        }
                        "cancel" -> {
                            check(running == 0 || running == code)
                            if (running == code) { discard = true; pause = true }
                            else {
                                folder(a).listFiles()?.filter { it.name.startsWith("$code.") }?.forEach { it.delete() }
                                failure = ""
                            }
                            result.success(null)
                        }
                        "status" -> result.success(mapOf("running" to (running == code),
                            "ready" to apk.isFile, "received" to if(apk.isFile) apk.length() else if (call.argument<Int>("from") == installed && !fallback(a,code).exists()) patch(a,code).length() else partial(a,code).length(),
                            "stage" to if (running == code) stage else "",
                            "full" to fallback(a,code).exists(),
                            "error" to failure))
                        "pause" -> { if (running == code) pause = true; result.success(null) }
                        "start", "install" -> {
                            val sha = requireNotNull(call.argument<String>("sha"))
                            val size = requireNotNull(call.argument<Number>("size")).toLong()
                            require(sha.matches(Regex("[a-f0-9]{64}")) && size in 1..2147483647L)
                            if (call.method == "start") {
                                check(running == 0)
                                val intent = Intent(a,AndroidUpdate::class.java)
                                    .putExtra("code",code).putExtra("size",size).putExtra("sha",sha)
                                if (call.argument<Int>("from") == installed) {
                                    intent.putExtra("bytes",call.argument<Number>("bytes")!!.toLong())
                                        .putExtra("base",call.argument<String>("base"))
                                        .putExtra("patchSha",call.argument<String>("patchSha"))
                                }
                                if (Build.VERSION.SDK_INT >= 26) a.startForegroundService(intent)
                                else a.startService(intent)
                                result.success(null)
                            } else if (Build.VERSION.SDK_INT >= 26 && !a.packageManager.canRequestPackageInstalls()) {
                                a.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,Uri.parse("package:"+a.packageName)))
                                result.success(false)
                            } else {
                                thread {
                                    val valid = runCatching { verify(a,apk,code,size,sha) }.getOrDefault(false)
                                    a.runOnUiThread {
                                        if (!valid) {
                                            apk.delete()
                                            result.error("verify","安装包校验失败，请重新下载",null)
                                        } else if (a.isFinishing || a.isDestroyed || !a.hasWindowFocus()) {
                                            result.error("inactive","请返回应用后重新点击安装",null)
                                        } else try {
                                            val uri = FileProvider.getUriForFile(a,a.packageName+".updates",apk)
                                            a.startActivity(Intent(Intent.ACTION_VIEW)
                                                .setDataAndType(uri,"application/vnd.android.package-archive")
                                                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
                                            result.success(true)
                                        } catch (_: Exception) { result.error("installer","无法打开系统安装程序",null) }
                                    }
                                }
                            }
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) { result.error("update","更新操作失败，请稍后重试",null) }
            }
        }
        private fun matches(f: File, sha: String): Boolean {
            val digest = MessageDigest.getInstance("SHA-256")
            f.inputStream().use { input ->
                val buf = ByteArray(65536)
                while (true) {
                    val n = input.read(buf)
                    if (n<0) break
                    digest.update(buf,0,n)
                }
            }
            return digest.digest().joinToString("") { "%02x".format(it) } == sha
        }
        private fun verify(c: Context, f: File, code: Int, size: Long, sha: String): Boolean {
            if (f.length()!=size) return false
            if (!matches(f,sha)) return false
            val pm = c.packageManager
            val candidate = pm.getPackageArchiveInfo(f.path,PackageManager.GET_SIGNATURES) ?: return false
            val self = pm.getPackageInfo(c.packageName,PackageManager.GET_SIGNATURES)
            return candidate.packageName == c.packageName && candidate.versionCode == code &&
                code > self.versionCode && !self.signatures.isNullOrEmpty() &&
                candidate.signatures?.toSet() == self.signatures?.toSet()
        }
    }
    override fun onTimeout(startId: Int, fgsType: Int) { pause = true; stopSelf() }
    override fun onBind(intent: Intent?) = null
    private fun notification(percent: Int, title: String): Notification {
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this,NOTIFICATIONS)
                else Notification.Builder(this)
        val open = packageManager.getLaunchIntentForPackage(packageName)
        if (open!=null) b.setContentIntent(PendingIntent.getActivity(this,0,open,PendingIntent.FLAG_IMMUTABLE))
        return b.setContentTitle(title).setSmallIcon(android.R.drawable.stat_sys_download)
            .setProgress(100,percent, !title.startsWith("正在下载")).setOngoing(true).setOnlyAlertOnce(true).build()
    }
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (running!=0) return START_NOT_STICKY
        val code = intent?.getIntExtra("code",0) ?: 0
        if (code<=current(this)) { stopSelf(); return START_NOT_STICKY }
        val size = intent!!.getLongExtra("size",0)
        val sha = intent.getStringExtra("sha")!!
        val manager = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT>=26) manager.createNotificationChannel(
            NotificationChannel(NOTIFICATIONS,"全信版本更新",NotificationManager.IMPORTANCE_LOW))
        startForeground(ID,notification(0,"正在下载全信"))
        discard=false
        stage="正在下载更新包"
        running=code
        pause=false
        failure=""
        thread {
            val bytes = intent.getLongExtra("bytes",0)
            val delta = bytes > 0
            val total = if (delta) bytes else size
            val part = if (delta) patch(this,code) else partial(this,code)
            val merged = File(folder(this),"$code.merge.apk")
            val output = if (delta) merged else part
            val retry = File(folder(this),"$code.retry")
            var transferring = false
            fun phase(value: String) {
                stage = value
                manager.notify(ID,notification(100,value))
            }
            try {
                folder(this).mkdirs()
                folder(this).listFiles()?.filter { it!=part && it!=retry && it!=fallback(this,code) }?.forEach { it.delete() }
                if (delta) {
                    phase("正在验证当前版本")
                    check(eligible(this,code,size,bytes,intent.getStringExtra("base")!!))
                }
                if(part.length()>total) check(part.delete())
                if (folder(this).usableSpace < total-part.length()+16*1024*1024) {
                    failure="存储空间不足"; return@thread
                }
                stage="正在下载更新包"
                transferring=true
                val path = if (delta) "patches/${current(this)}-$code.patch" else "$code.apk"
                if (part.length()<total) download(manager,part,path,total)
                transferring=false
                if (pause) return@thread
                if (delta) {
                    phase("正在校验更新包")
                    check(matches(part,intent.getStringExtra("patchSha")!!))
                    phase("正在合成新版本")
                    ApkDelta.apply(File(applicationInfo.sourceDir),part,merged,size) { pause }
                }
                phase("正在验证安装包")
                if (!verify(this,output,code,size,sha)) {
                    output.delete()
                    error("verify")
                }
                if (!pause) check(output.renameTo(archive(this,code)))
                if (delta && !pause) part.delete()
            } catch (e: Exception) {
                if (!pause && delta && (!transferring || e !is java.io.IOException || retry.exists())) {
                    part.delete()
                    runCatching { fallback(this,code).createNewFile() }
                    failure="增量更新失败，已切换到完整包，请确认流量后下载"
                } else if (!pause) {
                    if (delta) runCatching { retry.createNewFile() }
                    failure=if (transferring) "下载中断，请检查网络后继续" else "安装包验证失败，请重新下载"
                }
            } finally {
                merged.delete()
                android.os.Handler(mainLooper).post {
                    if (discard) {
                        folder(this).listFiles()?.filter { it.name.startsWith("$code.") }?.forEach { it.delete() }
                        failure=""
                    }
                    stopForeground(STOP_FOREGROUND_REMOVE)
                    stopSelf()
                    running=0
                }
            }
        }
        return START_NOT_STICKY
    }
    private fun download(manager: NotificationManager, part: File, path: String, size: Long) {
        // Keep the update origin fixed even when arguments come from Flutter.
        val http = URL("https://www.quanxinapp.com/android/$path").openConnection() as HttpsURLConnection
        try {
            val offset=part.length()
            http.instanceFollowRedirects=false
            http.connectTimeout=12000
            http.readTimeout=20000
            http.setRequestProperty("Accept-Encoding","identity")
            if (offset>0) http.setRequestProperty("Range","bytes=$offset-")
            val status=http.responseCode
            check(status==200 || (status==206 && offset>0 &&
                http.getHeaderField("Content-Range")=="bytes $offset-${size-1}/$size"))
            var received=if(status==206) offset else 0L
            var last=0L
            http.inputStream.use { input ->
                java.io.FileOutputStream(part,status==206).buffered().use { output ->
                    val buf=ByteArray(65536)
                    while(!pause) {
                        val n=input.read(buf)
                        if(n<0) break
                        received+=n
                        check(received<=size)
                        output.write(buf,0,n)
                        val now=android.os.SystemClock.elapsedRealtime()
                        if(now-last>=1000) {
                            val pct=(received*100/size).toInt()
                            manager.notify(ID,notification(pct,"正在下载全信 · $pct%"))
                            last=now
                        }
                    }
                }
            }
            if (!pause) check(received==size)
        } finally { http.disconnect() }
    }
}
