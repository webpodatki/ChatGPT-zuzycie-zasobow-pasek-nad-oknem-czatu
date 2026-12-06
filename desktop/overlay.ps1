# Run with powershell.exe -STA -File overlay.ps1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, UIAutomationClient, UIAutomationTypes
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class OverlayNative {
 [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
 [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
 [DllImport("user32.dll")] public static extern IntPtr GetAncestor(IntPtr h, uint flags);
 [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
 [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int height, uint flags);
 [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr h);
 [DllImport("user32.dll", EntryPoint="SetWindowLongPtrW")] public static extern IntPtr SetWindowLongPtr(IntPtr h, int index, IntPtr value);
 [DllImport("user32.dll", EntryPoint="GetWindowLongPtrW")] public static extern IntPtr GetWindowLongPtr(IntPtr h, int index);
}
'@
[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
 xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
 Title="ChatGPT Usage" Width="700" Height="20" MinWidth="320" MinHeight="20" FontSize="11"
 WindowStyle="None" ResizeMode="NoResize" Topmost="False" ShowActivated="False"
 ShowInTaskbar="False" Background="#F5F5F5" Foreground="#303030">
 <Window.Resources>
  <Style TargetType="Button">
   <Setter Property="Background" Value="Transparent"/>
   <Setter Property="BorderThickness" Value="0"/>
   <Setter Property="Padding" Value="0"/>
   <Setter Property="Foreground" Value="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Window}}"/>
   <Setter Property="Template">
    <Setter.Value><ControlTemplate TargetType="Button"><Border Background="{TemplateBinding Background}" CornerRadius="3"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border><ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="#33888888"/></Trigger><Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.4"/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value>
   </Setter>
  </Style>
 </Window.Resources>
 <DockPanel Margin="5,0">
  <Button x:Name="CloseButton" DockPanel.Dock="Right" Content="&#x00D7;" Width="20" ToolTip="Zamknij"/>
  <Button x:Name="RefreshButton" DockPanel.Dock="Right" Content="&#x21BB;" Width="22" FontSize="15" ToolTip="Odswiez limity"/>
  <TextBlock x:Name="Status" DockPanel.Dock="Left" VerticalAlignment="Center" Text="No data" Margin="0,0,8,0"/>
  <TextBlock x:Name="Resets" DockPanel.Dock="Right" VerticalAlignment="Center" Margin="8,0,4,0"/>
  <UniformGrid x:Name="Windows" Rows="1" VerticalAlignment="Center"/>
 </DockPanel>
</Window>
'@
$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)
$status = $window.FindName('Status')
$windows = $window.FindName('Windows')
$resets = $window.FindName('Resets')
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
  $status.Text = "$($data.plan) |".ToUpperInvariant()
  $resets.Text = if ($null -eq $data.resets) { '| R:?' } else { "| R:$($data.resets)" }
  $status.ToolTip = "Read: $($data.readAt)"
  foreach ($item in $data.windows) {
   $label = New-Object Windows.Controls.TextBlock
   $label.VerticalAlignment = 'Center'
   $name = switch ($item.windowDurationMins) { 300 {'5H'} 10080 {'L7D'} default {"$($item.windowDurationMins)m"} }
    $label.Text = "$name  "
   $percent = New-Object Windows.Controls.TextBlock
   $percent.Text = "  $($item.usedPercent)%"
   $percent.VerticalAlignment = "Center"
   $panel = New-Object Windows.Controls.DockPanel
   $panel.Margin = "0,0,6,0"
   [Windows.Controls.DockPanel]::SetDock($label,"Left")
   [Windows.Controls.DockPanel]::SetDock($percent,"Right")
   $bar = New-Object Windows.Controls.ProgressBar
   $bar.MinWidth = 10
   $bar.Background = [Windows.Media.BrushConverter]::new().ConvertFromString("#33888888")
   $bar.BorderThickness = "0"
   $bar.Height = 6
   $bar.Maximum = 100
   $bar.Value = $item.usedPercent
   $bar.Foreground = [Windows.Media.Brushes]::MediumSeaGreen
   $bar.Margin = '0'
   $bar.VerticalAlignment = 'Center'
   if ($null -ne $item.resetsAt) {
    $tip = 'Reset: ' + [DateTimeOffset]::FromUnixTimeSeconds([long]$item.resetsAt).LocalDateTime.ToString('yyyy-MM-dd HH:mm')
    $label.ToolTip = $tip
    $bar.ToolTip = $tip
   }
   [void]$panel.Children.Add($label)
   [void]$panel.Children.Add($percent)
   [void]$panel.Children.Add($bar)
   [void]$windows.Children.Add($panel)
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
  $status.Text = 'Odczyt...'
  $resets.Text = ''
  $timer.Start()
 } catch { $status.Text = 'Cannot start Node.js'; $refresh.IsEnabled = $true }
})
$script:lastBoundsAt = [DateTime]::MinValue
$positionTimer = New-Object Windows.Threading.DispatcherTimer
$positionTimer.Interval = [TimeSpan]::FromMilliseconds(150)
$positionTimer.Add_Tick({
 try {
  $handle = (New-Object Windows.Interop.WindowInteropHelper $window).Handle
  $fg = [OverlayNative]::GetForegroundWindow()
  $fg = [OverlayNative]::GetAncestor($fg, 2)
  [uint32]$ownerPid = 0
  [void][OverlayNative]::GetWindowThreadProcessId($fg, [ref]$ownerPid)
  $target = Get-Process -Id $ownerPid -ErrorAction SilentlyContinue
  if (!$target -or $target.ProcessName -ne 'ChatGPT' -or [OverlayNative]::IsIconic($fg)) { $script:lastBoundsAt = [DateTime]::MinValue; $window.Hide(); return }
  $root = [System.Windows.Automation.AutomationElement]::FromHandle($fg)
  $condition = New-Object System.Windows.Automation.PropertyCondition(
   [System.Windows.Automation.AutomationElement]::ClassNameProperty, 'ProseMirror')
  $editors = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, $condition)
  $editor = $editors | Where-Object { !$_.Current.IsOffscreen -and !$_.Current.BoundingRectangle.IsEmpty } | Sort-Object { $_.Current.BoundingRectangle.Bottom } -Descending | Select-Object -First 1
  if (!$editor) { throw 'Editor unavailable' }
  $parent = [System.Windows.Automation.TreeWalker]::ControlViewWalker.GetParent($editor)
  if (!$parent) { throw 'Composer unavailable' }
  $class = $parent.Current.ClassName
  if ($class -ne 'contents' -and $class -notmatch 'flex flex-col justify-end') { throw 'Composer unavailable' }
  $r = $parent.Current.BoundingRectangle
  if ($r.IsEmpty -or $r.Width -lt 320 -or $r.Height -le 0) { throw 'Invalid bounds' }
  $dpi = [OverlayNative]::GetDpiForWindow($fg)
  $h = [int][Math]::Round(20 * $dpi / 96)
  if ($h -le 0) { throw 'Invalid DPI' }
  [void][OverlayNative]::SetWindowLongPtr($handle, -8, $fg)
  if (!$window.IsVisible) { $window.Show() }
  [void][OverlayNative]::SetWindowPos($handle, [IntPtr]::Zero, [int]$r.X, [int]($r.Y-$h-2), [int]$r.Width, $h, 0x0010)
  $theme = Get-ItemPropertyValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' AppsUseLightTheme -ErrorAction SilentlyContinue
  $converter = New-Object Windows.Media.BrushConverter
  if ($theme -eq 0) {
   $window.Background = $converter.ConvertFromString('#262626')
   $window.Foreground = $converter.ConvertFromString('#EEEEEE')
  } else {
   $window.Background = $converter.ConvertFromString('#F5F5F5')
   $window.Foreground = $converter.ConvertFromString('#303030')
  }
  $window.Opacity = 1
  $window.IsHitTestVisible = $true
  $script:lastBoundsAt = [DateTime]::UtcNow
 } catch { if (([DateTime]::UtcNow - $script:lastBoundsAt).TotalMilliseconds -gt 1200) { $window.Hide() } }
})
$window.Opacity = 0
$window.Add_SourceInitialized({
 $h = (New-Object Windows.Interop.WindowInteropHelper $window).Handle
 $style = [OverlayNative]::GetWindowLongPtr($h,-20).ToInt64()
 [void][OverlayNative]::SetWindowLongPtr($h,-20,[IntPtr]($style -bor 0x08000000 -bor 0x80))
 $positionTimer.Start()
})
$close.Add_Click({ $window.Close() })
$window.Add_Closed({ $positionTimer.Stop(); $timer.Stop(); if ($script:proc) { $script:proc.Dispose() }; [Windows.Threading.Dispatcher]::CurrentDispatcher.InvokeShutdown() })
$window.Show()
[Windows.Threading.Dispatcher]::Run()
