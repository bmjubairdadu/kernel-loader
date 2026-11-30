@echo off
chcp 65001 >nul
title Kernel Loader - Driver Freeze Control Center
cd /d "%~dp0"
set "PS_TMP=%TEMP%\kl_freeze_ctrl_%RANDOM%.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$raw = Get-Content -LiteralPath '%~f0' -Raw -Encoding UTF8; $m = '###__PS_' + 'START__###'; $idx = $raw.IndexOf($m); if ($idx -lt 0) { exit 1 }; [System.IO.File]::WriteAllText('%PS_TMP%', $raw.Substring($idx + $m.Length), [System.Text.UTF8Encoding]::new($true))"
if errorlevel 1 (
    echo Failed to initialize control panel script.
    pause
    exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%PS_TMP%" "%~dp0."
del /f /q "%PS_TMP%" >nul 2>&1
exit /b
###__PS_START__###
param([string]$RepoDir)
$ErrorActionPreference = "Stop"
if ([string]::IsNullOrWhiteSpace($RepoDir)) { $RepoDir = (Get-Location).Path }
$RepoDir = [System.IO.Path]::GetFullPath($RepoDir).TrimEnd('\', '/')

Add-Type -AssemblyName System.Web

$Port = 8787
$GitSyncLock = New-Object System.Object
$Script:CachedManifest = $null

$ReasonPresets = @(
    @{ key = "payment_pending"; label = "Payment Pending / Unpaid Dues"; text = "Payment pending. Please clear your payment and contact the developer to unfreeze your driver." },
    @{ key = "expired_license"; label = "Subscription / License Expired"; text = "Your driver subscription has expired. Please contact the developer to renew and unfreeze access." },
    @{ key = "policy_violation"; label = "Unauthorized Sharing / Rule Violation"; text = "This driver has been freezed due to unauthorized sharing. Contact the developer for support." },
    @{ key = "maintenance"; label = "Scheduled Maintenance / Driver Update"; text = "This driver is temporarily freezed for maintenance and update. Please contact the developer." },
    @{ key = "verification"; label = "Security Verification Hold"; text = "Driver access is freezed pending verification. Please message the developer on WhatsApp or Telegram." },
    @{ key = "custom"; label = "Custom Reason..."; text = "" }
)

function Html-Enc([string]$s) {
    if ($null -eq $s) { return "" }
    return [System.Net.WebUtility]::HtmlEncode($s)
}

function Run-Git([string[]]$GitArgs, [string]$WorkDir = $RepoDir) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = "git"
    $psi.Arguments = (@("-C", ('"' + $WorkDir + '"')) + ($GitArgs | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } })) -join ' '
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8
    $p = [System.Diagnostics.Process]::Start($psi)
    $stdout = $p.StandardOutput.ReadToEnd()
    $stderr = $p.StandardError.ReadToEnd()
    $p.WaitForExit()
    if ($p.ExitCode -ne 0) {
        $msg = ($stderr + "`n" + $stdout).Trim()
        if ([string]::IsNullOrWhiteSpace($msg)) { $msg = "git exited with $($p.ExitCode)" }
        throw $msg
    }
    return $stdout.Trim()
}

function Load-Manifest([switch]$ForceFetch) {
    [System.Threading.Monitor]::Enter($GitSyncLock)
    try {
        if ($ForceFetch -or $null -eq $Script:CachedManifest) {
            Run-Git @("fetch", "origin", "drivers") | Out-Null
            $raw = Run-Git @("show", "origin/drivers:drivers.json")
            $data = $raw | ConvertFrom-Json
            if ($null -eq $data.drivers) {
                $data | Add-Member -NotePropertyName "drivers" -NotePropertyValue @() -Force
            }
            $Script:CachedManifest = $data
        }
        return $Script:CachedManifest
    }
    finally {
        [System.Threading.Monitor]::Exit($GitSyncLock)
    }
}

