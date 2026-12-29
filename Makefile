CHANNEL ?= stable
BASE ?= false
MULTIPLATFORM ?= false

# renovate: datasource=github-releases depName=aelsabbahy/goss
GOSS_VERSION := v0.3.21

APP_DIR = ./apps/$(APP)
METADATA = $(or $(wildcard $(APP_DIR)/metadata.yaml),$(APP_DIR)/metadata.json)
IMAGE = $(APP):$(CHANNEL)

.PHONY: help test download-goss

help:
	@printf '%s\n' \
		'Build and test an image with Goss' \
		'  make test APP=<app> [CHANNEL=stable] [BASE=false] [MULTIPLATFORM=false]' \
		'Download the local Goss tools' \
		'  make download-goss'

test: download-goss
	cue vet --schema '#Spec' "$(METADATA)" metadata.rules.cue
	@set -e; \
		version=$$(bash ./.github/scripts/upstream.sh "$(APP)" "$(CHANNEL)"); \
		if [ "$(MULTIPLATFORM)" = true ]; then \
			platforms=$$(cue export "$(METADATA)" | jq -er --arg channel "$(CHANNEL)" \
				'.channels[] | select(.name == $$channel).platforms | join(",")'); \
		else \
			platforms="linux/$$(uname -m | sed -e 's/^x86_64$$/amd64/' -e 's/^aarch64$$/arm64/')"; \
		fi; \
		docker buildx build --progress=plain --load \
			-t "$(IMAGE)" \
			--build-arg "CHANNEL=$(CHANNEL)" \
			--build-arg "VERSION=$$version" \
			--platform "$$platforms" \
			-f "$(APP_DIR)/Dockerfile" .
	CONTAINER_RUNTIME=docker \
		GOSS_PATH=./.goss/goss \
		GOSS_OPTS='--sleep 5s --retry-timeout 60s --color --format documentation' \
		GOSS_SLEEP=2 \
		GOSS_FILE="$(APP_DIR)/ci/goss.yaml" \
		GOSS_FILES_STRATEGY=cp \
		./.goss/dgoss run "$(IMAGE)" $(if $(filter true,$(BASE)),tail -f /dev/null)

download-goss: .goss/goss .goss/dgoss

.goss/goss: GOSS_URL = https://github.com/aelsabbahy/goss/releases/download/$(GOSS_VERSION)/goss-linux-amd64
.goss/dgoss: GOSS_URL = https://raw.githubusercontent.com/aelsabbahy/goss/$(GOSS_VERSION)/extras/dgoss/dgoss

.goss/goss .goss/dgoss:
	@mkdir -p .goss
	@set -e; \
		tmp=$$(mktemp "$@.XXXXXX"); \
		trap 'rm -f "$$tmp"' EXIT; \
		curl -fsSL -o "$$tmp" "$(GOSS_URL)"; \
		chmod 755 "$$tmp"; \
		mv -f "$$tmp" "$@"
