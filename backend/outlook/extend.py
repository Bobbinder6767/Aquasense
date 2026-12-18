"""Fit monthly seasonal regressions without fabricating missing measurements."""
from pathlib import Path
import pandas as pd
import numpy as np
import json
root=Path(__file__).parent
a=pd.read_csv(root/'stations.csv')
a.district=a.district.replace({'Ahmadnagar':'Ahmednagar','Buldana':'Buldhana','Sindudurg':'Sindhudurg'})
a=a[(a['size']>=10)&~a.month.between('2025-09','2025-12')]
series=a.groupby(['district','month'])['median'].agg(['median','size'])
series=series[series['size']>=3]['median'].unstack()
recent=set(json.loads((root/'model.json').read_text())['stations'])
limited=sorted(set(series.index)-recent)
old=pd.read_csv(root.parents[1]/'dataset/AquaSense_Groundwater_Analysis (1).csv')
old=old[old.groundwater_imputed.astype(str).str.lower()=='false']
old=old.pivot(index='district',columns='year_month',values='groundwater_level_mean_m')
assert len(limited)==21 and set(old.index)-set(series.index)=={'Mumbai','Mumbai Suburban'}
def basis(m):
    theta=np.pi*m/6
    return np.array([1,np.sin(theta),np.cos(theta),np.sin(2*theta),np.cos(2*theta)])
def fit(s):
    s=s.dropna().sort_index()
    X=np.stack([basis(int(d[-2:])) for d in s.index])
    beta=np.linalg.solve(X.T@X+np.diag([0,2,2,4,4]),X.T@s.values)
    return beta
def offset(s,beta):
    return float(np.median([v-beta@basis(int(d[-2:])) for d,v in s.tail(3).items()]))
extra={}
checks=[]
for names,table,method in [(limited,series,'seasonal'),(['Mumbai','Mumbai Suburban'],old,'historical')]:
    for name in names:
        s=table.loc[name].dropna().sort_index()
        extra[name]=dict(offset=offset(s,fit(s)) if method=="seasonal" else 0,coefficients=fit(s).tolist(),through=s.index[-1],months=len(s),method=method)
        for year in ([2024,2025] if method=='seasonal' else [2021,2022]):
            train=s[s.index<=str(year)+'-05'] if method=='seasonal' else s[s.index<=str(year)+'-12']
            beta=fit(train)
            for date,value in s[s.index.str.startswith(str(year+1))].items():
                lead=pd.Period(date,freq="M").ordinal-pd.Period(train.index[-1],freq="M").ordinal
                adj=offset(train,beta)*2**(-lead/12) if method=="seasonal" else 0
                pred=max(0,float(beta@basis(int(date[-2:])))+adj)
                checks.append([name,method,train.index[-1],date,value,pred,train.iloc[-1]])
(root/'seasonal.json').write_text(json.dumps(extra,indent=2))
b=pd.DataFrame(checks,columns=['district','method','origin','target','actual','estimate','persistence'])
b.to_csv(root/'seasonal_checks.csv',index=False)
for k,g in b.groupby('method'):
 print(k,len(g),g.target.str[-2:].unique(),g[['estimate','persistence']].sub(g.actual,axis=0).abs().mean())
print(extra['Thane'],set(i['through'] for i in extra.values()))
