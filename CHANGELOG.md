# Changelog — Kernel Loader

All notable changes are documented here.

---

## [7.3] — 2026-12-13 (tag `v7.3` / `versionCode 73`)
- **Pure Paradise Stealth Engine Only:** Removed all legacy `/dev` node (`rt dev` / `0x801`–`0x803` IOCTL) injection, probing, and self-test code paths from both the Kotlin loader (`DriverInstaller`, `DriverViewModel`, `DeviceReportCollector`) and the native ARM64 helper (`paradise_helper.c` / `paradise_helper_arm64`).
- **Streamlined Native Helper:** Rebuilt stripped freestanding `paradise_helper_arm64` supporting exclusively Paradise (`inject`, `probe`, `selftest`) via `SYS_reboot` + `[eventpoll]` anonymous FD.
- **Clean Device Report & UI Status:** Standardized all automatic, database, and custom `.ko` loading flows on Paradise Stealth Mode.

## [7.2] — 2026-12-05 (tag `v7.2` / `versionCode 72`)
- **Paradise Stealth Engine:** Introduced `SYS_reboot` + `[eventpoll]` in-memory injection engine (`paradise_helper_arm64`), hardened protection, and updated kernel compatibility audit.

## [7.1] — 2026-12-01 (tag `v7.1` / `versionCode 71`)
- **Timestamp Preservation (`st_atime == st_ctime`):** Removed redundant post-load `chmod 0600` shell calls in `DriverInstaller` since all drivers enforce `0600 root:root` in-kernel, preventing `ctime` drift so client mod tools discover and connect to `/dev/<node>` reliably.
- **Universal Driver Compatibility:** Preserves full compatibility with all existing remote OTA drivers on `origin/drivers` while pairing with updated `4.9.337.ko` (`ATTR_ATIME | ATTR_MTIME` sync + full stealth unlink + `pfn_is_map_memory` guard).

## [7.0] — 2026-11-30 (tag `v7.0` / `versionCode 70`)
- **Driver Freeze / Unfreeze Remote Control (`user_control.bat`):** Manage active vs. frozen drivers on `origin/drivers` without deleting entries from the database, supporting **Normal Freeze**, **Freeze & Restart**, and one-click **Unfreeze**.
- **Non-Dismissible Developer Contact Popup with Official Logos:** Frozen-driver devices display a non-closable dialog with the selected reason and official WhatsApp & Telegram buttons opening the developer's inbox directly.
- **Purple Status & IP Auto-Localized Popup:** Shows `Driver is Freezed` in purple above LOAD (preserving `Not Supported` for unsupported kernels) and automatically translates the popup UI and freeze reasons based on the user's IP country (e.g. Bangla for Bangladesh).
- **Enhanced .ko Driver Verification & Polling:** Excludes standard Android `/dev` nodes (`binder`, `random`, etc.), polls 10x100ms for newly created random character nodes, and validates `0x803` IOCTL handshake cleanly.

## [6.7] — 2026-11-24 (tag `v6.7` / `versionCode 67`)
- **Phonotactic Syllable Dynamic Node Engine:** Implemented systematic 6-character pronounceable system-style device nodes (`C-V-C-C-V-C` pattern in pure lowercase `[a-z]`, zero underscores, zero uppercase, zero numbers) generating over 1.6 million authentic system-like identifiers.
- **Universal Multi-Kernel Stealth Architecture:**
  - Automated `tainted_mask` reset to 0 with kprobe fallback for Kernel 5.7+ GKI kernels.
  - Complete sysfs unlink: `class_destroy()` and device kobject unlink to leave 0 sysfs trace.
  - Complete module list decoupling: `list_del_init(&mod->list)` removing all presence from `/proc/modules` and `lsmod`.
- **Pure Physical Page Table Engine:** Direct hardware MMU page table traversal with `TASK_SIZE` boundary protection.
- **Reboot-to-Unload Model:** Driver remains resident with maximum stealth until device reboot.

## [6.5] — 2026-11-21 (tag `v6.5` / `versionCode 65`)
- **Kernel Panic Elimination (Zero Crash Engine):** Completely removed unstable filesystem iterator kprobe hooks (`filldir64`), resolving Snapdragon watchdog bite crashes and kernel panics permanently. Driver verified 100% rock-solid and stable.
- **Direct Raw .ko Kernel Object Architecture:** Completely phased out legacy encrypted `.bin` container pipelines in favor of direct ARM64 ELF kernel objects (`.ko`), streamed straight into memory without persistent disk presence.
- **Automated Post-Load Trace Sanitization:**
  - Automated `dmesg -c` clearing immediately upon module activation to blind kernel ring buffer inspection by anti-cheat scanners.
  - Userspace logcat buffer flushing (`logcat -c`) and automated erasure of `/data/local/tmp/` staging binaries and script leftovers.
  - Immediate in-app deletion of `direct_inject_arm64` helper tool after execution.
