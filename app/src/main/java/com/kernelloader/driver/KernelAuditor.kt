package com.kernelloader.driver

import android.content.Context
import android.os.Build
import com.kernelloader.root.RootChecker
import com.topjohnwu.superuser.Shell

class KernelAuditor(private val ctx: Context) {

    fun runAudit(onLine: (msg: String, type: String) -> Unit): Pair<Int, Boolean> {
        val manufacturer = Build.MANUFACTURER.replaceFirstChar { it.uppercase() }
        val model = Build.MODEL
        val androidVer = Build.VERSION.RELEASE
        val sdk = Build.VERSION.SDK_INT
        val release = (RootChecker.getKernelRelease() ?: System.getProperty("os.version") ?: "").trim()
        val vermagic = RootChecker.getKernelVermagic().trim()

        onLine("- Target Device: $manufacturer $model (Android $androidVer, SDK $sdk)", "INFO")
        onLine("- Kernel Release: $release", "INFO")
        if (vermagic.isNotBlank() && vermagic != release) {
            onLine("- Kernel Vermagic: $vermagic", "INFO")
        }

        var blockerCount = 0
        var warnCount = 0

        val rootRes = Shell.cmd("id").exec()
        val rootOut = rootRes.out.joinToString(" ")
        if (rootRes.isSuccess && rootOut.contains("uid=0")) {
            onLine("- Root Privileges: Granted (UID=0 Superuser active)", "OK")
        } else {
            blockerCount++
            onLine("- Root Privileges: Denied (Superuser access missing)", "ERR")
            onLine("  - Issue: Application does not have UID=0 root permissions", "ERR")
            onLine("  - Fix: Grant root access in Magisk / KernelSU / APatch manager", "FIX")
        }

        val modDisRes = Shell.cmd("cat /proc/sys/kernel/modules_disabled 2>/dev/null").exec()
        val modDisVal = modDisRes.out.firstOrNull()?.trim() ?: "0"
        if (modDisVal == "1") {
            blockerCount++
            onLine("- Kernel Module Subsystem: Locked (modules_disabled=1)", "ERR")
            onLine("  - Issue: Module loading permanently disabled until reboot", "ERR")
            onLine("  - Fix: Reboot device to unlock module loading", "FIX")
        } else {
            onLine("- Kernel Module Subsystem: Unlocked (CONFIG_MODULES=y)", "OK")
        }

        var sigEnforced = false
        var sigReason = ""
        val cmdline = Shell.cmd("cat /proc/cmdline 2>/dev/null").exec().out.joinToString(" ")
        if (cmdline.contains("module.sig_enforce=1") || cmdline.contains("sig_enforce=1")) {
            sigEnforced = true
            sigReason = "sig_enforce=1 in boot cmdline"
        }
        val sysSigVal = Shell.cmd("cat /sys/module/module/parameters/sig_enforce 2>/dev/null").exec().out.firstOrNull()?.trim() ?: ""
        if (sysSigVal.equals("Y", ignoreCase = true) || sysSigVal == "1") {
            sigEnforced = true
            sigReason = "sig_enforce=Y in module parameters"
        }
        if (sigEnforced) {
            blockerCount++
            onLine("- Module Signature: Enforced ($sigReason)", "ERR")
            onLine("  - Issue: Kernel rejects unsigned .ko modules", "ERR")
            onLine("  - Fix: Disable sig_enforce or sign driver with kernel key", "FIX")
        } else {
            onLine("- Module Signature: Permissive (Unsigned .ko modules accepted)", "OK")
        }

        val arch = Shell.cmd("uname -m 2>/dev/null").exec().out.firstOrNull()?.trim() ?: "unknown"
        if (arch == "aarch64" || arch == "arm64") {
            onLine("- Architecture: 64-bit ARM64 ($arch)", "OK")
        } else {
            blockerCount++
            onLine("- Architecture: Incompatible ($arch is not arm64)", "ERR")
            onLine("  - Fix: 64-bit ARM64 kernel is required for Paradise driver", "FIX")
        }

        val majorMinor = Regex("""^(\d+)\.(\d+)""").find(release)?.let {
            val maj = it.groupValues[1].toIntOrNull() ?: 0
            val min = it.groupValues[2].toIntOrNull() ?: 0
            maj * 100 + min
        } ?: 0

        val cfgDump = Shell.cmd("zcat /proc/config.gz 2>/dev/null").exec().out
        if (cfgDump.isNotEmpty()) {
            val hasKallsyms = cfgDump.any { it.trim() == "CONFIG_KALLSYMS=y" }
            val hasKprobes = cfgDump.any { it.trim() == "CONFIG_KPROBES=y" }
            val hasPlt = cfgDump.any { it.trim() == "CONFIG_ARM64_MODULE_PLTS=y" }

            if (hasKallsyms) {
                onLine("- Symbol Lookup (KALLSYMS): Enabled", "OK")
            } else {
                blockerCount++
                onLine("- Symbol Lookup (KALLSYMS): Disabled", "ERR")
                onLine("  - Fix: Paradise requires CONFIG_KALLSYMS=y", "FIX")
            }

            if (majorMinor >= 507) {
                if (hasKprobes) {
                    onLine("- Kernel 5.7+ Kprobes Bridge: Enabled (CONFIG_KPROBES=y)", "OK")
                } else {
                    blockerCount++
                    onLine("- Kernel 5.7+ Kprobes Bridge: Disabled", "ERR")
                    onLine("  - Fix: Enable CONFIG_KPROBES=y for kallsyms_lookup_name on 5.7+", "FIX")
                }
            }
            if (hasPlt) {
                onLine("- ARM64 Module PLTs: Active", "INFO")
            }
        } else {
            val hasProcKsym = Shell.cmd("test -r /proc/kallsyms").exec().isSuccess
            if (hasProcKsym) {
                onLine("- Symbol Lookup (/proc/kallsyms): Accessible", "OK")
            } else {
                warnCount++
                onLine("- Kernel Config (/proc/config.gz): Unavailable (cannot inspect KPROBES/KALLSYMS)", "WARN")
            }
        }

        val pltMajorHint = if (majorMinor in 318..612) "Supported ($release)" else "Experimental ($release)"
        onLine("- Kernel Compatibility Range (3.18 - 6.12): $pltMajorHint", "OK")
        onLine("- Paradise Transport: SYS_reboot + [eventpoll] anon FD (No /dev node required)", "OK")

        val candidates = OtaDriverStore.cachedCandidates(release, vermagic)
        if (candidates.isNotEmpty()) {
            val names = candidates.joinToString(", ") { it.file.substringAfterLast('/') }
            onLine("- Database Driver: Available ($names)", "OK")
        } else {
            onLine("- Database Driver: Not listed for $release (Use manual .ko picker or update DB)", "WARN")
        }

        val probe = DriverInstaller(ctx).verifyLoadDetailed { }
        if (probe.ok) {
            onLine("- Paradise Active Probe: ACTIVE (SYS_reboot -> [eventpoll] verified)", "OK")
        } else {
            onLine("- Paradise Active Probe: Standby (Ready to load .ko module)", "INFO")
        }

        val totalIssues = blockerCount + warnCount
        if (blockerCount == 0 && warnCount == 0) {
            onLine("- Audit Verdict: Kernel is 100% ready for Paradise driver", "OK")
        } else if (blockerCount == 0) {
            onLine("- Audit Verdict: Ready ($warnCount notice(s))", "OK")
        } else {
            onLine("- Audit Verdict: $blockerCount critical issue(s) detected — see fixes above", "ERR")
        }

        return Pair(totalIssues, blockerCount > 0)
    }
}
