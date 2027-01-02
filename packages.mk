DB_DIR = $(LIBS)/db/native
PG_PREFIX ?= $(CURDIR)/target/pg

.PHONY: db sqlite postgres
db: crypto
	mkdir -p target/release-db/native target/package-db
	cp $(LIBS)/db/*.hl target/release-db/
	cp $(DB_DIR)/database.c $(DB_DIR)/hilen_db.h target/release-db/native/
	cp $(DB_DIR)/hilen_db.h target/package-db/
	$(package_manifest) $(LIBS)/db/hilen.toml > target/release-db/hilen.toml

DB_COMPILER ?= $(PACKAGE_COMPILER)
DB_TEST = $(LIBS)/sqlite/tests/database

.PHONY: test-postgres test-database-packages
test-database-packages: sqlite postgres
	@set -eu; \
	work=$$(mktemp -d /tmp/hilen-db.XXXXXXXX); \
	trap 'rm -rf "$$work"' EXIT; \
	hl="$(abspath $(DB_COMPILER))"; \
	export HILEN_REGISTRY="$$work/registry" XDG_CACHE_HOME="$$work/publisher"; \
	version=$$(awk -F'"' '/^version =/ {print $$2}' $(LIBS)/db/hilen.toml); \
	"$$hl" publish --binary-only $(LIBS)/tls; \
	"$$hl" publish --binary-only $(LIBS)/crypto; \
	"$$hl" publish --binary-only target/release-db; \
	"$$hl" publish --binary-only target/release-sqlite; \
	"$$hl" publish --binary-only target/release-postgres; \
	test -z "$$(find "$$work/registry" -type f ! -name index ! -name hilen.toml ! -name hilen.lock ! -name universal.hllib -print)"; \
	rm -rf "$$work/publisher"; \
	export XDG_CACHE_HOME="$$work/cache"; \
	for app in sqlite write read interrupt readonly postgres both; do \
		dir="$$work/$$app"; mkdir "$$dir"; \
		drivers=sqlite; \
		case $$app in \
			write|read|interrupt|readonly) cp $(LIBS)/sqlite/tests/persistence/$$app.hl "$$dir/main.hl" ;; \
			sqlite) cp $(DB_TEST)/main.hl $(DB_TEST)/builder.hl $(DB_TEST)/sqlite.hl "$$dir/" ;; \
			postgres) drivers=postgres; cp $(DB_TEST)/main.hl $(DB_TEST)/builder.hl $(LIBS)/postgres/tests/postgres/postgres.hl $(LIBS)/postgres/tests/postgres/temporary.hl "$$dir/" ;; \
			both) drivers="sqlite postgres"; cp $(LIBS)/postgres/tests/postgres/temporary.hl "$$dir/"; cp $(LIBS)/sqlite/tests/persistence/both.hl "$$dir/main.hl" ;; \
		esac; \
		printf '%s\n' '[package]' "name = 'consumer'" '[dependencies]' "db = '$$version'" > "$$dir/hilen.toml"; \
		for driver in $$drivers; do \
			release=$$(awk -F'"' '/^version =/ {print $$2}' $(LIBS)/$$driver/hilen.toml); \
			echo "$$driver = '$$release'" >> "$$dir/hilen.toml"; \
		done; \
		if test "$$(uname -s)" = Darwin; then \
			"$$hl" build -Wl,-map,"$$dir/link.map" "$$dir"; \
			otool -L "$$dir/target/consumer" > "$$dir/imports"; \
		else \
			"$$hl" build -Wl,-Map,"$$dir/link.map" "$$dir"; \
			readelf -d "$$dir/target/consumer" > "$$dir/imports"; \
		fi; \
		if grep -E 'lib(sqlite3|pq|hilen_sqlite|hilen_postgres)\.' "$$dir/link.map" "$$dir/imports"; then exit 1; fi; \
	done; \
	cd "$$work"; \
	export HILEN_LISTS=1; \
	for workers in 1 2 4 8; do \
		HILEN_WORKERS=$$workers ./sqlite/target/consumer 2> sqlite/log || { cat sqlite/log; exit 1; }; \
		grep -Fx 'lists left: 0' sqlite/log || { cat sqlite/log; exit 1; }; \
	done; \
	./write/target/consumer; \
	test -s fruit.db; test -f fruit.db-journal; test ! -s fruit.db-journal; \
	./read/target/consumer; \
	status=0; env -u HILEN_LISTS ./interrupt/target/consumer || status=$$?; \
	test $$status -eq 73; test -s fruit.db-journal; \
	./read/target/consumer; test ! -s fruit.db-journal; \
	chmod 444 fruit.db; ./readonly/target/consumer; chmod 600 fruit.db; \
	export PATH="$(abspath $(PG_PREFIX))/bin:$$PATH"; \
	for app in postgres both; do \
		./$$app/target/consumer 2> $$app/log || { cat $$app/log; exit 1; }; \
		grep -Fx 'lists left: 0' $$app/log || { cat $$app/log; exit 1; }; \
	done
