\set ON_ERROR_STOP on
DO $$
DECLARE c INT; n INT; a_id INT; d_id TEXT;
BEGIN
 SELECT COUNT(*) INTO c FROM hopitaux; IF c<>10 THEN RAISE EXCEPTION '10 hôpitaux attendus, trouvé %',c; END IF;
 SELECT SUM(lits_disponibles) INTO n FROM hopitaux; IF n<>615 THEN RAISE EXCEPTION '615 lits attendus, trouvé %',n; END IF;
 SELECT COUNT(*) INTO c FROM secteurs; IF c<>35 THEN RAISE EXCEPTION '35 secteurs attendus'; END IF;
END $$;

BEGIN;
INSERT INTO alertes_sismiques(event_id,magnitude,geom,source)
VALUES ('TEST-IDEMPOTENCE',6,ST_SetSRID(ST_MakePoint(-7.62,33.58),4326),'SCENARIO')
ON CONFLICT(event_id) DO NOTHING;
INSERT INTO alertes_sismiques(event_id,magnitude,geom,source)
VALUES ('TEST-IDEMPOTENCE',6,ST_SetSRID(ST_MakePoint(-7.62,33.58),4326),'SCENARIO')
ON CONFLICT(event_id) DO NOTHING;
DO $$ BEGIN
 IF (SELECT COUNT(*) FROM alertes_sismiques WHERE event_id='TEST-IDEMPOTENCE')<>1 THEN RAISE EXCEPTION 'idempotence échouée'; END IF;
END $$;
ROLLBACK;

DO $$
BEGIN
 BEGIN
  INSERT INTO alertes_sismiques(event_id,magnitude,geom,source)
  VALUES ('TEST-HORS-EMPRISE',6,ST_SetSRID(ST_MakePoint(-9,33.58),4326),'SCENARIO');
  RAISE EXCEPTION 'Le rejet hors emprise attendu n’a pas été appliqué';
 EXCEPTION WHEN SQLSTATE '22023' THEN
  IF SQLERRM='Epicentre hors emprise GeoRescue' THEN NULL; ELSE RAISE; END IF;
 WHEN OTHERS THEN
  RAISE;
 END;
END $$;

SELECT 'M5/M6/M7' AS cas;
WITH m(mag) AS (VALUES (5::REAL),(6::REAL),(7::REAL))
SELECT m.mag, (0.003*power(GREATEST(m.mag-3,0),2)) AS facteur_sans_population
FROM m;

SELECT 'rayons' AS cas, niveau, rayon_impact_km(6,niveau) AS rayon_km
FROM (VALUES ('SEVERE'),('MODERE'),('LEGER')) t(niveau);
