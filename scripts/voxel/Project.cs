using System;
using System.IO;
using System.Linq;
using System.Drawing;
using System.Collections.Generic;
using System.Windows.Forms;

class Project {
    public static string Root=AppDomain.CurrentDomain.BaseDirectory;
    public static readonly bool Skins=Path.GetFileNameWithoutExtension(Application.ExecutablePath)=="MonsterSkinStudio";
    public static readonly bool Beast=Path.GetFileNameWithoutExtension(Application.ExecutablePath)=="FellBeastStudio";
    public static readonly bool Dwarves=Path.GetFileNameWithoutExtension(Application.ExecutablePath)=="DwarfStudio";
    public static readonly bool Guard=Dwarves && Environment.GetCommandLineArgs().Contains("--guard");
    public static string Id=Dwarves?(Guard?"DwarfGuard":"DwarfMerchant"):Beast?"FellBeast":"UrukHai";
    public static string Title=Dwarves?(Guard?"Dwarf guard":"Dwarf merchant"):Beast?"Fell Beast":"Uruk-hai";
    public static string Reference=Dwarves?(Guard?"Automaton":"Shopkeeper"):Beast?"Cockatrice":"Goblin";
    public static string Work=Skins?Path.GetFullPath(Path.Combine(Root,@"..\..\Barony-Content\game\models\monster_skins")):Path.Combine(Root,Id);
    public static string Stock=Path.GetFullPath(Path.Combine(Root,@"..\runtime-fmod\models\creatures",Reference.ToLowerInvariant()));
    public static string[] Parts=Guard?new[]{"Head","Torso","ArmLeft","ArmRight","ArmLeftBent","ArmRightBent","LegLeft","LegRight","Head_F"}
        :Dwarves?new[]{"Head","Torso","ArmLeft","ArmRight","LegLeft","LegRight"}
        :Beast?new[]{"Head","Torso","WingLeft","WingRight","ArmLeft","ArmRight","LegLeft","LegRight"}
        :new[]{"Head","Torso","ArmLeft","ArmRight","ArmLeftBent","ArmRightBent",
        "LegLeft","LegRight","Head_F","Torso_F","LegLeft_F","LegRight_F"};
    public Dictionary<string,Slab> original=new Dictionary<string,Slab>();
    public Dictionary<string,Slab> custom=new Dictionary<string,Slab>();
    public static string FileName(string part) { return Path.Combine(Work,Id+part+".vox"); }
    public SkinCatalog catalog;
    public Project() {
        if(Skins) {
            catalog=new SkinCatalog(this);
            return;
        }
        Directory.CreateDirectory(Work);
        foreach(string part in Parts) {
            Slab m=Slab.Read(Path.Combine(Stock,(Beast||Dwarves?Reference.ToLowerInvariant()+"_"+part.ToLowerInvariant().Replace("_f","_F"):"Goblin"+part)+".vox"));
            original.Add(part,m);
            Slab design=Dwarves?(Slab)new Dwarf(part,Guard):Beast?(Slab)new FellBeast(part):new Infantry(part,m);
            if(!File.Exists(FileName(part))) design.Write(FileName(part));
            var edit=Slab.Read(FileName(part));
            if(edit.X!=design.X || edit.Y!=design.Y || edit.Z!=design.Z || edit.rgb.Any(b=>b>63)
                || edit.cells.Any(b=>b!=255 && b>=16) || edit.cells.All(b=>b==255))
                throw new InvalidDataException("Unexpected geometry or palette in "+FileName(part));
            custom.Add(part,edit);
        }
    }
    public void Save() {
        if(Skins) {catalog.Save(custom);return;}
        foreach(string part in Parts) custom[part].Write(FileName(part));
    }
    public void Preview() {
        if(Skins) return;
        if(Dwarves) HeightChart();
        int width=Beast?600:420;
        using(var b=new Bitmap(width*2,480))
        using(var g=Graphics.FromImage(b)) {
            for(int i=0;i<2;i++) {
                var view=new Viewport(width/3,160,Beast?.69:.53,.3,1,false);
                view.Draw(i==0?original:custom,null,false,false);
                view.Paint(g,new Rectangle(i*width,0,width,480));
            }
            b.Save(Path.Combine(Root,(Beast||Dwarves?Id:"")+"Comparison.png"),System.Drawing.Imaging.ImageFormat.Png);
        }
        if(Beast) using(var sheet=new Bitmap(1200,780))
        using(var g=Graphics.FromImage(sheet)) {
            double[] angles={0,1.57,.94,3.7};
            for(int i=0;i<4;i++) {
                var v=new Viewport(200,130,angles[i],i==2?.5:.12,1,false);
                v.Draw(custom,null,i==2,false);
                v.Paint(g,new Rectangle(i%2*600,i/2*390,600,390));
            }
            sheet.Save(Path.Combine(Root,"FellBeastViews.png"),System.Drawing.Imaging.ImageFormat.Png);
        }
    }
    void HeightChart() {
        var merchant=Guard?new Dictionary<string,Slab>():custom;
        var guard=Guard?custom:new Dictionary<string,Slab>();
        string other=Guard?"DwarfMerchant":"DwarfGuard";
        foreach(string part in new[]{"Head","Torso","ArmLeft","ArmRight","LegLeft","LegRight","Head_F"}) {
            if(Guard && part=="Head_F") continue;
            string path=Path.Combine(Root,other,other+part+".vox");
            if(!File.Exists(path)) return;
            (Guard?merchant:guard).Add(part,Slab.Read(path));
        }
        // 186 rows / 31 model units gives six pixels per voxel, with feet
        // 11.5 units below the centre for all three figures.
        using(var image=new Bitmap(960,432))
        using(var g=Graphics.FromImage(image))
        using(var font=new Font("Segoe UI",12,FontStyle.Bold)) {
            g.Clear(Color.FromArgb(16,18,24));
            for(int i=0;i<3;i++) {
                var view=new Viewport(160,186,0,0,1,false);
                if(i==0) view.DrawGnome(Path.GetFullPath(Path.Combine(Stock,@"..\..")));
                else view.Draw(i==1?merchant:guard,null,false,false);
                view.Paint(g,new Rectangle(i*320,0,320,372));
                var label=(i==0?"Gnome":i==1?"Dwarf merchant":"Dwarf guard")+"   /   "+(view.PixelHeight()/6.0).ToString("0.#")+" voxels";
                g.DrawString(label,font,Brushes.WhiteSmoke,i*320+160-g.MeasureString(label,font).Width/2,372);
            }
            g.DrawLine(Pens.SlateGray,0,324,959,324);
            image.Save(Path.Combine(Root,"DwarfHeights.png"),System.Drawing.Imaging.ImageFormat.Png);
        }
    }
    public void Test() {
        if(Skins) {catalog.Test(this);return;}
        foreach(string part in Parts) {
            Slab m=custom[part];
            var file=Path.Combine(Root,Guid.NewGuid().ToString("N")+".vox");
            m.Write(file);
            Slab copy=Slab.Read(file);
            if(!m.cells.SequenceEqual(copy.cells)||!m.rgb.SequenceEqual(copy.rgb)) throw new Exception("Round trip failed");
            File.Delete(file);
            foreach(double angle in new[]{0,.6,1.57,3.14,4.2}) {
                var view=new Viewport(156,170,angle,.24,1,true);
                view.Draw(custom,part,false,false);
                if(!view.hits.Any(h=>h.part==part && m.cells[h.index]!=255)) throw new Exception("Picking failed "+part);
            }
        }
        foreach(bool bent in new[]{false,true}) foreach(bool alt in new[]{false,true}) {
            var v=new Viewport(190,240,.4,.2,1,false);
            v.Draw(custom,null,bent,alt);
            var visible=v.hits.Where(h=>h.part!=null).Select(h=>h.part).Distinct();
            if(Beast) {
                if(!visible.Contains("Head") || !visible.Contains("Torso") || (!alt && (!visible.Contains("WingLeft") || !visible.Contains("WingRight"))))
                    throw new Exception("Missing body or wing");
            } else if(visible.Count()!=6) throw new Exception("Missing visible limb");
        }
        Preview();
    }
    [STAThread]
    public static int Main(string[] args) {
        try {
            var p=new Project();
            if(args.Contains("--validate")) { p.Preview(); return 0; }
            if(args.Contains("--test")) { p.Test(); return 0; }
            Application.EnableVisualStyles();
            if(args.Contains("--test-ui")) {
                using(var editor=new Studio(p)) editor.CheckEditing();
                return 0;
            }
            Application.Run(new Studio(p));
            return 0;
        } catch(Exception ex) {
            if(args.Length!=0) File.WriteAllText(Path.Combine(Root,"test-error.txt"),ex.ToString());
            else MessageBox.Show(ex.Message,"Voxel Studio");
            return 1;
        }
    }
}
