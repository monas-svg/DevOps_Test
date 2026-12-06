# PHP-FPM and N

This document describes the architecture and deployment of a PHP application using Cloud Run, Cloud SQL, and other Google Cloud services. The application is containerized with nginx and php-fpm, and it utilizes a global HTTP(S) load balancer, serverless NEGs, and Cloud CDN for efficient traffic management and content delivery.

# Architecture Overview

Traffic comes

- The
- All other requests are sent to a serverless NEG.
- The serverless NEG forwards the requests to the Cloud Run service.
- The Cloud Run service consists of two components: nginx, listening on port 8080, and php-fpm, listening on port 9000. They communicate over localhost, with nginx handling static files and passing PHP requests to php-fpm.
- Cloud SQL 

Some things to know about this design:

- nginx and php-fpm are two containers in the same Cloud Run instance, so they share a network namespace and communicate over localhost. nginx serves the static files
- The application accesses Cloud SQL via the Cloud SQL connector socket. There is no authorized network and no password in any configuration file.
- `/static/*` is served by the load balancer directly from the bucket, with Cloud CDN in front. nginx keeps its own copy of the files as a fallback solution, which also allows `
- HTTPS is activated when you set `domain` in the tfvars (managed certificate plus HTTP to HTTPS redirect). Without a domain, you get plain HTTP on the load balancer IP, which is acceptable for a test.

## Structure of the repository

```
app/                    PHP application, tests, Dockerfiles
terraform/
  main.tf variables.tf outputs.tf versions.tf
  modules/              cloud_sql, storage, cloud_run, load
  modules/              cloud_sql, storage, cloud_run, load_balancer
  environments/         dev.tfvars, prod.tfvars, *.backend.hcl
scripts/
  get-service-ip.sh     Public IP of an environment
  bootstrap-state.sh    Creates the Terraform state bucket (once)
