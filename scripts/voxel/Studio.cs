using System;
using System.IO;
using System.Linq;
using System.Drawing;
using System.Windows.Forms;
using System.Diagnostics;
using System.Collections.Generic;

class Studio : Form {
    readonly Project p;
    readonly Color accent=Color.FromArgb(244,184,94),ink=Color.FromArgb(24,27,34),muted=Color.FromArgb(167,176,193);
    double angle=.53,elevation=.3,zoom=1;
    int tool=0,swatch=5;
    bool dirty,drag;
    string active="Head";
    Point start,last;
    Viewport viewport;
    Rectangle right;
    ComboBox parts,skins;
    CheckBox solo,bent,alternate;
    Button[] tools=new Button[4],chips=new Button[16];
    Label status,info;
    Stack<Action> undo=new Stack<Action>();
    Label TextAt(string text,int x,int y,int width,int height,Color color) {
        Label l=new Label{Text=text,Location=new Point(x,y),Size=new Size(width,height),ForeColor=color,TextAlign=ContentAlignment.MiddleLeft};
        Controls.Add(l);return l;
    }
    Button Btn(string text,int x,int y,int w,int h,Action onClick) {
        var b=new Button{Text=text,Location=new Point(x,y),Size=new Size(w,h),FlatStyle=FlatStyle.Flat,
            BackColor=Color.FromArgb(47,53,65),Cursor=Cursors.Hand,TabStop=false};
        b.FlatAppearance.BorderSize=0;
        b.Click+=delegate { Safe(onClick); };
        Controls.Add(b); return b;
    }
    void Safe(Action a) {
        try {a();} catch(Exception ex) {MessageBox.Show(this,ex.Message,"Voxel Studio");}
    }
    CheckBox Check(string label,int y) {
        var c=new CheckBox{Text=label,Location=new Point(20,y),Size=new Size(216,25)};
        c.CheckedChanged+=delegate { Invalidate(); };
        Controls.Add(c);return c;
    }
    public Studio(Project project) {
        p=project;
        Text="Barony Voxel Studio  /  "+Project.Title;
        if(Project.Beast) angle=.69;
        AutoScaleMode=AutoScaleMode.None; DoubleBuffered=true; KeyPreview=true;
        BackColor=ink; ForeColor=Color.WhiteSmoke; Font=new Font("Segoe UI",10);
        MinimumSize=new Size(900,690); ClientSize=new Size(1170,718);
        StartPosition=FormStartPosition.CenterScreen;
        TextAt("VOXEL  /  STUDIO",18,16,220,34,accent).Font=new Font("Segoe UI",15,FontStyle.Bold);
        if(Project.Skins) {
            skins=new ComboBox{DropDownStyle=ComboBoxStyle.DropDownList,Location=new Point(20,54),Width=212};
            skins.Items.AddRange(p.catalog.names);
            Controls.Add(skins);
        } else TextAt(Project.Dwarves?(Project.Guard?"GUARD":"MERCHANT"):Project.Beast?"FELL BEAST   /   FLIGHT":"URUK-HAI   /   INFANTRY",20,53,Project.Dwarves?100:224,24,muted);
        parts=new ComboBox{DropDownStyle=ComboBoxStyle.DropDownList,Location=new Point(20,93),Width=212};
        if(!Project.Skins) parts.Items.AddRange(Project.Parts); Controls.Add(parts);
        info=TextAt("",20,120,216,24,muted);
        solo=Check("Isolate selected part",150);
        bent=Check(Project.Beast?"Sweep wings back":"Bent arms",177);
        alternate=Check(Project.Beast?"Hide wings":"Alternate body  (_F)",204);
        if(Project.Dwarves) {
            bent.Visible=alternate.Visible=Project.Guard;
            alternate.Text="Alternate head";
            Btn(Project.Guard?"Open merchant":"Open guard",124,49,108,30,delegate {
                Process.Start(Application.ExecutablePath,Project.Guard?"":"--guard");
            });
        }
        parts.SelectedIndexChanged+=delegate {
            if(parts.SelectedIndex<0) return;
            if(Project.Skins) {
                int index=parts.SelectedIndex;
                active=p.catalog.Keys(p.catalog.group)[index];
                if(!p.catalog.Whole) {
                    if(index==4 || index==10) bent.Checked=false;
                    if(index==5 || index==11) bent.Checked=true;
                    if(index==8 || index==9) alternate.Checked=index==9;
                }
                RefreshUI();
                return;
            }
            active=(string)parts.SelectedItem;
            if(Project.Beast) { if(active.StartsWith("Wing")) alternate.Checked=false; }
            else if(active.StartsWith("Arm")) bent.Checked=active.EndsWith("Bent");
            else if(!Project.Guard || active.StartsWith("Head")) alternate.Checked=active.EndsWith("_F");
            RefreshUI();
        };
        TextAt("TOOLS",20,240,216,24,muted);
        for(int i=0;i<4;i++) {
            int j=i;
            tools[i]=Btn(new[]{"Paint","Add","Erase","Pick"}[i],20+(i%2)*108,269+i/2*36,104,32,delegate{tool=j;RefreshUI();});
        }
        TextAt("PART PALETTE",20,348,216,24,muted);
        for(int i=0;i<16;i++) {
            int j=i;
            chips[i]=Btn("",20+(i%8)*27,376+i/8*28,24,25,delegate {swatch=j;RefreshUI();});
            chips[i].FlatAppearance.BorderColor=Color.White;
        }
        Btn("Edit swatch",20,438,104,32,ChangeColor);
        Btn("Undo",128,438,104,32,Undo);
        Btn("Reset camera",20,478,212,32,delegate{angle=Project.Beast?.69:.53;elevation=.3;zoom=1;Invalidate();});
        Btn("Save VOX",20,520,104,34,Save);
        Btn("Files",128,520,104,34,delegate{Process.Start(Project.Work);});
        var play=Btn("Save + play test",20,565,212,40,Play);
        play.BackColor=accent;play.ForeColor=ink;
        status=TextAt("Click the right model to edit.",253,ClientSize.Height-44,ClientSize.Width-275,32,accent);
        status.Anchor=AnchorStyles.Bottom|AnchorStyles.Left|AnchorStyles.Right;
        if(Project.Skins) {
            play.Visible=false;
            bent.Text="Bend sword arm";
            alternate.Text="Show polearm";
            bent.Checked=true;
            skins.SelectedIndexChanged+=delegate {
                var c=p.catalog;
                c.group=skins.SelectedIndex;
                Text="Barony Voxel Studio  /  "+skins.Text+"  /  68 models";
                solo.Visible=bent.Visible=alternate.Visible=!c.Whole;
                solo.Checked=alternate.Checked=false;
                zoom=1;
                viewport=null;
                parts.Items.Clear();
                foreach(string key in c.Keys(c.group)) parts.Items.Add(c.Caption(int.Parse(key)));
                parts.SelectedIndex=0;
            };
            skins.SelectedIndex=0;
        } else parts.SelectedIndex=0;
        ResizeRedraw=true;
        FormClosing+=delegate(object sender,FormClosingEventArgs e) {
            if(!dirty) return;
            var result=MessageBox.Show(this,Project.Skins?"Save all changed monster skins?":"Save changes to the "+Project.Title+"?","Voxel Studio",MessageBoxButtons.YesNoCancel);
            if(result==DialogResult.Yes) { Safe(Save);e.Cancel=dirty; }
            if(result==DialogResult.Cancel) e.Cancel=true;
        };
    }
    void RefreshUI() {
        var m=p.custom[active];
        info.Text=String.Format("{0} x {1} x {2}    /    {3} voxels",m.X,m.Y,m.Z,m.cells.Count(b=>b!=255));
        for(int i=0;i<16;i++) {
            chips[i].BackColor=m.ColorAt(i);chips[i].FlatAppearance.BorderSize=i==swatch?2:0;
        }
        for(int i=0;i<4;i++) tools[i].ForeColor=i==tool?accent:Color.White;
        Invalidate();
    }
    void Save() {
        p.Save();dirty=false;
        status.Text=Project.Skins?"Saved changed skin files. Restart the game to see edits.":"Saved "+Project.Parts.Length+" native parts in "+Project.Work;
        p.Preview();
    }
    void Play() {
        Save();
        string script=Path.GetFullPath(Path.Combine(Project.Root,@"..\..\Barony\scripts\VoxelStudio.ps1"));
        Process.Start(new ProcessStartInfo("powershell.exe","-NoProfile -ExecutionPolicy Bypass -File \""+script+"\" -Play"+(Project.Dwarves?" -Dwarves":Project.Beast?" -FellBeast":"")){
            UseShellExecute=false,CreateNoWindow=true});
        status.Text="Preparing runtime-voxel. Close the test game before relaunching.";
    }
    void ChangeColor() {
        var m=p.custom[active];int i=swatch;
        using(var dlg=new ColorDialog{FullOpen=true,Color=m.ColorAt(i)}) {
            if(dlg.ShowDialog(this)!=DialogResult.OK) return;
            var old=m.ColorAt(i);undo.Push(delegate{m.SetColor(i,old);});
            m.SetColor(i,dlg.Color);Changed();
        }
    }
    void Changed() {dirty=true;status.Text="Unsaved changes    /    Ctrl+S to save    /    Ctrl+Z to undo";RefreshUI();}
    void Undo() {if(undo.Count>0) {undo.Pop()();Changed();}}
    protected override bool ProcessCmdKey(ref Message msg,Keys keys) {
        if(keys==(Keys.Control|Keys.Z)) {Undo();return true;}
        if(keys==(Keys.Control|Keys.S)) {Safe(Save);return true;}
        return base.ProcessCmdKey(ref msg,keys);
    }
    protected override void OnPaint(PaintEventArgs e) {
        base.OnPaint(e);
        int width=(ClientSize.Width-276)/2;
        var g=e.Graphics;
        using(var title=new Font("Segoe UI",13,FontStyle.Bold))
        using(var subtle=new SolidBrush(muted)) {
            for(int i=0;i<2;i++) {
                Rectangle r=new Rectangle(254+i*(width+6),78,width,ClientSize.Height-132);
                g.DrawString(Project.Skins?(i==0?p.catalog.Reference:skins.Text):(i==0?Project.Reference:Project.Title),title,Brushes.White,r.X,16);
                g.DrawString(i==0?"Reference   /   read only":"Prototype   /   editable",Font,subtle,r.X,46);
                var view=new Viewport(r.Width/3,r.Height/3,angle,elevation,zoom,solo.Checked && !Project.Skins);
                if(Project.Skins) p.catalog.Draw(view,i==0?p.original:p.custom,active,solo.Checked,bent.Checked,alternate.Checked);
                else view.Draw(i==0?p.original:p.custom,solo.Checked?active:null,bent.Checked,alternate.Checked);
                view.Paint(g,r);
                if(i==1) {viewport=view; right=r;}
            }
            g.DrawString("Drag to turn   /   Wheel to zoom",Font,subtle,18,615);
        }
    }
    protected override void OnMouseWheel(MouseEventArgs e) {
        zoom=Math.Max(.5,Math.Min(3,zoom*Math.Pow(1.12,e.Delta/120.0)));Invalidate();
    }
    protected override void OnMouseDown(MouseEventArgs e) {
        if(e.X<250) return;
        start=last=e.Location;drag=false;Capture=true;ActiveControl=null;
    }
    protected override void OnMouseMove(MouseEventArgs e) {
        if(!Capture||e.Button==MouseButtons.None) return;
        if(Math.Abs(e.X-start.X)+Math.Abs(e.Y-start.Y)>3) drag=true;
        if(!drag) return;
        angle+=(e.X-last.X)*.012;elevation=Math.Max(-1.57,Math.Min(1.57,elevation+(e.Y-last.Y)*.012));
        last=e.Location;Invalidate();
    }
    protected override void OnMouseUp(MouseEventArgs e) {
        Capture=false;
        if(drag||!right.Contains(e.Location)||viewport==null) return;
        int x=(e.X-right.X)*viewport.width/right.Width, y=(e.Y-right.Y)*viewport.height/right.Height;
        Edit(viewport.hits[y*viewport.width+x],e.Button==MouseButtons.Right?3:tool);
    }
    void Edit(Hit h,int action) {
        if(h.part==null) return;
        if(Project.Skins) parts.SelectedIndex=Array.IndexOf(p.catalog.Keys(p.catalog.group),h.part);
        else parts.SelectedItem=h.part;
        var m=p.custom[active];
        if(action==3) {swatch=m.cells[h.index]; RefreshUI(); status.Text="Picked color from "+active;return;}
        int i=action==1?h.adjacent:h.index;
        if(i<0) {status.Text="Grid edge. Rotate to another face or paint inside the part.";return;}
        if(action==2 && m.cells.Count(b=>b!=255)==1) {status.Text="Each part needs at least one voxel.";return;}
        byte old=m.cells[i];
        undo.Push(delegate{m.cells[i]=old;});
        m.cells[i]=action==2?(byte)255:(byte)swatch;Changed();
    }
    // Exercise editing against real rendered faces, without writing any edits to disk.
    public void CheckEditing() {
        using(var image=new Bitmap(Width,Height)) {
            DrawToBitmap(image,new Rectangle(Point.Empty,Size));
            if(Project.Skins) {
                for(int g=skins.Items.Count-1;g>=0;g--) {
                    skins.SelectedIndex=g;
                    DrawToBitmap(image,new Rectangle(Point.Empty,Size));
                    if(!viewport.hits.Any(h=>h.part==active)) throw new Exception("Missing model "+skins.Text);
                }
            }
            var hit=viewport.hits.First(h=>h.part==(Project.Skins?active:"Head") && h.adjacent>=0);
            var m=p.custom[hit.part];
            var before=(byte[])m.cells.Clone();
            Edit(hit,3);
            if(swatch!=before[hit.index]) throw new Exception("Color pick failed");
            swatch=(swatch+1)%16;
            Edit(hit,0);
            if(m.cells[hit.index]!=swatch) throw new Exception("Paint failed");
            Edit(hit,1);
            if(m.cells[hit.adjacent]!=swatch) throw new Exception("Add failed");
            Edit(hit,2);
            if(m.cells[hit.index]!=255) throw new Exception("Erase failed");
            Undo(); Undo(); Undo();
            if(!before.SequenceEqual(m.cells)) throw new Exception("Undo failed");
        }
    }
}
