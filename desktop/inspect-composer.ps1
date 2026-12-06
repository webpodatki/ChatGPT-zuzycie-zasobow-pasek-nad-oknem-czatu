# Read-only diagnostic; does not read message contents or invoke UI actions.
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
$root = [System.Windows.Automation.AutomationElement]::RootElement
$condition = New-Object System.Windows.Automation.PropertyCondition(
 [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
 [System.Windows.Automation.ControlType]::Window)
$targets = $root.FindAll([System.Windows.Automation.TreeScope]::Children,$condition)
foreach ($target in $targets) {
 try {
  $process = Get-Process -Id $target.Current.ProcessId -ErrorAction Stop
  if ($process.ProcessName -notmatch '^ChatGPT$') { continue }
  $edit = New-Object System.Windows.Automation.PropertyCondition(
   [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
   [System.Windows.Automation.ControlType]::Edit)
  $items = $target.FindAll([System.Windows.Automation.TreeScope]::Descendants,$edit)
  foreach ($item in $items) {
   $r = $item.Current.BoundingRectangle
   if ($item.Current.IsOffscreen -or $r.IsEmpty) { continue }
   [pscustomobject]@{
    Process = $process.ProcessName
    AutomationId = $item.Current.AutomationId
    X = $r.X; Y = $r.Y; Width = $r.Width; Height = $r.Height
    KeyboardFocusable = $item.Current.IsKeyboardFocusable
   }
  }
 } catch { Write-Warning 'Window inspection failed.' }
}
