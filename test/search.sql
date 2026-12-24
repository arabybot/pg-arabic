-- test/search.sql : which spellings PostgreSQL itself takes for the same word, method by method.
-- Prints method|number of the pair|answer. Run by .github/workflows/search.yml on PostgreSQL 14 to 19; needs the extension arabic
-- for the last method only.
\set QUIET 1
\pset format unaligned
\pset tuples_only on
\set ON_ERROR_STOP 0
\set VERBOSITY terse
SET client_min_messages = error;
CREATE EXTENSION IF NOT EXISTS unaccent;
CREATE EXTENSION IF NOT EXISTS pg_trgm;
SELECT 'version|0|' || current_setting('server_version');
CREATE TEMP TABLE pairs (n int, a text, b text);
INSERT INTO pairs VALUES (1, 'أحمد', 'احمد'), (2, 'إيمان', 'ايمان'), (3, 'آمال', 'امال'), (4, 'على', 'علي'), (5, 'هبة', 'هبه'),
  (6, 'مُحَمَّد', 'محمد'), (7, 'محـــمد', 'محمد'), (8, 'سؤال', 'سوال'), (9, 'فائز', 'فايز'), (10, '٠١٠', '010'), (11, 'شئ', 'شيء');

-- 1. A collation of ICU that ignores accents and case, with the general locale and with the Arabic one
CREATE COLLATION icu_level1 (provider = icu, locale = 'und-u-ks-level1', deterministic = false);
CREATE COLLATION icu_ar_level1 (provider = icu, locale = 'ar-u-ks-level1', deterministic = false);

