# Local settings of the kplan wrapper, if any; public defaults otherwise.
KPLAN_SETTINGS ?= $(firstword $(wildcard ../kplan-settings.mk ../../kplan-settings.mk))
-include $(patsubst %kplan-settings.mk,%kplan-local.mk,$(KPLAN_SETTINGS)) $(KPLAN_SETTINGS)
# OCI base `make push` pushes to, e.g. a private registry for tests; official releases are
# published by the repository's workflow
CUSTOM_OCI ?=

MODULE = schema
BUILDDIR = build

KCL_FILES = $(wildcard *.k)

all:
	@echo "Make targets"
	@echo "  check          Run tests, lint and docs check (before every commit)"
	@echo "  test           Run the schema test suite in tests/ (RUN=<regex> to select tests)"
	@echo "  lint           kcl lint the module"
	@echo "  docs           Regenerate docs/reference.md from the docstrings"
	@echo "  docs-check     Fail if docs/reference.md is stale"
	@echo "  build          Build the module (version: $$(bin/version-tick.sh get))"
	@echo "  push           Push the module to the registry ($(or $(CUSTOM_OCI),<CUSTOM_OCI>)/${MODULE})"
	@echo "  version        Advance version by 1 tick"
	@echo "  release        Release new version"

.PHONY: check test lint docs docs-check manifest-check
check: test lint docs-check manifest-check

# kplan.yaml holds the version (and the compatibility); kcl.mod must agree
manifest-check:
	@[ "$$(bin/version-tick.sh get)" = "$$(bin/version-tick.sh get kcl.mod)" ] || \
		{ echo "kplan.yaml has version $$(bin/version-tick.sh get), kcl.mod $$(bin/version-tick.sh get kcl.mod)"; exit 1; }

test:
	@rm -f tests/_kcl_test_*.k   # kcl test leaves these behind after compile errors
	cd tests && kcl test ./... $(if $(RUN),--run '$(RUN)')

lint:
	kcl lint .

docs:
	bin/reference.sh

docs-check:
	bin/reference.sh --check

build: kcl.mod kplan.yaml ${KCL_FILES}
	rm -rf ${BUILDDIR}
	mkdir -p ${BUILDDIR}
	@bin/version-tick.sh set kcl.mod "$$(bin/version-tick.sh get)"
	cp kcl.mod ${BUILDDIR}/kcl.mod
	cp kplan.yaml ${BUILDDIR}/kplan.yaml
	touch ${BUILDDIR}/kcl.mod.lock
	cp ${KCL_FILES} ${BUILDDIR}/
	@echo "Built version: $$(bin/version-tick.sh get build/kcl.mod)"

.PHONY: push
push:
ifeq ($(CUSTOM_OCI),)
	@echo "CUSTOM_OCI is not set: not pushed; the repository's workflow publishes tagged versions"
	@echo "to the official registry. For a test push: make push CUSTOM_OCI=<registry>"
else
	(cd ${BUILDDIR} && kcl mod push oci://$(CUSTOM_OCI)/${MODULE})
	@echo "Pushed version: $$(bin/version-tick.sh get build/kcl.mod)"
endif

.PHONY: version
version:
	@bin/version-tick.sh tick kplan.yaml
	@bin/version-tick.sh set kcl.mod "$$(bin/version-tick.sh get)"
	@echo "New version: $$(bin/version-tick.sh get)"

.PHONY: release
release:
	@bin/version-tick.sh set kcl.mod "$$(bin/version-tick.sh get)"
	@git add kcl.mod kplan.yaml
	git commit -m "New version: $$(bin/version-tick.sh get)"
	git tag -a -m $$(bin/version-tick.sh get) $$(bin/version-tick.sh get)
	git push --follow-tags
	@echo "Tag pushed: the repository's workflow publishes the module. For a test push: make build push CUSTOM_OCI=..."
