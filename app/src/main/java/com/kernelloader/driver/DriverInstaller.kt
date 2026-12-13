package com.kernelloader.driver

import android.content.Context
import java.io.File

class DriverInstaller(private val ctx: Context) {

    data class Result(
        val ok: Boolean,
        val module: String = "",
        val devName: String = "",
        val major: Int = 0,
        val node: String = "",
        val exitCode: Int = -1,
        val alreadyLoaded: Boolean = false,
        val error: String = "",
        val rawLog: String = ""
    )

    fun installBytes(
        rawBytes: ByteArray,
        fileName: String,
        onLine: (String) -> Unit = {}
    ): Result {
        if (!fileName.endsWith(".ko", ignoreCase = true)) {
            onLine("- Error: Only .ko drivers are supported")
            return Result(ok = false, error = "unsupported_driver_format")
        }
        return injectInMemory(rawBytes, onLine)
    }

    private fun isValidElf(bytes: ByteArray): Boolean =
        bytes.size >= 64 &&
            bytes[0] == 0x7f.toByte() &&
            bytes[1] == 'E'.code.toByte() &&
            bytes[2] == 'L'.code.toByte() &&
            bytes[3] == 'F'.code.toByte()

    private fun cleanupRuntimeTraces(
        clearKernelLogs: Boolean = false,
        onLine: (String) -> Unit = {}
    ) {
        val helperBin = File(ctx.filesDir, HELPER_BIN_NAME)
        runCatching { helperBin.delete() }
        runCatching { File(ctx.filesDir, "logs").deleteRecursively() }
        runCatching { File(ctx.cacheDir, "report_pack").deleteRecursively() }
        OtaDriverStore.cleanTempDrivers(ctx)

        val cmd = buildString {
            append(
                "rm -rf '${helperBin.absolutePath}' " +
                    "/data/local/tmp/kloader* /data/local/tmp/*.ko /data/local/tmp/*.bin " +
                    "/data/local/tmp/*.dat /data/local/tmp/ftl /data/tmpf /data/.km_* 2>/dev/null"
            )
            if (clearKernelLogs) {
                append("; dmesg -c >/dev/null 2>&1; logcat -c 2>/dev/null")
            }
        }
        su(cmd) {}

        onLine("[+] Cleanup [App Storage]: wiped ${helperBin.name}, logs/ & temp cache")
        onLine("[+] Cleanup [Temp]: removed /data/local/tmp/*.ko & staging artifacts")
        if (clearKernelLogs) {
            onLine("[+] Cleanup [System Logs]: flushed kernel dmesg & Android logcat")
        }
    }

    private inline fun <T> withHelperBin(block: (String) -> T): T {
        val helperBin = File(ctx.filesDir, HELPER_BIN_NAME)
        return try {
            ctx.assets.open("bin/$HELPER_BIN_NAME").use { input ->
                helperBin.outputStream().use { output -> input.copyTo(output) }
            }
            su("chmod 700 '${helperBin.absolutePath}'") {}
            block(helperBin.absolutePath)
        } finally {
            runCatching { helperBin.delete() }
            su("rm -f '${helperBin.absolutePath}' 2>/dev/null") {}
        }
    }

