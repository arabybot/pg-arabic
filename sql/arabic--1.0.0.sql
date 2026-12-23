-- arabic 1.0.0: Arabic text and phone numbers. Everything here is SQL and PL/pgSQL.
\echo Use "CREATE EXTENSION arabic" to load this file. \quit

-- ---------------------------------------------------------------- text

-- The joined shapes of old programs and PDF files, as the letters they stand for
CREATE FUNCTION arabic__shapes(text) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE
AS $$
  SELECT string_agg(CASE WHEN sign ~ '[\uFB50-\uFDFF\uFE70-\uFEFC]' THEN ltrim(normalize(sign, NFKC), ' ') ELSE sign END, '' ORDER BY at)
  FROM unnest(string_to_array($1, NULL)) WITH ORDINALITY AS signs (sign, at)
$$;

CREATE FUNCTION arabic_normalize(text) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE
AS $$
  SELECT btrim(regexp_replace(translate(regexp_replace(
      CASE WHEN $1 ~ '[\uFB50-\uFDFF\uFE70-\uFEFC]' THEN @extschema@.arabic__shapes($1) ELSE $1 END,
      -- vowel signs, tatweel, marks of direction
      '[\u0610-\u061A\u061C\u0640\u064B-\u065F\u0670\u06D6-\u06DC\u06DF-\u06E4\u06E7\u06E8\u06EA-\u06ED\u08CA-\u08E1\u08E3-\u08FF\u00AD\u200B-\u200F\u202A-\u202E\u2060-\u2069\uFEFF]+', '', 'g'),
      -- alef with madda, hamza above, hamza below, wasla; alef maksura, Persian yeh, yeh with two dots, yeh with hamza;
      -- waw with hamza; Persian kaf; teh marbuta, two Urdu hehs, Kurdish ae; the point and the comma of numbers
      U&'\0622\0623\0625\0671\0649\06CC\06D0\0626\0624\06A9\0629\06BE\06C1\06D5\066B\066C'
        || U&'\0660\0661\0662\0663\0664\0665\0666\0667\0668\0669'
        || U&'\06F0\06F1\06F2\06F3\06F4\06F5\06F6\06F7\06F8\06F9'
        || U&'\FF10\FF11\FF12\FF13\FF14\FF15\FF16\FF17\FF18\FF19',
      U&'\0627\0627\0627\0627\064A\064A\064A\064A\0648\0643\0647\0647\0647\0647.,'
        || '012345678901234567890123456789'),
    '[\u0009-\u000D\u0020\u0085\u00A0\u2000-\u200A\u2028\u2029\u202F\u205F\u3000]+', ' ', 'g'), ' ')
$$;

CREATE FUNCTION arabic_strip_marks(text) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE
AS $$
  SELECT regexp_replace($1, '[\u0610-\u061A\u0640\u064B-\u065F\u0670\u06D6-\u06DC\u06DF-\u06E4\u06E7\u06E8\u06EA-\u06ED\u08CA-\u08E1\u08E3-\u08FF]+', '', 'g')
$$;

CREATE FUNCTION arabic_to_ascii_digits(text) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE
AS $$
  SELECT translate($1,
    U&'\066B\066C'
      || U&'\0660\0661\0662\0663\0664\0665\0666\0667\0668\0669'
      || U&'\06F0\06F1\06F2\06F3\06F4\06F5\06F6\06F7\06F8\06F9'
      || U&'\FF10\FF11\FF12\FF13\FF14\FF15\FF16\FF17\FF18\FF19',
    '.,012345678901234567890123456789')
$$;

CREATE FUNCTION arabic_from_ascii_digits(text) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE
AS $$
  SELECT translate($1, '0123456789', U&'\0660\0661\0662\0663\0664\0665\0666\0667\0668\0669')
$$;

CREATE FUNCTION arabic_share(text) RETURNS double precision
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE
AS $$
  SELECT arabic::double precision / nullif(arabic + other, 0)
  FROM (
    SELECT
      length(regexp_replace($1, '[^\u0620-\u063F\u0641-\u064A\u066E\u066F\u0671-\u06D3\u06D5\u06EE\u06EF\u06FA-\u06FF\u0750-\u077F\u0870-\u0887\u08A0-\u08C9\uFB50-\uFBB1\uFBD3-\uFD3D\uFD50-\uFDFB\uFE70-\uFEFC]+', '', 'g')) AS arabic,
      length(regexp_replace($1, '[^A-Za-z\u00C0-\u00D6\u00D8-\u00F6\u00F8-\u02AF\u0370-\u05F4\u0700-\u074F\u0780-\u086F\u0900-\u1FFF\u3041-\u30FF\u3400-\u9FFF\uAC00-\uD7A3\U00020000-\U0003FFFF]+', '', 'g')) AS other
  ) AS letters
