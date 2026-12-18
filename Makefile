LOCAL_BUILD_DIR ?= $(CURDIR)/.local-build-mk_iii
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
	mkdir -p "$(CURDIR)/firmwares/local/mk_iii"; \
	for shield in phasmic_left phasmic_right settings_reset; do \
	    dir=$${shield#phasmic_}; \
	    if [ ! -f "$$dir/CMakeCache.txt" ] || ! cmp -s .current-build-inputs .build-inputs; then \
	        west build -p always -s zmk/app -d "$$dir" -b nice_nano -- \
	            -DSHIELD="$$shield" -DZMK_CONFIG="$$PWD/config" \
	            -DZMK_EXTRA_MODULES="$(CURDIR)" \
	            -DZephyr_DIR="$$PWD/zephyr/share/zephyr-package/cmake" \
	            -DUSER_CACHE_DIR="$$PWD/cache"; \
	    else \
	        west build -d "$$dir"; \
	    fi; \
	    output="$(CURDIR)/firmwares/local/mk_iii/$$shield-nice_nano-zmk.uf2"; \
	    cp "$$dir/zephyr/zmk.uf2" "$$output"; \
	    printf 'Firmware: %s\n' "$$output"; \
	done; \
	cp .current-build-inputs .build-inputs
