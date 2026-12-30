.DEFAULT_GOAL := db
include ../tooling/packages.mk

.PHONY: test
test: sqlite postgres
	"$(PACKAGE_COMPILER)" test tests/integration
