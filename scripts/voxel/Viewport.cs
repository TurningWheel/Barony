using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;

struct Hit {
    public string part;
    public int index, adjacent;
}

// Orthographic pixel rasterizer with a depth and picking buffer shared by the two views.
class Viewport {
    public int width,height;
    public Hit[] hits;
    int[] pixels;
    double[] depth;
    double[] u,v,n;
    double scale,center;
    public void Frame(double span,double z) {
        scale*=Math.Min(width/span,height/span)/Math.Min(width/21.0,height/26.0);
        center=z;
    }
    public Viewport(int w,int h,double angle,double elevation,double zoom,bool solo) {
        width=w; height=h;
        pixels=new int[w*h]; depth=new double[w*h]; hits=new Hit[w*h];
        for(int i=0;i<pixels.Length;i++) pixels[i]=unchecked((int)0xff101218);
        double c=Math.Cos(angle),s=Math.Sin(angle),a=Math.Cos(elevation),b=Math.Sin(elevation);
        u=new[]{-s,-c,0.0}; v=new[]{c*b,-s*b,a}; n=new[]{c*a,-s*a,-b};
        scale=Math.Min(w/(solo?17.0:21.0),h/(solo?17.0:26.0))*zoom;
        if(Project.Beast && !solo) scale=Math.Min(w/66.0,h/42.0)*zoom;
        center=solo?0:4.5;
        if(Project.Dwarves && !solo) {
            scale=Math.Min(w/24.0,h/31.0)*zoom;
            center=Project.Guard?5:6;
        }
    }
    public void Draw(Dictionary<string,Slab> models,string solo,bool bent,bool alternate) {
        if(solo!=null) {
            var m=models[solo];
            if(Project.Beast || Project.Dwarves) scale*=15.0/Math.Max(m.X,Math.Max(m.Y,m.Z));
            Part(solo,m,0,0,0); return;
        }
        if(Project.Dwarves) {
            bool guard=models.ContainsKey("Head_F");
            center=guard?5:6;
            string head=guard && alternate?"Head_F":"Head";
            // opengl.cpp scales both entity and focal offsets by two.
            Part(head,models[head],0,0,-3);
            Part("Torso",models["Torso"],-.5,0,guard?4:5);
            foreach(string side in new[]{"Left","Right"}) {
                int sign=side=="Right"?1:-1;
                string leg="Leg"+side,arm="Arm"+side+(guard && bent?"Bent":"");
                Part(leg,models[leg],guard?-.5:.5,sign*(guard?1.8:2),guard?12:14);
                if(guard) Part(arm,models[arm],bent?1.6:-1.4,sign*(bent?4.5:4),bent?3.2:5.2);
                else Part(arm,models[arm],-.4,sign*4.5,6);
            }
            return;
        }
        if(Project.Beast) {
            // monster_cockatrice.cpp, standing offsets converted to voxel units.
            Part("Head",models["Head"],2,0,0);
            Part("Torso",models["Torso"],-5,0,7.5);
            foreach(string side in new[]{"Left","Right"}) {
                int sign=side=="Right"?1:-1;
                Part("Leg"+side,models["Leg"+side],-2,sign*2,14);
                Part("Arm"+side,models["Arm"+side],.25,sign*5.3,5.75);
                if(alternate) continue;
                double yaw=bent?sign*Math.PI/3:0;
                // Transform camera basis into wing space around the shoulder joint.
                var oldU=u;var oldV=v;var oldN=n;
                u=Rotate(u,yaw);v=Rotate(v,yaw);n=Rotate(n,yaw);
                double[] joint=Rotate(new[]{-5.0,sign*2.0},yaw);
                Part("Wing"+side,models["Wing"+side],joint[0]+.5,joint[1]+sign*2,2);
                u=oldU;v=oldV;n=oldN;
            }
            return;
        }
        string suffix=alternate?"_F":"", bend=bent?"Bent":"";
        Part("Head"+suffix,models["Head"+suffix],0,0,-1.75);
        Part("Torso"+suffix,models["Torso"+suffix],-.5,0,4);
        foreach(string side in new[]{"Left","Right"}) {
            int sign=side=="Right"?1:-1;
            string leg="Leg"+side+suffix, arm="Arm"+side+bend;
            Part(leg,models[leg],.5,2*sign,10);
            Part(arm,models[arm],bent?.35:-.4,5.15*sign,bent?2.25:3);
        }
    }
    static double[] Rotate(double[] a,double angle) {
        double c=Math.Cos(angle),s=Math.Sin(angle);
        return new[]{c*a[0]+s*a[1],-s*a[0]+c*a[1],a.Length>2?a[2]:0};
    }
    // Front elevation of a standard gnome, including its short loafer models.
    public void DrawGnome(string root) {
        center=0;
        Func<string,Slab> load=path=>Slab.Read(System.IO.Path.Combine(root,path+".vox"));
        Part("Head",load("creatures/gnome/gnome_head"),0,0,-3.5);
        Part("Torso",load("creatures/gnome/gnome_torso"),-1.03,0,3);
        foreach(string side in new[]{"left","right"}) {
            int sign=side=="right"?1:-1;
            Part("Leg"+side,load("items/short/leg"+side+"-loafer_short"),-.5,sign*1.9,8.5);
            Part("Arm"+side,load("creatures/gnome/gnome_"+side+"arm"),-1.3,sign*5.1,4.5);
        }
    }
    public int PixelHeight() {
        int first=Array.FindIndex(hits,h=>h.part!=null);
        int last=Array.FindLastIndex(hits,h=>h.part!=null);
        return first<0?0:last/width-first/width+1;
    }
    public void Part(string part,Slab m,double ox,double oy,double oz) {
        for(int x=0;x<m.X;x++) for(int y=0;y<m.Y;y++) for(int z=0;z<m.Z;z++) {
            int index=m.Index(x,y,z);
            if(m.cells[index]==255) continue;
            double X=x+ox-(m.X-1)*.5,Y=y+oy-(m.Y-1)*.5,Z=z+oz-(m.Z-1)*.5-center;
            double sx=width*.5+(u[0]*X+u[1]*Y)*scale;
            double sy=height*.5+(v[0]*X+v[1]*Y+v[2]*Z)*scale;
            double d=100+n[0]*X+n[1]*Y+n[2]*Z;
            Color color=m.ColorAt(m.cells[index]);
            for(int k=0;k<3;k++) {
                if(Math.Abs(n[k])<.00001) continue;
                int sign=Math.Sign(n[k]);
                int next=m.Index(x+(k==0?sign:0),y+(k==1?sign:0),z+(k==2?sign:0));
                if(next>=0 && m.cells[next]!=255) continue;
                double light=k==2?(sign<0?1.14:.52):(k==0?1:.76);
                int rgb=Color.FromArgb(Math.Min(255,(int)(color.R*light)),Math.Min(255,(int)(color.G*light)),Math.Min(255,(int)(color.B*light))).ToArgb();
                Face(sx+u[k]*scale*sign*.5,sy+v[k]*scale*sign*.5,d+n[k]*sign*.5,k,rgb,
                    new Hit{part=part,index=index,adjacent=next});
            }
        }
    }
    void Face(double cx,double cy,double d,int axis,int rgb,Hit hit) {
        int i=(axis+1)%3,j=(axis+2)%3;
        double det=(u[i]*v[j]-u[j]*v[i])*scale;
        double rx=scale*.5*(Math.Abs(u[i])+Math.Abs(u[j])),ry=scale*.5*(Math.Abs(v[i])+Math.Abs(v[j]));
        int x0=Math.Max(0,(int)(cx-rx)),y0=Math.Max(0,(int)(cy-ry));
        int x1=Math.Min(width-1,(int)(cx+rx)),y1=Math.Min(height-1,(int)(cy+ry));
        for(int y=y0;y<=y1;y++) for(int x=x0;x<=x1;x++) {
            double dx=x+.5-cx,dy=y+.5-cy;
            double a=(dx*v[j]-dy*u[j])/det,b=(dy*u[i]-dx*v[i])/det;
            if(Math.Abs(a)>.500001||Math.Abs(b)>.500001) continue;
            int pos=y*width+x;
            double t=d+a*n[i]+b*n[j];
            if(t<depth[pos]) continue;
            depth[pos]=t; pixels[pos]=rgb; hits[pos]=hit;
        }
    }
    public void Paint(Graphics g,Rectangle rect) {
        using(var bmp=new Bitmap(width,height,PixelFormat.Format32bppArgb)) {
            var data=bmp.LockBits(new Rectangle(0,0,width,height),ImageLockMode.WriteOnly,bmp.PixelFormat);
            Marshal.Copy(pixels,0,data.Scan0,pixels.Length);
            bmp.UnlockBits(data);
            g.InterpolationMode=InterpolationMode.NearestNeighbor;
            g.PixelOffsetMode=PixelOffsetMode.Half;
            g.DrawImage(bmp,rect,0,0,width,height,GraphicsUnit.Pixel);
        }
    }
}