function Update-ManifestAndPush([scriptblock]$Mutator, [string]$CommitMsg) {
    [System.Threading.Monitor]::Enter($GitSyncLock)
    $wt = Join-Path $env:TEMP ("kl_freeze_wt_" + [Guid]::NewGuid().ToString("N").Substring(0, 8))
    try {
        Run-Git @("fetch", "origin", "drivers") | Out-Null
        try { Run-Git @("worktree", "prune") | Out-Null } catch {}
        Run-Git @("worktree", "add", "--detach", $wt, "origin/drivers") | Out-Null
        Run-Git @("checkout", "-B", "drivers", "origin/drivers") $wt | Out-Null

        $rootJson = Join-Path $wt "drivers.json"
        $subJson = Join-Path $wt "drivers\drivers.json"
        $raw = [System.IO.File]::ReadAllText($rootJson, [System.Text.Encoding]::UTF8)
        $data = $raw | ConvertFrom-Json

        if ($null -eq $data.drivers) {
            $data | Add-Member -NotePropertyName "drivers" -NotePropertyValue @() -Force
        }

        & $Mutator $data

        $nowIso = [DateTimeOffset]::UtcNow.ToString("yyyy-MM-ddTHH:mm:ssZ")
        $data.generated_at = $nowIso
        if ($null -ne ($data.PSObject.Properties | Where-Object { $_.Name -eq "updated" })) {
            $data.updated = $nowIso
        } else {
            $data | Add-Member -NotePropertyName "updated" -NotePropertyValue $nowIso -Force
        }
        $data.drivers = @($data.drivers)
        if ($null -ne ($data.PSObject.Properties | Where-Object { $_.Name -eq "count" })) {
            $data.count = $data.drivers.Count
        }
        $Script:CachedManifest = $data

        $rendered = ($data | ConvertTo-Json -Depth 12) + "`n"
        $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
        [System.IO.File]::WriteAllText($rootJson, $rendered, $utf8NoBom)
        if (Test-Path (Split-Path $subJson -Parent)) {
            [System.IO.File]::WriteAllText($subJson, $rendered, $utf8NoBom)
        }

        Run-Git @("add", "drivers.json", "drivers/drivers.json") $wt | Out-Null
        $status = Run-Git @("status", "--porcelain") $wt
        if ([string]::IsNullOrWhiteSpace($status)) { return $false }
        Run-Git @("commit", "-m", $CommitMsg) $wt | Out-Null
        Run-Git @("push", "origin", "drivers") $wt | Out-Null
        return $true
    }
    finally {
        try { Run-Git @("worktree", "remove", "--force", $wt) | Out-Null } catch {}
        if (Test-Path $wt) { Remove-Item -LiteralPath $wt -Recurse -Force -ErrorAction SilentlyContinue }
        [System.Threading.Monitor]::Exit($GitSyncLock)
    }
}

function Set-DriverFreezeState($DriverObj, [bool]$Freeze, [string]$Reason = "", [string]$Mode = "freeze") {
    if ($Freeze) {
        $DriverObj | Add-Member -NotePropertyName "status" -NotePropertyValue "Frozen" -Force
        $DriverObj | Add-Member -NotePropertyName "freeze_reason" -NotePropertyValue $Reason -Force
        $DriverObj | Add-Member -NotePropertyName "freeze_mode" -NotePropertyValue $Mode -Force
    } else {
        $DriverObj | Add-Member -NotePropertyName "status" -NotePropertyValue "Active" -Force
        $DriverObj | Add-Member -NotePropertyName "freeze_reason" -NotePropertyValue "" -Force
        $DriverObj | Add-Member -NotePropertyName "freeze_mode" -NotePropertyValue "" -Force
    }
}

function Read-TextBody($Request) {
    $sr = New-Object System.IO.StreamReader($Request.InputStream, [System.Text.Encoding]::UTF8)
    try { return $sr.ReadToEnd() } finally { $sr.Close() }
}

function Send-Html($Response, [string]$Html, [int]$Status = 200) {
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($Html)
    $Response.StatusCode = $Status
    $Response.ContentType = "text/html; charset=utf-8"
    $Response.Headers.Set("Cache-Control", "no-store, no-cache, must-revalidate")
    $Response.ContentLength64 = $bytes.Length
    $Response.OutputStream.Write($bytes, 0, $bytes.Length)
    $Response.OutputStream.Close()
}

function Send-Redirect($Response, [string]$OkMsg, [string]$ErrMsg) {
    $loc = "/"
    if (-not [string]::IsNullOrWhiteSpace($OkMsg)) {
        $loc = "/?ok=" + [System.Uri]::EscapeDataString($OkMsg)
    } elseif (-not [string]::IsNullOrWhiteSpace($ErrMsg)) {
        $loc = "/?err=" + [System.Uri]::EscapeDataString($ErrMsg)
    }
    $Response.StatusCode = 303
    $Response.RedirectLocation = $loc
    $Response.OutputStream.Close()
}

