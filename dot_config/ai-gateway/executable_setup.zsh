#!/usr/bin/env zsh
# Run the local AI gateway (Bifrost) as a Docker container on 127.0.0.1:4000.
# Run by core's chezmoi script on every apply, and by hand once after storing
# the upstream (see README). Every apply, not only on change, so a run skipped
# while Docker was down is retried; an unchanged, running gateway is left alone,
# and it is a no-op until an upstream is stored. Docker's restart policy keeps it running, so there is no
# launchd/systemd unit to manage.
#
# config.json (JSON, so its notes live here):
# - config_store (SQLite in the data volume) backs the web UI and is what lets
#   Bifrost enforce auth. config.json is reapplied to it on every start, so this
#   file stays the source of truth; edits made only in the UI can be overwritten.
# - The one virtual key, local-clients, takes its value from AI_GATEWAY_KEY in
#   the machine-local secrets.env; clients send it as `Authorization: Bearer`.
# - auth_config predefines the dashboard admin (user "admin", password from
#   secrets.env), so the UI shows a login instead of a first-account setup.
# - enable_logging off: otherwise every request, including the code editors
#   send for completion, is kept in logs.db.
# - allow_private_network: Bifrost refuses LAN addresses by default, and a
#   homelab upstream resolves to one.
# - The upstream URL is read from AI_GATEWAY_UPSTREAM, so this public config
#   never names a host.
set -e

source "${HOME}/.config/zsh/00-logging.zsh"

_dir="${HOME}/.config/ai-gateway"
# The upstream names a private host, so like the IRC password it lives in the
# OS secret store rather than this repo. It is also the per-machine opt-in:
# without one there is nothing to route to, so pull nothing and start nothing.
case "$(uname -s)" in
Darwin) AI_GATEWAY_UPSTREAM="$(security find-generic-password -s ai-gateway-upstream -w 2>/dev/null || true)" ;;
*) AI_GATEWAY_UPSTREAM="$(secret-tool lookup service ai-gateway-upstream 2>/dev/null || true)" ;;
esac
if [ -z "$AI_GATEWAY_UPSTREAM" ]; then
	debug_log "ai-gateway" "No ai-gateway-upstream secret; skipping the local AI gateway"
	exit 0
fi
export AI_GATEWAY_UPSTREAM

# Pinned so an apply never silently picks up a Bifrost release with new defaults.
_image=maximhq/bifrost:v2.8.0
_name=ai-gateway

if ! command -v docker >/dev/null 2>&1 || ! docker info >/dev/null 2>&1; then
	# On macOS this usually means colima is not running; the next apply retries.
	warn_log "ai-gateway" "Docker is not reachable; skipping the local AI gateway"
	exit 0
fi

# Secrets are generated once per machine, readable only by this user, and never
# stored in a repo: the inference key clients send, the dashboard admin's
# password (so no first-run account setup is needed), and the setup token
# Bifrost insists on having configured. Each is added only if missing, so a new
# secret reaches machines that already have the file.
_secrets="${_dir}/secrets.env"
(umask 077 && touch "$_secrets")
_ensure_secret() {
	# Only a full 48-hex value counts, so an entry left empty or short by an
	# earlier failed run is regenerated rather than kept forever.
	grep -Eq "^$1=$2[0-9a-f]{48}\$" "$_secrets" && return
	info_log "ai-gateway" "Generating $1..."
	# /dev/urandom via od needs no openssl. A failed generator would leave the
	# value empty, so check it instead of trusting set -e, which ignores
	# failures inside a pipeline.
	local value
	value="$(od -An -tx1 -N24 /dev/urandom | tr -d ' \n')"
	if [[ ! "$value" =~ '^[0-9a-f]{48}$' ]]; then
		error_log "ai-gateway" "Could not generate $1 from /dev/urandom"
		exit 1
	fi
	# Drop any malformed old entry first so only the new value remains.
	local tmp="${_secrets}.tmp"
	(umask 077 && { grep -v "^$1=" "$_secrets" || true; } >"$tmp")
	print -r -- "$1=$2$value" >>"$tmp"
	mv "$tmp" "$_secrets"
}
_ensure_secret AI_GATEWAY_KEY sk-bf-
_ensure_secret BIFROST_ADMIN_PASSWORD ""
_ensure_secret BIFROST_SETUP_TOKEN ""

if [ -n "${CHEZMOI_SKIP_SERVICES:-}" ]; then
	exit 0
fi

if ! docker image inspect "$_image" >/dev/null 2>&1; then
	info_log "ai-gateway" "Pulling ${_image}..."
	docker pull -q "$_image" >/dev/null
fi

# Fingerprint of everything the container is created from. Since this runs on
# every apply, an existing container with the same fingerprint is kept as is,
# so applies do not restart the gateway for nothing.
# A partial input or failed hash must never trigger container replacement.
typeset -a digest=(sha256sum)
command -v sha256sum >/dev/null 2>&1 || digest=(shasum -a 256)
_fingerprint="$(
	setopt pipefail
	{
		print -r -- "$_image" "$AI_GATEWAY_UPSTREAM" &&
			cat "${_dir}/config.json" "$_secrets" "$0"
	} | "${digest[@]}"
)" || { error_log "ai-gateway" "Could not fingerprint gateway inputs"; exit 1; }
_fingerprint=${_fingerprint%%[[:space:]]*}
[[ -n "$_fingerprint" ]] || { error_log "ai-gateway" "Empty gateway fingerprint"; exit 1; }
if [ "$(docker inspect -f '{{ index .Config.Labels "ai-gateway.fingerprint" }}' "$_name" 2>/dev/null)" = "$_fingerprint" ]; then
	debug_log "ai-gateway" "Local AI gateway is up to date"
	exit 0
fi

# Recreate rather than restart: env files and the config.json bind mount are
# read only at creation, and chezmoi replaces config.json with a new file.
docker rm -f "$_name" >/dev/null 2>&1 || true
docker run -d --name "$_name" \
	--label "ai-gateway.fingerprint=${_fingerprint}" \
	--restart unless-stopped \
	-p 127.0.0.1:4000:8080 \
	-v ai-gateway-data:/app/data \
	-v "${_dir}/config.json:/app/data/config.json:ro" \
	-e AI_GATEWAY_UPSTREAM \
	--env-file "$_secrets" \
	"$_image" >/dev/null

# Bifrost needs a few seconds to migrate its store before it answers.
for _ in {1..30}; do
	curl -fs -m 1 -o /dev/null http://127.0.0.1:4000/health && break
	sleep 1
done
if ! curl -fsS -m 1 -o /dev/null http://127.0.0.1:4000/health; then
	error_log "ai-gateway" "Container started but is not answering; see: docker logs ${_name}"
	exit 1
fi
info_log "ai-gateway" "Local AI gateway (${_image}) running on 127.0.0.1:4000"
