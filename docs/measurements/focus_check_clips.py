import sys, numpy as np
from focus_check_measure import probe, frame, measure
tot=dict(clips=0,sharp_flag=0,b8=0,b16=0,frames=0,frame_flag=0,judged=0); mins=[]
for p in sys.argv[2:]:
    try: w,h,d=probe(p)
    except Exception: continue
    n=int(sys.argv[1]); seg=min(10.0,d/n)
    for i in range(n):
        start=(d-seg)*i/max(n-1,1)
        res={}
        for b in (0,8,16):
            ms=[]
            for pos in (0.2,0.5,0.8):
                g=frame(p,start+seg*pos,w,h,b)
                if g is not None: ms.append(measure(g))
            res[b]=ms
        if len(res[0])<3: continue
        if max(m[0] for m in res[0])<0.04 or sum(m[0] for m in res[0])/3<0.16: continue  # black/dark clips are reported as that instead
        soft=lambda ms: all(m[1]>=0.08 and m[2]<0.25*m[1] for m in ms)
        tot["clips"]+=1; tot["sharp_flag"]+=soft(res[0]); tot["b8"]+=soft(res[8]); tot["b16"]+=soft(res[16])
        for m in res[0]:
            tot["frames"]+=1
            if m[1]>=0.08:
                tot["judged"]+=1; r=m[2]/m[1]; mins.append(r); tot["frame_flag"]+=r<0.25
    print(p[-40:],tot,flush=True)
mins=np.array(mins); print("ratio percentiles 1,5,25,50:",np.percentile(mins,[1,5,25,50]).round(2), "min",mins.min().round(2))
