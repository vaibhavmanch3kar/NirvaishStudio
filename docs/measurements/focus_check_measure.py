import subprocess, sys, json
import numpy as np
def probe(p):
    o=subprocess.run(["ffprobe","-v","error","-select_streams","v:0","-show_entries","stream=width,height:format=duration","-of","json",p],capture_output=True,text=True).stdout
    j=json.loads(o); s=j["streams"][0]; return s["width"],s["height"],float(j["format"]["duration"])
def measure(g):
    g=g.astype(np.int32); h,w=g.shape
    mean=g.mean(); spread=g.std()/255
    dx=np.abs(g[:,:-1]-g[:,1:]).ravel(); dy=np.abs(g[:-1,:]-g[1:,:]).ravel()
    steps=np.bincount(np.concatenate([dx,dy]),minlength=256); remaining=steps.sum()//100; edge=0
    for s in range(255,-1,-1):
        remaining-=steps[s]
        if remaining<0: edge=s;break
    return mean/255,spread,edge/255
def frame(p,t,w,h,blur):
    sc=min(1,640/max(w,h)); ow=max(round(w*sc),2); oh=max(round(h*sc),2)
    vf=(f"gblur=sigma={blur}," if blur else "")+f"scale={ow}:{oh}:flags=bilinear,format=gray"
    r=subprocess.run(["ffmpeg","-v","error","-ss",str(t),"-i",p,"-frames:v","1","-vf",vf,"-f","rawvideo","-"],capture_output=True).stdout
    if len(r)<ow*oh: return None
    return np.frombuffer(r[:ow*oh],dtype=np.uint8).reshape(oh,ow)
if __name__=="__main__":
    n=int(sys.argv[1]); blurs=[0,4,8,16]
    for p in sys.argv[2:]:
        try: w,h,d=probe(p)
        except Exception as e: print("skip",p[-40:],e); continue
        rows={b:[] for b in blurs}
        for i in range(n):
            t=d*(i+0.5)/n
            for b in blurs:
                g=frame(p,t,w,h,b)
                if g is not None: rows[b].append(measure(g))
        print(f"\n{p[-45:]}  {w}x{h} {d:.0f}s")
        for b in blurs:
            a=np.array(rows[b]); 
            if not len(a): continue
            ratio=a[:,2]/np.maximum(a[:,1],1e-6)
            judged=a[:,1]>=0.08; soft=judged&(ratio<0.25)
            print(f" blur {b:>2}: n={len(a)} spread med {np.median(a[:,1]):.3f} detail med {np.median(a[:,2]):.3f} ratio min {ratio.min():.2f} med {np.median(ratio):.2f} max {ratio.max():.2f} | judged {judged.sum()} soft {soft.sum()}")