$$;

-- ---------------------------------------------------------------- phone numbers

-- `possible` is every number of a length and a beginning that the country has, `mobile` and `other` are the real ones.
-- `trunk`: a 0 is dialled before the number inside the country.
CREATE FUNCTION arabic__rules()
RETURNS TABLE (country text, code text, trunk boolean, possible text, mobile text, other text, names text[])
LANGUAGE sql IMMUTABLE PARALLEL SAFE ROWS 22
AS $$
  VALUES
-- <rules>
    ('EG', '20', true,
     '^(?:[189][0-9]{8,9}|[24-6][0-9]{8}|[135][0-9]{7})$',
     '^(?:1[0-25][0-9]{8})$',
     '^(?:13[23][0-9]{6}|(?:15|57)[0-9]{6,7}|(?:2[0-9]|3|4[05-8]|5[05]|6[24-689]|8[2468]|9[235-7])[0-9]{7}|800[0-9]{7})$',
     ARRAY['egypt', 'égypte', 'جمهوريه مصر العربيه', 'مصر']),
    ('SA', '966', true,
     '^(?:(?:[15][0-9]|800|92)[0-9]{7})$',
     '^(?:579[0-8][0-9]{5}|5(?:[013-689][0-9]|7[0-8])[0-9]{6})$',
     '^(?:1(?:1[0-9]|2[24-8]|3[35-8]|4[3-68]|6[2-5]|7[235-7])[0-9]{6}|800[0-9]{7}|920[0-9]{6})$',
     ARRAY['arabie saoudite', 'ksa', 'saudi', 'saudi arabia', 'السعوديه', 'المملكه العربيه السعوديه']),
    ('AE', '971', true,
     '^(?:(?:[4-7][0-9]|9[0-689])[0-9]{7}|800[0-9]{2,9}|[2-4679][0-9]{7})$',
     '^(?:5[02-68][0-9]{7})$',
     '^(?:[2-4679][2-8][0-9]{6}|600[25][0-9]{5}|400[0-9]{6}|800[0-9]{2,9}|700[05][0-9]{5})$',
     ARRAY['emirates', 'uae', 'united arab emirates', 'émirats arabes unis', 'الامارات', 'الامارات العربيه المتحده']),
    ('KW', '965', false,
     '^(?:18[0-9]{5}|(?:[2569][0-9]|41)[0-9]{6})$',
     '^(?:(?:41[0-9][0-9]|5(?:(?:[05][0-9]|1[0-7]|6[56])[0-9]|2(?:22|5[25])|7(?:55|77)|88[58]|999)|6(?:(?:0[034679]|5[015-9]|6[0-9])[0-9]|1(?:00|11|6[16])|2[26]2|3[36]3|4[46]4|7(?:0[013-9]|[67][0-9])|8[68]8|9(?:[069][0-9]|3[039]))|9(?:(?:[04679][0-9]|8[057-9])[0-9]|1(?:00|1[01]|99)|2(?:00|2[0-9])|3(?:00|3[03])|5(?:00|5[0-9])))[0-9]{4})$',
     '^(?:2(?:[23][0-9][0-9]|4(?:[1-35-9][0-9]|44)|5(?:0[034]|[2-46][0-9]|5[1-3]|7[1-7]))[0-9]{4}|18[0-9]{5})$',
     ARRAY['koweït', 'kuwait', 'الكويت']),
    ('QA', '974', false,
     '^(?:800[0-9]{4}|(?:2|800)[0-9]{6}|(?:0080|[3-7])[0-9]{7})$',
     '^(?:[35-7][0-9]{7})$',
     '^(?:4(?:(?:[014][0-9][0-9]|999)[0-9]|2022)[0-9]{3}|800[0-9]{4}|(?:0080[01]|800)[0-9]{6})$',
     ARRAY['qatar', 'قطر']),
    ('BH', '973', false,
     '^(?:[136-9][0-9]{7})$',
     '^(?:(?:3(?:[0-79][0-9]|8[0-57-9])[0-9]|6(?:3(?:00|33|6[16])|441|6(?:3[03-9]|[69][0-9]|7[0-689])))[0-9]{4})$',
     '^(?:(?:1(?:3[1356]|6[0156]|7[0-9])[0-9]|6(?:1[16][0-9]|500|6(?:0[0-9]|3[12]|44|55|7[7-9]|88)|9[69][69])|7(?:[07][0-9][0-9]|1(?:11|78)))[0-9]{4}|8[02369][0-9]{6}|84[0-9]{6})$',
     ARRAY['bahrain', 'bahreïn', 'البحرين']),
    ('OM', '968', false,
     '^(?:(?:1505|[279][0-9]{3}|500)[0-9]{4}|800[0-9]{5,6})$',
     '^(?:(?:1505|90[1-9][0-9])[0-9]{4}|(?:7[124-9]|9[1-9])[0-9]{6})$',
     '^(?:2[1-6][0-9]{6}|8007[0-9]{4,5}|(?:500|800[05])[0-9]{4})$',
     ARRAY['oman', 'سلطنه عمان', 'عمان']),
    ('JO', '962', true,
     '^(?:(?:(?:[2689]|7[0-9])[0-9]|32|427|53)[0-9]{6})$',
     '^(?:(?:427|7(?:11|[29][0-9]|[78][0-25-9]))[0-9]{6})$',
     '^(?:87(?:000|90[01])[0-9]{3}|(?:2(?:6(?:2[0-35-9]|3[0-578]|4[24-7]|5[0-24-8]|[6-8][023]|9[0-3])|7(?:0[1-79]|10|2[014-7]|3[0-689]|4[019]|5[0-3578]))|32(?:0[1-69]|1[1-35-7]|2[024-7]|3[0-9]|4[0-3]|[5-7][023])|53(?:0[0-3]|[13][023]|2[0-59]|49|5[0-35-9]|6[15]|7[45]|8[1-6]|9[0-36-9])|6(?:2(?:[05]0|22)|3(?:00|33)|4(?:0[0-25]|1[2-7]|2[0569]|[38][07-9]|4[025689]|6[0-589]|7[0-9]|9[0-2])|5(?:[01][056]|2[034]|3[0-57-9]|4[178]|5[0-69]|6[0-35-9]|7[1-379]|8[0-68]|9[0239]))|87(?:20|7[078]|99))[0-9]{4}|8(?:10|8[0-9])[0-9]{5}|80[0-9]{6}|70[0-9]{7}|85[0-9]{6})$',
     ARRAY['jordan', 'jordanie', 'الاردن', 'المملكه الاردنيه الهاشميه']),
    ('LB', '961', true,
     '^(?:[27-9][0-9]{7}|[13-9][0-9]{6})$',
     '^(?:(?:(?:3|81)[0-9]|7(?:[01][0-9]|6[013-9]|8[7-9]|9[0-4]))[0-9]{5})$',
     '^(?:7(?:62|8[0-6]|9[04-9])[0-9]{4}|(?:[14-69][0-9]|2(?:[14-69][0-9]|[78][1-9])|7[2-57]|8[02-9])[0-9]{5}|80[0-9]{6})$',
     ARRAY['lebanon', 'liban', 'لبنان']),
    ('SY', '963', true,
     '^(?:[1-359][0-9]{8}|[1-5][0-9]{7})$',
     '^(?:(?:50|9[03-689])[0-9]{7})$',
     '^(?:(?:1(?:[1478][0-9]|[2356])|21[0-9]|3(?:[13][0-9]|4)|4[134]|5[1-3])[0-9]{6}|2[1-5][0-9]{6})$',
     ARRAY['syria', 'syrie', 'سوريا', 'سوريه']),
    ('IQ', '964', true,
     '^(?:(?:1|7[0-9][0-9])[0-9]{7}|[2-6][0-9]{7,8})$',
     '^(?:7[3-9][0-9]{8})$',
     '^(?:1[0-9]{7}|(?:2[13-5]|3[02367]|4[023]|5[03]|6[026])[0-9]{6,7})$',
     ARRAY['irak', 'iraq', 'العراق']),
    ('PS', '970', true,
     '^(?:[2489]2[0-9]{6}|(?:1[0-9]|5)[0-9]{8})$',
     '^(?:5[69][0-9]{7})$',
     '^(?:(?:22[2-47-9]|42[45]|82[014-68]|92[3569])[0-9]{5}|1800[0-9]{6}|1700[0-9]{6})$',
     ARRAY['palestine', 'palestinian territories', 'territoires palestiniens', 'الاراضي الفلسطينيه', 'فلسطين']),
    ('YE', '967', true,
     '^(?:(?:1|7[0-9])[0-9]{7}|[1-7][0-9]{6})$',
     '^(?:7[0-378][0-9]{7})$',
     '^(?:78[0-7][0-9]{4}|17[0-9]{6}|(?:[12][2-68]|3[2358]|4[2-58]|5[2-6]|6[3-58]|7[24-6])[0-9]{5})$',
     ARRAY['yemen', 'yémen', 'اليمن']),
    ('SD', '249', true,
     '^(?:[19][0-9]{8})$',
     '^(?:(?:1[0-2]|9[0-3569])[0-9]{7})$',
     '^(?:1(?:5[0-9]|8[35-7])[0-9]{6})$',
     ARRAY['soudan', 'sudan', 'السودان']),
    ('LY', '218', true,
     '^(?:[2-9][0-9]{8})$',
     '^(?:9[1-6][0-9]{7})$',
     '^(?:(?:2(?:0[56]|[1-6][0-9]|7[124579]|8[124])|3(?:1[0-9]|2[2356])|4(?:[17][0-9]|2[1-357]|5[2-4]|8[124])|5(?:[1347][0-9]|2[1-469]|5[13-5]|8[1-4])|6(?:[1-479][0-9]|5[2-57]|8[1-5])|7(?:[13][0-9]|2[13-79])|8(?:[124][0-9]|5[124]|84))[0-9]{6})$',
     ARRAY['libya', 'libye', 'ليبيا']),
    ('TN', '216', false,
     '^(?:[2-57-9][0-9]{7})$',
     '^(?:3(?:001|[12]40)[0-9]{4}|(?:(?:[259][0-9]|4[0-8])[0-9]|3(?:1[1-35]|6[0-4]|91))[0-9]{5})$',
     '^(?:81200[0-9]{3}|(?:3[0-2]|7[0-9])[0-9]{6}|8010[0-9]{4}|8[12]10[0-9]{4})$',
     ARRAY['tunisia', 'tunisie', 'تونس']),
    ('DZ', '213', true,
     '^(?:(?:[1-4]|[5-79][0-9]|80)[0-9]{7})$',
     '^(?:5(?:4[0-29]|6[0-5])[0-9]{6}|(?:55|6[0-9]|7[7-9])[0-9]{7})$',
     '^(?:(?:[1-4][0-9][0-9]|9619)[0-9]{5}|98[23][0-9]{6}|800[0-9]{6}|80[12]1[0-9]{5})$',
     ARRAY['algeria', 'algérie', 'الجزاير']),
    ('MA', '212', true,
     '^(?:[5-8][0-9]{8})$',
     '^(?:(?:6(?:[0-79][0-9]|8[0-247-9])|7(?:[016-8][0-9]|2[0-8]|3[01]|5[0-5]))[0-9]{6})$',
     '^(?:5(?:(?:18|4[0679]|5[03])[0-9]|2(?:[0-25-79][0-9]|3[1-578]|4[02-46-8]|8[0235-9])|3(?:[0-47][0-9]|5[02-9]|6[02-8]|8[014-9]|9[3-9]))[0-9]{5}|(?:592(?:4[0-2]|93)|80[89][0-9][0-9])[0-9]{4}|80[0-7][0-9]{6}|528[89][0-9]{5}|(?:592(?:4[0-2]|93)|80[89][0-9][0-9])[0-9]{4}|80[0-7][0-9]{6})$',
     ARRAY['maroc', 'morocco', 'المغرب']),
    ('MR', '222', false,
     '^(?:800[0-9]{5}|(?:[2-4][0-9]|77)[0-9]{6})$',
     '^(?:(?:[2-4][0-46-9]|77)[0-9]{6})$',
     '^(?:(?:25[08]|35[0-9]|45[1-7])[0-9]{5}|800[0-9]{5})$',
     ARRAY['mauritania', 'mauritanie', 'موريتانيا']),
    ('SO', '252', true,
     '^(?:[346-9][0-9]{8}|[12679][0-9]{7}|[1-5][0-9]{6}|[1348][0-9]{5})$',
     '^(?:(?:(?:15|(?:3[59]|4[89]|6[0-9]|7[0-35-9]|8[08])[0-9]|9(?:0[0-9]|[2-9]))[0-9]|2(?:4[0-9]|8))[0-9]{5}|(?:[67][0-9][0-9]|904)[0-9]{5})$',
     '^(?:(?:1[0-9]|2[0-79]|3[0-46-8]|4[0-7]|5[57-9])[0-9]{5}|(?:[134][0-9]|8[125])[0-9]{4})$',
     ARRAY['somalia', 'somalie', 'الصومال']),
    ('DJ', '253', false,
     '^(?:(?:2[0-9]|77)[0-9]{6})$',
     '^(?:77[0-9]{6})$',
     '^(?:2(?:1[2-5]|7[45])[0-9]{5})$',
     ARRAY['djibouti', 'جيبوتي']),
    ('KM', '269', false,
     '^(?:[3478][0-9]{6})$',
     '^(?:[34][0-9]{6})$',
     '^(?:7[4-7][0-9]{5})$',
     ARRAY['comores', 'comoros', 'جزر القمر'])
