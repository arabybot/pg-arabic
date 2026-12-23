\pset format unaligned
CREATE EXTENSION arabic;
-- Names of customers
SELECT arabic_normalize('مُحَمَّـد  أَحْمَد') = arabic_normalize('محمد احمد') AS same;
SELECT arabic_strip_marks('الـعَـرَبِيَّة') = 'العربية' AS stripped;
SELECT arabic_to_ascii_digits('١٬٢٥٠٫٧٥') AS ascii, arabic_from_ascii_digits('2026') = '٢٠٢٦' AS arabic;
SELECT arabic_share('أهلًا') AS all_of_it, arabic_share('OK تمام') > 0.6 AS most, arabic_share('12') IS NULL AS no_letters;
-- Phone numbers
SELECT arabic_phone('0100 123 4567', 'EG'), arabic_phone('٠٥٠١٢٣٤٥٦٧', 'السعودية'), arabic_phone('+971501234567');
SELECT * FROM arabic_phone_info('02 2391 2345', 'EG');
SELECT * FROM arabic_phone_info('0100 123 456', 'EG');
SELECT arabic_phone(NULL) IS NULL AS no_text, arabic_phone('0100 123 4567') IS NULL AS no_country, arabic_phone('+201001234567', NULL) AS not_needed;
SELECT arabic_phone(E'0100 123 4567\n', 'EG') AS one_line, arabic_phone(E'0100 123 4567\n0111 222 3333', 'EG') IS NULL AS two_numbers;
SELECT arabic_whatsapp_link('0100 123 4567', 'EG');
SELECT arabic_whatsapp_link('0100 123 4567', 'EG', E' أهلًا & 100%\n');
SELECT arabic_whatsapp_link('0100 123 4567', 'EG', ' ') = arabic_whatsapp_link('0100 123 4567', 'EG') AS no_message;
-- In a table: a generated column, an index and a rule
CREATE TABLE customers (
  name text NOT NULL,
  phone text CHECK (arabic_phone(phone) IS NOT DISTINCT FROM phone),
  key text GENERATED ALWAYS AS (arabic_normalize(name)) STORED
);
CREATE INDEX customers_name ON customers (arabic_normalize(name));
INSERT INTO customers SELECT 'عميل ' || n FROM generate_series(1, 5000) AS n;
INSERT INTO customers VALUES ('أحمد عليّ', arabic_phone('0100 123 4567', 'EG')) RETURNING phone, key = 'احمد علي' AS key;
INSERT INTO customers VALUES ('هدى');
\set VERBOSITY terse
INSERT INTO customers VALUES ('هدى', '0100 123 4567');
ANALYZE customers;
EXPLAIN (COSTS OFF) SELECT * FROM customers WHERE arabic_normalize(name) = 'احمد علي';
SELECT count(*) FROM customers WHERE arabic_normalize(name) = arabic_normalize('احمد على');
-- Thousands of cases, with the answers of the same functions in C++ (github.com/arabybot/duckdb-arabic)
CREATE TEMP TABLE cases (what text, written text, more text, expected text);
\copy cases FROM 'test/data/cases.tsv' WITH (ENCODING 'UTF8')
CREATE TEMP VIEW answers AS SELECT *, CASE what
  WHEN 'normalize' THEN arabic_normalize(written)
  WHEN 'strip' THEN arabic_strip_marks(written)
  WHEN 'ascii' THEN arabic_to_ascii_digits(written)
  WHEN 'arabic' THEN arabic_from_ascii_digits(written)
  WHEN 'share' THEN coalesce(to_char(arabic_share(written), 'FM0.0000'), '-')
  WHEN 'phone' THEN coalesce((SELECT country || ' ' || substr(phone, 2) || CASE WHEN mobile THEN ' m' ELSE ' o' END FROM arabic_phone_info(written, more)), '-')
  WHEN 'link' THEN arabic_whatsapp_link(written, 'EG', more)
END AS got FROM cases;
SELECT count(*) > 8000 AS enough, count(*) FILTER (WHERE what = 'phone' AND got <> '-') > 1500 AS numbers FROM answers;
SELECT what, written, more, expected, got FROM answers
WHERE got <> CASE WHEN what = 'share' AND expected <> '-' THEN to_char(expected::float8, 'FM0.0000') ELSE expected END
ORDER BY what, written LIMIT 20;
-- The extension goes away without a trace
DROP TABLE customers;
DROP VIEW answers;
DROP EXTENSION arabic;
