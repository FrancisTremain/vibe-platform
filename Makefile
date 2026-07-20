# Phase 7 — CI/CD parity: this is the single source of truth for what
# "passing" means. Both the pre-push hook and GitHub Actions call `make
# check`, so they can't drift apart from each other.
#
# Force a real POSIX shell — GNU Make on Windows defaults to cmd.exe,
# which can't parse the for-loops below. CI (ubuntu-latest) already has
# /bin/sh; this only matters for local Windows dev.
SHELL := C:/PROGRA~1/Git/bin/bash.exe
.SHELLFLAGS := -ec

TF_ROOTS := platform/infra/bootstrap \
            platform/infra/environments/state-backend \
            platform/infra/environments/core \
            platform/infra/environments/apps/_example \
            platform/infra/environments/apps/vibesdk \
            platform/governance/waf

.PHONY: check
check: fmt-check validate secrets-scan
	@echo "make check: all green"

.PHONY: fmt-check
fmt-check:
	terraform fmt -check -recursive platform/infra

.PHONY: validate
validate:
	@for root in $(TF_ROOTS); do \
		echo "--- terraform validate: $$root ---"; \
		(cd $$root && terraform init -backend=false -input=false >/dev/null && terraform validate) || exit 1; \
	done

.PHONY: secrets-scan
secrets-scan:
	gitleaks detect --source . --no-banner

.PHONY: proxy-image
proxy-image:
	@test -n "$$AWS_ACCOUNT_ID" || (echo "set AWS_ACCOUNT_ID first" && exit 1)
	aws ecr get-login-password --region ap-southeast-2 | docker login --username AWS --password-stdin $$AWS_ACCOUNT_ID.dkr.ecr.ap-southeast-2.amazonaws.com
	docker build -t $$AWS_ACCOUNT_ID.dkr.ecr.ap-southeast-2.amazonaws.com/dark-factory-egress-proxy:latest platform/infra/environments/core/proxy
	docker push $$AWS_ACCOUNT_ID.dkr.ecr.ap-southeast-2.amazonaws.com/dark-factory-egress-proxy:latest

.PHONY: install-hooks
install-hooks:
	cp scripts/pre-push .git/hooks/pre-push
	chmod +x .git/hooks/pre-push
	@echo "pre-push hook installed"
