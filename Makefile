# Handy shortcuts. `make help` lists them.
ENV ?= dev
TF   = terraform -chdir=terraform

.PHONY: help test up init plan apply destroy ip fmt

help:    ## show this help
	@grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-10s %s\n", $$1, $$2}'

test:    ## run the PHP unit tests
	cd app && composer install -q && vendor/bin/phpunit

up:      ## run the stack locally (http://localhost:8080)
	docker compose up --build

init:    ## terraform init for ENV (dev|prod)
	$(TF) init -reconfigure -backend-config=environments/$(ENV).backend.hcl

plan:    ## terraform plan for ENV
	$(TF) plan -var-file=environments/$(ENV).tfvars

apply:   ## terraform apply for ENV
	$(TF) apply -var-file=environments/$(ENV).tfvars

destroy: ## terraform destroy for ENV (dev only, prod is deletion protected)
	$(TF) destroy -var-file=environments/$(ENV).tfvars

ip:      ## print the public IP of ENV
	scripts/get-service-ip.sh -e $(ENV)

fmt:     ## format terraform code
	$(TF) fmt -recursive
