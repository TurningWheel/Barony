using System;
using System.IO;
using System.Linq;
using System.Collections.Generic;

// The slot order follows content/MonsterSkins.hpp. Reference slabs are read-only.
class SkinCatalog {
    static readonly int[] starts={0,7,14,20,26,32,38,44,56,68};
    static readonly int[] references={
        131,265,1063,1064,1065,1066,1067,1068,1069,1070,1071,1072,1073,1074,
        189,1108,1109,1110,1111,1112,210,1113,1114,1115,1116,1117,
        1380,1383,1384,1385,1386,1387,1381,1388,1389,1390,1391,1392,
        1382,1393,1394,1395,1396,1397,
        229,230,236,235,233,234,231,232,15,14,233,234,
        481,482,436,435,433,434,431,432,21,14,433,434
    };
    static readonly string[] limbs={"Head","Torso","Right leg","Left leg","Right arm","Right arm bent",
        "Left arm","Left arm bent","Sword","Polearm","Arm with blade","Bent arm with blade"};
    public readonly string[] names={"Rat","Named rat","Blue slime","Green slime","Magma slime","Tar slime",
        "Metal slime","Skeleton","Shadow"};
    readonly Slab[] saved=new Slab[68];
    public int group;
    public bool Whole {get{return group<7;}}
    public string Reference {get{return group<2?"Rat":Whole?"Slime":group==7?"Skeleton":"Shadow";}}
    static string FileAt(int i) {return Path.Combine(Project.Work,i+".vox");}
    public string[] Keys(int g) {
        return Enumerable.Range(starts[g],starts[g+1]-starts[g]).Select(i=>i.ToString()).ToArray();
    }
    public string Caption(int slot) {
        int n=slot-starts[group];
        if(!Whole) return limbs[n];
        if(group<2) {
            if(n<2) return "Walk "+(n+1);
            n--;
        }
        return n==0?"Idle":"Attack "+n+(n==4?" (hit)":"");
    }
    public SkinCatalog(Project p) {
        string labels=Path.Combine(Project.Root,@"..\..\Barony-Content\tools\MonsterSkinNames.txt");
        if(File.Exists(labels)) names=File.ReadAllLines(labels);
        if(names.Length!=starts.Length-1) throw new InvalidDataException("Expected nine skin names");
        string root=Path.Combine(Project.Root,@"..\runtime-fmod");
        string[] models=File.ReadAllLines(Path.Combine(root,"models","models.txt"));
        for(int i=0;i<saved.Length;i++) {
            var m=Slab.Read(FileAt(i));
            if(m.cells.All(b=>b==255)||m.cells.Any(b=>b!=255 && b>=16)||m.rgb.Any(b=>b>63))
                throw new InvalidDataException("Unsupported palette or empty skin "+i);
            saved[i]=Slab.Read(FileAt(i));
            p.custom.Add(i.ToString(),m);
            p.original.Add(i.ToString(),Slab.Read(Path.Combine(root,models[references[i]])));
        }
    }
    static bool Equal(Slab a,Slab b) {
        return a.X==b.X && a.Y==b.Y && a.Z==b.Z && a.cells.SequenceEqual(b.cells) && a.rgb.SequenceEqual(b.rgb);
    }
    public void Save(Dictionary<string,Slab> models) {
        var changes=Enumerable.Range(0,saved.Length).Where(i=>!Equal(saved[i],models[i.ToString()])).ToArray();
        foreach(int i in changes)
            if(!Equal(saved[i],Slab.Read(FileAt(i)))) throw new IOException("File changed outside Studio: "+FileAt(i));
        foreach(int i in changes) {
            models[i.ToString()].Write(FileAt(i));
            saved[i]=Slab.Read(FileAt(i));
        }
    }
    public void Draw(Viewport view,Dictionary<string,Slab> models,string key,bool solo,bool bent,bool pole) {
        int offset=starts[group],part=int.Parse(key)-offset;
        if(Whole || solo) {
            var m=models[key];
            int min=m.Z,max=0;
            for(int i=0;i<m.cells.Length;i++) if(m.cells[i]!=255) {
                min=Math.Min(min,i%m.Z);max=Math.Max(max,i%m.Z);
            }
            view.Frame(Whole?(group<2?36:39):Math.Max(12,max-min+5),(min+max-m.Z+1)*.5);
            view.Part(key,m,0,0,0);
            return;
        }
        view.Frame(32,5);
        Action<int,double,double,double> add=(id,x,y,z)=>{
            string name=(offset+id).ToString();
            view.Part(name,models[name],x,y,z);
        };
        add(0,0,0,-3);add(1,-.5,0,4);
        add(2,.5,2,12);add(3,.5,-2,12);
        add(part>=10?(bent?11:10):(bent?5:4),bent?1:0,5,bent?4:5);
        add(part==7?7:6,0,-5,5);
        if(part<10) add(pole?9:8,bent?5:3,5,bent?1:4);
    }
    public void Test(Project p) {
        for(group=0;group<names.Length;group++) foreach(string key in Keys(group)) {
            foreach(var models in new[]{p.original,p.custom}) foreach(bool solo in new[]{true,false}) {
                var view=new Viewport(156,190,.53,.3,1,false);
                Draw(view,models,key,solo,true,Caption(int.Parse(key))=="Polearm");
                if(!view.hits.Any(h=>h.part!=null && (!solo || h.part==key)))
                    throw new Exception("Missing rendered skin "+key);
            }
        }
        group=0;
    }
}