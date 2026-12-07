import json
import math
import os
import random
import time
import uuid
from confluent_kafka import Producer

BOOTSTRAP=os.environ.get('KAFKA_BOOTSTRAP','localhost:9092')
INTERVAL=float(os.environ.get('SIMULATOR_INTERVAL','5'))
ENABLED=os.environ.get('SIMULATOR_ENABLED','true').lower()=='true'
FAILLE=[(-7.95,33.35),(-7.75,33.45),(-7.55,33.60),(-7.30,33.72)]

def epicentre():
 i=random.randrange(len(FAILLE)-1); t=random.random()
 lon=FAILLE[i][0]+t*(FAILLE[i+1][0]-FAILLE[i][0])+random.gauss(0,.03)
 lat=FAILLE[i][1]+t*(FAILLE[i+1][1]-FAILLE[i][1])+random.gauss(0,.03)
 return min(max(lat,33.20),34.05),min(max(lon,-8.05),-6.95)

def magnitude():
 u=random.random(); return round(min(7.5,3.8-math.log10(1-u*(1-10**(-4)))),1)

if not ENABLED:
 print('Simulateur désactivé');
 while True: time.sleep(60)

producer=Producer({'bootstrap.servers':BOOTSTRAP,'client.id':'georescue-simulator'})
print('Simulateur démarré')
while True:
 lat,lon=epicentre(); mag=magnitude()
 message={'event_id':str(uuid.uuid4()),'lat':round(lat,5),'lon':round(lon,5),'magnitude':mag,'source':'SIMULATEUR','hypothese':'démonstration'}
 producer.produce('seismes',json.dumps(message).encode('utf-8'))
 producer.flush()
 print('Message envoyé',message)
 time.sleep(INTERVAL)
