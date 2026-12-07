-- migrate:up
CREATE TABLE parametres_georescue (
 cle TEXT PRIMARY KEY,
 valeur TEXT NOT NULL,
 description TEXT NOT NULL
);
INSERT INTO parametres_georescue VALUES
 ('RAYON_MAX_KM','80','Hypothèse de démonstration : rayon maximal d’examen des hôpitaux'),
 ('MODE_ALLOCATION','CUMULATIF','Réservations cumulatives actives jusqu’à expiration'),
 ('EXPIRATION_RESERVATION_MIN','30','Durée de validité des réservations, en minutes'),
 ('FACTEUR_MODERE','0.20','Hypothèse de démonstration : capacité effective en zone modérée'),
 ('COEFF_VICTIMES','0.003','Hypothèse de démonstration : coefficient du modèle simplifié'),
 ('EXP_MAGNITUDE','2','Hypothèse de démonstration : exposant de magnitude'),
 ('FACTEUR_MODERE_VICTIMES','0.20','Hypothèse de démonstration : poids de la zone modérée'),
 ('PART_BLESSES','0.70','Hypothèse de démonstration : part blessée des victimes estimées'),
 ('EMPRISE_MIN_LON','-8.05','Emprise simulée minimale longitude'),
 ('EMPRISE_MAX_LON','-6.95','Emprise simulée maximale longitude'),
 ('EMPRISE_MIN_LAT','33.20','Emprise simulée minimale latitude'),
 ('EMPRISE_MAX_LAT','34.05','Emprise simulée maximale latitude');

CREATE TABLE lits_reservations (
 id SERIAL PRIMARY KEY,
 alerte_id INT NOT NULL REFERENCES alertes_sismiques(id) ON DELETE CASCADE,
 hopital_id INT NOT NULL REFERENCES hopitaux(id) ON DELETE CASCADE,
 lits INT NOT NULL CHECK (lits >= 0),
 expire_at TIMESTAMPTZ NOT NULL,
 UNIQUE (alerte_id,hopital_id)
);
CREATE INDEX idx_reservations_actives ON lits_reservations(hopital_id,expire_at);

