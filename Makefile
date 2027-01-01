DEV_KEY ?= $(HOME)/.Garmin/ConnectIQ/developer_key
DEVICE ?= fenix847mm
MONKEYC ?= monkeyc
MONKEYDO ?= monkeydo

TEST_APP_ID := 35388b6e-170d-4ecb-8194-38592d105903
# The store needs separate app IDs for the dev and production listings. manifest.xml holds the dev ID.
# Never change this one after the first production upload.
PRODUCTION_APP_ID := 4cc741cf-b031-439b-82c3-612d2dd7f3e2
# One product per screen size (ADR-0007).
TEST_DEVICES := fenix847mm fenix9pro51mm
.DEFAULT_GOAL := dev

# dev or production, for release and release-prg.
VARIANT ?= dev
ifeq ($(VARIANT),dev)
JUNGLE := monkey.jungle
else ifeq ($(VARIANT),production)
JUNGLE := production.jungle
release release-prg: production-manifest
else
$(error VARIANT must be dev or production, not "$(VARIANT)")
endif
COMMON_FLAGS = -f $(JUNGLE) -y $(DEV_KEY) -l 3 -w --no-gen-styles
RELEASE_FLAGS := -O 2z -r

.PHONY: dev sim test-build test profile production-manifest release release-prg schemes check-schemes fonts icons clean

dev:
	@mkdir -p bin
	$(MONKEYC) $(COMMON_FLAGS) -O 2 -d $(DEVICE) -o bin/ya-twf.prg

# The simulator looks up the settings schema by uppercase program name.
sim: dev
	$(MONKEYDO) bin/ya-twf.prg $(DEVICE) -a bin/ya-twf-settings.json:GARMIN/Settings/YA-TWF-settings.json

# Older simulator installs may already store the live face under YA-TWF-TEST.
# Give destructive fixtures both a distinct app ID and a new filename.
test-build: JUNGLE := test/monkey.jungle
test-build:
	@mkdir -p bin
	@sed -e '/<iq:application /s/id="[^"]*"/id="$(TEST_APP_ID)"/' \
	     -e 's/@Strings.AppName/@Strings.TestAppName/' manifest.xml > bin/test-manifest.xml
	@grep -Fiq 'id="$(TEST_APP_ID)"' bin/test-manifest.xml && ! grep -Fiq 'id="$(TEST_APP_ID)"' manifest.xml
	set -e; for device in $(TEST_DEVICES); do \
		$(MONKEYC) $(COMMON_FLAGS) -t -d $$device -o bin/ya-twf-unit-$$device.prg; \
	done

test: test-build
	@# SDK 9.3.1 MonkeyDoDeux has a broken PASSED regex and always exits 1 on pass.
	@failed=; for device in $(TEST_DEVICES); do \
		echo "== $$device"; \
		out=$$($(MONKEYDO) bin/ya-twf-unit-$$device.prg $$device -t 2>&1); \
		printf '%s\n' "$$out"; \
		printf '%s\n' "$$out" | grep -qE '^PASSED \(passed=[1-9][0-9]*, failed=0, errors=0\)$$' || failed="$$failed $$device"; \
	done; \
	if [ -n "$$failed" ]; then echo "Tests failed on:$$failed"; exit 1; fi

profile:
	@mkdir -p bin
	$(MONKEYC) $(COMMON_FLAGS) -O 2 -k -d $(DEVICE) -o bin/ya-twf-prof.prg

# The SDK looks for the default resource folders next to the manifest, so this one cannot go in bin/.
production-manifest:
	@sed -e '/<iq:application /s/id="[^"]*"/id="$(PRODUCTION_APP_ID)"/' manifest.xml > production-manifest.xml
	@grep -Fiq 'id="$(PRODUCTION_APP_ID)"' production-manifest.xml && ! grep -Fiq 'id="$(PRODUCTION_APP_ID)"' manifest.xml

release:
	@mkdir -p bin
	$(MONKEYC) $(COMMON_FLAGS) $(RELEASE_FLAGS) -e -o bin/ya-twf.iq

release-prg:
	@mkdir -p bin
	$(MONKEYC) $(COMMON_FLAGS) $(RELEASE_FLAGS) -d $(DEVICE) -o bin/ya-twf-$(DEVICE).prg

schemes:
	python3 -B tools/gen_schemes.py

check-schemes:
	python3 -B tools/gen_schemes.py --check

fonts:
	python3 tools/gen_fonts.py

icons:
	python3 tools/gen_icons.py

clean:
	rm -rf bin production-manifest.xml
