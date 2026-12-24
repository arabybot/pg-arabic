-- test/search.sql : which spellings PostgreSQL itself takes for the same word, method by method. Prints method|pair|answer.
\set QUIET 1
\pset format unaligned
\pset tuples_only on
\set ON_ERROR_STOP 0
SET client_min_messages = error;
CREATE EXTENSION IF NOT EXISTS unaccent;
CREATE EXTENSION IF NOT EXISTS pg_trgm;
CREATE TEMP TABLE pairs (n int, a text, b text);
INSERT INTO pairs VALUES (1, 'أحمد', 'احمد'), (2, 'على', 'علي'), (3, 'هبة', 'هبه'), (4, 'مُحَمَّد', 'محمد'), (5, 'محـــمد', 'محمد'),
  (6, '٠١٠', '010'), (7, 'سؤال', 'سوال'), (8, 'شئ', 'شيء'), (9, 'المكتبة', 'مكتبة'), (10, 'إيمان', 'ايمان'), (11, 'آمال', 'امال');

CREATE COLLATION icu_level1 (provider = icu, locale = 'und-u-ks-level1', deterministic = false);
CREATE COLLATION icu_level2 (provider = icu, locale = 'und-u-ks-level2', deterministic = false);
CREATE COLLATION icu_ar_level1 (provider = icu, locale = 'ar-u-ks-level1', deterministic = false);
CREATE COLLATION icu_shifted (provider = icu, locale = 'und-u-ka-shifted-ks-level1', deterministic = false);
-- PostgreSQL 16 and later: a collation may bring rules of its own
CREATE COLLATION arabic_names (provider = icu, locale = 'und-u-ks-level1', deterministic = false, rules = '&ا=أ=إ=آ=ٱ &ي=ى &ه=ة &و=ؤ');

SELECT 'version|0|' || current_setting('server_version') || ' / ICU ' || coalesce((SELECT max(collversion) FROM pg_collation WHERE collname = 'und-x-icu'), '?');
SELECT '=|' || n || '|' || (a = b) FROM pairs ORDER BY n;
SELECT 'ILIKE|' || n || '|' || (a ILIKE b) FROM pairs ORDER BY n;
SELECT 'icu level1|' || n || '|' || (a = b COLLATE icu_level1) FROM pairs ORDER BY n;
SELECT 'icu level2|' || n || '|' || (a = b COLLATE icu_level2) FROM pairs ORDER BY n;
SELECT 'icu ar level1|' || n || '|' || (a = b COLLATE icu_ar_level1) FROM pairs ORDER BY n;
SELECT 'icu shifted|' || n || '|' || (a = b COLLATE icu_shifted) FROM pairs ORDER BY n;
SELECT 'icu rules|' || n || '|' || (a = b COLLATE arabic_names) FROM pairs ORDER BY n;
SELECT 'unaccent|' || n || '|' || (unaccent(a) = unaccent(b)) FROM pairs ORDER BY n;
SELECT 'unaccent + NFKD|' || n || '|' || (unaccent(normalize(a, NFKD)) = unaccent(normalize(b, NFKD))) FROM pairs ORDER BY n;
SELECT 'fts simple|' || n || '|' || (to_tsvector('simple', a) @@ plainto_tsquery('simple', b)) FROM pairs ORDER BY n;
SELECT 'fts arabic|' || n || '|' || (to_tsvector('arabic', a) @@ plainto_tsquery('arabic', b)) FROM pairs ORDER BY n;
SELECT 'pg_trgm %|' || n || '|' || (a % b) || ' ' || round(similarity(a, b)::numeric, 2) FROM pairs ORDER BY n;
SELECT 'arabic_normalize|' || n || '|' || (arabic_normalize(a) = arabic_normalize(b)) FROM pairs ORDER BY n;
-- LIKE on such a collation: PostgreSQL 18 and later
SELECT 'LIKE level1|4|' || ('مُحَمَّد علي' COLLATE icu_level1 LIKE 'محمد%');
SELECT 'LIKE rules|1|' || ('أحمد على' COLLATE arabic_names LIKE 'احمد%');
SELECT 'LIKE rules|2|' || ('أحمد على حسن' COLLATE arabic_names LIKE '%علي%');
-- the rules keep other words apart
SELECT 'rules apart|0|' || string_agg((x = y COLLATE arabic_names)::text, ',') FROM (VALUES ('سالم', 'سليم'), ('على', 'علا'), ('هبة', 'هبي'), ('عمر', 'عمرو'), ('ab', 'AB')) v(x, y);
-- does an index work with it?
CREATE TABLE people (id int, name text COLLATE arabic_names);
CREATE TABLE people_f (id int, name text);
INSERT INTO people_f SELECT i, (ARRAY['أحمد', 'محمد', 'فاطمة', 'هبة', 'على', 'إيمان', 'سالم'])[1 + i % 7] || ' ' || (ARRAY['حسن', 'علي', 'إبراهيم', 'السيد', 'عبده'])[1 + i % 5] || ' ' || i FROM generate_series(1, 200000) i;
INSERT INTO people SELECT * FROM people_f;
CREATE INDEX people_name ON people (name);
CREATE INDEX people_f_name ON people_f (arabic_normalize(name));
ANALYZE people; ANALYZE people_f;
\set ECHO none
SELECT 'found by rules|0|' || count(*) FROM people WHERE name = 'احمد ابراهيم 7';
SELECT 'found by function|0|' || count(*) FROM people_f WHERE arabic_normalize(name) = arabic_normalize('احمد ابراهيم 7');
SELECT 'sample|0|' || string_agg(name, ' ; ' ORDER BY id) FROM people WHERE id IN (6, 7, 8, 12, 14);
SELECT 'size rules|0|' || pg_size_pretty(pg_relation_size('people_name'));
SELECT 'size function|0|' || pg_size_pretty(pg_relation_size('people_f_name'));
EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF) SELECT * FROM people WHERE name = 'احمد السيد 63';
EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF) SELECT * FROM people_f WHERE arabic_normalize(name) = arabic_normalize('احمد السيد 63');
EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF) SELECT * FROM people_f WHERE replace(replace(name, 'أ', 'ا'), 'ى', 'ي') = 'احمد السيد 63';
