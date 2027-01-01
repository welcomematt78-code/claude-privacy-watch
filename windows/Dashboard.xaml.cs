using System;
using System.IO;
using System.Diagnostics;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Shapes;
using System.Windows.Threading;
using Forms=System.Windows.Forms;
using Path=System.IO.Path;
namespace PrivacyWatch;
public partial class Dashboard:Window {
    const string Ink="#142943",Gray="#526682",Blue="#1753CC",Purple="#6948B6",Teal="#00766A",Gold="#A24A05";
    static readonly string[] Tabs={"Overview","Findings","Scan history","Field guide","Settings"};
    static readonly string[] Icons={"\uE80F","\uE9D9","\uE81C","\uE82D","\uE713"};
    static readonly string[] Checks={"Sift DNS","Glistening Summit","Fingerprinting"};
    static readonly string[] Accents={Teal,Purple,Blue};
    readonly Forms.NotifyIcon tray=new();
    readonly DispatcherTimer clock=new(){Interval=TimeSpan.FromSeconds(1)};
    readonly Scanner scanner=new();
    readonly Evidence archive=new(Path.Combine(Desktop.Data,"Evidence"));
    string? imported;
    State state=new();
    Result? result;
    Scan S=>result?.Row??new Scan();
    int tab,focus,filter,period=7;
    DateTime due=DateTime.Now;
    bool paused,busy,quitting;
    CancellationTokenSource? cancel;
    DateTime? selected;
    string error="",notice="";
    static SolidColorBrush B(string hex)=>new((Color)ColorConverter.ConvertFromString(hex));
    static TextBlock T(string label,double size=14,string color=Ink,bool bold=false)=>new(){
        Text=label,FontSize=size,Foreground=B(color),FontWeight=bold?FontWeights.SemiBold:FontWeights.Normal,
        TextWrapping=TextWrapping.Wrap,VerticalAlignment=VerticalAlignment.Center};
    static StackPanel Stack(params UIElement[] elements){
        var box=new StackPanel();foreach(var e in elements)box.Children.Add(e);return box;
    }
    static DockPanel Row(UIElement left,UIElement right){
        var panel=new DockPanel();DockPanel.SetDock(right,Dock.Right);panel.Children.Add(right);panel.Children.Add(left);return panel;
    }
    static Border PanelOf(UIElement child)=>new(){Child=child,Background=Brushes.White,BorderBrush=B("#DBE3F0"),BorderThickness=new Thickness(1),CornerRadius=new CornerRadius(10),Padding=new Thickness(18),Margin=new Thickness(0,0,0,14)};
    static Button Btn(object content,Action action){
        var b=new Button{Content=content,HorizontalContentAlignment=HorizontalAlignment.Center};
        b.Click+=(_,_)=>{try{action();}catch(Exception ex){MessageBox.Show(ex.Message,"Privacy Watch");}};return b;
    }
    static TextBlock IconText(string glyph,string color)=>new(){Text=glyph,FontSize=17,FontFamily=new FontFamily("Segoe Fluent Icons, Segoe MDL2 Assets"),Foreground=B(color),Width=32,VerticalAlignment=VerticalAlignment.Center};
    static UIElement Pair(string name,string val){
        var r=Row(T(name,14,Gray),T(val,14,Ink,true));r.Margin=new Thickness(0,10,0,4);return r;
    }
    static UIElement Note(string name,string text){
        var body=T(text,14,Gray);body.Margin=new Thickness(0,8,0,0);body.LineHeight=22;
        return PanelOf(Stack(T(name,17,Ink,true),body));
    }
    void Add(UIElement item)=>ContentArea.Children.Add(item);
    public Dashboard(){
        InitializeComponent();
        Width=Math.Min(Width,SystemParameters.WorkArea.Width);Height=Math.Min(Height,SystemParameters.WorkArea.Height);
        using var icon=System.Drawing.Icon.ExtractAssociatedIcon(Environment.ProcessPath!);
        if(icon!=null){Icon=System.Windows.Interop.Imaging.CreateBitmapSourceFromHIcon(icon.Handle,Int32Rect.Empty,BitmapSizeOptions());Mark.Source=Icon;tray.Icon=(System.Drawing.Icon)icon.Clone();}
        if(Environment.GetCommandLineArgs().Contains("--smoke-test"))return;
        state=Desktop.Load();
        var menu=new Forms.ContextMenuStrip();
        void Item(string text,Action a)=>menu.Items.Add(text,null,(_,_)=>Dispatcher.Invoke(a));
        Item("Open Privacy Watch",Reveal);Item("Scan now",()=>{if(paused)Toggle();else Start();});
        Item("Pause / resume",Toggle);Item("Exit",()=>{quitting=true;Close();});
        tray.ContextMenuStrip=menu;tray.Text="Claude Privacy Watch";tray.Visible=true;
        tray.DoubleClick+=(_,_)=>Dispatcher.Invoke(Reveal);
        tray.BalloonTipClicked+=(_,_)=>Dispatcher.Invoke(()=>{Reveal();Go(2);});
        Closing+=(_,e)=>{if(!quitting){e.Cancel=true;Hide();}else{cancel?.Cancel();clock.Stop();tray.Dispose();}};
        Refresh.Click+=(_,_)=>{if(paused)Toggle();else Start();};PauseButton.Click+=(_,_)=>Toggle();
        PreviewKeyDown+=(_,e)=>{
            if(Keyboard.Modifiers!=ModifierKeys.Control)return;
            if(e.Key==Key.R){if(paused)Toggle();else Start();e.Handled=true;}
            if(e.Key>=Key.D1&&e.Key<=Key.D5){Go(e.Key-Key.D1);e.Handled=true;}
        };
        clock.Tick+=(_,_)=>{if(!paused&&!busy&&DateTime.Now>=due)Start();UpdateStatus();};
        Loaded+=(_,_)=>{if(Environment.GetCommandLineArgs().Contains("--tray"))Hide();Go(0);clock.Start();Start();};
    }
    static System.Windows.Media.Imaging.BitmapSizeOptions BitmapSizeOptions()=>System.Windows.Media.Imaging.BitmapSizeOptions.FromEmptyOptions();
    public void SmokeTest(){
        result=new Result();result.Row.Available=true;result.Row.DNS="Block verified";result.Row.Patterns=1;state.Record(result);
        for(int i=0;i<5;i++){Go(i);Measure(new Size(1100,760));Arrange(new Rect(0,0,1100,760));UpdateLayout();}
        foreach(var i in new[]{1,2}){focus=i;Go(1);}
        filter=2;Go(2);paused=true;Go(0);
    }
    void Reveal(){Show();WindowState=WindowState.Normal;Activate();}
    void Toggle(){paused=!paused;if(paused)cancel?.Cancel();else Start();Render();}
    void UpdateStatus(){
        Mode.Text=paused?"Paused":busy?"Scanning":error.Length>0?"Check scan":"Monitoring";
        Counter.Text=paused?"Checks are paused":busy?"Checking this PC…":$"Next scan in {Math.Max(0,(int)Math.Ceiling((due-DateTime.Now).TotalSeconds))}s";
        PauseButton.Content=paused?"Resume scans":"Pause scans";
        Refresh.IsEnabled=!busy;Refresh.Content=paused?"Resume":busy?"Scanning…":"Scan now";
        Last.Text=result==null?"Waiting for scan":"Last scan   "+S.At.ToString("T");
        Warning.Text=error.Length>0?error:notice;Warning.Visibility=Warning.Text==""?Visibility.Collapsed:Visibility.Visible;
        tray.Text="Privacy Watch  •  "+Mode.Text;
    }
    async void Start(){
        if(paused||busy)return;
        busy=true;UpdateStatus();cancel=new CancellationTokenSource(TimeSpan.FromMinutes(3));
        var token=cancel.Token;
        try{
            var next=await Task.Run(()=>{
                var p=Desktop.Package();return scanner.Run(p.path,p.version,Desktop.Profile(),token);
            },token);
            next.Row.DNS=await Desktop.CheckDns();
            token.ThrowIfCancellationRequested();
            result=next;error="";
            if(imported==null)archive.Setup(state.History);
            var alert=state.Record(next);
            archive.Append(next.Row);
            if(imported!=next.Row.Version){
                archive.Import(Desktop.Profile());
                imported=next.Row.Version;
            }
            if(alert.Length>0){
                notice=alert+"  •  Review findings in Scan history.";
                tray.ShowBalloonTip(10000,"Privacy Watch  •  Review findings",alert,Forms.ToolTipIcon.Warning);
            }
            Desktop.Save(state);
        }catch(OperationCanceledException){if(!paused)error="Scan interrupted. Retrying shortly.";}
        catch(Exception ex){error="Check scan or local storage. "+ex.Message;}
        finally{busy=false;cancel.Dispose();cancel=null;due=DateTime.Now.AddMinutes(1);if(!quitting)Render();}
    }
    void Go(int i){tab=i;Scroller.ScrollToTop();Render();}
    void Render(){
        UpdateStatus();TitleText.Text=Tabs[tab];Navigation.Children.Clear();ContentArea.Children.Clear();
        for(int i=0;i<Tabs.Length;i++){
            int ix=i;bool on=tab==i;
            var label=new StackPanel{Orientation=Orientation.Horizontal};
            label.Children.Add(IconText(Icons[i],on?"#8FCAFF":"#C3CFE5"));label.Children.Add(T(Tabs[i],14,on?"#FFFFFF":"#D8E3F6",on));
            var b=Btn(label,()=>Go(ix));b.Background=on?B("#213F6E"):Brushes.Transparent;b.BorderBrush=on?B("#31558B"):Brushes.Transparent;
            b.HorizontalContentAlignment=HorizontalAlignment.Stretch;b.Padding=new Thickness(13,12,7,12);b.Margin=new Thickness(0,2,0,2);
            b.ToolTip="Ctrl+"+(i+1);System.Windows.Automation.AutomationProperties.SetName(b,Tabs[i]);Navigation.Children.Add(b);
        }
        if(tab==0)Overview();else if(tab==1)Findings();else if(tab==2)History();else if(tab==3)Guide();else Settings();
    }
    string Value(int i)=>result==null?"Waiting":i==0?S.DNS:i==1?S.Summit:S.Fingerprint;
    string Headline()=>paused?"Monitoring paused":error!=""?"Scan needs attention":result==null?"Checking this PC…":S.Finch==true||S.Installed||S.Probe?"Review installed code":!S.Available?"App check unavailable":S.New>0?"New cached matches":S.DNS!="Block verified"?"Review Sift DNS":S.Missing>0?"Partial scan":"No installed matches";
    void Overview(){
        var s=S;
        var text=paused?"Resume scans to check for changes.":error!=""?"See the message above.":result==null?"Reading local Claude files.":s.Finch==true||s.Installed||s.Probe?"A code match warrants review. Execution is unconfirmed.":!s.Available?"Open Claude Desktop, then scan again.":s.New>0?$"{s.New} new cached scripts match monitored indicators.":s.DNS!="Block verified"?"Check the optional host rule in Settings.":s.Missing>0?"Some local folders were unavailable.":s.Code+s.Patterns+s.Schedules>0?"Only local cache or storage traces were found.":"No known indicators in the files checked.";
        var title=T(Headline(),29,"#FFFFFF",true);title.Margin=new Thickness(0,7,0,5);
        var art=new Canvas{Width=280,Height=145,ClipToBounds=true};
        for(int j=0;j<22;j++){
            var curve=new Polyline{Stroke=B("#65CFFF"),Opacity=.28+.02*j,StrokeThickness=1.1};
            for(int x=0;x<=280;x+=4)curve.Points.Add(new Point(x,102+j*3.8-(88-j*1.6)*Math.Exp(-Math.Pow((x-162-j*2)/71.0,2))+10*Math.Sin(x*.029+j*.12)));
            art.Children.Add(curve);
        }
        foreach(double d in new[]{46,28,11}){
            var dot=new Ellipse{Width=d,Height=d,Fill=B("#88EDFF"),Opacity=d==11?1:.17};Canvas.SetLeft(dot,163-d/2);Canvas.SetTop(dot,14-d/2);art.Children.Add(dot);
        }
        var lead=Stack(T("CLAUDE DESKTOP    /    "+s.Version,12,"#A3DAFF",true),title,T(text,14,"#DFEBFF"));
        lead.VerticalAlignment=VerticalAlignment.Center;lead.Margin=new Thickness(23,14,0,14);
        var hero=new Border{Background=new LinearGradientBrush(B("#102955").Color,B("#134EB7").Color,10),CornerRadius=new CornerRadius(11),Child=Row(lead,art),Margin=new Thickness(0,0,0,14)};
        Add(hero);
        var tiles=new UniformGrid{Columns=3,Margin=new Thickness(-5,0,-5,14)};
        for(int i=0;i<3;i++){
            int ix=i;var name=Row(T(Checks[i],14,Ink,true),T("›",19,Gray));
            var value=T(Value(i),20,Value(i) is "Detected" or "Installed match" or "Unavailable" or "Rule conflict" or "Check DNS"?Gold:Accents[i],true);
            value.Margin=new Thickness(0,8,0,6);
            var label=result==null?"Awaiting scan":i==0?$"{s.Pixels} cached pixel responses":i==1?$"{s.Code} cached code files":$"Cached matches: {s.Patterns}";
            var b=Btn(Stack(name,value,T(label,13,Gray)),()=>{focus=ix;Go(1);});
            b.Padding=new Thickness(14,12,14,15);b.Margin=new Thickness(5,0,5,0);b.HorizontalContentAlignment=HorizontalAlignment.Stretch;
            System.Windows.Automation.AutomationProperties.SetName(b,Checks[i]+", "+Value(i));tiles.Children.Add(b);
        }
        Add(tiles);
        if(result==null)return;
        var coverage=PanelOf(Stack(T("Scan coverage",17,Ink,true),T(s.Files.ToString("N0"),29,Ink,true),T("files reviewed",13,Gray),Pair("Skipped",s.Skipped.ToString()),Pair("Folders",$"{3-s.Missing} of 3"),Btn("About coverage",()=>Go(3))));
        coverage.Width=194;coverage.Margin=new Thickness(14,0,0,14);
        var picker=new ComboBox{ItemsSource=new[]{"7 days","14 days"},SelectedIndex=period==7?0:1,MinWidth=92,Padding=new Thickness(7,4,7,4)};
        picker.SelectionChanged+=(_,_)=>{period=picker.SelectedIndex==0?7:14;Render();};
        var chart=new UniformGrid{Columns=period,Margin=new Thickness(0,12,0,9)};
        var days=Enumerable.Range(1-period,period).Select(i=>DateTime.Today.AddDays(i)).ToList();
        var nums=days.Select(d=>(day:d,a:result.Pixels.Count(x=>x.Date==d),b:result.Code.Count(x=>x.Date==d))).ToList();
        var peak=Math.Max(1,nums.Max(v=>Math.Max(v.a,v.b)));
        foreach(var v in nums){
            var bars=new StackPanel{Orientation=Orientation.Horizontal,Height=83,HorizontalAlignment=HorizontalAlignment.Center};
            foreach(var (n,c) in new[]{(v.a,Teal),(v.b,Purple)})bars.Children.Add(new Rectangle{Fill=B(n==0?"#DAE4F4":c),Width=period==7?9:5,Margin=new Thickness(1),RadiusX=2,RadiusY=2,Height=Math.Max(3,78.0*n/peak),VerticalAlignment=VerticalAlignment.Bottom});
            var date=T(v.day.ToString("dd"),11,Gray);date.HorizontalAlignment=HorizontalAlignment.Center;
            var cell=Stack(bars,date);cell.Background=Brushes.Transparent;cell.ToolTip=$"{v.day:d}   •   Sift pixels {v.a}   •   Summit files {v.b}";
            System.Windows.Automation.AutomationProperties.SetName(cell,cell.ToolTip.ToString());chart.Children.Add(cell);
        }
        var legend=new StackPanel{Orientation=Orientation.Horizontal};legend.Children.Add(T("●  Sift pixels      ",12,Teal));legend.Children.Add(T("●  Summit code",12,Purple));
        Add(Row(PanelOf(Stack(Row(T("Cache activity",17,Ink,true),picker),legend,chart,T($"File changes   •   {days.First():MMM d} – {days.Last():MMM d}",12,Gray))),coverage));
        var today=state.History.Where(x=>x.At.Date==DateTime.Today).ToList();
        Add(PanelOf(Row(Stack(T("Today’s scan history",15,Ink,true),T($"Saved scans: {today.Count}    •    New scripts: {today.Sum(x=>x.New)}",13,Gray)),Btn("View history",()=>{filter=0;Go(2);}))));
    }
    void Choices(string[] names,int chosen,Action<int> change){
        var bar=new WrapPanel{Margin=new Thickness(0,0,0,12)};
        for(int i=0;i<names.Length;i++){
            int ix=i;var b=Btn(names[i],()=>change(ix));b.Margin=new Thickness(0,0,7,4);
            if(i==chosen){b.Background=B(Blue);b.Foreground=Brushes.White;}bar.Children.Add(b);
        }
        Add(bar);
    }
    void Findings(){
        Choices(Checks,focus,i=>{focus=i;Render();});
        var s=S;
        string Date(DateTime? date)=>date?.ToString("g")??"None found";
        var box=Stack(Row(T(Checks[focus],19,Ink,true),T(Value(focus),16,Accents[focus],true)));
        if(result!=null){
            var rows=focus switch{
                0=>new[]{("Host",Rule.Domain),("System resolver",s.DNS),("Cached pixel responses",s.Pixels+""),("Last pixel change",Date(s.LastPixel)),("Scripts or loaders",s.Scripts+""),("Last script change",Date(s.LastScript))},
                1=>new[]{("Claude version",s.Version),("Installed markers",!s.Available?"Unknown":s.Installed?"Detected":"None found"),("Cached code files",s.Code+""),("Reporting markers",s.Reports+""),("Schedule traces",s.Schedules+""),("Last file change",Date(s.LastCode))},
                _=>new[]{("Claude version",s.Version),("Installed pattern",!s.Available?"Unknown":s.Probe?"Detected":"None found"),("Cached matches",s.Patterns+""),("New scripts across checks",s.New+""),("Last new script match",Date(state.History.FirstOrDefault(x=>x.New>0)?.At))}
            };
            foreach(var (k,v) in rows)box.Children.Add(Pair(k,v));
        }
        Add(PanelOf(box));
        Add(Note("How to read this result",new[]{"Verified means the tagged rule was found and Windows resolved the host only to both expected sink addresses. Cached pixels may predate the rule. Other resolvers may still connect.","Historical means known traces remain in storage or cache and the installed archives lack the known names. File timestamps do not show when code ran.","Nearby graphics, audio, device and reporting calls can indicate fingerprinting. Legitimate rendering and compatibility checks can also match. A file does not prove transmission."}[focus]));
        Add(Btn(focus==0?"Open settings":"Review scans",()=>Go(focus==0?4:2)));
    }
    void History(){
        Add(PanelOf(Row(Stack(T("Umber Finch   •   "+S.FinchStatus,15,Ink,true),
            T("Archived locally until cleared. A match cannot confirm execution.",13,Gray)),
            Btn("Export redacted CSV…",()=>{
                var save=new Microsoft.Win32.SaveFileDialog{Filter="CSV files|*.csv",FileName="Privacy-Watch.csv"};
                if(save.ShowDialog(this)==true){archive.Export(save.FileName);notice="Redacted CSV saved";UpdateStatus();}
            }))));
        Add(Note("Claude updates from local logs",archive.Events.Length==0?"No supported entries found. Scan versions are included in the export.":
            string.Join("\n",archive.Events.Reverse().Take(4).Select(x=>x.Replace("[info] [updater] Previous update install succeeded ","")))));
        Choices(new[]{"All scans","For review","New scripts"},filter,i=>{filter=i;selected=null;Render();});
        var rows=state.History.Where(x=>filter==0||(filter==1?x.Review:x.New>0)).ToList();
        var label=T("");label.LineHeight=22;
        var table=new DataGrid{AutoGenerateColumns=false,IsReadOnly=true,CanUserAddRows=false,CanUserReorderColumns=false,SelectionMode=DataGridSelectionMode.Single,HeadersVisibility=DataGridHeadersVisibility.Column,RowHeight=34,ColumnHeaderHeight=36,Background=Brushes.White,GridLinesVisibility=DataGridGridLinesVisibility.Horizontal,HorizontalGridLinesBrush=B("#DFE6F0"),BorderBrush=B("#DCE5F2"),Height=310,ItemsSource=rows};
        foreach(var (title,field,width) in new[]{("Scan time","At",1.6),("Sift DNS","DNS",1.2),("Summit","Summit",1.1),("Fingerprinting","Fingerprint",1.25),("New","New",.5)})
            table.Columns.Add(new DataGridTextColumn{Header=title,Binding=new System.Windows.Data.Binding(field){StringFormat=field=="At"?"{0:G}":null},Width=new DataGridLength(width,DataGridLengthUnitType.Star)});
        table.SelectionChanged+=(_,_)=>{if(table.SelectedItem is Scan s){selected=s.At;label.Text=s.Summary;}};
        if(rows.Count>0){
            table.SelectedItem=rows.FirstOrDefault(x=>x.At==selected)??rows[0];label.Text=((Scan)table.SelectedItem).Summary;
            Add(table);var copy=Btn("Copy summary",()=>Clipboard.SetText(label.Text));copy.VerticalAlignment=VerticalAlignment.Center;
            Add(PanelOf(Row(label,copy)));
        }else Add(Note("No matching scans","Choose another filter or wait for the next scan."));
        Add(Row(T($"{rows.Count:N0} scans   •   Latest 1,440 shown",13,Gray),Btn("Clear history…",()=>{
            if(MessageBox.Show("Remove all recent scans and archived summaries? Claude logs remain and may be imported again. Notification baselines and DNS rules will remain.","Clear history",MessageBoxButton.YesNo,MessageBoxImage.Warning,MessageBoxResult.No)==MessageBoxResult.Yes){
                archive.Clear();state.History.Clear();Desktop.Save(state);notice="";Render();
            }
        })));
    }
    void Guide(){
        Add(Note("Monitoring on this PC","Privacy Watch scans about once per minute while awake. Closing the window keeps the blue shield in the notification area. Double-click to reopen it or right-click to exit. Use Ctrl+R to scan and Ctrl+1 through Ctrl+5 to switch pages."));
        Add(Note("What triggers an alert","The first cache check establishes a baseline. Later checks group new matching scripts into one Windows notification. A new installed match alerts once per affected Claude version and resets after a clear package check. Windows notification settings and Do not disturb can suppress popups."));
        Add(Note("Coverage","The app checks Claude Desktop’s app.asar and ion-dist.asar plus a local HTTP cache, shared dictionary and storage. Launch Claude if the package is unavailable. Files over 8 MiB, unreadable or unsupported cache records, and noncached code can be missed. Chart dates are file modifications."));
        Add(Note("Interpreting evidence","A known name or a cluster of rendering and device probes is a reason to investigate. Neither proves a script ran. For review includes installed findings, new scripts, missing folders and incomplete app or DNS checks."));
        Add(Note("Local data","Only summary records and matching script checksums are saved in your Windows profile. No cached script contents, chats or account identifiers are saved. This independent project is unaffiliated with Anthropic and Sift."));
    }
    void Settings(){
        var toggle=new CheckBox{Content="Start in the notification area when I sign in",IsChecked=Desktop.Startup,Margin=new Thickness(0,15,0,8)};
        toggle.Click+=(_,_)=>{try{Desktop.SetStartup(toggle.IsChecked==true);}catch(Exception e){MessageBox.Show(e.Message);toggle.IsChecked=Desktop.Startup;}};
        Add(PanelOf(Stack(T("Windows startup",18,Ink,true),toggle)));
        Add(PanelOf(Row(T("Desktop notifications",16,Ink,true),Btn("Notification settings",()=>Process.Start(new ProcessStartInfo("ms-settings:notifications"){UseShellExecute=true})))));
        Add(Note("Optional Sift host rule","This computer-wide change can interfere with sign-in. Only the tagged entries for s-cdn.anthropic.com are managed. Changes require administrator approval. No network settings change during installation or scanning."));
        var add=S.DNS=="No rule";
        var rule=Btn(add?"Enable Sift block":"Remove Sift block",async ()=>{
            try{await Desktop.ToggleRule(add);if(!paused)Start();}catch(Exception ex){MessageBox.Show(ex.Message);}
        });
        rule.IsEnabled=!paused&&!busy&&S.DNS is "No rule" or "Block verified" or "Rule installed" or "Check DNS";
        Add(PanelOf(Row(T("Sift DNS    •    "+S.DNS,15,Ink,true),rule)));
        Add(Note("Claude Privacy Watch   /   1.6.0   •   Build 160","Windows x64 preview. To remove the app, disable startup and undo any optional block first. Exit from the notification area and follow the removal steps in the included guide."));
    }
}
