# Run with powershell.exe -STA -File overlay.ps1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, UIAutomationClient, UIAutomationTypes
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class OverlayNative {
 [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
 [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
 [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int height, uint flags);
 [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr h);
}
'@
[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
 xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
 Title="ChatGPT Usage" Width="700" Height="36" MinWidth="320" MinHeight="36"
 WindowStyle="None" ResizeMode="NoResize" Topmost="True" ShowActivated="False"
 ShowInTaskbar="False" Background="#202020" Foreground="#EEEEEE">
 <DockPanel Margin="6,2">
  <Button x:Name="CloseButton" DockPanel.Dock="Right" Content="X" Width="25"/>
  <Button x:Name="RefreshButton" DockPanel.Dock="Right" Content="Refresh" Width="65" Margin="4,0"/>
  <TextBlock x:Name="Status" DockPanel.Dock="Left" VerticalAlignment="Center" Text="No data" Margin="0,0,8,0"/>
  <StackPanel x:Name="Windows" Orientation="Horizontal" VerticalAlignment="Center"/>
 </DockPanel>
</Window>
'@
$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)
$status = $window.FindName('Status')
$windows = $window.FindName('Windows')
$refresh = $window.FindName('RefreshButton')
$close = $window.FindName('CloseButton')
$script:proc = $null
$script:outputTask = $null
$script:errorTask = $null
$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(150)
$timer.Add_Tick({
 if ($null -eq $script:proc -or -not $script:proc.HasExited) { return }
 $timer.Stop()
 try {
  $raw = $script:outputTask.GetAwaiter().GetResult()
  if ($script:proc.ExitCode -ne 0) { throw 'Read failed' }
  $data = $raw | ConvertFrom-Json
  $windows.Children.Clear()
  $status.Text = "$($data.plan) | R:$($data.resets)".ToUpperInvariant()
  if ($null -eq $data.resets) { $status.Text = "$($data.plan) | R:?" }
  $status.ToolTip = "Read: $($data.readAt)"
  foreach ($item in $data.windows) {
   $label = New-Object Windows.Controls.TextBlock
   $label.VerticalAlignment = 'Center'
   $name = switch ($item.windowDurationMins) { 300 {'5H'} 10080 {'L7D'} default {"$($item.windowDurationMins)m"} }
   $label.Text = "$name $($item.usedPercent)% "
   $bar = New-Object Windows.Controls.ProgressBar
   $bar.Width = 110
   $bar.Height = 6
   $bar.Maximum = 100
   $bar.Value = $item.usedPercent
   $bar.Foreground = [Windows.Media.Brushes]::MediumSeaGreen
   $bar.Margin = '0,0,8,0'
   if ($null -ne $item.resetsAt) {
    $tip = 'Reset: ' + [DateTimeOffset]::FromUnixTimeSeconds([long]$item.resetsAt).LocalDateTime.ToString('yyyy-MM-dd HH:mm')
    $label.ToolTip = $tip
    $bar.ToolTip = $tip
   }
   [void]$windows.Children.Add($label)
   [void]$windows.Children.Add($bar)
  }
  if (@($data.windows).Count -eq 0) { $status.Text += ' | No limits returned' }
 } catch {
  $windows.Children.Clear()
  $status.Text = 'Read failed - retry'
 } finally {
  $script:proc.Dispose()
  $script:proc = $null
  $refresh.IsEnabled = $true
 }
})
$refresh.Add_Click({
 try {
  $node = (Get-Command node.exe -ErrorAction Stop).Source
  $info = New-Object Diagnostics.ProcessStartInfo
  $info.FileName = $node
  $info.Arguments = '"' + (Join-Path $PSScriptRoot 'read-limits.mjs') + '"'
  $info.UseShellExecute = $false
  $info.CreateNoWindow = $true
  $info.RedirectStandardOutput = $true
  $info.RedirectStandardError = $true
  $script:proc = [Diagnostics.Process]::Start($info)
  $script:outputTask = $script:proc.StandardOutput.ReadToEndAsync()
  $script:errorTask = $script:proc.StandardError.ReadToEndAsync()
  $refresh.IsEnabled = $false
  $windows.Children.Clear()
  $status.Text = 'Reading...'
  $timer.Start()
 } catch { $status.Text = 'Cannot start Node.js'; $refresh.IsEnabled = $true }
})
$positionTimer = New-Object Windows.Threading.DispatcherTimer
$positionTimer.Interval = [TimeSpan]::FromMilliseconds(500)
$positionTimer.Add_Tick({
 try {
  $handle = (New-Object Windows.Interop.WindowInteropHelper $window).Handle
  $fg = [OverlayNative]::GetForegroundWindow()
  $target = Get-Process ChatGPT -ErrorAction SilentlyContinue | Where-Object {
   $_.MainWindowHandle -ne 0 -and ($_.MainWindowHandle -eq $fg -or $fg -eq $handle)
  } | Select-Object -First 1
  if (!$target -or [OverlayNative]::IsIconic($target.MainWindowHandle)) { $window.Opacity = 0; $window.IsHitTestVisible = $false; return }
  $root = [System.Windows.Automation.AutomationElement]::FromHandle($target.MainWindowHandle)
  $condition = New-Object System.Windows.Automation.PropertyCondition(
   [System.Windows.Automation.AutomationElement]::ClassNameProperty, 'ProseMirror')
  $editor = $root.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $condition)
  if (!$editor -or $editor.Current.IsOffscreen) { throw 'Editor unavailable' }
  $parent = [System.Windows.Automation.TreeWalker]::ControlViewWalker.GetParent($editor)
  if (!$parent -or $parent.Current.ClassName -notmatch 'flex flex-col justify-end') { throw 'Composer unavailable' }
  $r = $parent.Current.BoundingRectangle
  if ($r.IsEmpty -or $r.Width -lt 320 -or $r.Height -le 0) { throw 'Invalid bounds' }
  $dpi = [OverlayNative]::GetDpiForWindow($target.MainWindowHandle)
  $h = [int][Math]::Round(36 * $dpi / 96)
  if ($h -le 0) { throw 'Invalid DPI' }
  [void][OverlayNative]::SetWindowPos($handle, [IntPtr](-1), [int]$r.X, [int]($r.Y-$h-2), [int]$r.Width, $h, 0x0010)
  $window.Opacity = 1
  $window.IsHitTestVisible = $true
 } catch { $window.Opacity = 0; $window.IsHitTestVisible = $false }
})
$window.Opacity = 0
$window.Add_SourceInitialized({ $positionTimer.Start() })
$close.Add_Click({ $window.Close() })
$window.Add_Closed({ $positionTimer.Stop(); $timer.Stop(); if ($script:proc) { $script:proc.Dispose() } })
[void]$window.ShowDialog()
