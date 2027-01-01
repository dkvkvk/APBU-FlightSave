// Build via Build.ps1 -WithTests. Only disposable copies under .share-qa are modified.
using System;
using System.IO;
using System.Drawing;
using System.Drawing.Imaging;
using System.Text;
using System.Linq;
using System.Windows.Forms;
using System.Reflection;
namespace FlightDeskSetup {
internal static class InstallTests {
    static int count;
    static string qa, game, bin, mod;
    static void Check(bool pass,string description) {
        if(!pass) throw new Exception(description);
        count++;
        Console.WriteLine("PASS "+description);
    }
    static void Blocked(Action body,string test) {
        try {body();} catch(UserError) {Check(true,test); return;}
        throw new Exception("Expected refusal: "+test);
    }
    static void PreparePreview(Control parent) {
        IntPtr h=parent.Handle;
        foreach(Control child in parent.Controls) PreparePreview(child);
    }
    static void Picture(FlightForm form,string name) {
        // Use a short sample Steam path in the documentation, never a local workspace or account.
        foreach(Control child in form.Controls) {
            if(child is Label && child.Text==game)
                child.Text=@"E:\SteamLibrary\steamapps\common\ALL PASSENGERS BUCKLE UP Demo";
        }
        PreparePreview(form);
        form.CreateControl();
        form.PerformLayout();
        using(var image=new Bitmap(form.Width,form.Height)) {
            form.DrawToBitmap(image,new Rectangle(0,0,form.Width,form.Height));
            image.Save(Path.Combine(qa,name+".png"),ImageFormat.Png);
        }
    }
    static bool Shows(FlightForm form,string text) {
        return form.Controls.Cast<Control>().Any(c=>c.Text.Contains(text));
    }
    static int Start(string[] args) {
        qa=Path.GetFullPath(AppDomain.CurrentDomain.BaseDirectory).TrimEnd('\\');
        if(!qa.EndsWith(@"\.share-qa",StringComparison.OrdinalIgnoreCase) ||
           (File.GetAttributes(qa)&FileAttributes.ReparsePoint)!=0) throw new Exception("QA root only");
        string library=Path.Combine(qa,"测试 Steam 库");
        game=Path.Combine(library,@"steamapps\common",SteamGame.Name);
        bin=Path.Combine(game,SteamGame.Bin);
        mod=Path.Combine(bin,@"ue4ss\Mods\TJMultiplayerSave");
        if(!Directory.Exists(bin) || !bin.StartsWith(qa+"\\",StringComparison.OrdinalIgnoreCase))
            throw new Exception("Test fixture missing");
        for(string dir=bin;dir!=qa;dir=Path.GetDirectoryName(dir))
            if((File.GetAttributes(dir)&FileAttributes.ReparsePoint)!=0) throw new Exception("Link refused");
        var p=new ModPackage(game);
        if(args.Length>0 && args[0]=="remove-sample") {
            p.Uninstall();
            Check(p.Inspect()==State.Fresh,"clean uninstall after native game run");
            Check(!File.Exists(Path.Combine(bin,"dwmapi.dll")),"standalone loader removed");
            return 0;
        }
        var root=Path.Combine(qa,"Steam");
        Directory.CreateDirectory(Path.Combine(root,"steamapps"));
        File.WriteAllText(Path.Combine(root,@"steamapps\libraryfolders.vdf"),"\"path\"      \""+library.Replace(@"\",@"\\")+"\"");
        Check(SteamGame.Libraries(root).Contains(library),"extra Steam library with spaces and Unicode");
        Check(SteamGame.FromFile(Path.Combine(game,"TrashJet.exe"))==game,"manual root selection");
        Check(SteamGame.FromFile(Path.Combine(bin,SteamGame.Exe))==game,"manual shipping binary selection");
        Check(SteamGame.Local(@"\\server\game")==null,"no network locations");
        Check(SteamGame.FromFile(Path.Combine(root,"TrashJet.exe"))==null,"reject wrong folder");
        var real=SteamGame.Locate();
        Console.WriteLine("Detected local Steam installation = "+(real!=null));
        if (real!=null && !real.StartsWith(qa+"\\",StringComparison.OrdinalIgnoreCase))
            Console.WriteLine("Read-only check of existing installation = "+new ModPackage(real).Inspect());
        string bad=Path.Combine(qa,"other");
        Directory.CreateDirectory(Path.Combine(bad,SteamGame.Bin));
        File.WriteAllText(Path.Combine(bad,SteamGame.Bin,SteamGame.Exe),"wrong build");
        Blocked(()=>new ModPackage(bad).Install(),"wrong game build refuses writes");
        Check(!Directory.Exists(Path.Combine(bad,SteamGame.Bin,"ue4ss")),"wrong game untouched");
        Check(p.Inspect()==State.Fresh,"clean game detected");
        var loader=Path.Combine(bin,"dwmapi.dll");
        var config=Path.Combine(bin,@"ue4ss\Mods\mods.txt");
        var entry=Path.Combine(mod,"enabled.txt");
        var sample=Path.Combine(qa,@"Local\TrashJet\Saved\SaveMod\slots");
        Directory.CreateDirectory(sample);
        var sampleFile=Path.Combine(sample,"slot_1.json");
        File.WriteAllText(sampleFile,"{\"test\":\"original\"}");
        string sampleHash=ModPackage.HashFile(sampleFile);
        File.WriteAllText(loader,"external unrelated file");
        Blocked(()=>p.Install(),"foreign loader preserved");
        Check(File.ReadAllText(loader)=="external unrelated file","no overwrite");
        File.Delete(loader);
        using(var form=new FlightForm()) {
            form.Run(()=>form.InspectFolder(null));
            Picture(form,"locate");
            form.Run(()=>form.InspectFolder(game));
            Check(Shows(form,"已找到游戏"),"ready screen");
            Picture(form,"ready");
            form.Run(form.Install);
            Check(Shows(form,"安装完成"),"GUI install from blank game");
            Picture(form,"done");
            form.Run(()=>form.InspectFolder(game));
            Check(Shows(form,"无需重复操作"),"repeat install screen");
        }
        Check(p.Inspect()==State.InstalledFresh,"owned installation detected");
        Check(p.Install()==State.InstalledFresh,"repeat is idempotent");
        foreach(var e in Manifest.Files)
            if(ModPackage.HashFile(Path.Combine(bin,e.Key))!=e.Value) throw new Exception(e.Key);
        Check(true,"every installed file matches manifest");
        string script=Path.Combine(mod,@"Scripts\flightdesk.lua");
        var old=File.ReadAllBytes(script);
        File.AppendAllText(script,"-- local change");
        Blocked(()=>p.Install(),"mod changes preserved on install");
        Blocked(()=>p.Uninstall(),"mod changes preserved on uninstall");
        File.WriteAllBytes(script,old);
        p.Uninstall();
        Check(!File.Exists(loader)&&!Directory.Exists(mod)&&!File.Exists(config),"own files removed");
        Check(p.Inspect()==State.Fresh,"can reinstall after removal");
        p.Install();
        var otherMod=Path.Combine(bin,@"ue4ss\Mods\FriendsMod");
        Directory.CreateDirectory(otherMod);
        File.WriteAllText(Path.Combine(otherMod,"enabled.txt"),"1");
        File.WriteAllText(config,"FriendsMod : 1\r\nTJMultiplayerSave : 1\r\n");
        string initialHash=ModPackage.HashFile(config);
        p.Uninstall();
        Check(File.Exists(loader)&&!Directory.Exists(mod)&&File.Exists(Path.Combine(otherMod,"enabled.txt"))&&
            initialHash==ModPackage.HashFile(config),"shared runtime and new mod preserved");
        File.WriteAllText(config,"FriendsMod : 1\r\nTJMultiplayerSave : 0\r\n");
        Blocked(()=>p.Install(),"disabled mod setting respected");
        File.WriteAllText(config,"FriendsMod : 1\r\n");
        initialHash=ModPackage.HashFile(config);
        Check(p.Install()==State.InstalledShared&&File.Exists(entry),"shares compatible UE4SS");
        Check(initialHash==ModPackage.HashFile(config),"existing mods.txt unchanged");
        p.Uninstall();
        Check(File.Exists(loader)&&!Directory.Exists(mod)&&initialHash==ModPackage.HashFile(config),"existing UE4SS kept after removal");
        Check(ModPackage.HashFile(sampleFile)==sampleHash,"test save unchanged");
        // Only QA-owned files within the isolated game copy. No directory recursion.
        File.Delete(Path.Combine(otherMod,"enabled.txt"));
        Directory.Delete(otherMod,false);
        File.Delete(config);
        foreach(var e in Manifest.Files) {
            if(e.Key.StartsWith(@"ue4ss\Mods\TJMultiplayerSave\")) continue;
            string file=Path.Combine(bin,e.Key);
            if(ModPackage.HashFile(file)!=e.Value) throw new Exception("Edited QA core file");
            File.Delete(file);
        }
        foreach(string folder in new[]{@"ue4ss\Mods\shared\UEHelpers",@"ue4ss\Mods\shared",@"ue4ss\Mods","ue4ss"})
            Directory.Delete(Path.Combine(bin,folder),false);
        Check(p.Inspect()==State.Fresh,"QA game back to original");
        Console.WriteLine("Passed "+count+" installer checks.");
        return 0;
    }
    [STAThread] static int Main(string[] args) {
        try {Application.EnableVisualStyles();Application.SetCompatibleTextRenderingDefault(false);return Start(args);}
        catch(Exception err){Console.Error.WriteLine(err.ToString());return 1;}
    }
}
}
