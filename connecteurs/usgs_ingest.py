import json
import os
import time
import requests
from confluent_kafka import Producer

FEED=os.environ.get('USGS_FEED_URL','https://earthquake.usgs.gov/earthquakes/feed/v1.0/summary/all_hour.geojson')
BOOTSTRAP=os.environ.get('KAFKA_BOOTSTRAP','kafka:29092')
MAG_MIN=float(os.environ.get('USGS_MAG_MIN','5.0'))
POLL=int(os.environ.get('USGS_POLL_SECONDS','300'))
producer=Producer({'bootstrap.servers':BOOTSTRAP,'client.id':'georescue-usgs'})
seen=set(); print('Connecteur USGS démarré',FEED)
while True:
 try:
  response=requests.get(FEED,timeout=15); response.raise_for_status(); payload=response.json()
  for feature in payload.get('features',[]):
   props=feature.get('properties',{}); coords=feature.get('geometry',{}).get('coordinates',[]); event_id=str(feature.get('id','')); mag=props.get('mag')
   if not event_id or mag is None or len(coords)<2: continue
   lon,lat=float(coords[0]),float(coords[1])
   if float(mag)<MAG_MIN or event_id in seen: continue
   if not(-8.05<=lon<=-6.95 and 33.20<=lat<=34.05): continue
   producer.produce('seismes',json.dumps({'event_id':'USGS:'+event_id,'lat':lat,'lon':lon,'magnitude':float(mag),'source':'USGS'}).encode('utf-8')); seen.add(event_id)
  producer.flush()
 except (requests.RequestException,json.JSONDecodeError,ValueError) as exc: print('Erreur connecteur USGS:',exc)
 time.sleep(POLL)
