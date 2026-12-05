#!/usr/bin/env bash
#
# get-service-ip.sh - print the public IP address of a deployed environment.
#
# A note on what "the public IP of a Cloud Run service" means: Cloud Run itself
# has no stable IP, it is addressed by a *.run.app hostname that resolves to
# Google front ends and can change. Here the service sits behind a global
# HTTP(S) load balancer (see terraform/modules/load_balancer), and *that*
# reserved global address is the IP users actually hit. This script reads it.
#
# Usage:
#   scripts/get-service-ip.sh -e <dev|staging|prod> [-p project] [-r region] [-a app] [-d domain] [-j] [-c]
#
#   -e  environment (required)
#   -p  GCP project id. Default: $GCP_PROJECT_ID_<ENV>, then $GCP_PROJECT_ID,
#       then `gcloud config get-value project`
#   -r  region. Default: $GCP_REGION or europe-west1
#   -a  application name used as resource prefix. Default: phpapp
#   -j  JSON output instead of the bare IP
#   -d  public domain of the environment (e.g. app.example.com). With -c, the health
#       check is then done over HTTPS for that domain, forced to resolve to the LB IP.
#       Without -d, HTTP is used: a 301/308 is accepted, because when HTTPS is enabled
#       the LB answers port 80 with a redirect (proof that it routes, not of the app).
#   -c  also do a HTTP GET on /healthz through that IP (needs curl)
#   -h  help
#
# Output: the IP alone on stdout (so `IP=$(scripts/get-service-ip.sh -e dev)` works).
# Everything else (logs, warnings) goes to stderr and to logs/get-service-ip-<date>.log.
#
# Exit codes: 0 ok | 2 bad usage | 3 missing tool | 4 not authenticated
#             5 resource not found | 6 unexpected value | 7 health check failed
#
# Examples:
#   scripts/get-service-ip.sh -e dev
#   scripts/get-service-ip.sh -e prod -p my-prod-project -j -c

set -Eeuo pipefail
IFS=$'\n\t'

readonly SCRIPT_NAME="$(basename "$0")"
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly LOG_DIR="${LOG_DIR:-${SCRIPT_DIR}/../logs}"
readonly LOG_FILE="${LOG_DIR}/get-service-ip-$(date +%Y%m%d).log"
readonly MAX_ATTEMPTS=3

ENVIRONMENT=""
PROJECT_ID=""
REGION="${GCP_REGION:-europe-west1}"
APP_NAME="phpapp"
DOMAIN=""
JSON_OUTPUT=false
HEALTH_CHECK=false
ERR_FILE="$(mktemp)"

# ---------------------------------------------------------------- helpers ---

# log LEVEL message...   -> stderr + log file, never stdout
log() {
  local level="$1"; shift
  local line
  line="$(date -u +%Y-%m-%dT%H:%M:%SZ) [${level}] [env=${ENVIRONMENT:-?}] $*"
  echo "${line}" >&2
  echo "${line}" >>"${LOG_FILE}" 2>/dev/null || true
}

die() {  # die EXIT_CODE message...
  local code="$1"; shift
  log ERROR "$*"
  exit "${code}"
}

usage() {
  # print the header comment block (everything up to the first blank line after 'set')
  sed -n '2,/^set -Eeuo/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'
}

cleanup() { rm -f "${ERR_FILE}"; }
on_error() { log ERROR "unexpected failure at line $1 (exit $2)"; }
trap cleanup EXIT
trap 'on_error "${LINENO}" "$?"' ERR

# gcloud_get <gcloud args...>
# Runs gcloud against the right project, retries transient failures with backoff,
# but fails fast on NOT_FOUND (retrying will not make a missing resource appear).
gcloud_get() {
  local attempt=1 delay=2 out
  while true; do
    if out="$(gcloud "$@" --project "${PROJECT_ID}" --quiet 2>"${ERR_FILE}")"; then
      printf '%s' "${out}"
      return 0
    fi
    if grep -qiE 'NOT_FOUND|was not found|could not be found|does not exist' "${ERR_FILE}"; then
      return 5
    fi
    if (( attempt >= MAX_ATTEMPTS )); then
      log ERROR "gcloud $1 $2 failed after ${attempt} attempts: $(tr '\n' ' ' <"${ERR_FILE}")"
      return 1
    fi
    log WARN "gcloud $1 $2 failed (attempt ${attempt}/${MAX_ATTEMPTS}), retrying in ${delay}s"
    sleep "${delay}"
    attempt=$((attempt + 1))
    delay=$((delay * 2))
  done
}

# -------------------------------------------------------------- arguments ---

while getopts ":e:p:r:a:d:jch" opt; do
  case "${opt}" in
    e) ENVIRONMENT="${OPTARG}" ;;
    p) PROJECT_ID="${OPTARG}" ;;
    r) REGION="${OPTARG}" ;;
    a) APP_NAME="${OPTARG}" ;;
    d) DOMAIN="${OPTARG}" ;;
    j) JSON_OUTPUT=true ;;
    c) HEALTH_CHECK=true ;;
    h) usage; exit 0 ;;
    :) usage >&2; die 2 "option -${OPTARG} needs a value" ;;
    *) usage >&2; die 2 "unknown option -${OPTARG}" ;;
  esac
