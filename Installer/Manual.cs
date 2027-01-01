// Typeset a Chinese quick-start sheet and three phone-friendly pages.
// The UI figures are unmodified game captures and a WinForms preview from InstallTests.
// The annotations live in the document renderer. Sources are opened read-only.
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.IO;
using System.Collections.Generic;

internal sealed class Manual : IDisposable {
    const int W=1200, H1=2250, H2=2100, H3=2460;
    static readonly int[] Height={H1,H2,H3};
    static readonly string[] Parts={"1-安装到电脑","2-第一次保存","3-下次继续玩"};
    static readonly Color Navy=Hex(0x102143), Blue=Hex(0x203B6B), Muted=Hex(0x455976),
        Coral=Hex(0xFF7454), Gold=Hex(0xFFDC50), Paper=Hex(0xF6F8FC), Ink=Hex(0x12274C),
        Mist=Hex(0xCDDAED), Sea=Hex(0x006B59), White=Color.White;
    static Color Hex(int code) {return Color.FromArgb(255,(code>>16)&255,(code>>8)&255,code&255);}
    readonly string root, art, output;
    readonly Dictionary<string,Image> pictures=new Dictionary<string,Image>();
    Graphics g;
    int part;
    Manual(string project) {
        root=Path.GetFullPath(project);
        art=Path.Combine(root,@"Installer\Art");
        output=Path.Combine(root,@".share-qa\manual");
        Directory.CreateDirectory(output);
    }
    public void Dispose() {foreach(Image im in pictures.Values) im.Dispose();}
    Image Picture(string file) {
        Image im;
        if(!pictures.TryGetValue(file,out im)) {
            var path=Path.Combine(art,file+".png");
            if(!File.Exists(path)) path=Path.Combine(root,"截图",file+".png");
            im=Image.FromFile(path);
            pictures.Add(file,im);
        }
        return im;
    }
    static GraphicsPath Round(RectangleF a,float r) {
        float d=Math.Min(r*2,Math.Min(a.Width,a.Height));
        var p=new GraphicsPath();
        if(d<=0){p.AddRectangle(a);return p;}
        p.AddArc(a.Left,a.Top,d,d,180,90);
        p.AddArc(a.Right-d,a.Top,d,d,270,90);
        p.AddArc(a.Right-d,a.Bottom-d,d,d,0,90);
        p.AddArc(a.Left,a.Bottom-d,d,d,90,90);
        p.CloseFigure();
        return p;
    }
    void Box(float x,float y,float w,float h,float r,Color color) {
        using(var p=Round(new RectangleF(x,y,w,h),r))
        using(var b=new SolidBrush(color)) g.FillPath(b,p);
    }
    void Edge(RectangleF bounds,float radius,Color color,float width) {
        using(var p=Round(bounds,radius))
        using(var pen=new Pen(color,width)) g.DrawPath(pen,p);
    }
    void Dot(float x,float y,float r,Color color) {
        using(var b=new SolidBrush(color)) g.FillEllipse(b,x-r,y-r,2*r,2*r);
    }
    void Line(float x1,float y1,float x2,float y2,Color color,float w) {
        using(var p=new Pen(color,w)){p.StartCap=p.EndCap=LineCap.Round;g.DrawLine(p,x1,y1,x2,y2);}
    }
    // Single-line type always measures before drawing. Supply an explicit max width.
    void T(string text,float x,float yc,float size,Color color,float max,bool bold=true,int center=0,string face="Microsoft YaHei UI") {
        using(var font=new Font(face,size,bold?FontStyle.Bold:FontStyle.Regular,GraphicsUnit.Pixel))
        using(var fmt=(StringFormat)StringFormat.GenericTypographic.Clone())
        using(var brush=new SolidBrush(color)) {
            fmt.LineAlignment=StringAlignment.Center;
            fmt.Alignment=center==1?StringAlignment.Center:(center==2?StringAlignment.Far:StringAlignment.Near);
            fmt.FormatFlags|=StringFormatFlags.NoWrap|StringFormatFlags.NoClip;
            float width=g.MeasureString(text,font,5000,fmt).Width;
            if(width>max+.8f) throw new InvalidOperationException("Page "+part+" text "+text+" needs "+width.ToString("F1")+" px, only "+max);
            g.DrawString(text,font,brush,new PointF(x,yc),fmt);
        }
    }
    void Tag(string text,float x,float y,float w,float h,Color bg,Color fg,float size) {
        Box(x,y,w,h,h*.5f,bg); T(text,x+w/2,y+h/2-1,size,fg,w-14,true,1);
    }
    void Number(int n,float x,float cy) {
        Dot(x,cy,29,Coral);
        T(n.ToString(),x,cy-1,35,Navy,50,true,1,"Segoe UI");
    }
    void Step(int n,float x,float cy,string text,float max=985,float sz=42) {
        Number(n,x+29,cy);
        T(text,x+79,cy-1,sz,Ink,max);
    }
    void Check(float x,float cy) {
        Dot(x,cy,24,Sea);
        Line(x-11,cy,x-3,cy+8,White,5);
        Line(x-3,cy+8,x+12,cy-9,White,5);
    }
    void Section(int i,string title,string hint) {
        Box(0,0,W,256,0,Navy);
        Box(0,0,W,8,0,Coral);
        Travel(905,0,280,243);
        T("航班存档   /   房主新手图解",64,54,29,Mist,630);
        T(title,60,132,71,White,850);
        T(hint,64,212,34,White,1075,false);
        Tag(i.ToString("00")+" / 03",961,43,175,64,Coral,Navy,31);
    }
    void Footer(int y,string caption,bool dark=false) {
        Box(0,y,W,Height[part-1]-y,0,dark?Navy:Hex(0xE8EEF8));
        T(caption,64,(y+Height[part-1])*.5f,30,dark?White:Blue,1080,true);
    }
    void Travel(float x,float y,float w,float h) {
        using(var p=new Pen(Hex(0x425B82),3)){
            p.DashPattern=new float[]{3,4};
            g.DrawBezier(p,x,y+h,x+w*.1f,y+h*.22f,x+w*.64f,y+h*1.2f,x+w,y-10);
        }
    }
    struct Figure {
        internal float x,y,z;
        internal RectangleF At(float u,float v,float w,float h) {
            return new RectangleF(x+u*z,y+v*z,w*z,h*z);
        }
    }
    // Named figures are embedded at their original aspect ratio. A viewport keeps
    // each relevant UI region large enough to read on a phone.
    Figure Fig(string file,float x,float y,float width,int sx,int sy,int sw,int sh,float r=22) {
        Image im=Picture(file);
        if(sx<0||sy<0||sx+sw>im.Width||sy+sh>im.Height) throw new ArgumentException(file);
        float scale=width/sw;
        var bounds=new RectangleF(x,y,width,sh*scale);
        Box(x,y+7,width,bounds.Height,r,Hex(0xDDE4F0));
        var gs=g.Save();
        using(var p=Round(bounds,r))g.SetClip(p,CombineMode.Intersect);
        g.DrawImage(im,Rectangle.Round(bounds),sx,sy,sw,sh,GraphicsUnit.Pixel);
        g.Restore(gs);
        Edge(bounds,r,Color.FromArgb(55,31,51,86),2);
        return new Figure{x=x-sx*scale,y=y-sy*scale,z=scale};
    }
    // High-contrast focus frame and optional folded pointer with a reading-order label.
    void Aim(Figure fig,int x,int y,int w,int h,string label="",int side=0,float margin=5) {
        var a=fig.At(x,y,w,h);
        a.Inflate(margin,margin);
        Edge(a,11,Navy,11);
        Edge(a,11,Gold,6);
        if(label=="")return;
        float length=label.Length*29+30, span=52;
        float mx=(a.Left+a.Right)/2,my=(a.Top+a.Bottom)/2;
        float lx=side<0?a.Left-25-length:side>0?a.Right+25:mx-length/2;
        float ly=side==0?a.Top-25-span:my-span/2;
        if(lx<8 || lx+length>1192)throw new InvalidOperationException("Pointer outside page "+label);
        var tip=side==0?new PointF(mx,a.Top-8):new PointF(side<0?a.Left-8:a.Right+8,my);
        var p1=side==0?new PointF(mx-14,ly+span-3):new PointF(side<0?lx+length-3:lx+3,my-14);
        var p2=side==0?new PointF(mx+14,ly+span-3):new PointF(side<0?lx+length-3:lx+3,my+14);
        using(var edge=new Pen(Navy,7)) {
            edge.LineJoin=LineJoin.Round;
            g.DrawPolygon(edge,new[]{tip,p1,p2});
        }
        Edge(new RectangleF(lx,ly,length,span),13,Navy,7);
        Box(lx,ly,length,span,13,Gold);
        using(var b=new SolidBrush(Gold))g.FillPolygon(b,new[]{tip,p1,p2});
        T(label,lx+length/2,ly+span/2-1,29,Navy,length-15,true,1);
    }
    static void Disk(Graphics gfx,float x,float y,float size) {
        var old=gfx.Save();
        gfx.TranslateTransform(x,y);
        gfx.ScaleTransform(size/64f,size/64f);
        using(var dark=new SolidBrush(Navy))
        using(var bright=new SolidBrush(Coral))
        using(var frame=Round(new RectangleF(1,1,62,62),13)) {
            gfx.FillPath(dark,frame);
            gfx.FillPolygon(bright,new[]{new Point(12,12),new Point(43,12),new Point(52,21),new Point(52,52),new Point(12,52)});
            gfx.FillRectangle(dark,20,12,19,14);
            gfx.FillRectangle(bright,32,14,4,9);
            gfx.FillRectangle(dark,19,33,26,19);
            gfx.FillRectangle(bright,23,37,18,3);
            gfx.FillRectangle(bright,23,44,18,3);
        }
        gfx.Restore(old);
    }
    void SaveIcon() {
        int[] sizes={16,24,32,48,64,128,256};
        using(var writer=new BinaryWriter(File.Create(Path.Combine(output,"FlightDesk.ico")))) {
            writer.Write((ushort)0);writer.Write((ushort)1);writer.Write((ushort)sizes.Length);
            int pos=6+sizes.Length*16;
            var files=new List<byte[]>();
            foreach(int n in sizes) {
                using(var bmp=new Bitmap(n,n,PixelFormat.Format32bppArgb))
                using(var buffer=new MemoryStream()) {
                    using(var ctx=Graphics.FromImage(bmp)) {
                        ctx.SmoothingMode=SmoothingMode.AntiAlias;
                        Disk(ctx,0,0,n);
                    }
                    bmp.Save(buffer,ImageFormat.Png);
                    byte[] data=buffer.ToArray();
                    files.Add(data);
                    writer.Write((byte)(n%256));writer.Write((byte)(n%256));
                    writer.Write((ushort)0);writer.Write((ushort)1);writer.Write((ushort)32);
                    writer.Write(data.Length);writer.Write(pos);pos+=data.Length;
                }
            }
            foreach(byte[] data in files)writer.Write(data);
        }
    }
    void Cover() {
        Box(0,0,W,340,0,Navy);
        Travel(566,7,580,302);
        T("ALL PASSENGERS BUCKLE UP Demo",63,59,29,Hex(0xCDDDF8),570,true,0,"Segoe UI");
        T("航班存档",56,159,109,White,558);
        Tag("房主新手图解",64,252,300,62,Coral,Navy,35);
        T("1.3.0",394,281,34,White,140,true,0,"Segoe UI");
        var im=Picture("Plane");
        g.DrawImage(im,551,11,625,625*im.Height/im.Width);
        Box(0,340,W,112,0,Hex(0xFFF0CF));
        T("只加入朋友的房间？不用安装，接受 Steam 邀请就行。",61,396,40,Ink,1095);
        Tag("01 / 03",64,502,165,62,Navy,White,30);
        T("安装到电脑",257,531,53,Navy,515);
        T("Windows 10 / 11   ·   64 位",1136,536,29,Muted,438,true,2);
        Step(1,64,647,"在 Steam 装好这款试玩版，然后退出游戏。");
        Step(2,64,746,"右键点压缩包，选中「全部解压」或「全部提取」。",996,40);
        T("在弹出的窗口里点「提取」，再打开解压后的文件夹。",144,813,34,Muted,978,false);
        Step(3,64,903,"双击带这个图标的「航班存档安装器」。",822,41);
        Disk(g,1002,869,69);
        T("看到「已找到游戏」，点右下角橙色的「安装航班存档」。",144,970,34,Muted,985,false);
        var win=Fig("安装",170,1035,860,0,0,590,423,7);
        Aim(win,340,323,216,45,"点这里",-1,8);
        Step(4,64,1761,"安装完成后点「完成」，再从 Steam 启动游戏。",994,40);
        var welcome=Fig("欢迎登机",65,1843,348,24,425,335,284,19);
        Aim(welcome,54,639,275,41,"",0,4);
        T("第一次看到「欢迎登机！」",465,1884,43,Navy,680);
        T("点左下角「进入主菜单」。",467,1960,37,Muted,665,false);
        T("左侧出现「航班存档」就装好了。",467,2029,37,Sea,680);
        T("联机点「创建航班」，单人点「单人机长」。",467,2100,32,Muted,665,false);
        Footer(2173,"如果系统拦截安装，先停下，把提示截图发给朋友。");
    }
    void SavePage() {
        Section(2,"第一次保存","回到航站楼，先别开登机口。让大家放下手里的设备。");
        Step(1,64,345,"按 Esc，点「设置」",356,37);
        Step(2,495,345,"点设置底部的「航班存档」",560,39);
        var pause=Fig("暂停页",64,411,405,421,83,438,555);
        Aim(pause,505,304,270,39,"",0,4);
        var settings=Fig("局内设置",495,411,641,324,107,632,506);
        Aim(settings,555,530,170,42,"点这里",0,5);
        Step(3,64,1020,"先选一个「空槽位」，再点「保存本局」。",990,43);
        var empty=Fig("空槽位",64,1091,1072,103,40,1074,641);
        Aim(empty,206,213,327,57,"先选",-1,4);
        Aim(empty,682,536,186,54,"再点",1,6);
        Box(64,1776,1072,210,25,Hex(0xDFF4ED));
        Check(114,1832);
        T("看到这行绿色提示，就可以放心退出了。",158,1830,40,Sea,943);
        Fig("已保存",157,1872,430,190,609,198,40,9);
        T("数字对应刚才选的位置。",622,1914,32,Sea,493,false);
        Footer(2022,"如果按钮显示「覆盖保存」，想保留旧进度就换个空位。");
    }
    void ResumePage() {
        Section(3,"下次继续玩","用上次开房的那台电脑。先选择存档，再自己开房。");
        Step(1,64,344,"在主菜单左侧点「航班存档」。");
        var home=Fig("主菜单",64,413,478,13,272,392,188);
        Aim(home,37,301,309,43,"",0,5);
        T("在「单人机长」上方找。",592,450,40,Navy,549);
        T("如果有「重返上次航班」，",592,529,37,Muted,549,false);
        T("就看它上面那一行。",592,589,37,Muted,549,false);
        Step(2,64,752,"选上次保存的进度，点「预约读档」。");
        var select=Fig("选择进度",64,820,1072,103,40,1074,641);
        Aim(select,206,213,327,57,"先选",-1,4);
        Aim(select,879,536,195,54,"再点",1,5);
        Step(3,64,1550,"点「确认预约」，然后点右上角的「返回」。",986,42);
        var confirm=Fig("确认预约",64,1620,610,300,170,680,381);
        Aim(confirm,579,453,341,48,"",0,4);
        var back=Fig("已预约",731,1620,405,877,40,278,136);
        Aim(back,957,85,117,41,"",0,5);
        T("点右上角「返回」",933,1870,38,Ink,404,true,1);
        T("预约后先回到主菜单。",933,1925,31,Muted,414,false,1);
        Step(4,64,2040,"联机点「创建航班」，自己玩点「单人机长」。",996,40);
        var start=Fig("新建航班",64,2112,465,14,287,379,170);
        Aim(start,37,352,309,102,"",0,4);
        T("左上方显示「已预约」就对了。",563,2154,37,Navy,573);
        T("联机时先邀请朋友，等大家到齐，",565,2224,34,Muted,571,false);
        T("在准备室开始航班。",565,2284,34,Muted,571,false);
        Footer(2350,"进入航站楼后会自动恢复进度。换了队友也能继续玩。",true);
    }
    void Draw(Graphics graphics,int page,int offset,float zoom) {
        part=page; g=graphics;
        g.PageUnit=GraphicsUnit.Pixel;
        g.CompositingQuality=CompositingQuality.HighQuality;
        g.SmoothingMode=SmoothingMode.AntiAlias;
        g.InterpolationMode=InterpolationMode.HighQualityBicubic;
        g.PixelOffsetMode=PixelOffsetMode.HighQuality;
        g.TextRenderingHint=TextRenderingHint.AntiAliasGridFit;
        g.TextContrast=2;
        var saved=g.Save();
        g.ScaleTransform(zoom,zoom);
        g.TranslateTransform(0,offset);
        g.SetClip(new Rectangle(0,0,W,Height[page-1]));
        Box(0,0,W,Height[page-1],0,Paper);
        if(page==1) Cover(); else if(page==2) SavePage(); else ResumePage();
        g.Restore(saved);
    }
    void Render() {
        SaveIcon();
        int fullHeight=H1+H2+H3;
        using(var full=new Bitmap(W,fullHeight,PixelFormat.Format24bppRgb))
        using(var graphics=Graphics.FromImage(full)) {
            int top=0;
            for(int i=0;i<3;i++){
                using(var page=new Bitmap(W,Height[i],PixelFormat.Format24bppRgb)) {
                    using(var a=Graphics.FromImage(page))Draw(a,i+1,0,1);
                    page.Save(Path.Combine(output,Parts[i]+".png"),ImageFormat.Png);
                    graphics.DrawImageUnscaled(page,0,top);
                    top+=Height[i];
                }
            }
            full.Save(Path.Combine(output,"航班存档-新手图解.png"),ImageFormat.Png);
            // Proof the layout at chat width. This proof is never distributed.
            using(var proof=new Bitmap(W*2/5,fullHeight*2/5,PixelFormat.Format24bppRgb)) {
                using(var pg=Graphics.FromImage(proof)){
                    pg.InterpolationMode=InterpolationMode.HighQualityBicubic;
                    pg.PixelOffsetMode=PixelOffsetMode.HighQuality;
                    pg.DrawImage(full,0,0,proof.Width,proof.Height);
                }
                proof.Save(Path.Combine(output,"preview.png"),ImageFormat.Png);
            }
        }
        Console.WriteLine("Manual 1200 x {0} and 3 PNG pages.",fullHeight);
    }
    static int Main(string[] args) {
        if(args.Length!=1) return 2;
        try{
            using(var manual=new Manual(args[0]))manual.Render();
        }catch(Exception failure){Console.Error.WriteLine(failure.ToString());return 1;}
        return 0;
    }
}
