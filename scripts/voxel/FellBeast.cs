using System;
using System.Drawing;

// Slab coordinates are local to each moving part. Keep the empty padding:
// the engine rotates each grid about the stock cockatrice limb origin.
sealed class FellBeast : Slab {
    static readonly string[] Colors={
        "100C18","181824","242838","303C50","48546C","607088","8490A0","A4A8AC",
        "302C3C","484054","64586C","803440","C05C48","FCAC38","D4C4A4","F8E4C0"
    };
    static int[] Size(string part) {
        if(part=="Head") return new[]{35,7,15};
        if(part=="Torso") return new[]{51,9,21};
        if(part.StartsWith("Wing")) return new[]{15,49,17};
        if(part.StartsWith("Leg")) return new[]{11,5,11};
        return new[]{9,5,13};
    }
    public FellBeast(string part):this(part,Size(part)) {}
    FellBeast(string part,int[] size):base(size[0],size[1],size[2]) {
        for(int i=0;i<Colors.Length;i++) SetColor(i,ColorTranslator.FromHtml("#"+Colors[i]));
        if(part=="Head") Head();
        else if(part=="Torso") Body();
        else if(part.StartsWith("Wing")) Wing();
        else if(part.StartsWith("Leg")) Foot();
        else Forelimb();
        if(part.EndsWith("Left")) {
            for(int x=0;x<X;x++) for(int y=0;y<Y/2;y++) for(int z=0;z<Z;z++) {
                int a=Index(x,y,z),b=Index(x,Y-1-y,z);
                byte c=cells[a];cells[a]=cells[b];cells[b]=c;
            }
        }
    }
    // X goes from tail to nose. Signed Y is measured from the middle of the part.
    void Put(int x,int y,int z,int color) {
        int index=Index(x,Y/2+y,z);
        if(index<0) throw new InvalidOperationException("Outside slab: "+x+","+y+","+z);
        cells[index]=(byte)color;
    }
    void Band(int x,int z,string row) {
        for(int j=0;j<row.Length;j++)
            if(row[j]!='.') Put(x,j-row.Length/2,z,"0123456789ABCDEF".IndexOf(row[j]));
    }
    void Slice(int x,int z,params string[] rows) {
        foreach(string row in rows) Band(x,z++,row);
    }
    void Head() {
        // Curved neck with pale ventral scutes and a broken line of swept spines.
        for(int x=12;x<=26;x++) {
            int z=Math.Max(6,12-(x-12)*2/3);
            Slice(x,z-2,"343","24442","23432","45554",x%3==0?"676":"565");
            if(x%3==1 && x<25) { Put(x,0,z-3,2);Put(x-1,0,z-4,3);Put(x,0,z-4,3); }
        }
        for(int x=26;x<=30;x++) {
            Slice(x,3,"344","34543","2344432","1233321","23332","34443","565");
        }
        // Horns, brow, eyes and flared corners of the jaw.
        foreach(int s in new[]{-1,1}) {
            for(int i=0;i<4;i++) {
                Put(27-i,2*s,4-i/2,3);
                Put(27-i,2*s,3-i/2,i==3?6:4);
            }
            Put(29,3*s,5,5); Put(30,3*s,5,4);
            Put(29,3*s,6,0); Put(30,3*s,6,13);
            Put(29,2*s,9,2); Put(29,2*s,10,2);
            Put(28,2*s,10,3); Put(28,2*s,11,2);
            Put(28,2*s,12,2); Put(27,2*s,12,3);
        }
        for(int x=31;x<=34;x++) {
            Slice(x,5,"454","34443","23332");
            int low=x<33?9:10;
            Band(x,low,x==34?"343":"33433");
            Band(x,low-1,x==33?"E.B.E":"1BBB1");
            if(x==31 || x==34) Band(x,8,"F...F");
            if(x==32) Band(x,8,".1B1.");
        }
        Band(34,6,"20302"); Band(34,7,"23C32");
        Band(34,9,".2B2.");
    }
    void Body() {
        // Torso origin (-5,0,7.5), local centre (25,4,10).
        for(int x=18;x<=30;x++) {
            int r=x<20?2:x<22?3:x>28?3:4;
            int top=x<22?8:6;
            for(int z=top;z<=14;z++) {
                int w=Math.Max(1,r-(z==top?2:z==top+1?1:z>11?z-11:0));
                for(int y=-w;y<=w;y++) {
                    int color=z>=12?(z==14?6:5):z<8?3:2;
                    if(Math.Abs(y)==w && (x+z)%4==0) color++;
                    Put(x,y,z,color);
                }
            }
            if(x%3==1) {
                for(int z=top-3;z<top;z++) Put(x,0,z,2);
                Put(x-1,0,top-3,4);
            }
        }
        for(int x=29;x<=32;x++) Slice(x,7,"333","23432","23432","45554","565");
        // Curled, diminishing tail ends in a dark barbed point.
        int[] tail={14,14,15,16,17,17,18,18,18,18,17,17,16,15,14,13,12,11,11};
        for(int x=0;x<tail.Length;x++) {
            int z=tail[x];
            if(x<10) {Put(x,0,z,3);if(x>0) Put(x,0,z+1,2);}
            else if(x<15) Slice(x,z-1,"2","343","5");
            else Slice(x,z-2,"2","232","343","454","5");
        }
    }
    void Wing() {
        // Each column is a spanwise station. Raised knuckle, three membrane
        // bays and a tapering, hooked tip. Positive Y is the right wing.
        int[] ridge={8,7,6,5,4,3,2,2,1,1,2,2,3,3,4,4,5,5,6,6,7,7,8,9,10,11,12};
        int[] hem={12,13,14,13,12,11,11,12,14,16,14,12,11,10,10,11,12,14,15,13,12,11,11,11,12,13,14};
        for(int i=0;i<ridge.Length;i++) {
            int x=i<9?8+i/3:11-(i-9)/2, y=i-2;
            for(int z=ridge[i];z<=hem[i];z++) {
                int drop=z-ridge[i];
                int xx=x-drop/3;
                bool rib=i==9 || i==18 || i==26 || i+drop/3==9;
                int color=rib?2:(i<9?8:9);
                if(!rib && (drop==2 || z==hem[i]-1)) color=10;
                if(drop<2) color=drop==0?4:2;
                Put(xx,y,z,color);
                if(drop%3==0 && drop>0) Put(xx+1,y,z,color);
                if(drop<=1) Put(xx+1,y,z,3);
                if(i>0 && z==ridge[i] && ridge[i-1]!=z) Put(x,y-1,z,3);
            }
        }
        Put(12,7,0,5);Put(13,7,0,6);
    }
    void Foot() {
        for(int z=0;z<8;z++) {
            int x=5-z/3;
            Band(x,z,"232");Band(x+1,z,"343");
            if(z<4) Band(x+2,z,"233");
        }
        Slice(5,7,"23432","33333");
        foreach(int y in new[]{-2,0,2}) {
            int end=y==0?9:8;
            for(int x=5;x<=end;x++) Put(x,y,8, x==end?6:3);
            Put(end,y,9,7);Put(end-1,y,9,6);
        }
        Put(3,0,8,4);Put(2,0,8,6);Put(2,0,9,7);
    }
    void Forelimb() {
        // The cockatrice's swinging arms form a pair of folded shoulder hooks.
        for(int z=2;z<=7;z++) {
            int x=z<5?1:2;
            Band(x,z,".232.");Band(x+1,z,".343.");Put(x,-2,z,2);
        }
        Slice(3,7,"333","454","3");
        Put(4,0,8,5);Put(5,0,8,6);Put(5,0,7,7);
    }
}