done

mkdir -p "${LOG_DIR}" 2>/dev/null || true

[[ -n "${ENVIRONMENT}" ]] || { usage >&2; die 2 "-e <environment> is required"; }

# Per-environment configuration. Only the things that really differ live here;
# resource names follow the same <app>-<env> convention as the Terraform code.
case "${ENVIRONMENT}" in
  dev)     ENV_PROJECT_VAR="GCP_PROJECT_ID_DEV" ;;
  staging) ENV_PROJECT_VAR="GCP_PROJECT_ID_STAGING" ;;
  prod)    ENV_PROJECT_VAR="GCP_PROJECT_ID_PROD" ;;
  *)       die 2 "unknown environment '${ENVIRONMENT}' (expected dev, staging or prod)" ;;
esac

# Project resolution order: -p flag > per-env variable > generic variable > gcloud default
if [[ -z "${PROJECT_ID}" ]]; then
  PROJECT_ID="${!ENV_PROJECT_VAR:-${GCP_PROJECT_ID:-}}"
fi

# ---------------------------------------------------------- preconditions ---

command -v gcloud >/dev/null 2>&1 || die 3 "gcloud CLI not found, install it: https://cloud.google.com/sdk/docs/install"
if "${HEALTH_CHECK}"; then
  command -v curl >/dev/null 2>&1 || die 3 "-c needs curl"
fi

if [[ -z "${PROJECT_ID}" ]]; then
  PROJECT_ID="$(gcloud config get-value project 2>/dev/null || true)"
fi
[[ -n "${PROJECT_ID}" ]] || die 2 "no project: use -p, ${ENV_PROJECT_VAR}, GCP_PROJECT_ID or 'gcloud config set project'"

ACTIVE_ACCOUNT="$(gcloud auth list --filter=status:ACTIVE --format='value(account)' 2>/dev/null || true)"
[[ -n "${ACTIVE_ACCOUNT}" ]] || die 4 "no active gcloud credentials, run 'gcloud auth login' (or use the CI service account)"

NAME_PREFIX="${APP_NAME}-${ENVIRONMENT}"
log INFO "start: project=${PROJECT_ID} region=${REGION} prefix=${NAME_PREFIX} account=${ACTIVE_ACCOUNT}"

# ------------------------------------------------------------------ main ---

# 1) the reserved global address of the load balancer
rc=0
IP="$(gcloud_get compute addresses describe "${NAME_PREFIX}-ip" --global --format='value(address)')" || rc=$?
case "${rc}" in
  0) ;;
  5) die 5 "address '${NAME_PREFIX}-ip' not found in ${PROJECT_ID}. Has 'terraform apply' run for '${ENVIRONMENT}'?" ;;
  *) die 1 "could not read address '${NAME_PREFIX}-ip'" ;;
esac

# sanity check: a surprising value is better caught here than in a DNS record later
[[ "${IP}" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || die 6 "'${IP}' does not look like an IPv4 address"

# 2) the Cloud Run URL, purely informational (ingress is LB-only, so it will not answer from outside)
RUN_URL="$(gcloud_get run services describe "${NAME_PREFIX}" --region "${REGION}" --format='value(status.url)')" || {
  log WARN "Cloud Run service '${NAME_PREFIX}' not readable in ${REGION}, continuing with the IP only"
  RUN_URL=""
}

log INFO "resolved ip=${IP} run_url=${RUN_URL:-n/a}"

# 3) optional end-to-end check through the LB
if "${HEALTH_CHECK}"; then
  # A new LB takes a few minutes to start routing, so allow several tries.
  # With a domain: HTTPS on that name, pinned to the LB IP (--resolve), so the managed
  # certificate validates and no DNS record is needed yet. Only 200 is accepted.
  # Without a domain: plain HTTP on the IP. If HTTPS is enabled on the LB, port 80 only
  # answers a redirect, so 301/308 counts as "the LB is routing".
  if [[ -n "${DOMAIN}" ]]; then
    CHECK_URL="https://${DOMAIN}/healthz"
    CURL_ARGS=(--resolve "${DOMAIN}:443:${IP}")
    OK_CODES=" 200 "
  else
    CHECK_URL="http://${IP}/healthz"
    CURL_ARGS=()
    OK_CODES=" 200 301 308 "
  fi
  ok=false
  for i in 1 2 3 4 5 6; do
    code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 ${CURL_ARGS[@]+"${CURL_ARGS[@]}"} "${CHECK_URL}" || true)"
    if [[ "${OK_CODES}" == *" ${code} "* ]]; then ok=true; break; fi
    log WARN "health check ${i}/6 on ${CHECK_URL} returned '${code:-none}', waiting 10s"
    sleep 10
  done
  "${ok}" || die 7 "${CHECK_URL} did not answer as expected (LB may still be provisioning)"
  log INFO "health check OK (${CHECK_URL}, HTTP ${code})"
fi

# --------------------------------------------------------------- output ---

if "${JSON_OUTPUT}"; then
  printf '{"environment":"%s","project":"%s","ip":"%s","cloud_run_url":"%s"}\n' \
    "${ENVIRONMENT}" "${PROJECT_ID}" "${IP}" "${RUN_URL}"
else
  printf '%s\n' "${IP}"
fi