.github/workflows/      ci-cd.yml
cloudbuild.yaml         Optional Cloud Build path
docker-compose.yml      Local stack
dr
extra.md                What I added beyond the brief, and why
```

## Before you begin

You need a GCP project with billing enabled (or rights to create one, see `create_project`), gcloud connected (`gcloud auth login && gcloud auth application-default login`), terraform >= 1.6 and docker. PHP 8.3 and
- **State bucket** : `bucket` in `terraform/environments/<env>.backend.hcl`. The bootstrap script below creates it and displays the name.
- **Domain** (optional) : `domain` in the tfvars. Leave it empty for HTTP on the load balancer IP.

The differences between dev and prod (database level, HA, min/max instances, deletion protection) are only in `environments/*.tfvars`.

## Deploying

```bash
export TF_VAR_project_id=my-project

# 1. Remote state bucket, once per project. Prints the name to put in *.backend.hcl
scripts/bootstrap-state.sh "$TF_VAR_project_id"

# 2. Init with the remote backend (the state prefix differs per environment)
cd terraform
terraform init -backend-config=environments/dev.backend.hcl

# 3. Registry first: Cloud Run needs images, and images need a registry (see "Problems I ran into")
terraform apply -var-file=environments/dev.tfvars \
  -target=google_project_service.apis \
  -target=google_artifact_registry_repository.app

# 4. Build and push the two images (CI does this for you, this is the manual way)
REGION=europe-west1
REGISTRY=$REGION-docker.pkg.dev/$TF_VAR_project_id/phpapp-dev
TAG=$(git rev-parse --short HEAD)
gcloud auth configure-docker $REGION-docker.pkg.dev
docker build -f ../app/php/Dockerfile   -t $REGISTRY/php:$TAG   ../app && docker push $REGISTRY/php:$TAG
docker build -f ../app/nginx/Dockerfile -t $REGISTRY/nginx:$TAG ../app && docker push $REGISTRY/nginx:$TAG

# 5. Everything else
terraform apply

# 6. Static files
```
Be patient on the first apply. Cloud SQL alone takes around 10 minutes, and the load balancer needs a few more before it answers. A 404 or 502 right after the apply is normal, give it 3 to 5 minutes.

If you don't want to type all this, `make init|plan|apply|ip ENV=dev` wraps the common commands.

To remove a dev environment: `terraform destroy -var-file=environments/dev.tfvars`. Dev has `protect_data = false`, so Cloud SQL and the bucket can go. Prod refuses, on purpose.

## Accessing the application

```bash
terraform output app_url                               # http://<load balancer ip>, or https://<domain>
curl -i "$(terraform output -raw app_url)/healthz"     # 200 ok
curl -i "$(terraform output -raw app_url)/db"          # JSON with the MySQL version
```

`/` shows nginx talking to php-fpm, and `/static/style.css` should come from the bucket. `/healthz` only says the app is up, it never touches the database. `/db` is the real end-to-end test: PHP reaching Cloud SQL through the socket with the password from Secret Manager.

Don't be surprised if the `*.run.app` URL doesn't answer from the internet. That is intended, since ingress is restricted to the load balancer.

## Getting the public IP with the Bash script

```bash
scripts/get-service-ip.sh -e dev                          # prints only the IP
scripts/get-service-ip.sh -e prod -p my-prod -j           # JSON
scripts/get-service-ip.sh -e dev -c                       # also checks /healthz through that IP
scripts/get-service-ip.sh -e prod -c -d app.example.com   # prod with a domain: checks https://app.example.com/healthz
scripts/get-service-ip.sh -h
```

Cloud Run has no fixed public IP of its own. What clients actually connect to is the reserved global address of the load balancer, and that is what the

About `-c`: without `-d` the check is plain HTTP on the IP. Once HTTPS is on (a `domain` is set), port 80 only answers a redirect, so the script accepts 200, 301 or 308 there. Pass `-d <domain>` to get a real HTTPS check of the app. The managed certificate can take up to an hour to become active on a new environment.

## CI/CD

The workflow is `.github/workflows/ci-cd.yml`.

- **On a pull request**: PHPUnit, `php -l`, hadolint, shellcheck, `terraform fmt` and `validate`, then a `terraform plan` against dev.
- **On a push to main**: the same checks, then both images are built (tagged with the commit sha) and pushed to Artifact Registry, `terraform apply` rolls out the new Cloud Run revision, the static files are synced, and a smoke test runs through the load balancer.
- **On a manual run**: you choose dev or prod, and whether to build with docker on the runner or with Cloud Build.

### Setting up the pipeline (once)

Authentication uses Workload Identity Federation, so there is no JSON key lying around.

```bash
PROJECT_ID=my-project; PROJECT_NUMBER=$(gcloud projects describe $PROJECT_ID --format='value(projectNumber)')
GH_REPO=my-user/my-repo

gcloud iam service-accounts create gh-deployer --project $PROJECT_ID
gcloud iam workload-identity-pools create github --
gcloud iam workload-identity-pools providers create-oidc github-repo --project $PROJECT_ID \
  --location global --workload-identity-pool github \
  --issuer-uri https://token.actions.githubusercontent.com \
  --attribute-mapping 'google.subject=assertion.sub,attribute.repository=assertion.repository' \
  --attribute-condition "assertion.repository=='${GH_REPO}'"

# only this
gcloud iam service-accounts add-iam-policy-binding \
  gh-deployer@$PROJECT_ID.iam.gserviceaccount.com --project $PROJECT_ID \
  --role roles/iam.workloadIdentityUser \
  --member "principalSet://iam.googleapis.com/projects/$PROJECT_NUMBER/locations/global/workloadIdentityPools/github/attribute.repository/$GH_REPO"

# roles the deployer needs for what Terraform manages
for role in run.admin cloudsql.admin compute.loadBalancerAdmin compute.networkAdmin storage.admin \
            artifactregistry.admin secretmanager.admin iam.serviceAccountAdmin iam.serviceAccountUser \
            resourcemanager.projectIamAdmin serviceusage.serviceUsageAdmin cloud
  gcloud projects add-iam-policy-binding $PROJECT_ID \
    --member serviceAccount:gh-deployer@$PROJECT_ID.iam.gserviceaccount.com --role roles/$role
done
# plus read/write on the state bucket
gcloud storage buckets add-iam-policy-binding gs://$PROJECT_ID-tfstate \
  --member serviceAccount:gh-deployer@$PROJECT_ID.iam.gserviceaccount.com --role roles/storage.objectAdmin
```

Yes, that is a lot of admin roles. It is the quick way to get going, and narrowing it down is on the list at the bottom.

Then go to GitHub, **Settings > Environments > dev** (and `prod`, ideally with required reviewers) and add four secrets:

- `GCP_PROJECT_ID`: the project id of that environment
- `GCP_WORKLOAD_IDENTITY_PROVIDER`: `projects/<number>/locations/global/workloadIdentityPools/github/providers/github-repo`
- `GCP_DEPLOYER_SA`: `gh-deployer@<project>.iam.gserviceaccount.com`
- `TF_STATE_BUCKET`: the state bucket name

The database password is deliberately not a GitHub secret. Terraform generates it, gives it to Cloud SQL and stores it in Secret Manager, and Cloud Run reads it from there, so the pipeline never sees it. I preferred that to copying it into a CI secret. The catch is that it still ends up in the Terraform state, which is why the state bucket has versioning, uniform access and public access prevention.

## Running things locally

```bash
make test        # PHPUnit
make up          # nginx + php-fpm + MySQL on http://localhost:8080
```

## When something goes wrong

**`terraform apply` fails with `403 ... API has not been used`.** The APIs weren't enabled yet. Run the targeted apply from step 3, wait a minute, retry.

**`Failed to get existing workspaces` or bucket not found at init.** Either the bucket name in `*.backend.hcl` is wrong or you're not logged in (`gcloud auth application-default login`).

**Cloud Run revision fails with "image not found".** The images for that `image_tag` were never pushed. Push them (step 4) or pass the right `-var image_tag=`.

**Revision starts, then dies with `container failed to start and listen on the port`.** Look at the nginx and php container logs separately in Cloud Logging. nginx must listen on 8080 and php-fpm on 9000.

**`/db` returns 503.** The response hides the real error on purpose, so read the Cloud Run logs. The usual suspects are a service account missing `roles/cloudsql.client`, a secret version that wasn't created, or wrong `DB_*` values.

**502 or 404 from the IP right after apply.** The load balancer is still propagating (3 to 5 minutes). Retry, or use `scripts/get-service-ip.sh -e dev -c`, which retries for you.

**`/static/style.css` gives 404 or 403.** Either the files weren't synced to `gs://<bucket>/static/` (the `static/` prefix matters)

**`members/allUsers ... violates organization policy`.** Domain restricted sharing is on. Relax it for the project, or serve the static files through nginx only by removing the `/static/*` path rule.

**Cloud SQL name already exists after a destroy.** Deleted names stay reserved for about a week. The module adds a random suffix, so a re-create gets a fresh name.

**Managed certificate stuck in `PROVISIONING`.** The DNS A record for `domain` has to point at the load balancer IP first. After that it can still take up

**`get-service-ip.sh` exits

## Problems I ran into

I tried to design around the spots where I expected a first attempt to fail.

1. **The registry has to exist before Cloud Run.** A Cloud Run service can't be created if its image doesn't exist
2. **There is no "public IP of a Cloud Run service".** Cloud Run URLs are shared Google front ends. So I put a global load balancer with a reserved IP in front, and the script reads that address. As a bonus I get a CDN for the bucket and a place to plug in Cloud Armor later.
3. **Anyone can call the `run.app` URL by default.** Ingress is set to `INTERNAL_LOAD_BALANCER` so the load balancer is the only way in.
4. **Sidecar start order.** If nginx comes up before php-fpm is listening, the first requests get a 502. nginx has `depends_on = ["php"]` and php has a TCP startup probe on 9000.
5. **PHP-FPM wipes environment variables.** The default pool clears the environment, so the DB settings would be empty inside PHP. `clear_env = no` in `zz-app.conf` fixes it.
6. **Cloud SQL names and deletion.** Random suffix on the name, and deletion protection in prod controlled by a single variable.
7. **Secrets
8. **The health probe and the database.** `/healthz` doesn't query MySQL, deliberately. Otherwise a short database blip would make Cloud Run treat every instance as unhealthy.
9. **The check in the script on a prod environment.** Once HTTPS is on, port 80 only redirects, so a plain HTTP check on the IP never returned 200. The script now accepts a redirect on the IP, and with `-d <domain>` it does a real HTTPS check pinned to the load balancer IP.

## What I'd do before calling this production-ready

- **Network**: private IP for Cloud SQL with Direct VPC egress, Cloud Armor (WAF and rate limiting) on the load balancer, signed URLs if some assets shouldn't be public.
- **Observability**: an uptime check on `/healthz`, alerts (5xx rate, p95 latency, Cloud SQL CPU/disk/connections, instance count hitting the max), log-based metrics, dashboards, error reporting, OpenTelemetry tracing.
- **Security**: replace the admin roles above with a custom role, use a separate read-only identity for `terraform plan` on PRs, add Binary Authorization and vulnerability scanning, CMEK on Cloud SQL and the bucket, secret rotation.
- **Delivery**: canary roll
- **Data**: HA and a cross-region read replica in prod (see `dr.md`), scheduled Cloud SQL exports to a bucket in another region, and actual restore drills.
- **Cost**: budgets and alerts, and `min_instances` tuned per environment.

More in [`dr.md`](dr.md) for disaster recovery and [`extra.md`](extra.md) for the additional work.