-- 2. PostgreSQL 16 and later: a collation with rules of its own. The first rule makes the vowel signs ignorable,
--    the others give letters that people write for one another the same weight
CREATE COLLATION arabic_names (
  provider = icu, locale = 'und', deterministic = false,
  rules = U&'&[first tertiary ignorable]
    =\064B=\064C=\064D=\064E=\064F=\0650=\0651=\0652=\0670
    &ا=أ=إ=آ=ٱ &ي=ى=ئ &و=ؤ &ه=ة');

-- 3. Every version: one built-in function. A sign with no partner at the same place of the second list is removed
CREATE FUNCTION one_spelling(text) RETURNS text IMMUTABLE STRICT PARALLEL SAFE LANGUAGE sql AS
  $$SELECT translate($1, U&'أإآٱىئؤة٠١٢٣٤٥٦٧٨٩\0640\064B\064C\064D\064E\064F\0650\0651\0652\0670', 'ااااييوه0123456789')$$;

SELECT '=|' || n || '|' || (a = b) FROM pairs ORDER BY n;
SELECT 'ILIKE|' || n || '|' || (a ILIKE b) FROM pairs ORDER BY n;
SELECT 'unaccent|' || n || '|' || (unaccent(a) = unaccent(b)) FROM pairs ORDER BY n;
SELECT 'und-u-ks-level1|' || n || '|' || (a = b COLLATE icu_level1) FROM pairs ORDER BY n;
SELECT 'ar-u-ks-level1|' || n || '|' || (a = b COLLATE icu_ar_level1) FROM pairs ORDER BY n;
SELECT 'collation with rules|' || n || '|' || (a = b COLLATE arabic_names) FROM pairs ORDER BY n;
SELECT 'full text simple|' || n || '|' || (to_tsvector('simple', a) @@ plainto_tsquery('simple', b)) FROM pairs ORDER BY n;
SELECT 'full text arabic|' || n || '|' || (to_tsvector('arabic', a) @@ plainto_tsquery('arabic', b)) FROM pairs ORDER BY n;
SELECT 'pg_trgm|' || n || '|' || (a % b) FROM pairs ORDER BY n;
SELECT 'translate|' || n || '|' || (one_spelling(a) = one_spelling(b)) FROM pairs ORDER BY n;
SELECT 'arabic_normalize|' || n || '|' || (arabic_normalize(a) = arabic_normalize(b)) FROM pairs ORDER BY n;

-- Words that must stay apart, and the same letter written as two characters
SELECT 'apart|' || row_number() OVER () || '|' || x || ' ' || y || ': ar ' || (x = y COLLATE icu_ar_level1) || ', rules ' || (x = y COLLATE arabic_names) || ', translate ' || (one_spelling(x) = one_spelling(y))
  FROM (VALUES ('هبة', 'هبت'), ('حسن', 'حسين'), ('على', 'علا'), ('سالم', 'سليم'), ('عمر', 'عمرو'), ('بيت', 'بيث'), ('ماء', 'ما'), ('Ahmed', 'ahmed'), ('café', 'cafe')) v(x, y);
SELECT 'two characters|1|' || ('احمد' = normalize('أحمد', NFD) COLLATE arabic_names) || ' ' || ('احمد' = normalize('أحمد', NFD) COLLATE icu_ar_level1);
SELECT 'stem|' || row_number() OVER () || '|' || w || ' ' || to_tsvector('arabic', w)::text FROM unnest(ARRAY['على', 'علي', 'هبة', 'هبه', 'المكتبة', 'مكتبة']) w;
SELECT 'order "C"|0|' || string_agg(w, ' ' ORDER BY w COLLATE "C") FROM unnest(ARRAY['أمل', 'احمد', 'إيمان', 'باسم', 'آمال', 'اسماء']) w;
SELECT 'order rules|0|' || string_agg(w, ' ' ORDER BY w COLLATE arabic_names) FROM unnest(ARRAY['أمل', 'احمد', 'إيمان', 'باسم', 'آمال', 'اسماء']) w;

-- Does a strength reach a collation that has rules?
CREATE COLLATION in_locale (provider = icu, locale = 'und-u-ks-level1', deterministic = false, rules = '&ا=أ');
CREATE COLLATION in_rules (provider = icu, locale = 'und', deterministic = false, rules = '[strength 1] &ا=أ');
SELECT 'strength in the locale|0|' || ('مُحَمَّد' = 'محمد' COLLATE in_locale);
SELECT 'strength in the rules|0|' || ('مُحَمَّد' = 'محمد' COLLATE in_rules);

-- An ordinary user, a table of 200,000 names, and the query that the application already has
CREATE ROLE app; GRANT CREATE, USAGE ON SCHEMA public TO app; SET ROLE app;
CREATE COLLATION public.arabic_app (
  provider = icu, locale = 'und', deterministic = false,
  rules = U&'&[first tertiary ignorable]
    =\064B=\064C=\064D=\064E=\064F=\0650=\0651=\0652=\0670
    &ا=أ=إ=آ=ٱ &ي=ى=ئ &و=ؤ &ه=ة');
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
SELECT 'plan rules =';
EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF, BUFFERS OFF) SELECT * FROM people WHERE name = 'احمد السيد 63';
SELECT 'plan rules LIKE';
EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF, BUFFERS OFF) SELECT * FROM people WHERE name LIKE 'احمد السيد 63%';
SELECT 'plan translate =';
EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF, BUFFERS OFF) SELECT * FROM people_f WHERE one_spelling(name) = one_spelling('أحمد السيد 63');
SELECT 'plan translate LIKE';
EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF, BUFFERS OFF) SELECT * FROM people_f WHERE one_spelling(name) LIKE 'احمد السيد 63%';
SELECT 'ILIKE on rules|0|' || count(*) FROM people WHERE name ILIKE 'احمد السيد 63%';
SELECT 'regular expression on rules|0|' || count(*) FROM people WHERE name ~ '^احمد السيد 63$';
CREATE TABLE unique_names (name text COLLATE arabic_names UNIQUE);
INSERT INTO unique_names VALUES ('أحمد'); INSERT INTO unique_names VALUES ('احمد');
