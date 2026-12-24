-- test/search.sql : which spellings PostgreSQL itself takes for the same word, method by method. Prints method|pair|answer.
\set QUIET 1
\pset format unaligned
\pset tuples_only on
\set ON_ERROR_STOP 0
\set VERBOSITY terse
SET client_min_messages = error;
SELECT 'version|0|' || current_setting('server_version');
CREATE EXTENSION IF NOT EXISTS unaccent;
CREATE EXTENSION IF NOT EXISTS pg_trgm;
CREATE TEMP TABLE pairs (n int, a text, b text);
INSERT INTO pairs VALUES (1, 'أحمد', 'احمد'), (2, 'على', 'علي'), (3, 'هبة', 'هبه'), (4, 'مُحَمَّد', 'محمد'), (5, 'محـــمد', 'محمد'),
  (6, '٠١٠', '010'), (7, 'سؤال', 'سوال'), (8, 'فائز', 'فايز'), (9, 'شئ', 'شيء'), (10, 'إيمان', 'ايمان'), (11, 'آمال', 'امال');

-- 1. a collation of ICU that ignores accents and case
CREATE COLLATION icu_level1 (provider = icu, locale = 'und-u-ks-level1', deterministic = false);
CREATE COLLATION icu_ar_level1 (provider = icu, locale = 'ar-u-ks-level1', deterministic = false);
-- 2. PostgreSQL 16 and later: the same with rules for Arabic letters. The strength stands in the rules: with rules, the one in the locale is not used
CREATE COLLATION arabic_names (provider = icu, locale = 'und', deterministic = false,
  rules = '[strength 1] &ا=أ=إ=آ=ٱ &ي=ى=ئ &و=ؤ &ه=ة');
CREATE COLLATION locale_strength (provider = icu, locale = 'und-u-ks-level1', deterministic = false, rules = '&ا=أ');
-- 3. every version: one built-in function. A letter with no partner at the same place in the second list is removed
CREATE FUNCTION one_spelling(text) RETURNS text IMMUTABLE STRICT PARALLEL SAFE LANGUAGE sql AS
  $$SELECT translate($1, 'أإآٱىئؤة٠١٢٣٤٥٦٧٨٩ًٌٍَُِّْٰـ', 'اااايي' || 'وه0123456789')$$;

SELECT '=|' || n || '|' || (a = b) FROM pairs ORDER BY n;
SELECT 'ILIKE|' || n || '|' || (a ILIKE b) FROM pairs ORDER BY n;
SELECT 'icu level1|' || n || '|' || (a = b COLLATE icu_level1) FROM pairs ORDER BY n;
SELECT 'icu ar level1|' || n || '|' || (a = b COLLATE icu_ar_level1) FROM pairs ORDER BY n;
SELECT 'icu rules|' || n || '|' || (a = b COLLATE arabic_names) FROM pairs ORDER BY n;
SELECT 'unaccent|' || n || '|' || (unaccent(a) = unaccent(b)) FROM pairs ORDER BY n;
SELECT 'fts simple|' || n || '|' || (to_tsvector('simple', a) @@ plainto_tsquery('simple', b)) FROM pairs ORDER BY n;
SELECT 'fts arabic|' || n || '|' || (to_tsvector('arabic', a) @@ plainto_tsquery('arabic', b)) FROM pairs ORDER BY n;
SELECT 'pg_trgm|' || n || '|' || (a % b) || ' ' || round(similarity(a, b)::numeric, 2) FROM pairs ORDER BY n;
SELECT 'translate|' || n || '|' || (one_spelling(a) = one_spelling(b)) FROM pairs ORDER BY n;
SELECT 'arabic_normalize|' || n || '|' || (arabic_normalize(a) = arabic_normalize(b)) FROM pairs ORDER BY n;

-- the Arabic dictionary of the full-text search has a list of words to leave out
SELECT 'fts word|' || w || '|' || coalesce(nullif(to_tsvector('arabic', w)::text, ''), 'left out') FROM unnest(ARRAY['على', 'علي', 'على حسن', 'هبة', 'هبه', 'أحمد', 'احمد', 'حمد', 'المكتبة', 'مكتبة', 'مكتبات', 'كتاب', 'والكتاب', 'ليلى', 'منى', 'من', 'رضا', 'هدى', 'نور', 'سيدة', 'سيد']) w;
SELECT 'locale strength used with rules|0|' || ('مُحَمَّد' = 'محمد' COLLATE locale_strength);
-- PostgreSQL 16 to 18 take the strength neither from the locale nor from the rules, so the vowel signs are made ignorable one by one
CREATE COLLATION arabic_marks (provider = icu, locale = 'und', deterministic = false,
  rules = '[strength 1] &[last tertiary ignorable]=\u064B=\u064C=\u064D=\u064E=\u064F=\u0650=\u0651=\u0652=\u0670 &ا=أ=إ=آ=ٱ &ي=ى=ئ &و=ؤ &ه=ة');
