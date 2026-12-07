import json
import os
import time
import uuid
import psycopg2
from confluent_kafka import Consumer,Producer

BOOTSTRAP=os.environ.get('KAFKA_BOOTSTRAP','localhost:9092')
PASSWORD=os.environ.get('POSTGRES_PASSWORD','georescue-demo-only')

def connect_db():
 return psycopg2.connect(dbname=os.environ.get('POSTGRES_DB','georescue'),user=os.environ.get('POSTGRES_USER','user'),password=PASSWORD,host=os.environ.get('POSTGRES_HOST','localhost'),port=int(os.environ.get('POSTGRES_PORT','5435')),application_name='georescue-consumer')

def valide(message):
 if not isinstance(message,dict): return None,'message JSON attendu'
 try:
  lat=float(message['lat']); lon=float(message['lon']); mag=float(message['magnitude'])
 except (KeyError,TypeError,ValueError): return None,'champs lat, lon et magnitude requis'
 if not(-90<=lat<=90 and-180<=lon<=180): return None,'coordonnées hors limites'
 if not(0<=mag<=10): return None,'magnitude hors limites'
 if not(-8.05<=lon<=-6.95 and 33.20<=lat<=34.05): return None,'Epicentre hors emprise GeoRescue'
 source=str(message.get('source','SIMULATEUR')).upper(); source=source if source in ('SIMULATEUR','SCENARIO','USGS') else 'SIMULATEUR'
 event_id=str(message.get('event_id') or uuid.uuid4())
 return {'lat':lat,'lon':lon,'magnitude':mag,'source':source,'event_id':event_id},None

consumer=Consumer({'bootstrap.servers':BOOTSTRAP,'group.id':'georescue-processor','enable.auto.commit':False,'auto.offset.reset':'earliest'})
consumer.subscribe(['seismes'])
producer=Producer({'bootstrap.servers':BOOTSTRAP})
print('Consommateur démarré')
while True:
 try:
  conn=connect_db(); break
 except psycopg2.Error:
  time.sleep(2)

while True:
 record=consumer.poll(1.0)
 if record is None: continue
 if record.error():
  print('Erreur Kafka',record.error()); continue
 try:
  message=json.loads(record.value().decode('utf-8'))
 except (UnicodeDecodeError,json.JSONDecodeError) as exc:
  producer.produce('seismes.dlq',json.dumps({'raw':record.value().hex(),'raison':f'JSON invalide: {exc}'}).encode('utf-8')); producer.flush(); consumer.commit(record); continue
 donnees,raison=valide(message)
 if donnees is None:
  producer.produce('seismes.dlq',json.dumps({'raw':message,'raison':raison}).encode('utf-8')); producer.flush(); consumer.commit(record); continue
 ok=False
 for tentative in range(3):
  try:
   with conn.cursor() as cur:
    cur.execute("""INSERT INTO alertes_sismiques(event_id,magnitude,geom,source) VALUES(%s,%s,ST_SetSRID(ST_MakePoint(%s,%s),4326),%s) ON CONFLICT(event_id) DO NOTHING RETURNING id""",(donnees['event_id'],donnees['magnitude'],donnees['lon'],donnees['lat'],donnees['source']))
    row=cur.fetchone()
   conn.commit(); consumer.commit(record); print('Doublon ignoré' if row is None else f'Alerte insérée #{row[0]}'); ok=True; break
  except psycopg2.Error as exc:
   conn.rollback(); print('Erreur base',exc)
   if tentative==2:
    producer.produce('seismes.dlq',json.dumps({'raw':message,'raison':f'Erreur PostgreSQL: {exc}'}).encode('utf-8')); producer.flush(); consumer.commit(record); ok=True
   else:
    time.sleep(2)
    try: conn=connect_db()
    except psycopg2.Error: pass