CREATE TABLE voronoi_cache (
 hopital_id INT PRIMARY KEY REFERENCES hopitaux(id) ON DELETE CASCADE,
 geom GEOMETRY(Polygon,4326) NOT NULL,
 aire_km2 INT NOT NULL,
 actualise_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_voronoi_cache_geom ON voronoi_cache USING GIST (geom);

CREATE OR REPLACE FUNCTION param_texte(p_cle TEXT) RETURNS TEXT LANGUAGE sql STABLE AS $$
 SELECT valeur FROM parametres_georescue WHERE cle=p_cle;
$$;
CREATE OR REPLACE FUNCTION param_reel(p_cle TEXT) RETURNS REAL LANGUAGE sql STABLE AS $$
 SELECT valeur::REAL FROM parametres_georescue WHERE cle=p_cle;
$$;
CREATE OR REPLACE FUNCTION param_entier(p_cle TEXT) RETURNS INT LANGUAGE sql STABLE AS $$
 SELECT valeur::INT FROM parametres_georescue WHERE cle=p_cle;
$$;

CREATE OR REPLACE FUNCTION emprise_georescue() RETURNS GEOMETRY LANGUAGE sql STABLE AS $$
 SELECT ST_MakeEnvelope(param_reel('EMPRISE_MIN_LON'),param_reel('EMPRISE_MIN_LAT'),
                        param_reel('EMPRISE_MAX_LON'),param_reel('EMPRISE_MAX_LAT'),4326);
$$;

CREATE OR REPLACE FUNCTION est_hors_emprise(p_geom GEOMETRY) RETURNS BOOLEAN LANGUAGE sql STABLE AS $$
 SELECT NOT ST_Contains(emprise_georescue(),p_geom);
$$;

CREATE OR REPLACE FUNCTION trg_verifier_emprise() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF est_hors_emprise(NEW.geom) THEN
  RAISE EXCEPTION 'Epicentre hors emprise GeoRescue' USING ERRCODE='22023';
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER trg_alerte_emprise_avant_insert
BEFORE INSERT ON alertes_sismiques
FOR EACH ROW EXECUTE FUNCTION trg_verifier_emprise();

ALTER TABLE alertes_sismiques ALTER COLUMN event_id SET NOT NULL;

CREATE OR REPLACE FUNCTION calculer_impact(p_alerte_id INT) RETURNS VOID LANGUAGE plpgsql AS $$
DECLARE
 a RECORD; niv TEXT; r REAL; g GEOMETRY; pop INT;
 pop_sev INT:=0; pop_mod INT:=0; pop_tot INT:=0; victimes REAL; morts INT; blesses INT;
 coeff REAL; expmag REAL; factor_mod REAL; part_blesses REAL; emprise GEOMETRY;
 zone_total GEOMETRY; tronquee BOOLEAN:=FALSE;
BEGIN
 SELECT * INTO a FROM alertes_sismiques WHERE id=p_alerte_id;
 emprise:=emprise_georescue();
 DELETE FROM zones_impact WHERE alerte_id=p_alerte_id;
 FOREACH niv IN ARRAY ARRAY['SEVERE','MODERE','LEGER'] LOOP
  r:=rayon_impact_km(a.magnitude,niv);
  g:=ST_Buffer(a.geom::geography,r*1000)::geometry;
  IF niv='LEGER' AND NOT ST_Covers(emprise,g) THEN tronquee:=TRUE; END IF;
  SELECT COALESCE(SUM(s.population*ST_Area(ST_Intersection(s.geom,g)::geography)/NULLIF(ST_Area(s.geom::geography),0)),0)::INT
  INTO pop FROM secteurs s WHERE ST_Intersects(s.geom,g);
  INSERT INTO zones_impact(alerte_id,niveau,rayon_km,population,geom) VALUES(p_alerte_id,niv,r,pop,g);
  IF niv='SEVERE' THEN pop_sev:=pop; zone_total:=g;
  ELSIF niv='MODERE' THEN pop_mod:=pop;
  ELSE pop_tot:=pop; END IF;
 END LOOP;
 coeff:=param_reel('COEFF_VICTIMES'); expmag:=param_reel('EXP_MAGNITUDE');
 factor_mod:=param_reel('FACTEUR_MODERE_VICTIMES'); part_blesses:=param_reel('PART_BLESSES');
 victimes:=ROUND((pop_sev+factor_mod*GREATEST(pop_mod-pop_sev,0))*coeff*power(GREATEST(a.magnitude-3,0),expmag));
 blesses:=ROUND(victimes*part_blesses);
 morts:=GREATEST(ROUND(victimes)-blesses,0);
 UPDATE alertes_sismiques SET population_severe=pop_sev,population_totale=pop_tot,
  morts_estimes=morts,blesses_estimes=blesses,victimes_estimees=morts+blesses,
  zone_tronquee=tronquee WHERE id=p_alerte_id;
END $$;

CREATE OR REPLACE FUNCTION affecter_secours(p_alerte_id INT) RETURNS VOID LANGUAGE plpgsql AS $$
DECLARE
 a RECORD; h RECORD; zone_sev GEOMETRY; reste INT; aff INT; k INT:=0;
 distance_m DOUBLE PRECISION; statut TEXT; disponible INT; capacite_effective INT;
 rayon REAL; mode_alloc TEXT; duree INT; factor_mod REAL;
BEGIN
 SELECT * INTO a FROM alertes_sismiques WHERE id=p_alerte_id;
 SELECT geom INTO zone_sev FROM zones_impact WHERE alerte_id=p_alerte_id AND niveau='SEVERE';
 DELETE FROM lits_reservations WHERE alerte_id=p_alerte_id;
 DELETE FROM dispatches WHERE alerte_id=p_alerte_id;
 reste:=COALESCE(a.blesses_estimes,0);
 rayon:=param_reel('RAYON_MAX_KM'); mode_alloc:=param_texte('MODE_ALLOCATION'); duree:=param_entier('EXPIRATION_RESERVATION_MIN'); factor_mod:=param_reel('FACTEUR_MODERE');

 FOR h IN
  WITH candidats AS (
   SELECT hp.* FROM hopitaux hp ORDER BY hp.geom <-> a.geom LIMIT 20
  )
  SELECT c.id,c.nom,c.capacite,c.lits_disponibles,c.geom,
         ST_Distance(c.geom::geography,a.geom::geography)/1000.0 AS distance_km
  FROM candidats c
  WHERE ST_DWithin(c.geom::geography,a.geom::geography,rayon*1000)
  ORDER BY ST_Distance(c.geom::geography,a.geom::geography)
 LOOP
  k:=k+1;
  PERFORM 1 FROM hopitaux WHERE id=h.id FOR UPDATE;
  distance_m:=h.distance_km*1000;
  IF ST_Intersects(h.geom,zone_sev) THEN
   statut:='HORS_SERVICE'; capacite_effective:=0;
  ELSIF EXISTS (SELECT 1 FROM zones_impact z WHERE z.alerte_id=p_alerte_id AND z.niveau='MODERE' AND ST_Intersects(h.geom,z.geom)) THEN
   statut:='DEGRADE'; capacite_effective:=GREATEST(0,FLOOR(h.lits_disponibles*factor_mod)::INT);
  ELSE
   statut:='DISPONIBLE'; capacite_effective:=h.lits_disponibles;
  END IF;
  disponible:=capacite_effective;
  IF mode_alloc='CUMULATIF' THEN
   disponible:=GREATEST(0,disponible-(SELECT COALESCE(SUM(lits),0) FROM lits_reservations r WHERE r.hopital_id=h.id AND r.expire_at>now()));
  END IF;
  aff:=LEAST(GREATEST(reste,0),GREATEST(disponible,0));
  INSERT INTO dispatches(alerte_id,hopital_id,rang,distance_km,patients_assignes,dans_zone_severe,statut_hopital)
  VALUES(p_alerte_id,h.id,k,h.distance_km,aff,statut='HORS_SERVICE',statut);
  IF aff>0 AND mode_alloc='CUMULATIF' THEN
   INSERT INTO lits_reservations(alerte_id,hopital_id,lits,expire_at)
   VALUES(p_alerte_id,h.id,aff,now()+make_interval(mins=>duree));
  END IF;
  reste:=reste-aff;
 END LOOP;
 UPDATE alertes_sismiques SET deficit_lits=GREATEST(reste,0) WHERE id=p_alerte_id;
END $$;

CREATE OR REPLACE FUNCTION trg_traiter_alerte() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 PERFORM calculer_impact(NEW.id);
 PERFORM affecter_secours(NEW.id);
 PERFORM pg_notify('nouvelle_alerte',NEW.id::text);
 RETURN NULL;
END $$;
DROP TRIGGER IF EXISTS trg_alerte_apres_insert ON alertes_sismiques;
CREATE TRIGGER trg_alerte_apres_insert AFTER INSERT ON alertes_sismiques
FOR EACH ROW EXECUTE FUNCTION trg_traiter_alerte();

CREATE OR REPLACE FUNCTION rafraichir_voronoi() RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
 DELETE FROM voronoi_cache;
 INSERT INTO voronoi_cache(hopital_id,geom,aire_km2)
 WITH points AS (
  SELECT ST_Collect(ST_Transform(geom,32629)) AS geom_utm FROM hopitaux
 ), cells AS (
  SELECT (ST_Dump(ST_VoronoiPolygons(points.geom_utm,0,
       ST_Transform(emprise_georescue(),32629)))).geom AS geom_utm
  FROM points
 ), matches AS (
  SELECT h.id,cells.geom_utm FROM cells JOIN hopitaux h
   ON ST_Contains(cells.geom_utm,ST_Transform(h.geom,32629))
 )
 SELECT matches.id,ST_Transform(matches.geom_utm,4326),
        ROUND((ST_Area(ST_Intersection(ST_Transform(matches.geom_utm,4326),emprise_georescue())::geography)/1000000)::numeric,0)::INT
 FROM matches;
END $$;

CREATE OR REPLACE FUNCTION trg_hopitaux_voronoi() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN PERFORM rafraichir_voronoi(); RETURN NULL; END $$;
CREATE TRIGGER trg_hopitaux_voronoi AFTER INSERT OR UPDATE OR DELETE ON hopitaux
FOR EACH STATEMENT EXECUTE FUNCTION trg_hopitaux_voronoi();
SELECT rafraichir_voronoi();

CREATE OR REPLACE FUNCTION remettre_reservations_a_zero() RETURNS VOID LANGUAGE sql AS $$
 DELETE FROM lits_reservations WHERE expire_at <= now();
$$;

-- migrate:down
DROP TRIGGER IF EXISTS trg_alerte_emprise_avant_insert ON alertes_sismiques;
DROP TRIGGER IF EXISTS trg_alerte_apres_insert ON alertes_sismiques;
DROP TRIGGER IF EXISTS trg_hopitaux_voronoi ON hopitaux;
DROP TABLE IF EXISTS voronoi_cache,lits_reservations,parametres_georescue CASCADE;
ALTER TABLE alertes_sismiques DROP COLUMN IF EXISTS zone_tronquee;
ALTER TABLE alertes_sismiques ALTER COLUMN event_id DROP NOT NULL;
