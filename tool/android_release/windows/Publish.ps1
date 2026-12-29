param([switch]$Preview,[switch]$Clean,[ValidateRange(1,100)][int]$Keep=3,
      [ValidateRange(1,365)][int]$GraceDays=14)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root='C:\BigChatServer\BigChatRelease\android'
$patchRoot=Join-Path $root patches
$index=Join-Path $root latest.json
$stable=Join-Path $root BigChat.apk
$utf8=New-Object System.Text.UTF8Encoding($false)
function Assert-Regular($path) {
    if ((Get-Item -LiteralPath $path).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "拒绝链接目录或文件 $path" }
}
function Assert-File($file,$info) {
    Assert-Regular $file
    if ($info.sha256 -cnotmatch '^[a-f0-9]{64}$' -or [long]$info.fileSize -lt 1 -or
        (Get-Item -LiteralPath $file).Length -ne [long]$info.fileSize -or
        (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $info.sha256) { throw "文件校验失败 $file" }
}
function Expand-Apk($old,$patch,$output,[long]$size) {
    # Windows PowerShell 5.1 自带 .NET Framework。仅编译脚本内固定的解码器。
    if (!('BigChatQX01' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.IO.Compression;
public static class BigChatQX01 {
    static int Number(BinaryReader reader) {
        return System.Net.IPAddress.NetworkToHostOrder(reader.ReadInt32());
    }
    public static void Restore(string source, string patch, string output, long left) {
        using (var old = File.OpenRead(source))
        using (var input = File.OpenRead(patch))
        using (var gzip = new GZipStream(input, CompressionMode.Decompress))
        using (var reader = new BinaryReader(gzip))
        using (var dest = new FileStream(output, FileMode.CreateNew, FileAccess.Write, FileShare.None)) {
            if (Number(reader) != 0x51583031 || left <= 0 || left > Int32.MaxValue)
                throw new InvalidDataException("QX01 header");
            byte[] buffer = new byte[65536];
            int count = 0;
            while (left > 0) {
                int offset = Number(reader), length = Number(reader);
                if (++count > 200000 || length <= 0 || length > left || offset < -1 ||
                    (offset >= 0 && (long)offset + length > old.Length))
                    throw new InvalidDataException("QX01 bounds");
                Stream src = gzip;
                if (offset >= 0) {
                    old.Position = offset;
                    src = old;
                }
                left -= length;
                while (length > 0) {
                    int n = src.Read(buffer, 0, Math.Min(length, buffer.Length));
                    if (n == 0) throw new EndOfStreamException();
                    dest.Write(buffer, 0, n);
                    length -= n;
                }
            }
            if (gzip.ReadByte() != -1) throw new InvalidDataException("QX01 trailing data");
        }
    }
}
'@
    }
    [BigChatQX01]::Restore($old,$patch,$output,$size)
}
function Install-File($src,$dest,$info) {
    Assert-File $src $info
    if ([IO.File]::Exists($dest)) { Assert-File $dest $info; return }
    Write-Host "准备发布 $dest"
    if ($Preview) { return }
    $tmp="$dest.$id.tmp"
    try {
        [IO.File]::Copy($src,$tmp)
        Assert-File $tmp $info
        [IO.File]::Move($tmp,$dest)
    } finally { [IO.File]::Delete($tmp) }
}
function Switch-File($tmp,$dest) {
    if ([IO.File]::Exists($dest)) {
        [IO.File]::Replace($tmp,$dest,"$dest.$id.bak")
    } else { [IO.File]::Move($tmp,$dest) }
}
$id=[guid]::NewGuid().ToString('N')
$merged=$null
$mutex=New-Object Threading.Mutex($false,'Global\BigChatAndroidPublish')
if (!$mutex.WaitOne(0)) { throw '已有发布任务' }
try {
    foreach ($dir in @($root,$patchRoot)) {
        if (!$Preview) { [void][IO.Directory]::CreateDirectory($dir) }
        if (Test-Path -LiteralPath $dir) { Assert-Regular $dir }
    }
    $history=@()
    if (Test-Path -LiteralPath $index) {
        $history=@(Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_ })
        if (!$history.Count) { throw '版本历史为空' }
        Assert-File $stable $history[0]
    }
    if (!$Clean) {
        $meta=Get-Content -LiteralPath (Join-Path $PSScriptRoot release.json) -Raw -Encoding UTF8 | ConvertFrom-Json
        $code=[int]$meta.versionCode
        if ($code -lt 1 -or $meta.packageName -cne 'com.yxcod.bigchat' -or $meta.abi -cne 'arm64-v8a' -or
            $meta.versionName -notmatch '^\d+\.\d+\.\d+$' -or $meta.deltaFormat -cne 'QX01' -or
            ($history.Count -and $code -le [int]$history[0].versionCode)) { throw '应用信息不符或版本未递增' }
        $archive=Join-Path $root "$code.apk"
        $source=Join-Path $PSScriptRoot BigChat.apk
        if ([long]$meta.fileSize -lt 1 -or [long]$meta.fileSize -gt 2147483647 -or
            $meta.sha256 -cnotmatch '^[a-f0-9]{64}$') { throw '目标 APK 信息错误' }
        $deployPatch=$null
        $seen=@{}
        foreach ($p in $meta.patches) {
            $from=[int]$p.from
            $base=@($history | Where-Object { $_.versionCode -eq $from })
            if ($base.Count -ne 1 -or $base[0].sha256 -ne $p.baseSha256 -or $base[0].deltaFormat -cne 'QX01' -or
                $p.format -cne 'QX01' -or $p.to -ne $code -or $from -ge $code -or $seen.ContainsKey($from) -or
                $seen.Count -ge 3 -or [long]$p.fileSize*5 -gt [long]$meta.fileSize*4) { throw '补丁版本或基准错误' }
            $seen[$from]=$true
            $file=Join-Path $PSScriptRoot "patches/$from-$code.patch"
            Assert-File $file $p
            if ($from -eq [int]$history[0].versionCode) { $deployPatch=$file }
        }
        if (![IO.File]::Exists($source)) {
            if (!$deployPatch) { throw '缺少从线上当前版本出发的补丁，请补传本版 BigChat.apk 后重试' }
            $merged=Join-Path $PSScriptRoot "BigChat.$id.tmp"
            Write-Host "正在使用线上 $($history[0].versionCode) 合成 $code，原文件保持不变"
            try {
                Expand-Apk $stable $deployPatch $merged $meta.fileSize
                Assert-File $merged $meta
            } catch { throw "合成失败，未切换版本。请核对补丁或补传完整 APK。$($_.Exception.Message)" }
            $source=$merged
            Write-Host '合成 APK 大小及 SHA-256 验证通过'
        } else { Assert-File $source $meta }
        $items=@($meta)+@($history | Select-Object -First 99)
        do {
            $json=ConvertTo-Json -InputObject $items -Depth 8 -Compress
            if ($utf8.GetByteCount($json) -le 262144) { break }
            if ($items.Count -le 1) { throw '版本信息过大' }
            $items=@($items | Select-Object -First ($items.Count-1))
        } while ($true)
        foreach ($p in $meta.patches) {
            $name="$([int]$p.from)-$code.patch"
            Install-File (Join-Path $PSScriptRoot "patches/$name") (Join-Path $patchRoot $name) $p
        }
        Install-File $source $archive $meta
        if ($Preview) { Write-Host "预检通过，目标版本 $code，未写入"; return }
        $next="$stable.$id.tmp"
        $manifest="$index.$id.tmp"
        try {
            [IO.File]::WriteAllText($manifest,$json,$utf8)
            try { New-Item -ItemType HardLink -Path $next -Target $archive -ErrorAction Stop | Out-Null }
            catch { [IO.File]::Copy($archive,$next); Write-Warning '硬链接不可用，已复制' }
            Assert-File $next $meta
            Switch-File $next $stable
            try { Switch-File $manifest $index }
            catch {
                if ([IO.File]::Exists("$stable.$id.bak")) { [IO.File]::Replace("$stable.$id.bak",$stable,"$stable.$id.tmp") }
                else { [IO.File]::Delete($stable) }
                throw
            }
        } finally {
            [IO.File]::Delete($next)
            [IO.File]::Delete($manifest)
        }
        Write-Host "发布成功 $code。验收后可手动删除本次上传目录 $PSScriptRoot。使用 -Clean -Preview 查看清理候选。"
        $history=$items
    }
    if (!$history.Count) { throw '缺少历史记录' }
    $retained=@($history | Select-Object -First $Keep | ForEach-Object { [int]$_.versionCode })
    $latest=$retained[0]
    $list=@()
    foreach ($dir in @($root,$patchRoot)) {
        if (!(Test-Path -LiteralPath $dir)) { continue }
        foreach ($f in Get-ChildItem -LiteralPath $dir -File) {
            $n=$f.Name
            if ($dir -eq $root -and $n -match '^([1-9]\d{0,8})\.apk$') {
                $v=[int]$Matches[1]
            } elseif ($dir -eq $patchRoot -and $n -match '^[1-9]\d{0,8}-([1-9]\d{0,8})\.patch$') {
                $v=[int]$Matches[1]
            } elseif (($dir -eq $root -and $n -match '^(BigChat\.apk|latest\.json)(\.[a-f0-9]{32})?\.(bak|tmp)$') -or
                      ($dir -eq $root -and $n -match '^\d+\.apk\.[a-f0-9]{32}\.tmp$') -or
                      ($dir -eq $patchRoot -and $n -match '^\d+-\d+\.patch\.[a-f0-9]{32}\.tmp$')) {
                $v=0
            } else { continue }
            if ($v -ge $latest -or $retained -contains $v) { continue }
            Assert-Regular $f.FullName
            $marker=$f.FullName+'.retired'
            if (![IO.File]::Exists($marker)) {
                Write-Host "进入宽限期 $n"
                if (!$Preview) { [IO.File]::WriteAllText($marker,$id) }
                continue
            }
            Assert-Regular $marker
            if ([IO.File]::GetLastWriteTimeUtc($marker) -gt [DateTime]::UtcNow.AddDays(-$GraceDays)) { continue }
            Write-Host "清理候选 $n"
            $list+=$f.FullName
        }
    }
    if ($Clean -and !$Preview -and $list.Count -and (Read-Host '确认删除以上过期文件请输入 DELETE') -ceq 'DELETE') {
        foreach ($path in $list) {
            try {
                $handle=[IO.File]::Open($path,'Open','Read','Delete')
                try { [IO.File]::Delete($path) } finally { $handle.Dispose() }
                [IO.File]::Delete("$path.retired")
            } catch { Write-Warning "占用或无法清理，跳过 $path" }
        }
    }
} finally {
    try { if ($merged) { [IO.File]::Delete($merged) } }
    finally { $mutex.ReleaseMutex(); $mutex.Dispose() }
}
