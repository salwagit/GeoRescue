\set ON_ERROR_STOP on
EXPLAIN (ANALYZE,BUFFERS)
WITH candidats AS (
 SELECT h.* FROM hopitaux h
 ORDER BY h.geom <-> ST_SetSRID(ST_MakePoint(-7.62,33.58),4326)
 LIMIT 20
)
SELECT nom,
       ROUND((ST_Distance(geom::geography,
       ST_SetSRID(ST_MakePoint(-7.62,33.58),4326)::geography)/1000)::numeric,3) AS distance_km
FROM candidats
WHERE ST_DWithin(geom::geography,
      ST_SetSRID(ST_MakePoint(-7.62,33.58),4326)::geography,80000)
ORDER BY ST_Distance(geom::geography,
         ST_SetSRID(ST_MakePoint(-7.62,33.58),4326)::geography);