function Render-Page([string]$OkMsg = "", [string]$ErrMsg = "") {
    $m = Load-Manifest
    $drivers = @($m.drivers)
    $frozenCount = (@($drivers | Where-Object { ([string]$_.status) -match '^(Frozen|Freezed)$' })).Count
    $activeCount = $drivers.Count - $frozenCount
    $updatedIso = if ($m.generated_at) { [string]$m.generated_at } else { "Unknown" }

    $alertHtml = ""
    if (-not [string]::IsNullOrWhiteSpace($OkMsg)) {
        $alertHtml = "<div class='toast toast-ok'><span class='dot dot-ok'></span><div>" + (Html-Enc $OkMsg) + "</div></div>"
    } elseif (-not [string]::IsNullOrWhiteSpace($ErrMsg)) {
        $alertHtml = "<div class='toast toast-err'><span class='dot dot-err'></span><div>" + (Html-Enc $ErrMsg) + "</div></div>"
    }

    $driverOptions = New-Object System.Text.StringBuilder
    [void]$driverOptions.AppendLine("<option value='*'>ALL DRIVERS ($($drivers.Count) entries)</option>")
    foreach ($d in $drivers) {
        $f = [string]$d.file
        $k = [string]$d.kernel
        $st = if (([string]$d.status) -match '^(Frozen|Freezed)$') { "FREEZED" } else { "ACTIVE" }
        [void]$driverOptions.AppendLine("<option value='" + (Html-Enc $f) + "'>" + (Html-Enc "$k  [$f]  -  $st") + "</option>")
    }

    $reasonOptions = New-Object System.Text.StringBuilder
    foreach ($rp in $ReasonPresets) {
        [void]$reasonOptions.AppendLine("<option value='" + (Html-Enc $rp.key) + "' data-text='" + (Html-Enc $rp.text) + "'>" + (Html-Enc $rp.label) + "</option>")
    }

    $rowsHtml = New-Object System.Text.StringBuilder
    $idx = 0
    foreach ($d in $drivers) {
        $idx++
        $f = [string]$d.file
        $k = [string]$d.kernel
        $vm = [string]$d.vermagic
        $lbl = [string]$d.label
        $szKb = if ($d.size) { "{0:N1} KB" -f ([double]$d.size / 1024.0) } else { "-" }
        $isFrozen = ([string]$d.status) -match '^(Frozen|Freezed)$'
        $fReason = ([string]$d.freeze_reason).Trim()
        $fMode = ([string]$d.freeze_mode).Trim()

        $rowClass = if ($isFrozen) { "row-frozen" } else { "row-active" }
        $stParam = if ($isFrozen) { "frozen" } else { "active" }

        $badgeHtml = if ($isFrozen) {
            $mLabel = if ($fMode -eq "freeze_reboot") { "FREEZED &middot; RESTART" } else { "FREEZED &middot; NORMAL" }
            "<span class='badge badge-purple'>$mLabel</span>"
        } else {
            "<span class='badge badge-green'>ACTIVE</span>"
        }

        $reasonCell = if ($isFrozen) {
            "<div class='reason-pill'>" + (Html-Enc $(if ($fReason) { $fReason } else { "Freezed by developer" })) + "</div>"
        } else {
            "<span class='muted'>-</span>"
        }

        $actionsHtml = if ($isFrozen) {
            "<div class='row-actions'>" +
            "<form method='POST' action='/unfreeze' style='display:inline'>" +
            "<input type='hidden' name='file' value='" + (Html-Enc $f) + "'/>" +
            "<button type='submit' class='btn btn-sm btn-green'>Unfreeze</button></form>" +
            "<button type='button' class='btn btn-sm btn-ghost' onclick=""pickDriver('" + (Html-Enc $f).Replace("'", "\'") + "')"">Edit</button>" +
            "</div>"
        } else {
            "<div class='row-actions'>" +
            "<button type='button' class='btn btn-sm btn-purple' onclick=""pickDriver('" + (Html-Enc $f).Replace("'", "\'") + "')"">Select to Freeze</button>" +
            "</div>"
        }

        [void]$rowsHtml.AppendLine("<tr class='drv-row $rowClass' data-status='$stParam' data-search='" + (Html-Enc ("$k $vm $f $lbl $fReason").ToLower()) + "'>")
        [void]$rowsHtml.AppendLine("  <td class='mono muted'>" + ("{0:D2}" -f $idx) + "</td>")
        [void]$rowsHtml.AppendLine("  <td><div class='kern-name'>" + (Html-Enc $k) + "</div><div class='vm-sub mono'>" + (Html-Enc $vm) + "</div></td>")
        [void]$rowsHtml.AppendLine("  <td><div class='mono file-name'>" + (Html-Enc $f) + "</div><div class='muted sm'>" + (Html-Enc $szKb) + "</div></td>")
        [void]$rowsHtml.AppendLine("  <td>$badgeHtml</td>")
        [void]$rowsHtml.AppendLine("  <td>$reasonCell</td>")
        [void]$rowsHtml.AppendLine("  <td class='text-right'>$actionsHtml</td>")
        [void]$rowsHtml.AppendLine("</tr>")
    }

    $unfreezeAllBtn = if ($frozenCount -gt 0) {
        "<form method='POST' action='/unfreeze_all' style='display:inline' onsubmit=""return confirm('Unfreeze all $frozenCount frozen drivers and restore them to Active?')""><button type='submit' class='btn btn-green btn-sm'>Unfreeze All ($frozenCount)</button></form>"
    } else { "" }

    return @"
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8"/>
<meta name="viewport" content="width=device-width,initial-scale=1"/>
<title>Kernel Loader - Driver Freeze Control Center</title>
<style>
:root{
  --bg:#070812;
  --panel:rgba(17,19,36,0.78);
  --panel2:rgba(25,28,52,0.72);
  --border:rgba(168,85,247,0.22);
  --borderSoft:rgba(255,255,255,0.08);
  --text:#f4f4fb;
  --muted:#9aa3be;
  --purple:#a855f7;
  --purple2:#7c3aed;
  --pink:#ec4899;
  --green:#22c55e;
  --red:#ef4444;
  --blue:#38bdf8;
}
*{box-sizing:border-box}
body{
  margin:0;min-height:100vh;color:var(--text);
  font-family:'Segoe UI',Inter,system-ui,-apple-system,sans-serif;
  background:
    radial-gradient(900px 460px at 10% -10%, rgba(168,85,247,0.24), transparent 60%),
    radial-gradient(760px 420px at 92% 0%, rgba(236,72,153,0.16), transparent 60%),
    linear-gradient(180deg, #070812 0%, #0b0d1c 100%);
  padding:24px;
}
.wrap{max-width:1320px;margin:0 auto;display:flex;flex-direction:column;gap:20px}
.topbar{
  display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:16px;
  padding:20px 24px;border-radius:18px;background:var(--panel);
  backdrop-filter:blur(16px);border:1px solid var(--border);
  box-shadow:0 20px 50px rgba(0,0,0,0.45);
}
.brand{display:flex;align-items:center;gap:14px}
.logo{
  width:46px;height:46px;border-radius:14px;display:grid;place-items:center;
  background:linear-gradient(135deg,#a855f7,#ec4899);color:#fff;font-weight:900;font-size:20px;
  box-shadow:0 10px 25px rgba(168,85,247,0.38);
}
.brand h1{margin:0;font-size:20px;letter-spacing:-0.2px;font-weight:800}
.brand p{margin:3px 0 0;font-size:12.5px;color:var(--muted)}
.top-actions{display:flex;align-items:center;gap:10px;flex-wrap:wrap}
.stats{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:14px}
@media(max-width:860px){.stats{grid-template-columns:repeat(2,minmax(0,1fr))}}
.stat-card{
  background:var(--panel);backdrop-filter:blur(12px);border:1px solid var(--borderSoft);
  border-radius:16px;padding:16px 18px;
}
.stat-lbl{font-size:11px;text-transform:uppercase;letter-spacing:1px;color:var(--muted);font-weight:700}
.stat-val{font-size:28px;font-weight:800;margin-top:6px;line-height:1.1}
.stat-sub{font-size:11.5px;color:var(--muted);margin-top:5px}
.grid-main{display:grid;grid-template-columns:1.25fr 0.9fr;gap:20px}
@media(max-width:980px){.grid-main{grid-template-columns:1fr}}
.card{
  background:var(--panel);backdrop-filter:blur(16px);border:1px solid var(--borderSoft);
  border-radius:18px;padding:22px;box-shadow:0 16px 40px rgba(0,0,0,0.38);
}
.card-title{
  display:flex;align-items:center;justify-content:space-between;gap:10px;
  margin:0 0 16px;padding-bottom:12px;border-bottom:1px solid var(--borderSoft);
}
.card-title h2{margin:0;font-size:16px;font-weight:800}
label{display:block;font-size:12px;font-weight:700;color:#cbd5e1;margin:0 0 6px;letter-spacing:0.2px}
select,input,textarea{
  width:100%;padding:11px 13px;border-radius:11px;background:rgba(9,11,22,0.88);
  border:1px solid rgba(255,255,255,0.12);color:#fff;font-size:13.5px;outline:none;
  transition:border-color .15s,box-shadow .15s;font-family:inherit;
}
select:focus,input:focus,textarea:focus{border-color:var(--purple);box-shadow:0 0 0 3px rgba(168,85,247,0.22)}
textarea{resize:vertical;min-height:82px;line-height:1.45}
.form-group{margin-bottom:14px}
.mode-grid{display:grid;grid-template-columns:1fr 1fr;gap:10px}
.mode-opt{
  position:relative;display:flex;flex-direction:column;gap:4px;padding:12px 14px;border-radius:12px;
  background:rgba(9,11,22,0.75);border:1.5px solid rgba(255,255,255,0.1);cursor:pointer;transition:.15s;
}
.mode-opt input{position:absolute;opacity:0;pointer-events:none}
.mode-opt.selected{border-color:var(--purple);background:rgba(168,85,247,0.15);box-shadow:0 0 0 3px rgba(168,85,247,0.14)}
.mode-opt.warn.selected{border-color:var(--pink);background:rgba(236,72,153,0.16);box-shadow:0 0 0 3px rgba(236,72,153,0.16)}
.mode-title{font-weight:800;font-size:13.5px}
.mode-desc{font-size:11.5px;color:var(--muted);line-height:1.35}
.btn{
  border:0;border-radius:11px;padding:11px 16px;font-weight:700;font-size:13.5px;cursor:pointer;
  display:inline-flex;align-items:center;justify-content:center;gap:7px;transition:transform .08s,opacity .15s;
  color:#fff;text-decoration:none;
}
.btn:hover{opacity:.94}
.btn:active{transform:scale(0.985)}
.btn-purple{background:linear-gradient(135deg,#9333ea,#c026d3);box-shadow:0 8px 22px rgba(147,51,234,0.35)}
.btn-green{background:linear-gradient(135deg,#16a34a,#22c55e);color:#04160b}
.btn-ghost{background:rgba(255,255,255,0.07);border:1px solid rgba(255,255,255,0.13);color:#e2e8f0}
.btn-sm{padding:6px 11px;font-size:12px;border-radius:8px}
.btn-full{width:100%}
.phone-frame{
  background:linear-gradient(180deg,#0f1224,#080914);border:1px solid rgba(168,85,247,0.35);
  border-radius:20px;padding:16px;display:flex;flex-direction:column;gap:12px;
}
.phone-status{
  display:flex;align-items:center;justify-content:space-between;padding:10px 12px;border-radius:12px;
  background:rgba(168,85,247,0.14);border:1px solid rgba(168,85,247,0.45);
}
.phone-status-lbl{font-size:10px;text-transform:uppercase;letter-spacing:.8px;color:#d8b4fe;font-weight:700}
.phone-status-val{font-size:13px;font-weight:800;color:#c084fc;margin-top:2px}
.popup-mock{
  background:#15182d;border:1px solid rgba(168,85,247,0.42);border-radius:16px;padding:16px;
  box-shadow:0 16px 34px rgba(0,0,0,0.5);
}
.popup-mock h3{margin:0 0 10px;color:#c084fc;font-size:16px;font-weight:800}
.popup-reason{
  background:rgba(168,85,247,0.14);border:1px solid rgba(168,85,247,0.42);border-radius:10px;
  padding:10px 12px;margin-bottom:10px;
}
.popup-reason small{display:block;font-size:10px;font-weight:800;letter-spacing:.8px;color:#c084fc;margin-bottom:4px}
.popup-reason div{font-size:12.5px;color:#fff;font-weight:600;line-height:1.4}
.popup-note{font-size:11.5px;color:var(--muted);line-height:1.4;margin-bottom:12px}
.popup-btns{display:grid;grid-template-columns:1fr 1fr;gap:8px}
.mock-wa{background:#16a34a;border:1px solid rgba(37,211,102,.7);color:#fff;padding:9px 10px;border-radius:11px;font-weight:800;font-size:12.5px;display:flex;align-items:center;justify-content:center;gap:7px}
.mock-tg{background:#0088cc;border:1px solid rgba(42,171,238,.75);color:#fff;padding:9px 10px;border-radius:11px;font-weight:800;font-size:12.5px;display:flex;align-items:center;justify-content:center;gap:7px}
.mock-ico{width:22px;height:22px;border-radius:50%;display:grid;place-items:center;flex:none}
.mock-ico-wa{background:#25d366}
.mock-ico-tg{background:#2aabee}
.toolbar{display:flex;flex-wrap:wrap;gap:10px;align-items:center;justify-content:space-between;margin-bottom:14px}
.filter-pills{display:flex;gap:6px;flex-wrap:wrap}
.pill{
  padding:7px 12px;border-radius:999px;font-size:12px;font-weight:700;cursor:pointer;
  background:rgba(255,255,255,0.06);border:1px solid rgba(255,255,255,0.1);color:var(--muted);
}
.pill.active{background:rgba(168,85,247,0.22);border-color:var(--purple);color:#e9d5ff}
.search-box{max-width:300px;min-width:210px}
table{width:100%;border-collapse:collapse}
th{
  text-align:left;font-size:11px;text-transform:uppercase;letter-spacing:.9px;color:var(--muted);
  padding:10px 12px;border-bottom:1px solid var(--borderSoft);font-weight:700;
}
td{padding:12px;border-bottom:1px solid rgba(255,255,255,0.05);vertical-align:middle;font-size:13px}
tr.row-frozen{background:rgba(168,85,247,0.08)}
tr:hover{background:rgba(255,255,255,0.03)}
.mono{font-family:Consolas,'Cascadia Mono',monospace}
.muted{color:var(--muted)}
.sm{font-size:11.5px;margin-top:2px}
.kern-name{font-weight:800;color:#fff;font-size:13.5px}
.vm-sub{font-size:11px;color:var(--muted);margin-top:2px;word-break:break-word}
.file-name{font-size:12.5px;color:#cbd5e1}
.badge{
  display:inline-flex;align-items:center;padding:4px 9px;border-radius:999px;
  font-size:10.5px;font-weight:800;letter-spacing:.5px;white-space:nowrap;
}
.badge-green{background:rgba(34,197,94,0.15);color:#4ade80;border:1px solid rgba(34,197,94,0.35)}
.badge-purple{background:rgba(168,85,247,0.2);color:#d8b4fe;border:1px solid rgba(168,85,247,0.5)}
.reason-pill{
  font-size:12px;color:#e9d5ff;background:rgba(168,85,247,0.12);border:1px solid rgba(168,85,247,0.3);
  border-radius:8px;padding:6px 9px;max-width:300px;line-height:1.35;
}
.row-actions{display:flex;gap:6px;justify-content:flex-end}
.text-right{text-align:right}
.toast{
  display:flex;align-items:center;gap:10px;padding:13px 16px;border-radius:13px;font-size:13.5px;font-weight:600;
}
.toast-ok{background:rgba(34,197,94,0.14);border:1px solid rgba(34,197,94,0.4);color:#bbf7d0}
.toast-err{background:rgba(239,68,68,0.14);border:1px solid rgba(239,68,68,0.4);color:#fecaca}
.dot{width:9px;height:9px;border-radius:50%;flex:none}
.dot-ok{background:#22c55e}
.dot-err{background:#ef4444}
</style>
</head>
<body>
<div class="wrap">
  <div class="topbar">
    <div class="brand">
      <div class="logo">KL</div>
      <div>
        <h1>Driver Freeze Control Center</h1>
        <p>Freeze or Unfreeze kernel drivers on <span class="mono">origin/drivers</span> without deleting database entries</p>
      </div>
    </div>
    <div class="top-actions">
      $unfreezeAllBtn
      <form method="POST" action="/sync" style="display:inline">
        <button type="submit" class="btn btn-ghost btn-sm">Sync GitHub Database</button>
      </form>
    </div>
  </div>

  $alertHtml

  <div class="stats">
    <div class="stat-card">
      <div class="stat-lbl">Total Drivers</div>
      <div class="stat-val">$($drivers.Count)</div>
      <div class="stat-sub">Kept intact in database</div>
    </div>
    <div class="stat-card">
      <div class="stat-lbl">Active Drivers</div>
      <div class="stat-val" style="color:#4ade80">$activeCount</div>
      <div class="stat-sub">Normal download &amp; load</div>
    </div>
    <div class="stat-card">
      <div class="stat-lbl">Freezed Drivers</div>
      <div class="stat-val" style="color:#c084fc">$frozenCount</div>
      <div class="stat-sub">Purple status + contact popup</div>
    </div>
    <div class="stat-card">
      <div class="stat-lbl">Manifest Updated</div>
      <div class="stat-val mono" style="font-size:15px;padding-top:6px">$(Html-Enc $updatedIso)</div>
      <div class="stat-sub">Direct GitHub OTA sync</div>
    </div>
  </div>

  <div class="grid-main">
    <div class="card">
      <div class="card-title">
        <h2>Freeze Driver</h2>
        <span class="badge badge-purple">GIT OTA PUSH</span>
      </div>
      <form method="POST" action="/freeze" id="freezeForm">
        <div class="form-group">
          <label for="driverSelect">Target Driver</label>
          <select id="driverSelect" name="file" required>
            $($driverOptions.ToString())
          </select>
        </div>

        <div class="form-group">
          <label for="reasonPreset">Freeze Reason (Combo Box)</label>
          <select id="reasonPreset" name="reason_preset">
            $($reasonOptions.ToString())
          </select>
        </div>

        <div class="form-group">
          <label for="reasonText">Popup Message Shown on User Screen</label>
          <textarea id="reasonText" name="reason" required placeholder="Select a reason above or write a custom reason..."></textarea>
        </div>

        <div class="form-group">
          <label>Freeze Action Mode</label>
          <div class="mode-grid">
            <label class="mode-opt selected" id="optNormal" onclick="setMode('freeze')">
              <input type="radio" name="freeze_mode" value="freeze" checked/>
              <span class="mode-title" style="color:#d8b4fe">Normal Freeze</span>
              <span class="mode-desc">Keeps driver in DB, turns status purple &amp; locks app with non-closable popup.</span>
            </label>
            <label class="mode-opt warn" id="optReboot" onclick="setMode('freeze_reboot')">
              <input type="radio" name="freeze_mode" value="freeze_reboot"/>
              <span class="mode-title" style="color:#f472b6">Freeze &amp; Restart</span>
              <span class="mode-desc">Freezes driver AND restarts user's phone if this driver is currently loaded.</span>
            </label>
          </div>
        </div>

        <button type="submit" class="btn btn-purple btn-full">Apply Freeze &amp; Push to Database</button>
      </form>
    </div>

    <div class="card">
      <div class="card-title">
        <h2>Live User App Preview</h2>
        <span class="badge badge-purple">NON-DISMISSIBLE</span>
      </div>
      <div class="phone-frame">
        <div class="phone-status">
          <div>
            <div class="phone-status-lbl">STATUS BOX ABOVE LOAD BUTTON</div>
            <div class="phone-status-val">Driver is Freezed</div>
          </div>
          <span class="badge badge-purple">PURPLE STATE</span>
        </div>
        <div class="popup-mock">
          <h3>Driver is Freezed</h3>
          <div class="popup-reason">
            <small>REASON</small>
            <div id="previewReason">Payment pending. Please clear your payment and contact the developer to unfreeze your driver.</div>
          </div>
          <div class="popup-note">
            Please contact the developer to unfreeze this driver. Choose WhatsApp or Telegram below to open the developer's inbox directly.
          </div>
          <div class="popup-btns">
            <div class="mock-wa">
              <span class="mock-ico mock-ico-wa">
                <svg viewBox="0 0 24 24" width="14" height="14" fill="#fff"><path d="M17.472,14.382c-0.297,-0.148 -1.756,-0.867 -2.028,-0.966c-0.272,-0.099 -0.47,-0.148 -0.668,0.148c-0.198,0.297 -0.767,0.966 -0.94,1.164c-0.173,0.198 -0.347,0.223 -0.644,0.075c-0.297,-0.148 -1.254,-0.462 -2.389,-1.474c-0.883,-0.788 -1.479,-1.761 -1.652,-2.058c-0.173,-0.297 -0.018,-0.457 0.13,-0.605c0.133,-0.132 0.297,-0.347 0.446,-0.52c0.148,-0.173 0.198,-0.297 0.297,-0.495c0.099,-0.198 0.05,-0.371 -0.025,-0.52c-0.074,-0.148 -0.668,-1.609 -0.915,-2.203c-0.241,-0.579 -0.486,-0.5 -0.668,-0.51l-0.569,-0.01c-0.198,0 -0.52,0.075 -0.792,0.372c-0.272,0.297 -1.039,1.016 -1.039,2.477c0,1.462 1.064,2.874 1.212,3.072c0.148,0.198 2.094,3.197 5.073,4.483c0.709,0.306 1.262,0.489 1.694,0.626c0.712,0.226 1.36,0.194 1.872,0.118c0.571,-0.085 1.756,-0.718 2.004,-1.411c0.247,-0.694 0.247,-1.289 0.173,-1.413c-0.074,-0.124 -0.272,-0.198 -0.569,-0.347zM12.05,21.785h-0.004a9.87,9.87 0,0 1,-5.03 -1.378l-0.36,-0.214l-3.737,0.98l0.999,-3.645l-0.235,-0.374a9.86,9.86 0,0 1,-1.51 -5.26c0.001,-5.45 4.437,-9.884 9.889,-9.884a9.82,9.82 0,0 1,6.988 2.898a9.825,9.825 0,0 1,2.892 6.994c-0.003,5.45 -4.438,9.883 -9.892,9.883zM20.463,3.488A11.815,11.815 0,0 0,12.05 0.001C5.495,0 0.16,5.335 0.157,11.892c0,2.096 0.547,4.142 1.588,5.946L0,24l6.305,-1.654a11.882,11.882 0,0 0,5.683 1.448h0.005c6.554,0 11.89,-5.335 11.893,-11.893a11.821,11.821 0,0 0,-3.423 -8.413z"/></svg>
              </span>
              WhatsApp
            </div>
            <div class="mock-tg">
              <span class="mock-ico mock-ico-tg">
                <svg viewBox="0 0 24 24" width="13" height="13" fill="#fff"><path d="M8.99,19.04l0.33,-4.99l9.06,-8.17c0.4,-0.37 -0.08,-0.54 -0.61,-0.22L6.58,12.72l-4.84,-1.51c-1.04,-0.32 -1.05,-1.01 0.24,-1.53l18.9,-7.28c0.89,-0.33 1.65,0.21 1.36,1.59L18.44,20.21c-0.4,1.79 -1.47,2.24 -2.97,1.39l-4.57,-3.36l-2.21,2.12c-0.25,0.24 -0.45,0.45 -0.92,0.45l0.33,-5.31L8.99,19.04z"/></svg>
              </span>
              Telegram
            </div>
          </div>
        </div>
        <div class="muted sm" style="text-align:center">
          Unsupported kernels still show <span style="color:#f87171;font-weight:700">Not Supported</span> (no freeze popup).
        </div>
      </div>
    </div>
  </div>

  <div class="card">
    <div class="card-title">
      <h2>Drivers Database (<span class="mono">origin/drivers</span>)</h2>
      <span class="muted sm">Freezing changes <span class="mono">status</span> to <span class="mono">Frozen</span>; Unfreezing restores <span class="mono">Active</span></span>
    </div>
    <div class="toolbar">
      <div class="filter-pills">
        <button type="button" class="pill active" onclick="filterStatus('all', this)">All ($($drivers.Count))</button>
        <button type="button" class="pill" onclick="filterStatus('active', this)">Active ($activeCount)</button>
        <button type="button" class="pill" onclick="filterStatus('frozen', this)">Freezed ($frozenCount)</button>
      </div>
      <input type="text" id="searchInput" class="search-box" placeholder="Search kernel, vermagic, file..." oninput="applyFilters()"/>
    </div>
    <div style="overflow-x:auto">
      <table>
        <thead>
          <tr>
            <th>#</th>
            <th>Kernel &amp; Vermagic</th>
            <th>Driver File</th>
            <th>Status</th>
            <th>Freeze Reason</th>
            <th class="text-right">Action</th>
          </tr>
        </thead>
        <tbody id="drvBody">
          $($rowsHtml.ToString())
        </tbody>
      </table>
    </div>
  </div>
</div>

<script>
var currentStatusFilter = 'all';
function syncReasonFromPreset(){
  var sel = document.getElementById('reasonPreset');
  var opt = sel.options[sel.selectedIndex];
  var txt = opt ? (opt.getAttribute('data-text') || '') : '';
  var box = document.getElementById('reasonText');
  if(sel.value !== 'custom'){
    box.value = txt;
  } else if(!box.value.trim()) {
    box.focus();
  }
  updatePreview();
}
function updatePreview(){
  var v = document.getElementById('reasonText').value.trim();
  document.getElementById('previewReason').textContent = v || 'This driver has been freezed by the developer.';
}
function setMode(val){
  var n = document.getElementById('optNormal');
  var r = document.getElementById('optReboot');
  n.classList.toggle('selected', val === 'freeze');
  r.classList.toggle('selected', val === 'freeze_reboot');
  n.querySelector('input').checked = (val === 'freeze');
  r.querySelector('input').checked = (val === 'freeze_reboot');
}
function pickDriver(file){
  var sel = document.getElementById('driverSelect');
  sel.value = file;
  window.scrollTo({top: 0, behavior: 'smooth'});
}
function filterStatus(st, btn){
  currentStatusFilter = st;
  var pills = document.querySelectorAll('.pill');
  for(var i=0;i<pills.length;i++) pills[i].classList.remove('active');
  if(btn) btn.classList.add('active');
  applyFilters();
}
function applyFilters(){
  var q = (document.getElementById('searchInput').value || '').toLowerCase().trim();
  var rows = document.querySelectorAll('.drv-row');
  for(var i=0;i<rows.length;i++){
    var r = rows[i];
    var stOk = (currentStatusFilter === 'all' || r.getAttribute('data-status') === currentStatusFilter);
    var txtOk = (!q || (r.getAttribute('data-search') || '').indexOf(q) !== -1);
    r.style.display = (stOk && txtOk) ? '' : 'none';
  }
}
document.getElementById('reasonPreset').addEventListener('change', syncReasonFromPreset);
document.getElementById('reasonText').addEventListener('input', updatePreview);
syncReasonFromPreset();
</script>
</body>
</html>
"@
}

if ($env:KL_CHECK_ONLY -eq "1") {
    Load-Manifest -ForceFetch | Out-Null
    $testHtml = Render-Page
    Write-Host ("CHECK_OK drivers={0} html_bytes={1}" -f @($Script:CachedManifest.drivers).Count, $testHtml.Length)
    return
}

try { Load-Manifest -ForceFetch | Out-Null } catch { Write-Warning "Initial fetch failed: $_" }

$Listener = New-Object System.Net.HttpListener
$Listener.Prefixes.Add("http://127.0.0.1:$Port/")
$Listener.Start()

Write-Host ""
Write-Host "  ====================================================" -ForegroundColor Magenta
Write-Host "   Kernel Loader - Driver Freeze Control Center" -ForegroundColor White
Write-Host "   URL : http://127.0.0.1:$Port/" -ForegroundColor Cyan
Write-Host "   Keep this window open while managing driver freezes." -ForegroundColor Gray
Write-Host "  ====================================================" -ForegroundColor Magenta
Write-Host ""

Start-Process "http://127.0.0.1:$Port/"

try {
    while ($Listener.IsListening) {
        $ctx = $Listener.GetContext()
        $req = $ctx.Request
        $res = $ctx.Response
        try {
            $path = $req.Url.AbsolutePath
            if ($req.HttpMethod -eq "GET" -and $path -eq "/") {
                $ok = $req.QueryString["ok"]
                $err = $req.QueryString["err"]
                Send-Html $res (Render-Page $ok $err) 200
            }
            elseif ($req.HttpMethod -eq "POST" -and $path -eq "/sync") {
                Load-Manifest -ForceFetch | Out-Null
                Send-Redirect $res "Synced latest manifest from origin/drivers." ""
            }
            elseif ($req.HttpMethod -eq "POST" -and $path -eq "/freeze") {
                $form = [System.Web.HttpUtility]::ParseQueryString((Read-TextBody $req))
                $targetFile = ([string]$form["file"]).Trim()
                $reason = ([string]$form["reason"]).Trim()
                $mode = ([string]$form["freeze_mode"]).Trim()
                if ($mode -ne "freeze_reboot") { $mode = "freeze" }
                if ([string]::IsNullOrWhiteSpace($targetFile) -or [string]::IsNullOrWhiteSpace($reason)) {
                    Send-Redirect $res "" "Driver and freeze reason are required."
                    continue
                }
                $changed = Update-ManifestAndPush {
                    param($d)
                    $matched = 0
                    foreach ($drv in @($d.drivers)) {
                        if ($targetFile -eq "*" -or ([string]$drv.file).Trim().ToLower() -eq $targetFile.ToLower()) {
                            Set-DriverFreezeState $drv $true $reason $mode
                            $matched++
                        }
                    }
                    if ($matched -eq 0) { throw "Driver '$targetFile' not found in database." }
                } ("Freeze driver $targetFile ($mode)")
                $modeText = if ($mode -eq "freeze_reboot") { "Freeze & Restart" } else { "Normal Freeze" }
                if ($changed) {
                    Send-Redirect $res "Freezed '$targetFile' ($modeText) and pushed live to GitHub." ""
                } else {
                    Send-Redirect $res "Driver '$targetFile' is already set to those freeze settings." ""
                }
            }
            elseif ($req.HttpMethod -eq "POST" -and $path -eq "/unfreeze") {
                $form = [System.Web.HttpUtility]::ParseQueryString((Read-TextBody $req))
                $targetFile = ([string]$form["file"]).Trim()
                if ([string]::IsNullOrWhiteSpace($targetFile)) {
                    Send-Redirect $res "" "Driver file is required."
                    continue
                }
                $changed = Update-ManifestAndPush {
                    param($d)
                    foreach ($drv in @($d.drivers)) {
                        if (([string]$drv.file).Trim().ToLower() -eq $targetFile.ToLower()) {
                            Set-DriverFreezeState $drv $false "" ""
                        }
                    }
                } ("Unfreeze driver $targetFile")
                if ($changed) {
                    Send-Redirect $res "Unfreezed '$targetFile' - restored to Active in database." ""
                } else {
                    Send-Redirect $res "Driver '$targetFile' was already Active." ""
                }
            }
            elseif ($req.HttpMethod -eq "POST" -and $path -eq "/unfreeze_all") {
                $changed = Update-ManifestAndPush {
                    param($d)
                    foreach ($drv in @($d.drivers)) {
                        Set-DriverFreezeState $drv $false "" ""
                    }
                } "Unfreeze all drivers"
                if ($changed) {
                    Send-Redirect $res "All drivers unfreezed and restored to Active." ""
                } else {
                    Send-Redirect $res "No frozen drivers needed unfreezing." ""
                }
            }
            else {
                Send-Redirect $res "" "Unsupported route"
            }
        }
        catch {
            try { Send-Redirect $res "" $_.Exception.Message } catch {}
        }
    }
}
finally {
    $Listener.Stop()
    $Listener.Close()
}
