from router import router
import csv,json
from fastapi import FastAPI
from fastapi.testclient import TestClient
from pathlib import Path
root=Path(__file__).parent
app=FastAPI()
app.include_router(router)
c=TestClient(app)
cache={}
for name in c.get('/groundwater-v2/districts').json():
    response=c.get('/groundwater-v2/forecast',params={'district':name})
    assert response.status_code==200
    item=response.json()
    assert len(item['depth_m'])==12 and all(0<v<100 for v in item['depth_m'])
    cache[name]=item
assert c.get('/groundwater-v2/forecast?district=Unknown').status_code==404
rows=list(csv.DictReader((root/'forecast_2027.csv').open()))
assert len(rows)==156 and len(cache)==36
for r in rows:
    assert abs(cache[r['district']]['depth_m'][int(r['month'])-1]-float(r['estimate']))<.0011
(root.parents[1]/'lib/widgets/outlook_snapshot.dart').write_text("const outlookJson = r'''"+json.dumps(cache)+"''';\n")
with (root/'all36.csv').open('w',newline='') as f:
    writer=csv.writer(f)
    writer.writerow(['district','method','data_through']+['2027-%02d'%m for m in range(1,13)])
    for name,x in cache.items():
        writer.writerow([name,x['method'],x['through'],*x['depth_m']])
print(len(cache),cache['Thane'])
