param(
    [Parameter(Mandatory = $true)][int]$ProcessId,
    [string]$OutDir = "$env:TEMP\teshii-captures"
)

Add-Type -AssemblyName System.Drawing
Add-Type @"
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class WinCap {
    public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc cb, IntPtr lp);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern int GetWindowText(IntPtr hWnd, StringBuilder text, int count);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hWnd, IntPtr hdc, uint flags);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
}
"@

if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Force -Path $OutDir | Out-Null }
$captured = 0
$callback = [WinCap+EnumWindowsProc]{
    param([IntPtr]$hwnd, [IntPtr]$lparam)
    $pidValue = 0
    [WinCap]::GetWindowThreadProcessId($hwnd, [ref]$pidValue) | Out-Null
    if ($pidValue -ne $ProcessId) { return $true }
    if (-not [WinCap]::IsWindowVisible($hwnd)) { return $true }
    $sb = New-Object System.Text.StringBuilder 512
    [WinCap]::GetWindowText($hwnd, $sb, 512) | Out-Null
    $title = $sb.ToString()
    $rect = New-Object WinCap+RECT
    if (-not [WinCap]::GetWindowRect($hwnd, [ref]$rect)) { return $true }
    $width = $rect.Right - $rect.Left
    $height = $rect.Bottom - $rect.Top
    if ($width -lt 8 -or $height -lt 8) { return $true }
    $bmp = New-Object System.Drawing.Bitmap $width, $height
    $gfx = [System.Drawing.Graphics]::FromImage($bmp)
    $hdc = $gfx.GetHdc()
    $ok = [WinCap]::PrintWindow($hwnd, $hdc, 2)
    $gfx.ReleaseHdc($hdc)
    $gfx.Dispose()
    $safe = ($title -replace '[^A-Za-z0-9 _-]', '_').Trim()
    if ([string]::IsNullOrWhiteSpace($safe)) { $safe = 'window' }
    $file = Join-Path $OutDir ("{0}_{1}_{2}.png" -f $safe, $hwnd.ToInt64(), $width)
    if (-not $ok) {
        $bmp.Dispose()
        try {
            $bmp = New-Object System.Drawing.Bitmap $width, $height
            $gfx = [System.Drawing.Graphics]::FromImage($bmp)
            $gfx.CopyFromScreen($rect.Left, $rect.Top, 0, 0, (New-Object System.Drawing.Size $width, $height))
            $gfx.Dispose()
        } catch {
            $bmp.Dispose()
            return $true
        }
    }
    $bmp.Save($file, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    Write-Output $file
    $script:captured++
    return $true
}
[WinCap]::EnumWindows($callback, [IntPtr]::Zero) | Out-Null
if ($captured -eq 0) { Write-Output "NO_VISIBLE_WINDOWS" }
