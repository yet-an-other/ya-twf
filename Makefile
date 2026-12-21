DEV_KEY ?= $(HOME)/.Garmin/ConnectIQ/developer_key
DEVICE ?= fenix847mm
MONKEYC ?= monkeyc
MONKEYDO ?= monkeydo

TEST_APP_ID := 35388b6e-170d-4ecb-8194-38592d105903
TEST_PRG := bin/ya-twf-unit.prg
JUNGLE := monkey.jungle
COMMON_FLAGS = -f $(JUNGLE) -y $(DEV_KEY) -l 3 -w --no-gen-styles
RELEASE_FLAGS := -O 2z -r

.PHONY: dev test-build test profile release release-prg backdrop fonts icons clean

dev:
	@mkdir -p bin
	$(MONKEYC) $(COMMON_FLAGS) -O 2 -d $(DEVICE) -o bin/ya-twf.prg

# Older simulator installs may already store the live face under YA-TWF-TEST.
# Give destructive fixtures both a distinct app ID and a new filename.
test-build: JUNGLE := test/monkey.jungle
test-build:
	@mkdir -p bin
	@sed -e '/<iq:application /s/id="[^"]*"/id="$(TEST_APP_ID)"/' \
	     -e 's/@Strings.AppName/@Strings.TestAppName/' manifest.xml > bin/test-manifest.xml
	@grep -Fiq 'id="$(TEST_APP_ID)"' bin/test-manifest.xml && ! grep -Fiq 'id="$(TEST_APP_ID)"' manifest.xml
	$(MONKEYC) $(COMMON_FLAGS) -t -d fenix847mm -o $(TEST_PRG)

test: test-build
	@# SDK 9.3.1 MonkeyDoDeux has a broken PASSED regex and always exits 1 on pass.
	@out=$$($(MONKEYDO) $(TEST_PRG) fenix847mm -t 2>&1); \
	printf '%s\n' "$$out"; \
	printf '%s\n' "$$out" | grep -qE '^PASSED \(passed=[1-9][0-9]*, failed=0, errors=0\)$$'

profile:
	@mkdir -p bin
	$(MONKEYC) $(COMMON_FLAGS) -O 2 -k -d $(DEVICE) -o bin/ya-twf-prof.prg

release:
	@mkdir -p bin
	$(MONKEYC) $(COMMON_FLAGS) $(RELEASE_FLAGS) -e -o bin/ya-twf.iq

release-prg:
	@mkdir -p bin
	$(MONKEYC) $(COMMON_FLAGS) $(RELEASE_FLAGS) -d $(DEVICE) -o bin/ya-twf-$(DEVICE).prg

backdrop:
	python3 tools/gen_backdrop.py

fonts:
	python3 tools/gen_fonts.py

icons:
	python3 tools/gen_icons.py

clean:
	rm -rf bin
