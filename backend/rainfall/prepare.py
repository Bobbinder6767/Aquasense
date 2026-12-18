"""Use python prepare.py to re-fetch original NASA POWER data if required."""
import csv,json,sys,urllib.request
from pathlib import Path
root=Path(__file__).resolve().parent
rows=[]
for d in csv.DictReader((root/'districts.csv').open()):
    name=d['district_id']
    url=f"https://power.larc.nasa.gov/api/temporal/monthly/point?parameters=PRECTOTCORR&community=AG&longitude={d['longitude']}&latitude={d['latitude']}&start=1991&end=2025&format=JSON"
    a=json.loads((Path(sys.argv[1])/(name+'.json')).read_text()) if len(sys.argv)>1 else json.load(urllib.request.urlopen(url,timeout=90))
    assert a['parameters']['PRECTOTCORR']['units']=='mm/day'
    assert a['header']['sources']==['MERRA2']
    assert all(abs(float(d[k])-z)<0.002 for k,z in zip(['longitude','latitude'],a['geometry']['coordinates']))
    for y in range(1991,2026):
        for m in range(1,13):
            v=a['properties']['parameter']['PRECTOTCORR'][f'{y}{m:02d}']
            assert v>=0
            rows.append([name,y,m,v])
with (root/'monthly.csv').open('w',newline='') as f:
    w=csv.writer(f);w.writerow(['district_id','year','month','mm_day']);w.writerows(rows)
