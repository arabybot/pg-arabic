EXTENSION = arabic
DATA = $(wildcard sql/arabic--*.sql)
DOCS = doc/arabic.md
REGRESS = arabic
REGRESS_OPTS = --inputdir=test --encoding=UTF8

PG_CONFIG ?= pg_config
PGXS := $(shell $(PG_CONFIG) --pgxs)
include $(PGXS)
