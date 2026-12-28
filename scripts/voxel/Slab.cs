using System;
using System.Linq;
using System.IO;
using System.Drawing;

// Native slab VOX: X forward, Y across, Z down. Empty cells are index 255.
class Slab {
    public int X,Y,Z;
    public byte[] cells, rgb;
    public Slab(int x,int y,int z) {
        X=x; Y=y; Z=z;
        cells=Enumerable.Repeat((byte)255,x*y*z).ToArray();
        rgb=new byte[768];
    }
    public int Index(int x,int y,int z) {
        return x<0||x>=X||y<0||y>=Y||z<0||z>=Z ? -1 : (x*Y+y)*Z+z;
    }
    public Color ColorAt(int i) {
        return Color.FromArgb(rgb[i*3]*4,rgb[i*3+1]*4,rgb[i*3+2]*4);
    }
    public void SetColor(int i,Color c) {
        rgb[i*3]=(byte)(c.R/4); rgb[i*3+1]=(byte)(c.G/4); rgb[i*3+2]=(byte)(c.B/4);
    }
    public static Slab Read(string file) {
        using(var r=new BinaryReader(File.OpenRead(file))) {
            int x=r.ReadInt32(),y=r.ReadInt32(),z=r.ReadInt32();
            if(x<1||x>128||y<1||y>128||z<1||z>128||r.BaseStream.Length!=780+x*y*z)
                throw new InvalidDataException("Invalid slab dimensions or size: "+file);
            var m=new Slab(x,y,z);
            m.cells=r.ReadBytes(x*y*z); m.rgb=r.ReadBytes(768);
            return m;
        }
    }
    public void Write(string file) {
        string tmp=file+Guid.NewGuid().ToString("N");
        using(var w=new BinaryWriter(File.Create(tmp))) {
            w.Write(X); w.Write(Y); w.Write(Z); w.Write(cells); w.Write(rgb);
        }
        if(File.Exists(file)) File.Replace(tmp,file,null); else File.Move(tmp,file);
    }
}

// Original geometry. Coordinates correspond to the stock goblin's limb pivots.
// Each stamp is a row across Y at a constant X and height Z.
class Infantry : Slab {
    const string Keys="0123456789ABCDEF";
    static readonly string[] Paint={
        "141018","28242C","3C3840","50505C","686870","848088","ACA898","ECE0BC",
        "401C1C","682C24","903C28","AC5840","38241C","583824","805430","B48850"
    };
    void Row(int x,int z,string pattern) {
        int start=(Y-pattern.Length)/2;
        for(int j=0;j<pattern.Length;j++) {
            int i=Index(x,start+j,z);
            if(i>=0 && pattern[j]!='.') cells[i]=(byte)Keys.IndexOf(pattern[j]);
        }
    }
    void Rows(int x,int top,params string[] rows) {
        foreach(string p in rows) Row(x,top++,p);
    }
    public Infantry(string part,Slab reference) : base(reference.X,reference.Y,reference.Z) {
        for(int i=0;i<Paint.Length;i++) SetColor(i,ColorTranslator.FromHtml("#"+Paint[i]));
        bool left=part.Contains("Left");
        int mid=X/2;
        if(part.StartsWith("Head")) {
            // Flared crest, cheek guards, narrow eye slit and a russet jaw.
            Rows(mid,0,"566676665","543373345","4444444");
            Rows(mid-1,0,"3444443","2333332","34343");
            for(int x=mid-2;x<=mid+1;x++)
                Rows(x,2,"34443","23332","21112","28982","29992","11111");
            Rows(mid-3,3,"222","111","111","101","1");
            Rows(mid+1,1,"23432","44544","33433","20002","39993","37973","989");
            Rows(mid+2,2,"34543","45454","20002","49994","37973","9A9");
            Rows(mid+3,3,"55655","00400","42524","3...3","A9A");
            if(X==9) Rows(8,5,"3");
        } else if(part.StartsWith("Torso")) {
            for(int x=1;x<=4;x++) Rows(x,0,"111","23332","3333333","3333333",
                "3333333","23332","23332","11111","CDDDC","CDEDC","DCD");
            Rows(2,1,"345444543","54233333245","43233333234","32.....23");
            Rows(3,1,"445555544","45344444354","34233333243","32.....23");
            Rows(4,1,"2433342","442111244","334444433","2344432","2444322","23332","22222","CDDDC","C232C","121");
            Rows(5,2,"2333332","3437343","3377733","2377322","32223","DEFED","C343C","232","2");
            Rows(0,2,"22322","33333","23332","232","222","CDC","CDC");
        } else if(part.StartsWith("Leg")) {
            for(int x=1;x<=3;x++) Rows(x,0,"CCC","DCD","889","999","232","333","222","111","000");
            Rows(3,3,"A99","454","343","232","221","111");
            Rows(4,7,"222","111");
            Rows(0,6,"1","11.","11.");
            if(left) Mirror();
        } else if(part.Contains("Bent")) {
            Rows(0,0,"43.","32.","9..","A9.");
            Rows(1,0,"54.","43.","A9.","33.",".2.");
            Rows(2,3,"34.",".2.");
            Rows(3,3,".ED",".98");
            Rows(4,3,".A9",".99");
            if(left) Mirror();
        } else {
            Rows(0,1,".3",".9","89");
            Rows(1,0,"44","32","9A","A9","33","2.");
            Rows(2,0,"55","43","9.","..","54","32","ED","98");
            Rows(3,6,"A9","99");
            if(left) Mirror();
        }
    }
    void Mirror() {
        var original=(byte[])cells.Clone();
        for(int x=0;x<X;x++) for(int y=0;y<Y;y++) for(int z=0;z<Z;z++)
            cells[Index(x,y,z)]=original[Index(x,Y-1-y,z)];
    }
}
