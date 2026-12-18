import zipfile,sys,pandas as pd
z=zipfile.ZipFile(sys.argv[1])
seen=set()
parts=[]
for f in z.infolist():
 if not f.filename.lower().endswith('.csv') or (f.CRC,f.file_size) in seen:continue
 seen.add((f.CRC,f.file_size))
 x=pd.read_csv(z.open(f),usecols=[1,6,16,17,19,20])
 x.columns=['station','district','lat','lon','time','v']
 x.time=pd.to_datetime(x.time,format='%d-%m-%Y %H:%M')
 print(f.filename,len(x),x.time.min(),x.time.max(),x.v.quantile([0,.01,.5,.9,.99,1]),(x.v>0).mean(),flush=True)
 x['site']=x.groupby(['station','district','lat','lon']).ngroup()
 x['date']=x.time.dt.normalize()
 x=x.drop_duplicates(['site','time']).copy()
 x=x[x.v.between(-100,-.01)].copy()
 x['depth']=-x.v
 days=x.groupby(['district','station','lat','lon','date']).depth.median().reset_index()
 days['month']=days.date.dt.strftime('%Y-%m')
 parts.append(days)
a=pd.concat(parts).groupby(['district','station','lat','lon','month']).depth.agg(['median','size']).reset_index()
from pathlib import Path
a.to_csv(Path(__file__).with_name('stations.csv'),index=False)
