MAKEFLAGS += --no-builtin-rules
MAKEFLAGS += --warn-undefined-variables
SHELL := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c
ALL_TARGETS := $(shell grep -E -o ^[0-9A-Za-z_-]+: $(MAKEFILE_LIST) | sed 's/://')
.PHONY: $(ALL_TARGETS)
.DEFAULT_GOAL := help

all: check_for_updates format lint build trivy license_finder rspec ## Check updates, format, lint, build, scan image, and test

arbitre: ## Lint GitHub Actions workflow files
	@echo -e "\033[36m$@\033[0m"
	@./tools/arbitre.sh

backup: ## Backup database and web access logs
	@echo -e "\033[36m$@\033[0m"
	@./backup.sh

build: ## Build Docker image
	@echo -e "\033[36m$@\033[0m"
	@./tools/build.sh ghcr.io/shakiyam/bbs

check_for_action_updates: ## Check for GitHub Actions updates
	@echo -e "\033[36m$@\033[0m"
	@./tools/check_for_action_updates.sh actions/checkout
	@./tools/check_for_action_updates.sh docker/build-push-action
	@./tools/check_for_action_updates.sh docker/login-action
	@./tools/check_for_action_updates.sh docker/setup-buildx-action
	@./tools/check_for_action_updates.sh docker/setup-qemu-action

check_for_image_updates: ## Check for image updates
	@echo -e "\033[36m$@\033[0m"
	@./tools/check_for_image_updates.sh "$$(awk '/^FROM /{print $$2; exit}' Dockerfile)" docker.io/library/ruby:slim
	@./tools/check_for_image_updates.sh "$$(awk -F= '/MYSQL_IMAGE=container/&&!/aarch64/{print $$2}' generate_env.sh)" container-registry.oracle.com/mysql/community-server:9.7
	@./tools/check_for_image_updates.sh "$$(awk -F= '/MYSQL_IMAGE=container/&&/aarch64/{print $$2}' generate_env.sh)" container-registry.oracle.com/mysql/community-server:9.7-aarch64

check_for_library_updates: ## Check for library updates
	@echo -e "\033[36m$@\033[0m"
	@./tools/update_gemfile_lock.sh

check_for_new_release: ## Check for new release
	@echo -e "\033[36m$@\033[0m"
	@./tools/check_for_new_release.sh twbs/bootstrap "$$(grep -o 'bootstrap@[^\/]*' views/index.slim | awk -F'@' 'NR==1{printf "v%s", $$2}')"

check_for_updates: check_for_action_updates check_for_image_updates check_for_library_updates check_for_new_release ## Check for updates to all dependencies

check_local_image:
	@./tools/check_local_image.sh ghcr.io/shakiyam/bbs

clean: ## Stop and remove containers, networks, volumes, and images
	@echo -e "\033[36m$@\033[0m"
	@./tools/docker-compose-wrapper.sh down -v
	@./tools/remove_images.sh ghcr.io/shakiyam/bbs

clean_db: start ## Cleanup database by truncating posts table
	@echo -e "\033[36m$@\033[0m"
	@echo "TRUNCATE TABLE posts;" | ./mysql.sh 2>/dev/null || true

# --space-redirects=false writes redirects like shfmt does (>/dev/null); dockerfmt 1.0 adds a space by default
dockerfmt: ## Format Dockerfile
	@echo -e "\033[36m$@\033[0m"
	@./tools/dockerfmt.sh -i 2 -n --space-redirects=false -w Dockerfile

eslint: ## Lint JavaScript files
	@echo -e "\033[36m$@\033[0m"
	@./tools/eslint.sh eslint.config.js 'public/**/*.js'

format: dockerfmt oxfmt shfmt yamlfmt ## Run all formatting

hadolint: ## Lint Dockerfile
	@echo -e "\033[36m$@\033[0m"
	@./tools/hadolint.sh Dockerfile

help: ## Print this help
	@echo 'Usage: make [target]'
	@echo ''
	@echo 'Targets:'
	@awk 'BEGIN {FS = ":.*?## "} /^[0-9A-Za-z_-]+:.*?## / {printf "\033[36m%-30s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)

kics: ## Lint Compose file for security misconfigurations
	@echo -e "\033[36m$@\033[0m"
	@./tools/kics.sh scan --path compose.yaml --minimal-ui --no-progress | sed -n '/^Scanning with/,$$p'

license_finder: build ## Check licenses of dependencies
	@echo -e "\033[36m$@\033[0m"
	@./tools/license_finder.sh --from-image ghcr.io/shakiyam/bbs --decisions-file=dependency_decisions.yml

lint: arbitre eslint hadolint kics markdownlint rubocop shellcheck zizmor ## Run all linting

markdownlint: ## Lint Markdown files
	@echo -e "\033[36m$@\033[0m"
	@./tools/markdownlint-cli2.sh "*.md"

# Limited to public because Oxfmt also formats YAML and Markdown, which yamlfmt and markdownlint cover
oxfmt: ## Format JavaScript and CSS files
	@echo -e "\033[36m$@\033[0m"
	@./tools/oxfmt.sh public

restart: backup stop start ## Restart with backup

rspec: check_local_image clean_db ## Test the application
	@echo -e "\033[36m$@\033[0m"
# TODO: Remove once base image includes json >= 2.19.9 (CVE-2026-33210, CVE-2026-54696)
	@./test_json.sh
	@NETWORK=host ./tools/capybara.sh

rubocop: ## Lint Ruby scripts
	@echo -e "\033[36m$@\033[0m"
	@./tools/rubocop.sh

shellcheck: ## Lint shell scripts
	@echo -e "\033[36m$@\033[0m"
	@./tools/shellcheck.sh ./*.sh db/*.sh tools/*.sh

shfmt: ## Format shell scripts
	@echo -e "\033[36m$@\033[0m"
	@./tools/shfmt.sh -l -w -i 2 -ci -bn ./*.sh db/*.sh tools/*.sh

start: ## Start containers and wait for health checks
	@echo -e "\033[36m$@\033[0m"
	@./tools/docker-compose-wrapper.sh up -d
	@./tools/wait-to-get-healthy.sh bbs-db
	@./tools/wait-to-get-healthy.sh bbs-web

stop: backup ## Stop containers (includes backup)
	@echo -e "\033[36m$@\033[0m"
	@./tools/docker-compose-wrapper.sh stop

trivy: build ## Scan Docker image for vulnerabilities
	@echo -e "\033[36m$@\033[0m"
	@./tools/trivy.sh image --quiet --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 ghcr.io/shakiyam/bbs | sed -n '/^Total:/,$$p'

# --image-src remote skips a same-named local build, which trivy prefers by default
trivy_published: ## Scan published Docker image for vulnerabilities
	@echo -e "\033[36m$@\033[0m"
	@./tools/trivy.sh image --quiet --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 --image-src remote ghcr.io/shakiyam/bbs:latest | sed -n '/^Total:/,$$p'

yamlfmt: ## Format YAML files
	@echo -e "\033[36m$@\033[0m"
	@./tools/yamlfmt.sh .rubocop.yml compose.yaml .github/arbitre.yml .github/zizmor.yml .github/workflows/*.yml

zizmor: ## Lint GitHub Actions workflows for security issues
	@echo -e "\033[36m$@\033[0m"
	@./tools/zizmor.sh --strict-collection --persona=auditor .