SELECT 'icu rules + marks|' || n || '|' || (a = b COLLATE arabic_marks) FROM pairs ORDER BY n;
CREATE COLLATION arabic_first (provider = icu, locale = 'und', deterministic = false,
  rules = '&[first tertiary ignorable]=ً=ٌ=ٍ=َ=ُ=ِ=ّ=ْ=ٰ &ا=أ=إ=آ=ٱ &ي=ى=ئ &و=ؤ &ه=ة');
SELECT 'icu rules + marks B|' || n || '|' || (a = b COLLATE arabic_first) FROM pairs ORDER BY n;
SELECT 'taken for the same|' || row_number() OVER () || '|' || x || ' ' || y || ': ar ' || (x = y COLLATE icu_ar_level1) || ', marks ' || (x = y COLLATE arabic_marks) || ', marks B ' || (x = y COLLATE arabic_first)
  FROM (VALUES ('هبة', 'هبت'), ('سؤال', 'سءال'), ('حسن', 'حسين'), ('على', 'علا'), ('Ahmed', 'ahmed'), ('café', 'cafe'), ('كريم', 'کريم'), ('أَحْمَد', 'احمد'), ('شَّرِيف', 'شريف'), ('عمرو', 'عمر'), ('بيت', 'بيث'), ('ضياء', 'ضيا'), ('ماء', 'ما')) v(x, y);
SELECT 'rules apart|0|' || string_agg((x = y COLLATE arabic_names)::text, ',') FROM (VALUES ('سالم', 'سليم'), ('على', 'علا'), ('هبة', 'هبي'), ('عمر', 'عمرو'), ('حسن', 'حسين'), ('هدى', 'هدا')) v(x, y);
SELECT 'order C|0|' || string_agg(w, ' ' ORDER BY w COLLATE "C") FROM unnest(ARRAY['أمل', 'احمد', 'إيمان', 'باسم', 'آمال', 'أحمد', 'اسماء']) w;
SELECT 'order rules|0|' || string_agg(w, ' ' ORDER BY w COLLATE arabic_names, w COLLATE "C") FROM unnest(ARRAY['أمل', 'احمد', 'إيمان', 'باسم', 'آمال', 'أحمد', 'اسماء']) w;

-- an ordinary user, an ordinary table, and the application's own query
CREATE ROLE app LOGIN; GRANT CREATE, USAGE ON SCHEMA public TO app; GRANT USAGE ON SCHEMA public TO app;
SET ROLE app;
CREATE COLLATION public.arabic_app (provider = icu, locale = 'und', deterministic = false, rules = '[strength 1] &ا=أ=إ=آ=ٱ &ي=ى=ئ &و=ؤ &ه=ة');
CREATE TABLE people (id int, name text);
INSERT INTO people SELECT i, (ARRAY['أحمد', 'محمد', 'فاطمة', 'هبة', 'على', 'إيمان', 'سالم'])[1 + i % 7] || ' ' || (ARRAY['حسن', 'علي', 'إبراهيم', 'السيد', 'عبده'])[1 + i % 5] || ' ' || i FROM generate_series(1, 200000) i;
CREATE TABLE people_f AS SELECT * FROM people;
SELECT 'before|0|' || count(*) FROM people WHERE name = 'احمد ابراهيم 7';
ALTER TABLE people ALTER COLUMN name TYPE text COLLATE public.arabic_app;
CREATE INDEX people_name ON people (name);
SELECT 'after|0|' || count(*) FROM people WHERE name = 'احمد ابراهيم 7';
RESET ROLE;
CREATE INDEX people_f_name ON people_f (one_spelling(name) text_pattern_ops);
ANALYZE people; ANALYZE people_f;
PREPARE p(text) AS SELECT * FROM people WHERE name = $1;
SELECT 'prepared|0|see next line'; EXECUTE p('احمد السيد 63');
SELECT 'plan rules =';
EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF, BUFFERS OFF) SELECT * FROM people WHERE name = 'احمد السيد 63';
SELECT 'plan translate =';
EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF, BUFFERS OFF) SELECT * FROM people_f WHERE one_spelling(name) = one_spelling('احمد السيد 63');
SELECT 'plan translate LIKE';
EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF, BUFFERS OFF) SELECT * FROM people_f WHERE one_spelling(name) LIKE 'احمد السيد 63%';
SELECT 'plan rules LIKE';
EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF, BUFFERS OFF) SELECT * FROM people WHERE name LIKE 'احمد السيد 63%';
SELECT 'rules ILIKE|0|' || count(*) FROM people WHERE name ILIKE 'احمد السيد 63%';
SELECT 'rules ~|0|' || count(*) FROM people WHERE name ~ '^احمد السيد 63$';
SELECT 'rules strpos|0|' || count(*) FROM people WHERE strpos(name, 'احمد السيد 63') = 1;
SELECT 'rules unique|0|'; CREATE UNIQUE INDEX ON people ((left(name, 60)));
CREATE TABLE u (name text COLLATE arabic_names PRIMARY KEY); INSERT INTO u VALUES ('أحمد'); INSERT INTO u VALUES ('احمد');
