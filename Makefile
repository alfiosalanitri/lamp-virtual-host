PREFIX ?= /usr/local
DESTDIR ?=
# base image for the docker targets
DISTRO ?= debian:bookworm
# options forwarded to install.sh, ex: make setup ARGS="--ssl mkcert -y"
ARGS ?=

BIN := $(DESTDIR)$(PREFIX)/bin/lamp_virtual_host
SCRIPTS := lamp_virtual_host install.sh tests/helpers.bash tests/integration/run.sh
IMAGE := lamp-virtual-host-test:$(subst /,-,$(subst :,-,$(DISTRO)))

.DEFAULT_GOAL := help
.PHONY: help setup install link uninstall lint test check image check-docker test-integration clean

help: ## Show this help
	@awk -F':.*## ' '/^[a-z-]+:.*## / {printf "  %-18s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

setup: ## Install dependencies and the script (see ./install.sh -h)
	./install.sh --prefix "$(PREFIX)" $(ARGS)

install: ## Copy the script into PREFIX/bin
	install -D -m 0755 lamp_virtual_host "$(BIN)"

link: ## Symlink the script into PREFIX/bin (updates with git pull)
	mkdir -p "$(dir $(BIN))"
	ln -sfn "$(CURDIR)/lamp_virtual_host" "$(BIN)"

uninstall: ## Remove the script from PREFIX/bin
	rm -f "$(BIN)"

lint: ## Run shellcheck
	shellcheck -x $(SCRIPTS)

test: ## Run the sandboxed tests (needs bats)
	bats tests

check: lint test ## Run lint and tests

image:
	docker build -q -t $(IMAGE) --build-arg DISTRO=$(DISTRO) tests

check-docker: image ## Run lint and tests inside docker
	docker run --rm -v "$(CURDIR)":/src:ro -w /src $(IMAGE) make check

test-integration: image ## Run the end to end test on a real LAMP stack (docker)
	docker run --rm -v "$(CURDIR)":/src:ro $(IMAGE) /src/tests/integration/run.sh

clean: ## Remove the docker images built by the test targets
	@images=$$(docker images --format '{{.Repository}}:{{.Tag}}' lamp-virtual-host-test) || exit 1; \
	if [ -n "$$images" ]; then docker rmi $$images; else echo "Nothing to clean."; fi
