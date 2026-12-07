import { Injectable, OnModuleDestroy, OnModuleInit, UnprocessableEntityException } from '@nestjs/common';
import { Client, Pool } from 'pg';
import { Subject } from 'rxjs';
import { randomUUID } from 'crypto';

const parse = (value: string | null) => value ? JSON.parse(value) : null;

@Injectable()
export class AppService implements OnModuleInit, OnModuleDestroy {
  private pool: Pool;
  private listener?: Client;
  readonly nouvellesAlertes$ = new Subject<number>();
  private dbConfig: any;

  constructor() {
    this.dbConfig = {
      user: process.env.POSTGRES_USER || 'user',
      host: process.env.POSTGRES_HOST || 'localhost',
      database: process.env.POSTGRES_DB || 'georescue',
      password: process.env.POSTGRES_PASSWORD || 'georescue-demo-only',
      port: Number(process.env.POSTGRES_PORT || 5435),
    };
    this.pool = new Pool(this.dbConfig);
  }

  async onModuleInit() { await this.connectListener(); }
  async onModuleDestroy() { await this.listener?.end().catch(() => undefined); await this.pool.end(); }

  private async connectListener() {
    const client = new Client(this.dbConfig);
    client.on('notification', message => {
      const id = Number(message.payload);
      if (Number.isInteger(id)) this.nouvellesAlertes$.next(id);
    });
    client.on('error', () => setTimeout(() => this.connectListener(), 3000));
    client.on('end', () => setTimeout(() => this.connectListener(), 3000));
    try {
      await client.connect();
      await client.query('LISTEN nouvelle_alerte');
      this.listener = client;
      console.log('Ecoute PostgreSQL active');
    } catch (error) {
      setTimeout(() => this.connectListener(), 3000);
    }
  }

  async health() { await this.pool.query('SELECT 1'); return {status:'ok'}; }

  async getHopitaux() {
    const res = await this.pool.query(`SELECT h.id,h.nom,h.capacite,h.lits_disponibles,h.source_donnee,
      GREATEST(h.lits_disponibles-COALESCE((SELECT SUM(r.lits) FROM lits_reservations r WHERE r.hopital_id=h.id AND r.expire_at>now()),0),0)::int AS lits_effectifs,
      ST_AsGeoJSON(h.geom) AS geom FROM hopitaux h ORDER BY h.id`);
    return res.rows.map(row => ({...row,geom:parse(row.geom)}));
  }

  async getSecteurs() {
    const res = await this.pool.query(`SELECT s.id,s.nom,s.population,ST_AsGeoJSON(s.geom) AS geom,
      (SELECT COUNT(*)::int FROM zones_impact z JOIN alertes_sismiques a ON a.id=z.alerte_id
       WHERE z.niveau='SEVERE' AND a.timestamp>now()-interval '24 hours' AND ST_Intersects(s.geom,z.geom)) AS nb_alertes_severes_24h
      FROM secteurs s ORDER BY s.id`);
    return res.rows.map(row => ({...row,geom:parse(row.geom)}));
  }

  async getFailles() {
    const res = await this.pool.query('SELECT id,nom,ST_AsGeoJSON(geom) AS geom FROM failles');
    return res.rows.map(row => ({...row,geom:parse(row.geom)}));
  }

  async getVoronoi() {
    const res = await this.pool.query(`SELECT h.id,h.nom,v.aire_km2,ST_AsGeoJSON(v.geom) AS geom
      FROM voronoi_cache v JOIN hopitaux h ON h.id=v.hopital_id ORDER BY h.id`);
    return res.rows.map(row => ({...row,geom:parse(row.geom)}));
  }

  async getClusters() {
    const res = await this.pool.query(`WITH r AS (
      SELECT id,magnitude,geom,ST_ClusterDBSCAN(ST_Transform(geom,32629),eps:=15000,minpoints:=2) OVER() AS cid
      FROM (SELECT * FROM alertes_sismiques WHERE timestamp>now()-interval '1 hour' ORDER BY timestamp DESC LIMIT 300)t)
      SELECT cid,COUNT(*)::int AS nb,MAX(magnitude) AS mag_max,
       ST_AsGeoJSON(ST_Buffer(ST_ConvexHull(ST_Collect(geom))::geography,1500)::geometry) AS geom
      FROM r WHERE cid IS NOT NULL GROUP BY cid ORDER BY nb DESC`);
    return res.rows.map(row => ({...row,geom:parse(row.geom)}));
  }

