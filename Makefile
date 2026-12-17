DEV_KEY ?= $(HOME)/.Garmin/ConnectIQ/developer_key
DEVICE ?= fenix847mm
MONKEYC ?= monkeyc
MONKEYDO ?= monkeydo

COMMON_FLAGS := -f monkey.jungle -y $(DEV_KEY) -l 3 -w --no-gen-styles
RELEASE_FLAGS := -O 2z -r

.PHONY: dev test-build test profile release release-prg backdrop fonts icons clean

dev:
	@mkdir -p bin
	$(MONKEYC) $(COMMON_FLAGS) -O 2 -d $(DEVICE) -o bin/ya-twf.prg

test-build:
	@mkdir -p bin
	$(MONKEYC) $(COMMON_FLAGS) -t -d fenix847mm -o bin/ya-twf-test.prg

test: test-build
	@# SDK 9.3.1 MonkeyDoDeux has a broken PASSED regex and always exits 1 on pass.
	@out=$$($(MONKEYDO) bin/ya-twf-test.prg fenix847mm -t 2>&1); \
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
