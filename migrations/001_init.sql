-- migrate:up
CREATE EXTENSION IF NOT EXISTS postgis;

CREATE TABLE secteurs (
 id SERIAL PRIMARY KEY,
 nom VARCHAR(100) NOT NULL,
 population INT NOT NULL CHECK (population >= 0),
 geom GEOMETRY(Polygon,4326) NOT NULL CHECK (ST_IsValid(geom))
);
CREATE TABLE hopitaux (
 id SERIAL PRIMARY KEY,
 nom VARCHAR(255) NOT NULL UNIQUE,
 capacite INT NOT NULL CHECK (capacite >= 0),
 lits_disponibles INT NOT NULL CHECK (lits_disponibles >= 0),
 geom GEOMETRY(Point,4326) NOT NULL,
 source_donnee VARCHAR(20) NOT NULL DEFAULT 'HYPOTHESE' CHECK (source_donnee IN ('OSM','HYPOTHESE')),
 CHECK (lits_disponibles <= capacite)
);
CREATE TABLE failles (
 id SERIAL PRIMARY KEY,
 nom VARCHAR(100) NOT NULL,
 geom GEOMETRY(LineString,4326) NOT NULL
);
CREATE TABLE alertes_sismiques (
 id SERIAL PRIMARY KEY,
 event_id TEXT UNIQUE,
 magnitude REAL NOT NULL CHECK (magnitude BETWEEN 0 AND 10),
 geom GEOMETRY(Point,4326) NOT NULL,
 timestamp TIMESTAMPTZ NOT NULL DEFAULT now(),
 source VARCHAR(20) NOT NULL DEFAULT 'SIMULATEUR' CHECK (source IN ('SIMULATEUR','SCENARIO','USGS')),
 population_severe INT,
 population_totale INT,
 morts_estimes INT,
 blesses_estimes INT,
 victimes_estimees INT,
 deficit_lits INT,
 zone_tronquee BOOLEAN NOT NULL DEFAULT FALSE
);
CREATE TABLE zones_impact (
 id SERIAL PRIMARY KEY,
 alerte_id INT NOT NULL REFERENCES alertes_sismiques(id) ON DELETE CASCADE,
 niveau VARCHAR(10) NOT NULL CHECK (niveau IN ('SEVERE','MODERE','LEGER')),
 rayon_km REAL NOT NULL,
 population INT NOT NULL,
 geom GEOMETRY(Polygon,4326) NOT NULL,
 UNIQUE (alerte_id,niveau)
);
CREATE TABLE dispatches (
 id SERIAL PRIMARY KEY,
 alerte_id INT NOT NULL REFERENCES alertes_sismiques(id) ON DELETE CASCADE,
 hopital_id INT NOT NULL REFERENCES hopitaux(id),
 rang INT NOT NULL,
 distance_km DOUBLE PRECISION NOT NULL,
 patients_assignes INT NOT NULL DEFAULT 0,
 dans_zone_severe BOOLEAN NOT NULL DEFAULT FALSE,
 statut_hopital VARCHAR(20) NOT NULL DEFAULT 'DISPONIBLE',
 UNIQUE (alerte_id,hopital_id)
);

CREATE INDEX idx_secteurs_geom ON secteurs USING GIST (geom);
CREATE INDEX idx_hopitaux_geom ON hopitaux USING GIST (geom);
CREATE INDEX idx_failles_geom ON failles USING GIST (geom);
CREATE INDEX idx_alertes_geom ON alertes_sismiques USING GIST (geom);
CREATE INDEX idx_zones_geom ON zones_impact USING GIST (geom);
CREATE INDEX idx_alertes_ts ON alertes_sismiques (timestamp DESC);
CREATE INDEX idx_zones_alerte ON zones_impact (alerte_id);
CREATE INDEX idx_disp_alerte ON dispatches (alerte_id);
CREATE INDEX idx_disp_hopital ON dispatches (hopital_id);
CREATE INDEX idx_hopitaux_geog ON hopitaux USING GIST ((geom::geography));

CREATE OR REPLACE FUNCTION rayon_impact_km(mag REAL,niveau TEXT) RETURNS REAL LANGUAGE sql IMMUTABLE AS $$
 SELECT (1.5*power(10,0.30*(mag-4))*CASE niveau WHEN 'SEVERE' THEN 1.0 WHEN 'MODERE' THEN 2.5 ELSE 5.0 END)::REAL;
$$;

INSERT INTO hopitaux (nom,capacite,lits_disponibles,geom,source_donnee) VALUES
('CHU Ibn Rochd Casablanca',1000,120,ST_SetSRID(ST_MakePoint(-7.618,33.589),4326),'HYPOTHESE'),
('Hôpital Cheikh Khalifa',300,60,ST_SetSRID(ST_MakePoint(-7.657,33.558),4326),'HYPOTHESE'),
('Hôpital Moulay Youssef',150,35,ST_SetSRID(ST_MakePoint(-7.625,33.600),4326),'HYPOTHESE'),
('Hôpital Militaire Rabat',800,150,ST_SetSRID(ST_MakePoint(-6.840,33.980),4326),'HYPOTHESE'),
('Hôpital Provincial Mohammedia',220,40,ST_SetSRID(ST_MakePoint(-7.383,33.686),4326),'HYPOTHESE'),
('Hôpital Provincial Berrechid',180,30,ST_SetSRID(ST_MakePoint(-7.587,33.265),4326),'HYPOTHESE'),
('Hôpital Hassan II Settat',400,70,ST_SetSRID(ST_MakePoint(-7.617,33.001),4326),'HYPOTHESE'),
('Hôpital Ain Chock (démo)',250,45,ST_SetSRID(ST_MakePoint(-7.600,33.540),4326),'HYPOTHESE'),
('Clinique Anfa (démo)',120,25,ST_SetSRID(ST_MakePoint(-7.660,33.585),4326),'HYPOTHESE'),
('Hôpital Sidi Moumen (démo)',200,40,ST_SetSRID(ST_MakePoint(-7.500,33.600),4326),'HYPOTHESE');

INSERT INTO secteurs (nom,population,geom)
SELECT 'Secteur '||chr(65+j)||(i+1),
 (3000+140000*exp(-sqrt(power(lon+0.05+7.62,2)+power(lat+0.05-33.58,2))/0.12))::INT,
 ST_MakeEnvelope(lon,lat,lon+0.1,lat+0.1,4326)
FROM (SELECT i,j,-7.95+i*0.1 AS lon,33.25+j*0.1 AS lat FROM generate_series(0,6)i CROSS JOIN generate_series(0,4)j) g;

INSERT INTO failles (nom,geom) VALUES
('Faille de démonstration',ST_GeomFromText('LINESTRING(-7.95 33.35,-7.75 33.45,-7.55 33.60,-7.30 33.72)',4326));

-- migrate:down
DROP TABLE IF EXISTS dispatches, zones_impact, alertes_sismiques, failles, hopitaux, secteurs CASCADE;