  async getTile(z:string,x:string,y:number|string,yArg?:string) {
    const zoom=Number(z),tileX=Number(x),tileY=Number(y);
    if(!Number.isInteger(zoom)||zoom<0||zoom>19||!Number.isInteger(tileX)||tileX<0||!Number.isInteger(tileY)||tileY<0)
      throw new UnprocessableEntityException('Coordonnées de tuile invalides');
    const response=await fetch(`https://tile.openstreetmap.org/${zoom}/${tileX}/${tileY}.png`,{
      headers:{
        'User-Agent':'GeoRescue-Demo/1.0 (application locale de démonstration)',
        'Referer':'http://localhost:3000/'
      },
      signal:AbortSignal.timeout(10000),
    });
    if(!response.ok) {
      return {status:response.status,contentType:'text/plain; charset=utf-8',buffer:Buffer.from(`Tuile indisponible (HTTP ${response.status})`)};
    }
    return {
      status:200,
      contentType:response.headers.get('content-type')||'image/png',
      buffer:Buffer.from(await response.arrayBuffer()),
    };
  }

  async getStats() {
    const res = await this.pool.query("SELECT COUNT(*)::int AS nb_1h,COALESCE(MAX(magnitude),0) AS mag_max_1h FROM alertes_sismiques WHERE timestamp>now()-interval '1 hour'");
    const lits = await this.pool.query('SELECT COALESCE(SUM(lits_disponibles),0)::int AS lits_total,COUNT(*)::int AS nb_hopitaux FROM hopitaux');
    return {...res.rows[0],...lits.rows[0]};
  }

  async getAlertes(limit=10,id?:number) {
    const lim=Math.min(Math.max(limit||10,1),50);
    const alertes=(await this.pool.query(`SELECT a.id,a.event_id,a.magnitude,a.timestamp,a.source,a.population_severe,a.population_totale,
      a.morts_estimes,a.blesses_estimes,a.victimes_estimees,a.deficit_lits,a.zone_tronquee,
      ST_AsGeoJSON(a.geom) AS geom,f.nom AS faille_nom,f.dist_km AS faille_km
      FROM alertes_sismiques a LEFT JOIN LATERAL (
       SELECT nom,ST_Distance(f.geom::geography,a.geom::geography)/1000 AS dist_km FROM failles f
       ORDER BY f.geom<->a.geom LIMIT 1) f ON TRUE
      WHERE ($2::int IS NULL OR a.id=$2) ORDER BY a.timestamp DESC,a.id DESC LIMIT $1`,[lim,id??null])).rows;
    if(!alertes.length) return [];
    const ids=alertes.map(a=>a.id);
    const zones=(await this.pool.query('SELECT alerte_id,niveau,rayon_km,population,ST_AsGeoJSON(geom) AS geom FROM zones_impact WHERE alerte_id=ANY($1)',[ids])).rows;
    const dispatches=(await this.pool.query(`SELECT d.alerte_id,d.rang,d.distance_km,d.patients_assignes,d.dans_zone_severe,d.statut_hopital,
      h.id AS hopital_id,h.nom,h.lits_disponibles,h.source_donnee,ST_AsGeoJSON(h.geom) AS geom
      FROM dispatches d JOIN hopitaux h ON h.id=d.hopital_id WHERE d.alerte_id=ANY($1) ORDER BY d.alerte_id,d.rang`,[ids])).rows;
    return alertes.map(a=>({...a,geom:parse(a.geom),zones:zones.filter(z=>z.alerte_id===a.id).map(z=>({...z,geom:parse(z.geom)})),
      dispatches:dispatches.filter(d=>d.alerte_id===a.id).map(d=>({...d,geom:parse(d.geom)}))}));
  }

  async createScenario(lat:number,lon:number,magnitude:number) {
    if(![-8.05,-6.95].every(()=>true) || lon<-8.05 || lon>-6.95 || lat<33.20 || lat>34.05)
      throw new UnprocessableEntityException('Epicentre hors emprise GeoRescue');
    const eventId=randomUUID();
    const res=await this.pool.query(`INSERT INTO alertes_sismiques(event_id,magnitude,geom,source)
      VALUES ($1,$2,ST_SetSRID(ST_MakePoint($3,$4),4326),'SCENARIO') RETURNING id`,[eventId,Math.round(magnitude*10)/10,lon,lat]);
    return {id:res.rows[0].id,event_id:eventId};
  }

  async getNearestHopitaux(lat:number,lon:number) {
    const point='ST_SetSRID(ST_MakePoint($1,$2),4326)';
    const res=await this.pool.query(`WITH candidats AS (
      SELECT h.* FROM hopitaux h ORDER BY h.geom <-> ${point} LIMIT 20
    ) SELECT nom,ST_Distance(geom::geography,${point}::geography)/1000 AS distance_km
      FROM candidats ORDER BY ST_Distance(geom::geography,${point}::geography) LIMIT 3`,[lon,lat]);
    return res.rows;
  }

  async resetReservations() {
    await this.pool.query('DELETE FROM lits_reservations');
    return {ok:true,mode:'CUMULATIF'};
  }
}