-- </rules>
$$;

-- 0100 123 4567 -> 100 123 4567
CREATE FUNCTION arabic__national(digits text, possible text, trunk boolean) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE
AS $$
  SELECT CASE
    WHEN trunk AND left(digits, 1) = '0' AND NOT (digits ~ possible AND substr(digits, 2) !~ possible) THEN substr(digits, 2)
    ELSE digits
  END
$$;

CREATE FUNCTION arabic_phone_info(written text, home text DEFAULT NULL, OUT phone text, OUT country text, OUT mobile boolean)
LANGUAGE plpgsql IMMUTABLE PARALLEL SAFE
AS $$
DECLARE
  line text;
  digits text;
  plus boolean := true;
  name text;
  rule record;
  tries text[];
  one text;
BEGIN
  IF written IS NULL THEN
    RETURN;
  END IF;
  -- One kind of digit, of space and of long dash. A long dash is allowed, but it does not stand between two numbers.
  line := btrim(regexp_replace(regexp_replace(@extschema@.arabic_to_ascii_digits(translate(
      regexp_replace(written, '[\u061C\u00AD\u200B-\u200F\u202A-\u202E\u2060-\u2069\uFEFF]+', '', 'g'),
      U&'\066B\066C', '__')),
    '[\u0009\u000B-\u000D\u0085\u00A0\u2000-\u200A\u2028\u2029\u202F\u205F\u3000]', ' ', 'g'),
    '[\u2010-\u2015\u2212]', '~', 'g'), E' \n');

  -- https://wa.me/2010..., https://api.whatsapp.com/send?phone=2010...
  digits := coalesce(
    substring(line FROM '(?i)wa\.me/\+?([0-9]{7,15})(?![0-9A-Za-z_]|[^\u0001-\u007F])'),
    substring(line FROM '(?i)\?phone=\+?([0-9]{7,15})(?![0-9A-Za-z_]|[^\u0001-\u007F])'),
    substring(line FROM '(?i)&phone=\+?([0-9]{7,15})(?![0-9A-Za-z_]|[^\u0001-\u007F])'));

  IF digits IS NULL THEN
    line := regexp_replace(line, '^(?:tel|whatsapp|sms): *', '', 'i');
    IF line !~ '^[0-9 ().+~/\\,;|\n-]*$' THEN
      RETURN; -- letters: this is not a number
    END IF;
    IF (SELECT count(*) > 1 FROM regexp_split_to_table(line, '[/\\,;|\n]| - ') AS part
        WHERE length(regexp_replace(part, '[^0-9]+', '', 'g')) > 6) THEN
      RETURN; -- two numbers in one cell: which one?
    END IF;
    plus := line ~ '^[ (]*\+';
    digits := regexp_replace(line, '[^0-9]+', '', 'g');
    IF length(digits) NOT BETWEEN 4 AND 18 THEN
      RETURN;
    END IF;
  END IF;

  -- EG, 20, +20, 0020, Egypt, مصر
  IF home <> '' THEN
    name := translate(lower(@extschema@.arabic_normalize(home) COLLATE "C"), 'ÀÁÂÃÄÅÆÇÈÉÊËÌÍÎÏÐÑÒÓÔÕÖØÙÚÛÜÝÞ', 'àáâãäåæçèéêëìíîïðñòóôõöøùúûüýþ');
    SELECT r.* INTO rule FROM @extschema@.arabic__rules() AS r
    WHERE r.code = regexp_replace(name, '^(?:\+|00)', '') OR lower(r.country COLLATE "C") = name OR name = ANY (r.names);
    IF NOT FOUND THEN
      RETURN;
    END IF;
    IF NOT plus THEN
      -- As it is written inside the country, or with the code of the country and without +
      tries := ARRAY[@extschema@.arabic__national(digits, rule.possible, rule.trunk)];
      IF starts_with(digits, rule.code) THEN
        tries := tries || @extschema@.arabic__national(substr(digits, length(rule.code) + 1), rule.possible, rule.trunk);
      END IF;
      FOREACH mobile IN ARRAY ARRAY[true, false] LOOP
        FOREACH one IN ARRAY tries LOOP
          IF one ~ (CASE WHEN mobile THEN rule.mobile ELSE rule.other END) THEN
            phone := '+' || rule.code || one;
            country := rule.country;
            RETURN;
          END IF;
        END LOOP;
      END LOOP;
      mobile := NULL;
    END IF;
  END IF;

  IF NOT plus THEN
    IF NOT starts_with(digits, '00') THEN
      RETURN;
    END IF;
    digits := substr(digits, 3);
  END IF;
  SELECT r.* INTO rule FROM @extschema@.arabic__rules() AS r WHERE starts_with(digits, r.code);
  IF NOT FOUND THEN
    RETURN;
  END IF;
  one := @extschema@.arabic__national(substr(digits, length(rule.code) + 1), rule.possible, rule.trunk);
  IF one ~ rule.mobile OR one ~ rule.other THEN
    phone := '+' || rule.code || one;
    country := rule.country;
    mobile := one ~ rule.mobile;
  END IF;
