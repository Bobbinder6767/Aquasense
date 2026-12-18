from pathlib import Path
from statistics import median
from math import sin, cos, pi
import json
from fastapi import APIRouter, HTTPException

root=Path(__file__).parent
model=json.loads((root/'model.json').read_text())
errors=json.loads((root/'errors.json').read_text())
extra=json.loads((root/'seasonal.json').read_text())
router=APIRouter(prefix='/groundwater-v2')

@router.get('/districts')
def districts():
    return sorted(set(model['stations']) | set(extra))

@router.get('/forecast')
def predict(district: str):
    if district in extra:
        item=extra[district]
        values=[]
        for month in range(1,13):
            angle=month*pi/6
            x=[1,sin(angle),cos(angle),sin(2*angle),cos(2*angle)]
            depth=sum(a*b for a,b in zip(item['coefficients'],x))
            depth+=item['offset']*2**(-(month+7)/12)
            values.append(round(max(0,depth),3))
        return dict(district=district,year=2027,method=item['method'],months=item['months'],
                    through=item['through'],depth_m=values,experimental=True)
    wells=model['stations'].get(district)
    if not wells:
        raise HTTPException(404,'Insufficient recent matching wells')
    values=[]
    for h,weights in enumerate(model['weights']):
        m=(h+1)*pi/6
        def point(w):
            features=[1,w[-1],sum(w)/12,w[h],w[-2],sum(w[-3:])/3,sin(m),cos(m)]
            return max(0,sum(a*b for a,b in zip(weights,features)))
        values.append(round(median(point(w) for w in wells),3))
    return dict(district=district,year=2027,method='direct',through='2026-12-17',wells=len(wells),
                depth_m=values,error90_m=errors,experimental=True)
