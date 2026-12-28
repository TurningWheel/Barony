using System;
using System.Drawing;

// Both NPCs wear cloth. Slots 1-4 are hair, 5-7 skin, 8-A fabric,
// B-C plain leather, D-E beard ties and F the eye glint.
sealed class Dwarf : Slab {
    readonly bool guard;
    static readonly string[] Trader={
        "1C1010","341C18","583024","80482C","AC6840","AC583C","DC8860","F8BC88",
        "20243C","30446C","506898","301C1C","603C30","746058","BCAC98","F8E4CC"
    };
    static readonly string[] Warden={
        "1C1010","301C18","502C20","74402C","A8603C","A45038","D48058","F0AC78",
        "341C24","602830","903C38","2C1C1C","58382C","746058","BCAC98","F8E4CC"
    };
    static int[] Size(string part) {
        if(part.StartsWith("Head")) return new[]{13,11,27};
        if(part=="Torso") return new[]{9,13,13};
        if(part.StartsWith("Leg")) return new[]{7,4,9};
        if(part.EndsWith("Bent")) return new[]{9,6,7};
        return new[]{7,6,9};
    }
    public Dwarf(string part,bool isGuard):this(part,isGuard,Size(part)) {}
    Dwarf(string part,bool isGuard,int[] size):base(size[0],size[1],size[2]) {
        guard=isGuard;
        var palette=guard?Warden:Trader;
        for(int i=0;i<16;i++) SetColor(i,ColorTranslator.FromHtml("#"+palette[i]));
        if(part.StartsWith("Head")) Head(part.EndsWith("_F"));
        else if(part=="Torso") Coat();
        else if(part.StartsWith("Leg")) Boot();
        else Arm(part.EndsWith("Bent"));
        if(part.Contains("Left")) {
            for(int x=0;x<X;x++) for(int y=0;y<Y/2;y++) for(int z=0;z<Z;z++) {
                int a=Index(x,y,z),b=Index(x,Y-1-y,z);
                byte c=cells[a];cells[a]=cells[b];cells[b]=c;
            }
        }
    }
    // Periods leave the deeper layer exposed.
    void Rows(int x,int top,params string[] rows) {
        foreach(string row in rows) {
            for(int j=0;j<row.Length;j++) {
                if(row[j]=='.') continue;
                int i=Index(x,(Y-row.Length)/2+j,top);
                if(i<0) throw new InvalidOperationException("Dwarf stamp outside grid");
                cells[i]=(byte)"0123456789ABCDEF".IndexOf(row[j]);
            }
            top++;
        }
    }
    void Head(bool alt) {
        // The merchant origin sits a voxel higher. Offset the two crowns
        // equally above the floor without moving the engine's joint pivots.
        int t=guard?11:12;
        for(int x=2;x<=8;x++) {
            Rows(x,t+1,"2233322","233223332","323222323","232222232",
                "232555232","132666231","232666232","123222321","2121212");
        }
        // Swept-back crown, temples and long loose locks behind the shoulders.
        for(int x=4;x<=7;x++) Rows(x,t,"23332");
        for(int x=4;x<=6;x++) Rows(x,t-1,"23232");
        Rows(7,t,"34343");
        Rows(8,t+1,"34343","3366633","2267762");
        Rows(1,t+2,"3323233","323323323","223232232","232232323",
            "322323232","221323223","132232321","121323211","2212121","1.121.1");
        Rows(2,t+9,"323222323","212312212","12.2.21",".1...1.");
        Rows(3,t+9,"212121212","12.....21");
        Rows(9,t+2,"32.6.23","236776632","266666662","230676032",
            "325676523","232555232","223222322","132323231","2222222");
        // Deep-set eyes, heavy brows, broad nose and parted moustache.
        Rows(10,t+4,".321.123.",".2F070F2.","23.777.32","322232223",
            "243101342","232313232","122232221","2132312","23222");
        Rows(11,t+5,"6","676","343.343","42.1.24","3.232.3",
            "D.343.D","2.232.2","32323","232");
        Rows(12,t+6,"7","3.3","2...2","3","232","343","232","2");
        // Paired side braids and a longer centre plait. Small pale ties only.
        Rows(10,t+9,"D2.....2D","23.....32","2.......2");
        Rows(11,t+9,"3.....3","E.....E","2.....2","4.....4");
        Rows(11,t+13,"232","1");
        Rows(12,t+13,alt?"323":"D","2");
        if(alt) Rows(10,t+10,".3322233.","2323232","32323");
    }
    void Coat() {
        // Plain long-sleeved tunic and a narrow woven sash.
        for(int x=1;x<=6;x++) {
            Rows(x,3,"8888888","899999998","899999998","899999998",
                "899999998","888888888","BBBBBBBBB","899999998","899999998","888888888");
        }
        Rows(0,5,"8999998","899999998","898999898","888888888","BBBBBBBBB","898999898","898999898","888888888");
        Rows(7,4,"899888998","99A888A99","999A8A999","8999A9998",
            "899989998","BBBBCBBBB","899989998","898999898","888...888");
        if(!guard) Rows(8,9,".BCB.....",".CCC.....",".BBB.....");
    }
    void Boot() {
        int t=guard?1:0;
        for(int x=1;x<=4;x++) Rows(x,t,".888",".888",".888",".BBB",".CBC",".BBB",".BCB",".000");
        Rows(5,t+3,".BCB",".BCB",".BBB",".CCC",".000");
        Rows(6,t+5,".CCC",".BBB",".000");
    }
    void Arm(bool bent) {
        for(int x=1;x<=4;x++) {
            Rows(x,1,".9999.",".99A9.",".9999.",".8989.");
            if(!bent) Rows(x,5,".9999.","..88..","..66..","..55..");
        }
        if(bent) {
            for(int x=3;x<=6;x++) Rows(x,3,".999",".999",".888");
            Rows(6,3,".888",".888",".888");
            Rows(7,3,".666",".767",".555");Rows(8,4,".66.",".55.");
        } else {
            Rows(4,5,"..999.","..888.","..766.","..656.");
            Rows(5,7,"..767.","..566.");
        }
    }
}