END
$$;

CREATE FUNCTION arabic_phone(written text, home text DEFAULT NULL) RETURNS text
LANGUAGE sql IMMUTABLE PARALLEL SAFE
AS $$
  SELECT info.phone FROM @extschema@.arabic_phone_info(written, home) AS info
$$;

CREATE FUNCTION arabic_whatsapp_link(written text, home text DEFAULT NULL, message text DEFAULT NULL) RETURNS text
LANGUAGE sql IMMUTABLE PARALLEL SAFE
AS $$
  SELECT 'https://wa.me/' || substr(info.phone, 2) || coalesce('?text=' || (
    SELECT string_agg(
      CASE WHEN sign ~ '[A-Za-z0-9_.~-]' THEN sign
           ELSE regexp_replace(upper(encode(convert_to(sign, 'UTF8'), 'hex')), '(..)', '%\1', 'g') END, '' ORDER BY at)
    FROM unnest(string_to_array(btrim(message, E' \t\r\n'), NULL)) WITH ORDINALITY AS signs (sign, at)), '')
  FROM @extschema@.arabic_phone_info(written, home) AS info
$$;

COMMENT ON FUNCTION arabic_normalize(text) IS 'One spelling of an Arabic text, for matching and for indexes';
COMMENT ON FUNCTION arabic_strip_marks(text) IS 'The text without vowel signs and tatweel';
COMMENT ON FUNCTION arabic_to_ascii_digits(text) IS 'Arabic and Persian digits as 0-9';
COMMENT ON FUNCTION arabic_from_ascii_digits(text) IS '0-9 as Arabic digits';
COMMENT ON FUNCTION arabic_share(text) IS 'How much of the letters is Arabic, 0 to 1';
COMMENT ON FUNCTION arabic_phone(text, text) IS 'A phone number of an Arab country as +201001234567, or NULL';
COMMENT ON FUNCTION arabic_phone_info(text, text) IS 'The number, its country and whether it is a mobile';
COMMENT ON FUNCTION arabic_whatsapp_link(text, text, text) IS 'The address that opens a WhatsApp chat with the number';
