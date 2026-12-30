LUA ?= $(shell command -v lua5.1 || command -v luajit || echo lua)
BATS_FLAGS ?= --timing --verbose-run --formatter tap
SHFMT_FLAGS := -i 0 -ci -bn -ln=bats
SHELL_FILES := $(shell find bin lib tests -name '*.sh' -type f)
BATS_FILES := $(shell find tests -name '*-tests.sh' -type f)
LUA_TESTS := $(wildcard tests/lua/*_test.lua)

define require
@command -v $(1) >/dev/null 2>&1 || { echo "$(1) is not installed" >&2; exit 1; }
endef

.DEFAULT_GOAL := ci

.PHONY: format lint test-shell test-lua test package install release clean ci

format:
	$(call require,shfmt)
	@shfmt -w $(SHFMT_FLAGS) $(SHELL_FILES)

lint:
	$(call require,shfmt)
	@shfmt -d $(SHFMT_FLAGS) $(SHELL_FILES)
	$(call require,shellcheck)
	@shellcheck -x $(SHELL_FILES)
	$(call require,luacheck)
	@luacheck --quiet Grovekeeper tests/lua

test-shell:
	$(call require,bats)
	@bats $(BATS_FLAGS) $(BATS_FILES)

test-lua:
	$(call require,$(LUA))
	@for suite in $(LUA_TESTS); do $(LUA) "$$suite" || exit 1; done

test: test-lua test-shell

package:
	@./bin/package.sh

install:
	@./bin/install.sh

release:
	@./bin/release.sh

clean:
	@rm -rf ./dist

ci: lint test
