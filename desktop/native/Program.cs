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
 readonly IconButton refresh = new(false){Dock=DockStyle.Right,Width=34};
 readonly IconButton close = new(true){Dock=DockStyle.Right,Width=34};
 readonly ToolTip tip = new();
 readonly CancellationTokenSource lifetime = new();
 bool busy;
 int absent;
 protected override bool ShowWithoutActivation => true;
 protected override CreateParams CreateParams { get { var p=base.CreateParams; p.ExStyle |= 0x08000000 | 0x80; return p; } }
 public MonitorForm() {
 FormBorderStyle=FormBorderStyle.None; ShowInTaskbar=false; TopMost=true;
 StartPosition=FormStartPosition.Manual; Location=new Point(-10000,-10000); Size=new Size(700,34); Padding=new Padding(2);
 Controls.Add(bar); Controls.Add(status); Controls.Add(refresh); Controls.Add(close);
 status.TextAlign=ContentAlignment.MiddleLeft;
 refresh.FlatStyle=FlatStyle.Flat;close.FlatStyle=FlatStyle.Flat;
 refresh.FlatAppearance.BorderSize=1;close.FlatAppearance.BorderSize=1;
 refresh.FlatAppearance.BorderColor=SystemColors.ControlDark;close.FlatAppearance.BorderColor=SystemColors.ControlDark;
 refresh.Font=new Font("Segoe UI Symbol",10);close.Font=new Font("Segoe UI",10);
 refresh.Padding=Padding.Empty;close.Padding=Padding.Empty;
 refresh.TextAlign=ContentAlignment.MiddleCenter;close.TextAlign=ContentAlignment.MiddleCenter;
 tip.SetToolTip(refresh,"Odswiez limit");tip.SetToolTip(close,"Zamknij monitor v08");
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
 int leftReserve=250, rightReserve=250;
 int w=Math.Min(880,width-leftReserve-rightReserve);
 int x=r.Left+(width-w)/2, y=r.Top+5;
 if(!Visible)Show();
 SetWindowPos(Handle,new IntPtr(-1),x,y,w,34,0x0010);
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
sealed class IconButton : Button {
 readonly bool isClose;
 public IconButton(bool close) { isClose=close; AccessibleName=close?"Zamknij":"Odswiez"; SetStyle(ControlStyles.UserPaint|ControlStyles.OptimizedDoubleBuffer,true); }
 protected override void OnPaint(PaintEventArgs e) {
 var g=e.Graphics;g.Clear(BackColor);
 using var border=new Pen(SystemColors.ControlDark,1);
 g.DrawRectangle(border,0,0,Width-1,Height-1);
 g.SmoothingMode=System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
 using var pen=new Pen(Enabled?ForeColor:SystemColors.GrayText,1.7f);
 pen.StartCap=pen.EndCap=System.Drawing.Drawing2D.LineCap.Round;
 float x=Width/2f,y=Height/2f,a=Math.Min(7f,Math.Min(Width,Height)/3f);
 if(isClose){g.DrawLine(pen,x-a,y-a,x+a,y+a);g.DrawLine(pen,x-a,y+a,x+a,y-a);}
 else {g.DrawArc(pen,x-a,y-a,2*a,2*a,-45,300);g.DrawLines(pen,new[]{new PointF(x+a,y-a),new PointF(x+a,y),new PointF(x,y)});}
 }
}
