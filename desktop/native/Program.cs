using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text.Json;
using System.Drawing;
using System.Windows.Forms;

static class Program {
 [STAThread] static void Main() {
 using var mutex = new Mutex(true, @"Local\ChatGPTUsageNative", out bool first);
 if (!first) return;
 ApplicationConfiguration.Initialize();
 Application.Run(new MonitorForm());
 }
}
sealed class MonitorForm : Form {
 [StructLayout(LayoutKind.Sequential)] struct RECT { public int Left,Top,Right,Bottom; }
 [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
 [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h,out uint pid);
 [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h,out RECT r);
 [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
 [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h,IntPtr after,int x,int y,int w,int height,uint flags);
 readonly System.Windows.Forms.Timer timer = new(){Interval=500};
 readonly Label status = new(){Text="Odswiez limit",AutoSize=true,Dock=DockStyle.Left};
 readonly ProgressBar bar = new(){Dock=DockStyle.Fill,Maximum=100};
 readonly Button refresh = new(){Text="\u21BB",Dock=DockStyle.Right,Width=32};
 readonly Button close = new(){Text="\u00D7",Dock=DockStyle.Right,Width=32};
 readonly ToolTip tip = new();
 readonly CancellationTokenSource lifetime = new();
 bool busy;
 int absent;
 protected override bool ShowWithoutActivation => true;
 protected override CreateParams CreateParams { get { var p=base.CreateParams; p.ExStyle |= 0x08000000 | 0x80; return p; } }
 public MonitorForm() {
 FormBorderStyle=FormBorderStyle.None; ShowInTaskbar=false; TopMost=true;
 StartPosition=FormStartPosition.Manual; Location=new Point(-10000,-10000); Size=new Size(700,24);
 Controls.Add(bar); Controls.Add(status); Controls.Add(refresh); Controls.Add(close);
 status.TextAlign=ContentAlignment.MiddleLeft;
 refresh.FlatStyle=FlatStyle.Flat;close.FlatStyle=FlatStyle.Flat;
 refresh.FlatAppearance.BorderSize=1;close.FlatAppearance.BorderSize=1;
 refresh.FlatAppearance.BorderColor=SystemColors.ControlDark;close.FlatAppearance.BorderColor=SystemColors.ControlDark;
 refresh.Font=new Font("Segoe UI Symbol",10);close.Font=new Font("Segoe UI",10);
 refresh.Padding=Padding.Empty;close.Padding=Padding.Empty;
 refresh.TextAlign=ContentAlignment.MiddleCenter;close.TextAlign=ContentAlignment.MiddleCenter;
 tip.SetToolTip(refresh,"Odswiez limit");tip.SetToolTip(close,"Zamknij monitor v06");
 refresh.Click+=async (_,_)=>await ReadLimits(); close.Click+=(_,_)=>Close();
 timer.Tick+=(_,_)=>PositionBar(); timer.Start();
 Shown+=(_,_)=>PositionBar();
 FormClosed+=(_,_)=>{timer.Stop();lifetime.Cancel();};
 }
 void PositionBar() {
 try {
 var processes=Process.GetProcessesByName("ChatGPT");
 bool exists=processes.Length>0;
 foreach(var p in processes)p.Dispose();
 if(!exists){Hide();if(++absent>=10)Close();return;} absent=0;
 var h=GetForegroundWindow();GetWindowThreadProcessId(h,out uint pid);
 if(pid==0){Hide();return;}
 using var active=Process.GetProcessById((int)pid);
 if(!active.ProcessName.Equals("ChatGPT",StringComparison.OrdinalIgnoreCase)||IsIconic(h)||!GetWindowRect(h,out var r)){Hide();return;}
 int width=r.Right-r.Left;
 if(width<900){Hide();return;}
 int w=Math.Min(480,width-500);
 int x=r.Left+(width-w)/2, y=r.Top+8;
 if(!Visible)Show();
 SetWindowPos(Handle,new IntPtr(-1),x,y,w,26,0x0010);
 } catch {Hide();}
 }
 async Task ReadLimits() {
 if(busy)return;busy=true;refresh.Enabled=false;
 try {
 using var timeout=CancellationTokenSource.CreateLinkedTokenSource(lifetime.Token);
 timeout.CancelAfter(TimeSpan.FromSeconds(50));
 var info=new ProcessStartInfo("node"){UseShellExecute=false,CreateNoWindow=true,RedirectStandardOutput=true,RedirectStandardError=true};
 info.ArgumentList.Add(Path.Combine(AppContext.BaseDirectory,"read-limits.mjs"));
 using var p=Process.Start(info)??throw new Exception("Node unavailable");
 try {
 var output=p.StandardOutput.ReadToEndAsync(timeout.Token);
 var error=p.StandardError.ReadToEndAsync(timeout.Token);
 await p.WaitForExitAsync(timeout.Token);
 var json=await output; await error;
 if(p.ExitCode!=0)throw new Exception("Odczyt nieudany");
 using var doc=JsonDocument.Parse(json);var root=doc.RootElement;
 var windows=root.GetProperty("windows");
 if(windows.GetArrayLength()==0)throw new Exception("Brak danych");
 var win=windows[0];var used=win.GetProperty("usedPercent").GetDouble();
 bar.Value=(int)Math.Clamp(Math.Round(used),0,100);
 var minutes=win.GetProperty("windowDurationMins").GetInt32();
 var label=minutes==10080?"L7D":minutes==300?"5H":minutes+" min";
 status.Text=$"{root.GetProperty("plan").GetString()?.ToUpperInvariant()} | {label} {used:0.#}% | R:{root.GetProperty("resets")}";
 var reset=win.GetProperty("resetsAt");
 tip.SetToolTip(bar,reset.ValueKind==JsonValueKind.Number?"Reset: "+DateTimeOffset.FromUnixTimeSeconds(reset.GetInt64()).ToLocalTime().ToString("g"):"Reset: brak danych");
 } finally {if(!p.HasExited)try{p.Kill(true);}catch{}}
 } catch {if(!IsDisposed)status.Text="Blad odczytu - ponow";}
 finally {busy=false;if(!IsDisposed)refresh.Enabled=true;}
 }
}