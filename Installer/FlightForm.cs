using System;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Reflection;
using System.Windows.Forms;

[assembly: AssemblyTitle("航班存档 · 房主安装器")]
[assembly: AssemblyDescription("ALL PASSENGERS BUCKLE UP Demo 本地存档模组安装与卸载")]
[assembly: AssemblyProduct("航班存档")]
[assembly: AssemblyVersion("1.3.0.0")]
[assembly: AssemblyFileVersion("1.3.0.0")]

namespace FlightDeskSetup {
internal sealed class FlightForm : Form {
    static readonly Color Ink=Color.FromArgb(20,35,70), Coral=Color.FromArgb(255,112,78),
        Hint=Color.FromArgb(77,94,126), Paper=Color.FromArgb(245,247,251), Success=Color.FromArgb(13,105,83);
    readonly Label title, description, location, tag;
    readonly Button action, other;
    readonly ToolTip pathTip=new ToolTip();
    string folder;
    ModPackage package;
    Action primary, secondary;
    bool busy;
    internal FlightForm() {
        SuspendLayout();
        AutoScaleMode=AutoScaleMode.None;
        Text="航班存档  ·  房主安装器";
        BackColor=Color.White;
        ShowIcon=false;
        StartPosition=FormStartPosition.CenterScreen;
        FormBorderStyle=FormBorderStyle.FixedSingle;
        MaximizeBox=false;
        ClientSize=new Size(584,394);
        Font=new Font("Microsoft YaHei UI",10F);
        var top=new Panel {BackColor=Ink,Bounds=new Rectangle(0,0,584,92)};
        Controls.Add(top);
        top.Paint+=delegate(object sender,PaintEventArgs e) {
            var g=e.Graphics; g.SmoothingMode=SmoothingMode.AntiAlias;
            using(var c=new SolidBrush(Coral))
            using(var n=new SolidBrush(Ink)) {
                g.FillPolygon(c,new[]{new Point(31,26),new Point(65,26),new Point(73,34),new Point(73,67),new Point(31,67)});
                g.FillRectangle(n,40,26,21,14); g.FillRectangle(c,54,28,4,9);
                g.FillRectangle(n,38,48,28,19);
                g.FillRectangle(c,43,52,18,3);g.FillRectangle(c,43,59,18,3);
            }
        };
        AddText(top,"航班存档",91,12,250,43,19,true,Color.White);
        AddText(top,"ALL PASSENGERS BUCKLE UP Demo",94,51,355,24,9,false,Color.FromArgb(186,205,235));
        tag=AddText(top,"房主版   1.3.0",415,29,137,34,10,true,Color.White);
        tag.TextAlign=ContentAlignment.MiddleCenter;
        tag.BackColor=Color.FromArgb(45,64,104);
        title=AddText(this,"正在查找 Steam 游戏…",28,110,530,39,15,true,Ink);
        description=AddText(this,"",30,154,526,66,10.7F,false,Hint);
        description.TextAlign=ContentAlignment.TopLeft;
        location=AddText(this,"",30,228,524,44,9.5F,false,Hint);
        location.AutoEllipsis=true; location.Padding=new Padding(12,0,12,0); location.BackColor=Paper;
        other=MakeButton(30,296,168,47,Color.FromArgb(233,239,249));
        action=MakeButton(336,296,218,47,Coral);
        action.Font=new Font(Font.FontFamily,11,FontStyle.Bold);
        other.Click+=delegate{Run(secondary);};
        action.Click+=delegate{Run(primary);};
        AddText(this,"仅在本机安装模组，保留现有存档。加入朋友的房间无需安装。",29,354,527,26,9,false,Hint);
        AcceptButton=action;
        ResumeLayout(false);
        Shown+=delegate{ BeginInvoke(new Action(delegate{Run(Detect);})); };
    }
    static Label AddText(Control parent,string value,int x,int y,int w,int h,float size,bool bold,Color color) {
        var l=new Label{ Text=value,AutoSize=false,UseMnemonic=false,ForeColor=color,
            BackColor=Color.Transparent,TextAlign=ContentAlignment.MiddleLeft,
            Bounds=new Rectangle(x,y,w,h),Font=new Font("Microsoft YaHei UI",size,bold?FontStyle.Bold:FontStyle.Regular)};
        parent.Controls.Add(l);
        return l;
    }
    Button MakeButton(int x,int y,int w,int h,Color c) {
        var b=new Button{Bounds=new Rectangle(x,y,w,h),BackColor=c,ForeColor=Ink,
            FlatStyle=FlatStyle.Flat,UseVisualStyleBackColor=false,Cursor=Cursors.Hand,Enabled=false};
        b.FlatAppearance.BorderSize=0;Controls.Add(b); return b;
    }
    void SetScreen(string head,string text,string path,string first,Action go,string second,Action alt,bool okay) {
        title.Text=head;title.ForeColor=okay?Success:Ink;
        description.Text=text;location.Text=path;pathTip.SetToolTip(location,path);
        action.Text=first;other.Text=second;primary=go;secondary=alt;
        other.Visible=alt!=null;
    }
    void Problem(string reason) {
        SetScreen("暂时无法继续",reason,folder??SteamGame.Name,"重新检测",Detect,"手动选择游戏",Choose,false);
    }
    internal void Run(Action next) {
        if(next==null || busy) return;
        busy=true; other.Enabled=action.Enabled=false; UseWaitCursor=true;
        try { next(); }
        catch(UserError err) { Problem(err.Message); }
        catch(InvalidDataException) { Problem("安装包不完整。请让朋友重新发送原来的 ZIP 压缩包。"); }
        catch(UnauthorizedAccessException) { Problem("当前账号没有写入游戏文件夹的权限。请把提示发给朋友帮忙检查。"); }
        catch(IOException) { Problem("无法读写游戏文件，请确认游戏已退出、磁盘有剩余空间，再重新检测。"); }
        catch(Exception) { Problem("请确认安装包已全部解压，游戏安装完整。仍然失败时，请将窗口截图发给朋友。"); }
        finally {
            if(!IsDisposed) {UseWaitCursor=false; action.Enabled=primary!=null; other.Enabled=secondary!=null;}
            busy=false;
        }
    }
    internal void Detect() {
        if(!SteamGame.HasGame(folder)) folder=SteamGame.Locate();
        InspectFolder(folder);
    }
    internal void InspectFolder(string dir) {
        folder=dir;
        if(folder==null) {
            SetScreen("没有找到游戏","先在 Steam 安装这款试玩版。已经安装的话，点「手动选择游戏」，选中游戏文件夹里的 TrashJet.exe。",SteamGame.Name,"手动选择游戏",Choose,"重新检测",Detect,false);
            return;
        }
        package=new ModPackage(dir);
        var state=package.Inspect();
        if(state==State.InstalledFresh || state==State.InstalledShared || state==State.Existing) {
            Done(false,state!=State.Existing); return;
        }
        string msg=state==State.Fresh ? "会一起安装存档模组和所需的 UE4SS 4.0 组件。" : "会使用已有的 UE4SS 组件，保留其他模组。";
        SetScreen("已找到游戏",msg+"\r\n确认下方是你的游戏目录，然后点「安装航班存档」。",folder,"安装航班存档",Install,"手动选择游戏",Choose,false);
    }
    void Choose() {
        using(var d=new OpenFileDialog()) {
            d.Title="选择游戏文件夹里的 TrashJet.exe";
            d.Filter="游戏程序|TrashJet.exe;TrashJet-Win64-Shipping.exe";
            d.CheckFileExists=true;d.RestoreDirectory=true;
            if(d.ShowDialog(this)!=DialogResult.OK) return;
            string root=SteamGame.FromFile(d.FileName);
            if(root==null) throw new UserError("这里没有找到游戏。请在 Steam 里打开「管理 → 浏览本地文件」，选里面的 TrashJet.exe。");
            InspectFolder(root);
        }
    }
    internal void Install() {
        var result=package.Install();
        Done(result!=State.Existing,result!=State.Existing);
    }
    void Done(bool justInstalled,bool owned) {
        Action remove=owned ? new Action(Uninstall) : null;
        SetScreen(justInstalled?"安装完成，可以开始游戏了":"已安装，无需重复操作",
            "从 Steam 启动游戏，在主菜单左侧找「航班存档」。\r\n游戏中按 Esc，点「设置」，再点底部的「航班存档」。",
            folder,"完成",Close,"卸载模组",remove,true);
    }
    void Uninstall() {
        if(MessageBox.Show(this,"要卸载本安装包装入的航班存档模组吗？\r\n已保存的航班进度会保留。","卸载确认",MessageBoxButtons.YesNo,MessageBoxIcon.Question,MessageBoxDefaultButton.Button2)!=DialogResult.Yes) return;
        package.Uninstall();
        SetScreen("已卸载，存档已保留","现在可以从 Steam 启动游戏。以后需要继续使用时，重新打开这个安装器即可。",folder,"完成",Close,"重新检测",Detect,true);
    }
    [STAThread]
    static void Main() {
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        Application.Run(new FlightForm());
    }
}
}
