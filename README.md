# arabic: Arabic text and phone numbers in PostgreSQL

Customer lists from Arab countries hold the same person several times: `أحمد علي`, `احمد على`, `أحْمَد  علي`. The phone
numbers next to them are `0100 123 4567`, `٠١٠٠١٢٣٤٥٦٧` and `+20 100 123 4567`. This extension gives each of them one form,
so that `GROUP BY`, `JOIN` and an index work.

```sql
CREATE EXTENSION arabic;

SELECT arabic_normalize(name) AS person, arabic_phone(phone, 'EG') AS phone, count(*) AS orders
FROM orders
GROUP BY 1, 2;
```

- **Matching names:** `arabic_normalize('أحْمَد  علىّ')` is the same as `arabic_normalize('احمد علي')`.
- **Phone numbers:** `arabic_phone('٠١٠٠ ١٢٣ ٤٥٦٧', 'EG')` gives `+201001234567`, for the 22 Arab countries.
- **WhatsApp:** `arabic_whatsapp_link(phone, 'EG', 'أهلًا')` gives the address that opens the chat.
- **Indexes:** all functions are immutable, so an index, a generated column and a `CHECK` can use them.

The [documentation](doc/arabic.md) has every function, with examples for search.

## Install

It is SQL and PL/pgSQL, for PostgreSQL 14 to 19. There is nothing to compile.

```shell
git clone https://github.com/arabybot/pg-arabic
cd pg-arabic
make install   # needs pg_config: the package postgresql-server-dev-18 on Debian and Ubuntu
```

Then `CREATE EXTENSION arabic;` in the database. It asks for no superuser, only the right to create in the database.

On a database that you rent, where you cannot put files on the server, run `sql/arabic--1.0.0.sql` as a script instead: remove
the line that begins with `\echo`, and write the name of your schema, `public` for example, in place of `@extschema@`.

## Without the extension

If you only need names to match, PostgreSQL 16 and later can learn it with one command. The queries of the application stay as
they are, and an ordinary index works:

```sql
CREATE COLLATION arabic_names (provider = icu, locale = 'und', deterministic = false,
  rules = U&'&[first tertiary ignorable]=\064B=\064C=\064D=\064E=\064F=\0650=\0651=\0652=\0670 &ا=أ=إ=آ=ٱ &ي=ى=ئ &و=ؤ &ه=ة');

ALTER TABLE customers ALTER COLUMN name TYPE text COLLATE arabic_names;

SELECT * FROM customers WHERE name = 'احمد على';   -- finds أحمد علي
```

[`test/search.sql`](test/search.sql) measures this and nine other ways on PostgreSQL 14 to 19, `unaccent`, `pg_trgm` and the
Arabic full-text search among them. The table and its limits are in
[Arabic search in PostgreSQL, measured](https://arabybot.com/reports/arabic-search-postgresql?lang=en).

## Tests

`make installcheck` runs the examples and 8,000 random texts and numbers. Their answers come from
[the same functions in C++](https://github.com/arabybot/duckdb-arabic), which is the extension for DuckDB.

`tools/write_sql.py` writes the rules for phone numbers into the SQL file from `tools/regions.json`.

## Who makes this

[ArabyBot](https://arabybot.com/?lang=en), a platform for customer messages in Arabic on WhatsApp, Instagram and Messenger.
To check a list of numbers without a database, there is a
[phone number checker](https://arabybot.com/tools/arab-phone-number-checker?lang=en).
The extension is written and tested with the help of an AI assistant. Questions and faults: open an issue here.

MIT License. See `NOTICE` for the parts that come from others.
