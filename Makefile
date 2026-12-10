BATS := tests/bats/bin/bats
EXTENSIONS := append.bash meta.bash

# Honour PASSWORD_STORE_DIR like pass does; override EXTENSIONS_DIR to install elsewhere.
PASSWORD_STORE_DIR ?= $(HOME)/.password-store
EXTENSIONS_DIR ?= $(PASSWORD_STORE_DIR)/.extensions

.PHONY: test tests lint install uninstall

test tests: $(BATS)
	$(BATS) tests

$(BATS):
	git submodule update --init --recursive

lint:
	shellcheck -x append.bash meta.bash tests/test_helper/common.bash tests/*.bats

install:
	install -d "$(EXTENSIONS_DIR)"
	install -m 755 $(EXTENSIONS) "$(EXTENSIONS_DIR)/"
	@echo "Installed into $(EXTENSIONS_DIR)."
	@echo "Make sure PASSWORD_STORE_ENABLE_EXTENSIONS=true is set in your environment."

uninstall:
	rm -f $(addprefix "$(EXTENSIONS_DIR)"/,$(EXTENSIONS))