    private fun injectInMemory(
        rawBytes: ByteArray,
        onLine: (String) -> Unit
    ): Result {
        com.kernelloader.security.SecurityShield.verifyIntegrityAndEnvironment(ctx)
        onLine("- Mode: Paradise In-Memory Injection (No /dev node, SYS_reboot + [eventpoll])")

        var elfBytes = rawBytes
        val helperBin = File(ctx.filesDir, HELPER_BIN_NAME)

        val kv = HashMap<String, String>()
        val raw = StringBuilder()
        var processRc = -1
        var ok = false
        var finalNode = PARADISE_CHANNEL
        var finalMod = DEFAULT_MODULE

        try {
            onLine("- Step 1/5: Validating ELF .ko payload in RAM (${rawBytes.size} bytes)")
            val wasEncrypted = DriverCrypto.isEncrypted(rawBytes)
            elfBytes = if (wasEncrypted) {
                DriverCrypto.decrypt(rawBytes, ctx)
            } else {
                rawBytes
            }
            if (!isValidElf(elfBytes)) {
                onLine("- Error: Payload is not a valid ELF .ko module")
                return Result(ok = false, error = "invalid_elf")
            }
            onLine(
                if (wasEncrypted) "[+] Payload Staged in RAM: decrypted & ELF verified (0 disk writes for .ko)"
                else "[+] Payload Staged in RAM: ELF verified (0 disk writes for .ko)"
            )

            try {
                onLine("- Step 2/5: Staging Paradise helper -> ${helperBin.name} (chmod 700)")
                ctx.assets.open("bin/$HELPER_BIN_NAME").use { input ->
                    helperBin.outputStream().use { output -> input.copyTo(output) }
                }
                su("chmod 700 '${helperBin.absolutePath}'") {}
            } catch (e: Exception) {
                if (!helperBin.exists() || helperBin.length() == 0L) {
                    onLine("- Error staging Paradise helper: ${e.message}")
                    return Result(ok = false, error = "helper_stage_failed")
                }
            }

            val appPid = android.os.Process.myPid()
            onLine("- Step 3/5: Streaming .ko via stdin pipe -> init_module (inject)...")
            val p = ProcessBuilder("su", "-c", "'${helperBin.absolutePath}' inject $appPid").start()
            val reader = Thread {
                p.inputStream.bufferedReader().useLines { seq ->
                    seq.forEach { line ->
                        raw.appendLine(line)
                        val clean = line.trim()
                        if (clean.isNotBlank()) {
                            val eq = clean.indexOf('=')
                            if (eq > 0 && (
                                    clean.startsWith("STATUS=") ||
                                        clean.startsWith("STEALTH=") ||
                                        clean.startsWith("MODE=") ||
                                        clean.startsWith("RESIDENT=") ||
                                        clean.startsWith("BASE=") ||
                                        clean.startsWith("ERROR=") ||
                                        clean.startsWith("ERRNO=")
                                )
                            ) {
                                kv[clean.substring(0, eq)] = clean.substring(eq + 1).trim()
                            } else {
                                onLine(clean)
                            }
                        }
                    }
                }
            }
            reader.start()

            p.outputStream.use { out ->
                out.write(elfBytes)
                out.flush()
            }

            processRc = p.waitFor()
            reader.join()

            val status = kv["STATUS"].orEmpty()
            if (status == "OK") {
                ok = true
                finalNode = PARADISE_CHANNEL
                finalMod = DEFAULT_MODULE
                onLine("[+] Step 4/5: Paradise Handshake (SYS_reboot -> [eventpoll]) OK")
                onLine("[+] Kernel Unlink: module hidden from /proc/modules, /sys/module, /proc/kallsyms & mod_tree")
                onLine("- Driver status: ACTIVE & OPERATIONAL (Paradise Stealth Mode)")
                DriverSessionManager.markLoaded(ctx, PARADISE_CHANNEL, DEFAULT_MODULE, true)
            } else {
                ok = false
                val err = kv["ERROR"].orEmpty().ifBlank { "exit=$processRc" }
                val errnoStr = kv["ERRNO"].orEmpty()
                onLine("[-] Driver load failed: $err${if (errnoStr.isNotBlank()) " (errno=$errnoStr)" else ""}")
            }
        } catch (t: Throwable) {
            onLine("- Injection error: ${t.message}")
            return Result(ok = false, error = t.message.orEmpty())
        } finally {
            onLine("- Step 5/5: Zeroing RAM payload & cleaning runtime traces...")
            rawBytes.fill(0)
            if (elfBytes !== rawBytes) {
                elfBytes.fill(0)
            }
            onLine("[+] Cleanup [RAM]: zeroed rawBytes & decrypted ELF buffers")
            cleanupRuntimeTraces(clearKernelLogs = ok, onLine = onLine)
        }

        return Result(
            ok = ok,
            module = if (ok) finalMod else DEFAULT_MODULE,
            devName = if (ok) finalNode.substringAfterLast('/') else PARADISE_CHANNEL,
            node = if (ok) finalNode else "",
            exitCode = processRc,
            alreadyLoaded = kv["RESIDENT"] == "1",
            error = kv["ERROR"].orEmpty(),
            rawLog = raw.toString()
        )
    }

    data class VerifyResult(
        val ok: Boolean,
        val node: String? = null,
        val stealth: Boolean = false
    )

    fun testReadWrite(targetPid: Int, onLine: (String) -> Unit = {}): Pair<Boolean, String> {
        val pid = if (targetPid > 0) targetPid else android.os.Process.myPid()
        return try {
            withHelperBin { helperPath ->
                runSelftestCmd("'$helperPath' selftest $pid 2>&1", onLine)
            }
        } catch (t: Throwable) {
            Pair(false, t.message.orEmpty())
        }
    }

