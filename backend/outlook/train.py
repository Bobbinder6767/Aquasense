from pathlib import Path
import json
import numpy as np
import pandas as pd
from sklearn.linear_model import Ridge
from threadpoolctl import threadpool_limits
threadpool_limits(1)
here=Path(__file__).parent
a=pd.read_csv(here/'stations.csv')
a=a[a['size']>=10].copy()
a.district=a.district.replace({'Ahmadnagar':'Ahmednagar','Buldana':'Buldhana','Sindudurg':'Sindhudurg'})
t=a.pivot(index=['district','station','lat','lon'],columns='month',values='median')
dates=pd.period_range(t.columns.min(),t.columns.max(),freq='M')
t=t.reindex(columns=dates.astype(str))
d=t.index.get_level_values(0).to_numpy()
v=t.to_numpy()
v[:,(dates>=pd.Period("2025-09")) & (dates<=pd.Period("2025-12"))]=np.nan
def inputs(i,h):
 w=v[:,i-11:i+1]
 mask=(np.isfinite(w).all(1))&(np.ptp(w,axis=1)>.05)
 w=w[mask]
 now=w[:,-1]
 m=(dates[i].month+h)*np.pi/6
 x=np.column_stack([now,w.mean(1),w[:,h-1],w[:,-2],w[:,-3:].mean(1),np.full(len(w),np.sin(m)),np.full(len(w),np.cos(m))])
 return mask,x
def forecast(origin):
 k=dates.get_loc(origin)
 out=[]
 models=[]
 for h in range(1,13):
  samples=[]
  for i in range(11,k-h+1):
   mask,x=inputs(i,h)
   y=v[mask,i+h]
   samples.append(np.column_stack([x,y])[np.isfinite(y)])
  data=np.vstack(samples)
  model=Ridge(alpha=100).fit(data[:,:-1],data[:,-1])
  models.append([float(model.intercept_),*model.coef_.tolist()])
  mask,x=inputs(k,h)
  actual=v[mask,k+h] if k+h<len(dates) else np.full(len(x),np.nan)
  frame=pd.DataFrame(dict(district=d[mask],actual=actual,estimate=model.predict(x).clip(0),repeat=x[:,2],last=x[:,0]))
  if origin!='2026-12':frame=frame.dropna()
  g=frame.groupby('district')
  r=g.median()
  r['wells']=g.size()
  r['month']=h
  out.append(r[r.wells>=3].reset_index())
 if origin=='2026-12':
  (here/'model.json').write_text(json.dumps(dict(weights=models,stations={name:v[mask][d[mask]==name,-12:].tolist() for name in r.index}),allow_nan=False))
 return pd.concat(out,ignore_index=True)

tests=[]
for origin in ['2024-12','2025-05','2025-08']:
 b=forecast(origin)
 b['origin']=origin
 tests.append(b)
 print(origin,len(b),b.district.nunique(),b.groupby('month').size().to_dict(),(b[['estimate','repeat','last']].sub(b.actual,axis=0)).abs().mean())
f=forecast('2026-12')
print(f[f.district=='Pune'])
audit=pd.concat(tests,ignore_index=True)
audit['error']=(audit.estimate-audit.actual).abs()
audit.to_csv(here/'backtest.csv',index=False)
print('mean errors',audit[['estimate','repeat','last']].sub(audit.actual,axis=0).abs().mean())
print('h12',audit[audit.month==12].error.mean())
band=audit.groupby('month').error.quantile(.9).round(2).tolist()
(here/'errors.json').write_text(json.dumps(band))
f['error90']=f.month.map(dict(enumerate(band,1)))
f[['district','month','wells','estimate','error90']].round(3).to_csv(here/'forecast_2027.csv',index=False)