- **Hardened 0600 (`crw------- root:root`) Device Node Enforcement:** Strictly enforces `0600 root:root` permissions across all dynamic `/dev/` nodes, preventing unprivileged applications from probing or opening the communication channel.
- **Optimized & Pruned Production Database:** Streamlined database to strictly verified, active production targets (including kernel `4.9.337.ko`), dropping unneeded legacy builds.
- **Pure In-Memory Direct Injection Architecture:** Fully transitioned from legacy runner scripts to native in-memory direct injection (`direct_inject_arm64`), streaming decrypted `.bin` containers straight into kernel memory through memory pipes with zero disk footprint.
- **Stealth Alphabetic Kernel Module Display:** Real-time genuine module name extraction directly from driver ELF headers, enforcing clean alphabetic stealth identification.
- **Streamlined Database:** Database purged and optimized for active production targets, featuring verified pure in-memory `4.9.337.bin`.
- **Zero Driver Binaries in APK:** Complete remote on-demand driver isolation ensuring absolute driver protection.

## [6.2] — 2026-11-17 (tag `v6.2` / `versionCode 62`)
- **Bulletproof On-Demand Driver Download Engine:** Upgraded OTA driver download pipeline with cryptographic AES-256-GCM authentication verification and dual-hash validation. Eliminates download failures and hash mismatches across all kernel variants (including 4.14.186 and 4.19.191).
- **HTTP Redirect & Multi-Mirror Failover:** Enhanced cloud mirrors with automatic 301/302/307 redirect resolution and multi-CDN failover (Fastly, GitHub Raw, jsDelivr, GCore).
- **Zero Driver Binaries in APK (100% Remote Security):** Strictly 0 driver binaries bundled inside APK assets. Drivers are fetched securely from remote database, injected directly into kernel memory, and unlinked instantly from disk with zero persistence.
- **Military-Grade Anti-Crack Shield:** Certificate SHA-256 validation, anti-debug watcher, anti-Frida/Xposed dynamic hook scanner, and anti-virtual sandbox containment.

## [6.1] — 2026-11-17 (tag `v6.1` / `versionCode 61`)
- **SecurityShield Runtime Hardening:** Comprehensive anti-tamper and anti-crack protections.
- **Remote On-Demand Driver Storage:** Transitioned to pure encrypted remote driver downloads with instant disk erasure.

## [6.0] — 2026-11-15 (tag `v6.0` / `versionCode 60`)
- **Deep Kernel & Node Auto-Creation Audit:** Audits whether `CONFIG_DEVTMPFS=y` is active for synchronous kernel-level device node creation or if asynchronous `ueventd` daemon handling is required.
- **ARM64 Module PLT Kernel Audit:** Inspects `CONFIG_ARM64_MODULE_PLTS=y` to verify kernel relocations and module PLT memory layout compatibility.
- **Adaptive Dynamic Sysfs & Node Polling Engine:** Automatically polls `/dev` and `/sys/class` with zero unnecessary waiting, finishing immediately the moment the node appears, with gentle sysfs uevent pulses when needed.
- **Hardened Node Permissions (0600 root:root):** Driver character device nodes in `/dev` are strictly locked to `0600` (`root:root`) permissions, preventing any unprivileged user application or anti-cheat scanner from accessing or probing the node.
- **Filtered Internal Diagnostic Markers:** Silently filters internal `FTL_*` metadata (`FTL_OK`, `FTL_NODE`, `FTL_DEVNAME`) from user-visible terminal logs while preserving real-time in-memory tracking.
- **Automated GitHub Tag Release Pipeline:** Attached release APK asset generation directly to GitHub Actions tag builds.

## [5.9] — 2026-11-15 (tag `v5.9` / `versionCode 59`)
- **Clean Hyphenated Diagnostics Log:** Purged legacy verbose metadata tags (`FTL_*`), presenting clean `- Step` diagnostic reporting directly in the terminal interface.
- **Robust Driver Parsing Engine:** Added fallback pattern matching for dynamic stealth nodes and kernel memory status, ensuring robust driver detection even with stripped logs.
- **Universal Proportional Layout Engine:** Automatically normalizes screen density to a 392dp baseline across all display sizes and densities without text truncation.
- **AES-256-GCM Encrypted Driver Security (KLENC001):** Military-grade payload encryption protects the remote driver database.
- **Zero-Trace In-Memory Pipe Execution:** Decryption happens in memory and streams directly to root execution (`su`).

## [5.8] — 2026-11-15 (tag `v5.8` / `versionCode 58`)
- **Universal Adaptive UI Engine:** Proportional display scaling based on a 392dp baseline. Cards, headers, badges, and symmetric status boxes render cleanly across all screen sizes, densities (720p, 1080p, 2K, 4K), foldables, and tablets without text truncation.
- **AES-256-GCM Driver Security (KLENC001):** Military-grade payload encryption protects the remote driver database. Raw files downloaded from GitHub remain indecipherable ciphertext to unauthorized third parties.
- **Zero-Trace In-Memory Pipe Execution:** Decryption happens in memory and streams directly to root execution (`su`); temporary execution buffers are unlinked from disk immediately upon insmod.
- **SELinux & ueventd Node Audit:** 10-point kernel diagnostic scan explicitly displaying SELinux mode, ueventd device node auto-creation permissions, and actionable resolution steps.
- **Always-Accessible Live Verification:** One-click on-demand verification of active stealth character device nodes in `/dev`.
- **Cleaned Localization (28 Languages):** Redesigned and streamlined text across 28 global languages with auto IP country detection and globe picker dialog.
- **Clean Production Codebase:** Removed obsolete scripts, unused legacy documentation, and bundled binaries from git tracking.
