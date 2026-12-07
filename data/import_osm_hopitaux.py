"""Import optionnel des hôpitaux OSM dans la table hopitaux."""
import argparse
import os
import requests
import psycopg2

parser=argparse.ArgumentParser()
parser.add_argument('--south',type=float,default=33.20)
parser.add_argument('--west',type=float,default=-8.05)
parser.add_argument('--north',type=float,default=34.05)
parser.add_argument('--east',type=float,default=-6.95)
args=parser.parse_args()
query=f'[out:json];nwr[amenity=hospital]({args.south},{args.west},{args.north},{args.east});out center tags;'
response=requests.post('https://overpass-api.de/api/interpreter',data=query,timeout=60)
response.raise_for_status()
conn=psycopg2.connect(dbname=os.environ.get('POSTGRES_DB','georescue'),user=os.environ.get('POSTGRES_USER','user'),password=os.environ.get('POSTGRES_PASSWORD','georescue-demo-only'),host=os.environ.get('POSTGRES_HOST','localhost'),port=int(os.environ.get('POSTGRES_PORT','5435')))
count=0
with conn:
 with conn.cursor() as cur:
  for element in response.json().get('elements',[]):
   lat=element.get('lat') or element.get('center',{}).get('lat'); lon=element.get('lon') or element.get('center',{}).get('lon')
   if lat is None or lon is None: continue
   name=element.get('tags',{}).get('name') or f'Hôpital OSM {element["id"]}'
   cur.execute("INSERT INTO hopitaux(nom,capacite,lits_disponibles,geom,source_donnee) VALUES(%s,%s,%s,ST_SetSRID(ST_MakePoint(%s,%s),4326),'OSM') ON CONFLICT(nom) DO NOTHING",(name,0,0,lon,lat))
   count+=cur.rowcount
print(f'{count} hôpitaux OSM importés; les lits manquants restent à 0 et source_donnee=OSM')
