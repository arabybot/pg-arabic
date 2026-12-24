arabic 1.0.0
============

Synopsis
--------

    CREATE EXTENSION arabic;

    SELECT arabic_normalize(name) AS person, arabic_phone(phone, 'EG') AS phone, count(*) AS orders
    FROM orders
    GROUP BY 1, 2;

Description
-----------

Customer lists from Arab countries hold the same person several times: `أحمد علي`, `احمد على`, `أحْمَد  علي`. The phone
numbers next to them are `0100 123 4567`, `٠١٠٠١٢٣٤٥٦٧` and `+20 100 123 4567`. This extension gives each of them one
form, so that `GROUP BY`, `JOIN` and an index work.

It is written in SQL and PL/pgSQL: nothing to compile, no lookups, no accounts. The database has to be in UTF-8.

Functions
---------

All of them are `IMMUTABLE` and `PARALLEL SAFE`, so an index and a generated column can use them.

| Function | Gives |
|---|---|
| `arabic_normalize(text)` | One spelling, for matching: `مُحَمَّـد  أَحْمَد` → `محمد احمد` |
| `arabic_strip_marks(text)` | The text without vowel signs and tatweel, for showing: `الـعَـرَبِيَّة` → `العربية` |
| `arabic_to_ascii_digits(text)` | Arabic and Persian digits as 0-9: `١٬٢٥٠٫٧٥` → `1,250.75` |
| `arabic_from_ascii_digits(text)` | 0-9 as Arabic digits: `2026` → `٢٠٢٦` |
| `arabic_share(text)` | How much of the letters is Arabic, 0 to 1. `NULL` without letters |
| `arabic_phone(text [, country])` | The number as `+201001234567`, or `NULL` when it is not one |
| `arabic_phone_info(text [, country])` | One row: `phone`, `country`, `mobile` |
| `arabic_whatsapp_link(text [, country [, message]])` | The address that opens a WhatsApp chat |

### arabic_normalize

- `أ إ آ ٱ` become `ا`, `ة` becomes `ه`, `ى` and `ئ` become `ي`, `ؤ` becomes `و`.
- Letters of Persian, Urdu and Kurdish keyboards that look the same become the Arabic ones: `ی ک ہ`.
- The joined shapes that come out of old programs and PDF files become letters: `ﻣﺤﻤﺪ` becomes `محمد`.
- Vowel signs, tatweel and invisible direction marks go. Several spaces become one. Digits become 0-9.

The result is for comparing, not for showing: `فاطمة` comes back as `فاطمه`.

### arabic_phone

The country is a code (`EG`), a calling code (`20`, `+20`) or a name in Arabic, English or French (`مصر`, `Egypt`). A
number that begins with `+` or `00` needs none. A number without its first 0, as spreadsheets leave it, is understood.

The answer is `NULL` when the text is not a number of one of the 22 Arab countries: too short, two numbers in one field, a
number from elsewhere. A correct number is not always one that is in use.

Examples
--------

Find a customer however the name was typed, with an index:

    CREATE EXTENSION pg_trgm;
    CREATE INDEX customers_name ON customers USING gin (arabic_normalize(name) gin_trgm_ops);

    SELECT * FROM customers
    WHERE arabic_normalize(name) LIKE '%' || arabic_normalize('أحمد') || '%';

Full text search needs nothing from here. The Arabic stemmer of PostgreSQL reads past hamza and vowel signs by itself, and
finds `مدرسة` in `المدرسة`:

    CREATE INDEX articles_search ON articles USING gin (to_tsvector('arabic', body));

    SELECT title FROM articles
    WHERE to_tsvector('arabic', body) @@ plainto_tsquery('arabic', 'مدرسة');

Do not put `arabic_normalize` in front of the stemmer. It turns `ة` into `ه`, the stemmer keeps that letter in `المدرسه`, and
the two words no longer meet.

Keep only correct numbers in a column, in one form:

    ALTER TABLE customers ADD CHECK (arabic_phone(phone) IS NOT DISTINCT FROM phone);
    INSERT INTO customers (name, phone) VALUES ('هدى', arabic_phone('٠١٠٠ ١٢٣ ٤٥٦٧', 'EG'));

A `CHECK` with `=` would let wrong numbers in: it is content with `NULL`.

One customer for each number, although two people typed it:

    CREATE UNIQUE INDEX ON customers (arabic_phone(phone, country));

A chat link for every order. Write only to people who agreed to hear from you:

    SELECT arabic_whatsapp_link(phone, 'EG', format('أهلًا %s، طلبك رقم %s جاهز.', name, id)) FROM orders;

To see which numbers of a file are wrong, and why, without a database, there is a
[phone number checker for Arab countries](https://arabybot.com/tools/arab-phone-number-checker?lang=en) with the same rules.

Upgrading
---------

An index keeps what a function gave when the row was written. When a later version changes a rule, the notes of that version
say so: run `REINDEX` on the indexes that use the function.

Support
-------

Questions and faults: [the issues on GitHub](https://github.com/arabybot/pg-arabic/issues).

Author
------

[ArabyBot](https://arabybot.com/?lang=en), a platform for customer messages in Arabic on WhatsApp, Instagram and Messenger.
The extension is written and tested with the help of an AI assistant.

Copyright and License
---------------------

MIT License. The rules for phone numbers come from Google's
[libphonenumber](https://github.com/google/libphonenumber), Apache License 2.0.