    private fun runSelftestCmd(cmd: String, onLine: (String) -> Unit): Pair<Boolean, String> {
        var baseHex = ""
        var paddrHex = ""
        var elfHex = ""
        var writeOk = ""
        var errMsg = ""
        val rc = su(cmd) { line ->
            val t = line.trim()
            if (t.isNotBlank()) {
                when {
                    t.startsWith("BASE=") -> baseHex = t.substringAfter("BASE=").trim()
                    t.startsWith("PADDR=") -> paddrHex = t.substringAfter("PADDR=").trim()
                    t.startsWith("ELF=") -> elfHex = t.substringAfter("ELF=").trim()
                    t.startsWith("WRITE_OK=") -> writeOk = t.substringAfter("WRITE_OK=").trim()
                    t.startsWith("ERROR=") -> errMsg = t.substringAfter("ERROR=").trim()
                }
                onLine(t)
            }
        }
        val hasElfMagic = elfHex.lowercase().startsWith("7f 45 4c 46")
        return if (rc == 0 && baseHex.startsWith("0x") && baseHex != "0x0" && hasElfMagic && writeOk.isNotBlank()) {
            val detail = if (paddrHex.isNotBlank()) "libc.so=$baseHex · PA=$paddrHex (R/W OK)"
            else "libc.so=$baseHex (R/W OK)"
            Pair(true, detail)
        } else {
            Pair(false, "rc=$rc ${errMsg.ifBlank { "base=$baseHex" }}".trim())
        }
    }

    fun verifyLoadDetailed(module: String = DEFAULT_MODULE, onLine: (String) -> Unit = {}): VerifyResult =
        synchronized(verifyLock) {
            try {
                withHelperBin { helperPath ->
                    val appPid = android.os.Process.myPid()
                    onLine("- Probing Paradise SYS_reboot handshake -> [eventpoll]...")
                    var statusOk = false
                    var baseAddr = ""
                    var errMsg = ""
                    var errnoVal = ""
                    val rc = su("'$helperPath' probe $appPid 2>&1") { line ->
                        val t = line.trim()
                        when {
                            t == "STATUS=OK" -> statusOk = true
                            t.startsWith("BASE=") -> baseAddr = t.substringAfter("BASE=").trim()
                            t.startsWith("ERROR=") -> errMsg = t.substringAfter("ERROR=").trim()
                            t.startsWith("ERRNO=") -> errnoVal = t.substringAfter("ERRNO=").trim()
                        }
                    }

                    if (rc == 0 && statusOk && baseAddr.isNotBlank()) {
                        onLine("- Handshake (SYS_reboot -> [eventpoll]): SUCCESS")
                        onLine("- Physical Memory Engine: ACTIVE (libc.so base: $baseAddr)")
                        onLine("- Driver status: 100% OPERATIONAL (Paradise Stealth)")
                        DriverSessionManager.markLoaded(ctx, PARADISE_CHANNEL, module, true)
                        return@withHelperBin VerifyResult(ok = true, node = PARADISE_CHANNEL, stealth = true)
                    }

                    val reason = if (errnoVal.isNotBlank()) "$errMsg (errno=$errnoVal)" else errMsg.ifBlank { "rc=$rc" }
                    onLine("- Probe result: Driver not active ($reason)")
                    DriverSessionManager.clearSession(ctx)
                    VerifyResult(ok = false, stealth = true)
                }
            } catch (t: Throwable) {
                onLine("- Verification error: ${t.message}")
                VerifyResult(ok = false, stealth = true)
            }
        }

    private fun su(cmd: String, onLine: (String) -> Unit): Int = try {
        val p = ProcessBuilder("su", "-c", cmd).redirectErrorStream(true).start()
        p.inputStream.bufferedReader().useLines { seq -> seq.forEach(onLine) }
        p.waitFor()
    } catch (t: Throwable) {
        onLine("ERROR: ${t.javaClass.simpleName}: ${t.message}")
        -1
    }

    companion object {
        const val HELPER_BIN_NAME = "paradise_helper_arm64"
        const val PARADISE_CHANNEL = "[eventpoll]"
        const val DEFAULT_MODULE = "paradise"
        private val verifyLock = Any()
    }
}
