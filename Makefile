LOCAL_BUILD_DIR ?= $(CURDIR)/.local-build
LOCAL_PYTHON ?= /usr/bin/python3
GNUARMEMB_TOOLCHAIN_PATH ?= /Applications/ArmGNUToolchain/13.3.rel1/arm-none-eabi
UPDATE_DEPS ?= 0

.PHONY: build build_local

build:
	git add boards/* .github/workflows/build.yml build.yaml config/west.yml Makefile
	git commit -m "update boards"
	git push

build_local:
	@set -eu; \
	mkdir -p "$(LOCAL_BUILD_DIR)/config"; \
	rsync -ac --delete "$(CURDIR)/config/" "$(LOCAL_BUILD_DIR)/config/"; \
	cd "$(LOCAL_BUILD_DIR)"; \
	if [ ! -x env/bin/west ] || [ ! -x env/bin/cmake ] || [ ! -x env/bin/ninja ]; then \
	    "$(LOCAL_PYTHON)" -m venv env; \
	    env/bin/python -m pip install west 'cmake<4' ninja; \
	fi; \
	export PATH="$$PWD/env/bin:$$PATH"; \
	if [ ! -d .west ]; then west init -l config; fi; \
	if [ "$(UPDATE_DEPS)" = 1 ] || ! cmp -s config/west.yml .build-manifest || \
	    ! projects=$$(west list -f '{name} {cloned}') || \
	    printf '%s\n' "$$projects" | awk '$$1 != "manifest" && $$2 == "not-cloned" { missing = 1 } END { exit !missing }'; then \
	    : > .build-inputs; \
	    west update --fetch-opt=--filter=tree:0; \
	    cp config/west.yml .build-manifest; \
	fi; \
	if ! cmp -s zephyr/scripts/requirements-base.txt env/.build-requirements; then \
	    python -m pip install -q -r zephyr/scripts/requirements-base.txt; \
	    cp zephyr/scripts/requirements-base.txt env/.build-requirements; \
	fi; \
	export ZEPHYR_TOOLCHAIN_VARIANT=gnuarmemb; \
	export GNUARMEMB_TOOLCHAIN_PATH="$(GNUARMEMB_TOOLCHAIN_PATH)"; \
	( \
	    printf '%s\n' "$$GNUARMEMB_TOOLCHAIN_PATH"; \
	    cd "$(CURDIR)"; \
	    shasum -a 256 Makefile; \
	    find boards config -type f \( -name 'Kconfig*' -o -name '*.conf' \) \
	        -exec shasum -a 256 {} + | LC_ALL=C sort; \
	) > .current-build-inputs; \
	if [ ! -f left/CMakeCache.txt ] || ! cmp -s .current-build-inputs .build-inputs; then \
	    west build -p always -s zmk/app -d left -b nice_nano_v2 -- \
	        -DSHIELD=phasmic_left -DZMK_CONFIG="$$PWD/config" \
	        -DZMK_EXTRA_MODULES="$(CURDIR)" \
	        -DZephyr_DIR="$$PWD/zephyr/share/zephyr-package/cmake" \
	        -DUSER_CACHE_DIR="$$PWD/cache"; \
	    cp .current-build-inputs .build-inputs; \
	else \
	    west build -d left; \
	fi; \
	mkdir -p "$(CURDIR)/firmwares/local"; \
	cp left/zephyr/zmk.uf2 "$(CURDIR)/firmwares/local/phasmic_left-nice_nano_v2-zmk.uf2"; \
	printf 'Firmware: %s\n' "$(CURDIR)/firmwares/local/phasmic_left-nice_nano_v2-zmk.uf2"
