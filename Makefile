BATS := tests/bats/bin/bats

.PHONY: test tests lint

test tests: $(BATS)
	$(BATS) tests

$(BATS):
	git submodule update --init --recursive

lint:
	shellcheck -x append.bash meta.bash tests/test_helper/common.bash tests/*.bats
