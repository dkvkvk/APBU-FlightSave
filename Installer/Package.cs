// Windows, .NET Framework 4.5+. Only files named here can be installed.
// No downloads, shell commands, UAC requests or access to player profiles.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using Microsoft.Win32;

namespace FlightDeskSetup {
internal sealed class UserError : Exception {
    internal UserError(string explanation) : base(explanation) { }
}

internal static class SteamGame {
    internal const string Name = "ALL PASSENGERS BUCKLE UP Demo";
    internal const string Bin = @"TrashJet\Binaries\Win64";
    internal const string Exe = "TrashJet-Win64-Shipping.exe";
    internal const string Digest = "36F6CCD0096D16670A583C209E329642FBBAC1774858D26D51EEB43B1FAD5C0E";

    static string Read(RegistryHive hive, RegistryView view, string key, string field) {
        try {
            using(var root = RegistryKey.OpenBaseKey(hive,view))
            using(var k = root.OpenSubKey(key,false)) return k == null ? null : k.GetValue(field) as string;
        } catch (Exception) { return null; }
    }
    internal static string Local(string path) {
        if(String.IsNullOrWhiteSpace(path)) return null;
        path = Environment.ExpandEnvironmentVariables(path.Trim().Trim('"')).Replace('/','\\');
        if (!Regex.IsMatch(path,@"^[a-zA-Z]:\\") || path.Substring(2).Contains(":")) return null;
        try {
            string p=Path.GetFullPath(path);
            if (new DriveInfo(Path.GetPathRoot(p)).DriveType==DriveType.Network) return null;
            return p;
        } catch(Exception) {return null;}
    }
    internal static IEnumerable<string> Libraries(string home) {
        home=Local(home);
        if(home==null) yield break;
        yield return home;
        foreach(string rel in new[]{@"steamapps\libraryfolders.vdf",@"config\libraryfolders.vdf"}) {
            string[] lines;
            try {
                string v=Path.Combine(home,rel);
                if(!File.Exists(v) || new FileInfo(v).Length>4194304) continue;
                lines=File.ReadAllLines(v,Encoding.UTF8);
            } catch(Exception) {continue;}
            foreach(string line in lines) {
                Match m=Regex.Match(line,"^\\s*\"(?:path|[0-9]+)\"\\s+\"([a-zA-Z]:[^\"]+)\"",RegexOptions.IgnoreCase);
                if(!m.Success) continue;
                string lib=Local(m.Groups[1].Value.Replace(@"\\",@"\"));
                if(lib!=null) yield return lib;
            }
        }
    }
    internal static bool HasGame(string root) {
        return root!=null && File.Exists(Path.Combine(root,Bin,Exe));
    }
    internal static string Locate() {
        var homes=new List<string>();
        foreach(var view in new[]{RegistryView.Registry32,RegistryView.Registry64}) {
            string found=Local(Read(RegistryHive.LocalMachine,view,
                @"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Steam App 5734740","InstallLocation"));
            if(HasGame(found)) return found;
            homes.Add(Read(RegistryHive.CurrentUser,view,@"Software\Valve\Steam","SteamPath"));
            homes.Add(Read(RegistryHive.LocalMachine,view,@"SOFTWARE\Valve\Steam","InstallPath"));
        }
        homes.Add(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86),"Steam"));
        foreach(DriveInfo drive in DriveInfo.GetDrives()) {
            if(drive.DriveType!=DriveType.Fixed) continue;
            homes.Add(Path.Combine(drive.Name,"Steam"));
            homes.Add(Path.Combine(drive.Name,"SteamLibrary"));
        }
        foreach(string path in homes.Distinct(StringComparer.OrdinalIgnoreCase).SelectMany(Libraries).Distinct(StringComparer.OrdinalIgnoreCase)) {
            string game=Path.Combine(path,@"steamapps\common",Name);
            if(HasGame(game)) return game;
        }
        return null;
    }
    internal static string FromFile(string file) {
        string path=Local(file);
        if(path==null) return null;
        string dir=Path.GetDirectoryName(path);
        if (String.Equals(Path.GetFileName(path),Exe,StringComparison.OrdinalIgnoreCase) &&
            dir.EndsWith(@"\"+Bin,StringComparison.OrdinalIgnoreCase))
            dir=dir.Substring(0,dir.Length-Bin.Length-1);
        return HasGame(dir) ? dir : null;
    }
    internal static void RequireClosed() {
        foreach(string name in new[]{"TrashJet","TrashJet-Win64-Shipping"}) {
            var running=Process.GetProcessesByName(name);
            foreach(var p in running) p.Dispose();
            if (running.Length!=0) throw new UserError("请先退出游戏，再点「重新检测」。Steam 可以保持开启。");
        }
    }
}

internal enum State { Fresh, Shared, InstalledFresh, InstalledShared, Existing }
internal sealed class ModPackage {
    const string Loader=@"dwmapi.dll";
    const string Framework=@"ue4ss\";
    const string Mods=Framework+@"Mods\";
    const string Mod=Mods+@"TJMultiplayerSave\";
    const string ModList=Mods+"mods.txt";
    const string Owner=Mod+"FlightDesk.install";
    const string Enable=Mod+"enabled.txt";
    static readonly string[] CoreFiles = {
        Framework+"UE4SS.dll", Framework+"UE4SS-settings.ini",Framework+"LICENSE",
        Mods+@"shared\UEHelpers\UEHelpers.lua", Loader
    };
    static readonly string[] ModFiles = {
        Mod+@"Scripts\FlightMenu.dll", Mod+@"Scripts\json.lua", Mod+@"Scripts\crew.lua",
        Mod+@"Scripts\flightdesk.lua",Mod+@"Scripts\main.lua",Mod+"NOTICE.txt",Mod+"使用说明.md"
    };
    static readonly byte[] Flag=Encoding.ASCII.GetBytes("TJMultiplayerSave : 1\r\n");
    static readonly byte[] Empty=new byte[0];
    readonly Dictionary<string,byte[]> content = new Dictionary<string,byte[]>(StringComparer.OrdinalIgnoreCase);
    readonly string root,bin;
    internal ModPackage(string dir) {
        root=SteamGame.Local(dir);
        if (root==null || !SteamGame.HasGame(root)) throw new UserError("找不到本机游戏。请选 Steam 游戏目录中的 TrashJet.exe。");
        bin=Path.Combine(root,SteamGame.Bin);
        using(var stream=Assembly.GetExecutingAssembly().GetManifestResourceStream("FlightDesk.files"))
        using(var zip=new ZipArchive(stream,ZipArchiveMode.Read,false,Encoding.UTF8)) {
            string[] allowed=CoreFiles.Concat(ModFiles).ToArray();
            if(zip.Entries.Count!=allowed.Length) throw new InvalidDataException();
            foreach(var path in allowed) {
                var e=zip.GetEntry(path.Replace('\\','/'));
                if(e==null || e.Length<=0 || e.Length>25000000) throw new InvalidDataException();
                using(var input=e.Open())
                using(var memory=new MemoryStream()) {
                    input.CopyTo(memory);
                    var item=memory.ToArray();
                    if(Hash(item)!=Manifest.Files[path]) throw new InvalidDataException();
                    content.Add(path,item);
                }
            }
        }
    }
    static string Hash(byte[] b) {
        using(var sha=SHA256.Create()) return BitConverter.ToString(sha.ComputeHash(b)).Replace("-","");
    }
    internal static string HashFile(string path) {
        using(var sha=SHA256.Create())
        using(var file=new FileStream(path,FileMode.Open,FileAccess.Read,FileShare.Read,65536,FileOptions.SequentialScan))
            return BitConverter.ToString(sha.ComputeHash(file)).Replace("-","");
    }
    static void CheckLinks(string path) {
        for(string p=path;p!=null;p=Path.GetDirectoryName(p)) {
            try {
                if((File.GetAttributes(p)&FileAttributes.ReparsePoint)!=0)
                    throw new UserError("这个游戏目录含有链接，无法安全确认位置。请联系发包的人帮忙。");
            } catch(FileNotFoundException) {} catch(DirectoryNotFoundException) {}
        }
    }
    string Full(string rel) {
        string p=Path.GetFullPath(Path.Combine(bin,rel)).TrimEnd('\\');
        if(!p.StartsWith(bin+"\\",StringComparison.OrdinalIgnoreCase)) throw new InvalidDataException();
        CheckLinks(p);
        return p;
    }
    bool Matches(string rel,byte[] bytes) {
        string p=Full(rel);
        return File.Exists(p) && new FileInfo(p).Length==bytes.Length && HashFile(p)==Hash(bytes);
    }
    static byte[] Marker(bool fresh) {
        return Encoding.ASCII.GetBytes("APBU 5734740 | FlightDesk 1.3.0 | "+(fresh?"standalone":"shared")+"\r\n");
    }
    static UserError Conflict() {
        return new UserError("检测到已有的模组或不同的运行组件。为保护原文件，安装已停止。请把这个窗口截图发给朋友。");
    }
    int Listed() {
        string p=Full(ModList);
        if(!File.Exists(p)) return 0;
        if(new FileInfo(p).Length>1048576) throw Conflict();
        int result=0;
        foreach(var line in File.ReadAllLines(p)) {
            if(!Regex.IsMatch(line,@"^\s*TJMultiplayerSave\b",RegexOptions.IgnoreCase)) continue;
            if(!Regex.IsMatch(line,@"^\s*TJMultiplayerSave\s*:\s*1\s*(?:[;#].*)?$",RegexOptions.IgnoreCase)) return -1;
            result=1;
        }
        return result;
    }
    internal State Inspect() {
        SteamGame.RequireClosed();
        if(HashFile(Full(SteamGame.Exe))!=SteamGame.Digest)
            throw new UserError("游戏版本不匹配。本包适用于试玩版 1.0.0-69052845，请让朋友发与你的版本匹配的安装包。");
        bool loader=File.Exists(Full(Loader)), engine=File.Exists(Full(Framework+"UE4SS.dll"));
        if (loader!=engine || Directory.Exists(Full(Loader)) || File.Exists(Full(Framework)) ||
            File.Exists(Full(Mods)) || File.Exists(Full(Mod)) || Directory.Exists(Full(ModList))) throw Conflict();
        bool installed=Directory.Exists(Full(Mod));
        if (!engine) {
            if(installed || CoreFiles.Any(r=>File.Exists(Full(r))||Directory.Exists(Full(r))) || File.Exists(Full(ModList))) throw Conflict();
            // The game may have left its log directory after uninstall. Never load unknown mods.
            if(Directory.Exists(Full(Framework)) && Directory.EnumerateFileSystemEntries(Full(Framework))
                .Any(p=>!String.Equals(Path.GetFileName(p),"UE4SS.log",StringComparison.OrdinalIgnoreCase))) throw Conflict();
            return State.Fresh;
        }
        if(!CoreFiles.All(r=>Matches(r,content[r]))) throw Conflict();
        int listed=Listed();
        if(listed<0) throw Conflict();
        if (!installed) return State.Shared;
        // Recognize an existing manually installed 1.3.0 without the distribution's
        // Windows path fallback. The installer never takes ownership of that copy.
        if(!ModFiles.All(r=>Matches(r,content[r]) ||
            (r==Mod+@"Scripts\flightdesk.lua" && !File.Exists(Full(Owner)) && File.Exists(Full(r)) &&
             HashFile(Full(r))=="FC6DA8D6850DB391BBF409B65532C48F3F16D3DA8167CD5EA09C1E55F729D09F"))
            || (listed==0 && !File.Exists(Full(Enable)))) throw Conflict();
        if(Matches(Owner,Marker(true))) return State.InstalledFresh;
        if(Matches(Owner,Marker(false))) return State.InstalledShared;
        return State.Existing;
    }
    internal State Install() {
        State before=Inspect();
        if (before!=State.Fresh && before!=State.Shared) return before;
        bool fresh=before==State.Fresh;
        var plan=new List<KeyValuePair<string,byte[]>>();
        Action<string,byte[]> add=(rel,bytes)=>plan.Add(new KeyValuePair<string,byte[]>(rel,bytes));
        if(fresh) {
            foreach(var r in CoreFiles.Where(s=>s!=Loader)) add(r,content[r]);
            add(ModList,Flag);
        }
        foreach(string r in ModFiles) add(r,content[r]);
        add(Owner,Marker(fresh));
        if(fresh) add(Loader,content[Loader]); // only after everything else is ready
        else add(Enable,Empty); // existing UE4SS installation keeps its mods.txt byte-for-byte
        foreach(var entry in plan) {
            string dest=Full(entry.Key);
            if (File.Exists(dest)||Directory.Exists(dest)) throw Conflict();
        }
        var created=new List<string>();
        var dirs=new List<string>();
        try {
            SteamGame.RequireClosed();
            foreach(var entry in plan) {
                string dest=Full(entry.Key);
                var missing=new Stack<string>();
                for(string d=Path.GetDirectoryName(dest); !Directory.Exists(d); d=Path.GetDirectoryName(d)) {
                    if(!d.StartsWith(bin+"\\",StringComparison.OrdinalIgnoreCase)) throw new InvalidDataException();
                    missing.Push(d);
                }
                while(missing.Count>0) {
                    string d=missing.Pop();
                    Directory.CreateDirectory(d);
                    dirs.Add(d);
                }
                CheckLinks(dest);
                using(var f=new FileStream(dest,FileMode.CreateNew,FileAccess.Write,FileShare.None)) {
                    created.Add(entry.Key);
                    f.Write(entry.Value,0,entry.Value.Length);
                    f.Flush(true);
                }
                if(!Matches(entry.Key,entry.Value)) throw new IOException("Verification failed.");
            }
            var after=Inspect();
            if(after!=(fresh?State.InstalledFresh:State.InstalledShared)) throw new IOException("Verification failed.");
            return after;
        } catch {
            bool clean=true;
            foreach(string rel in created.AsEnumerable().Reverse()) {
                try { File.Delete(Full(rel)); } catch { clean=false; }
            }
            foreach(var d in dirs.AsEnumerable().Reverse()) {
                try { CheckLinks(d); if(Directory.Exists(d)&&!Directory.EnumerateFileSystemEntries(d).Any()) Directory.Delete(d,false); }
                catch { clean=false; }
            }
            if(!clean) throw new UserError("安装没有完成，有少数新文件未能撤回。请保留这个窗口并联系发包的人。");
            throw;
        }
    }
    internal void Uninstall() {
        var state=Inspect();
        if(state!=State.InstalledFresh && state!=State.InstalledShared) throw Conflict();
        bool fresh=state==State.InstalledFresh;
        bool removeCore=fresh && Matches(ModList,Flag) &&
            !Directory.EnumerateFileSystemEntries(Full(Mods)).Any(p=>
                !new[]{"TJMultiplayerSave","mods.txt","shared"}.Contains(Path.GetFileName(p),StringComparer.OrdinalIgnoreCase));
        var plan=new List<KeyValuePair<string,byte[]>>();
        Action<string,byte[]> add=(rel,bytes)=>plan.Add(new KeyValuePair<string,byte[]>(rel,bytes));
        if(removeCore) add(Loader,content[Loader]);
        if(!fresh) add(Enable,Empty);
        foreach(var r in ModFiles) add(r,content[r]);
        add(Owner,Marker(fresh));
        if(removeCore) {
            add(ModList,Flag);
            foreach(var r in CoreFiles.Where(s=>s!=Loader)) add(r,content[r]);
        }
        if(!plan.All(e=>Matches(e.Key,e.Value))) throw Conflict();
        var removed=new List<KeyValuePair<string,byte[]>>();
        try {
            SteamGame.RequireClosed();
            foreach(var e in plan) {
                if(!Matches(e.Key,e.Value)) throw Conflict();
                File.Delete(Full(e.Key));
                removed.Add(e);
            }
        } catch {
            bool clean=true;
            foreach(var e in removed.AsEnumerable().Reverse()) {
                try {
                    using(var f=new FileStream(Full(e.Key),FileMode.CreateNew,FileAccess.Write,FileShare.None)) {
                        f.Write(e.Value,0,e.Value.Length);
                    }
                } catch { clean=false; }
            }
            if(!clean) throw new UserError("卸载未完成。请保留这个窗口并请朋友帮忙。存档没有改动。");
            throw;
        }
        var folders=new List<string>{Mod+"Scripts",Mod};
        if(removeCore) folders.AddRange(new[]{Mods+@"shared\UEHelpers",Mods+"shared",Mods,Framework});
        foreach(string rel in folders) {
            try {
                string d=Full(rel);
                if(Directory.Exists(d) && !Directory.EnumerateFileSystemEntries(d).Any()) Directory.Delete(d,false);
            } catch { /* preserve any other files */ }
        }
    }
}
}
