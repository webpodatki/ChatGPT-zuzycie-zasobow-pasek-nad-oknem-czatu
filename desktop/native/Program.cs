using System.IO;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text.Json;
using System.Drawing;
using System.Windows.Forms;
using System.Windows.Automation;

static class Program {
 [STAThread] static void Main(string[] args) {
 if(args.Length==2 && args[0]=="--probe"){ComposerProbe.Run(args[1]);return;}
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
 readonly Label status = new(){Text="Odśwież limit",AutoSize=true,Dock=DockStyle.Left};
 readonly ProgressBar bar = new(){Dock=DockStyle.Fill,Maximum=100};
 readonly Button refresh = new(){Text="↻",Dock=DockStyle.Right,Width=32};
 readonly Button close = new(){Text="×",Dock=DockStyle.Right,Width=32};
 readonly ToolTip tip = new();
 readonly CancellationTokenSource lifetime = new();
 bool busy;
 bool probing, disabled;
 IntPtr cachedWindow;
 Rectangle cachedBounds;
 DateTime nextProbe=DateTime.MinValue;
 RECT previousWindow;
 int absent;
 protected override bool ShowWithoutActivation => true;
 protected override CreateParams CreateParams { get { var p=base.CreateParams; p.ExStyle |= 0x08000000 | 0x80; return p; } }
 public MonitorForm() {
 FormBorderStyle=FormBorderStyle.None; ShowInTaskbar=false; TopMost=true;
 StartPosition=FormStartPosition.Manual; Location=new Point(-10000,-10000); Size=new Size(700,24);
 Controls.Add(bar); Controls.Add(status); Controls.Add(refresh); Controls.Add(close);
 refresh.Font=new Font("Segoe UI Symbol",10);close.Font=new Font("Segoe UI",10);
 refresh.FlatStyle=FlatStyle.Flat;close.FlatStyle=FlatStyle.Flat;
 refresh.FlatAppearance.BorderSize=0;close.FlatAppearance.BorderSize=0;
 refresh.Padding=Padding.Empty;close.Padding=Padding.Empty;
 status.TextAlign=ContentAlignment.MiddleLeft;status.AutoSize=false;status.Width=190;
 refresh.Width=36;close.Width=36;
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
 if(disabled){Hide();return;}
 if(cachedWindow!=h || !previousWindow.Equals(r)){
 cachedBounds=Rectangle.Empty;cachedWindow=h;previousWindow=r;nextProbe=DateTime.MinValue;
 }
 if(!probing && DateTime.UtcNow>=nextProbe) _=ProbeAsync(h,r);
 if(cachedBounds.IsEmpty){Hide();return;}
 var b=cachedBounds;int height=26;
 if(b.Left<r.Left||b.Right>r.Right||b.Top-height<r.Top||b.Bottom>r.Bottom){Hide();return;}
 if(!Visible)Show();
 SetWindowPos(Handle,new IntPtr(-1),b.Left,b.Top-height-3,b.Width,height,0x0010);
 } catch {Hide();}
 }
 async Task ProbeAsync(IntPtr h,RECT bounds) {
 probing=true;nextProbe=DateTime.UtcNow.AddSeconds(5);
 try {
 using var timeout=CancellationTokenSource.CreateLinkedTokenSource(lifetime.Token);
 timeout.CancelAfter(TimeSpan.FromSeconds(2));
 var info=new ProcessStartInfo(Environment.ProcessPath!){UseShellExecute=false,CreateNoWindow=true,RedirectStandardOutput=true};
 info.ArgumentList.Add("--probe");info.ArgumentList.Add(h.ToInt64().ToString());
 using var p=Process.Start(info)??throw new Exception();
 try {
 var output=p.StandardOutput.ReadToEndAsync(timeout.Token);
 await p.WaitForExitAsync(timeout.Token);
 var raw=await output;
 if(IsDisposed||cachedWindow!=h||!previousWindow.Equals(bounds))return;
 var a=JsonSerializer.Deserialize<int[]>(raw);
 cachedBounds=a is {Length:4} && a[2]>=320 && a[3]>0?new Rectangle(a[0],a[1],a[2],a[3]):Rectangle.Empty;
 } finally {if(!p.HasExited)try{p.Kill(true);}catch{}}
 } catch(OperationCanceledException){disabled=true;cachedBounds=Rectangle.Empty;if(!IsDisposed)Hide();}
 catch{cachedBounds=Rectangle.Empty;}
 finally{probing=false;}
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
 } catch {if(!IsDisposed)status.Text="Błąd odczytu – ponów";}
 finally {busy=false;if(!IsDisposed)refresh.Enabled=true;}
 }
}
static class ComposerProbe {
 public static void Run(string arg) {
 try {
 var root=AutomationElement.FromHandle(new IntPtr(long.Parse(arg)));
 var editor=root.FindFirst(TreeScope.Descendants,new AndCondition(
 new PropertyCondition(AutomationElement.ClassNameProperty,"ProseMirror"),
 new PropertyCondition(AutomationElement.ControlTypeProperty,ControlType.Edit),
 new PropertyCondition(AutomationElement.IsOffscreenProperty,false)));
 if(editor==null)return;
 var parent=TreeWalker.ControlViewWalker.GetParent(editor);
 if(parent==null)return;
 var cls=parent.Current.ClassName;
 if(cls!="contents"&&!cls.Contains("flex flex-col justify-end"))return;
 var r=parent.Current.BoundingRectangle;
 if(r.IsEmpty||r.Width<320||r.Height<=0||r.Height>700)return;
 Console.WriteLine(JsonSerializer.Serialize(new[]{(int)r.X,(int)r.Y,(int)r.Width,(int)r.Height}));
 }catch{}
 }
}
