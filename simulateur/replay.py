import argparse
import json
import time
import uuid
from confluent_kafka import Producer

parser=argparse.ArgumentParser()
parser.add_argument('--count',type=int,default=100)
parser.add_argument('--rate',type=float,default=10.0)
parser.add_argument('--lat',type=float,default=33.58)
parser.add_argument('--lon',type=float,default=-7.62)
parser.add_argument('--magnitude',type=float,default=6.0)
args=parser.parse_args()
producer=Producer({'bootstrap.servers':'kafka:29092'})
interval=1.0/args.rate
for i in range(args.count):
 message={'event_id':str(uuid.uuid4()),'lat':args.lat,'lon':args.lon,'magnitude':args.magnitude,'source':'SCENARIO','replay':True}
 producer.produce('seismes',json.dumps(message).encode('utf-8')); producer.flush()
 if i+1<args.count: time.sleep(interval)
print(f'Rejoué {args.count} événements à {args.rate} msg/s')
