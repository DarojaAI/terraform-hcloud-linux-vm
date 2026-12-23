#!/bin/bash
# scripts/first-boot.sh — L1 first-boot provisioning umbrella (user_data template).
#
# Rendered by main.tf via templatefile(). scripts/git-pin.sh, scripts/host-hygiene.sh
# and the fail2ban fallback list are DOWNLOADED from this module's repo at the
# exact ref the caller pins (var.module_ref) and checked against the sha256
# Terraform computed from the module's own copy (filesha256), so they stay the
# single source of truth and an unexpected byte aborts the boot. They are not
# embedded: Hetzner limits user_data to 32768 bytes and the three files are
# ~225 KB (no VM could be created while they were inline). This module's
# hygiene variables are exported as HYGIENE_* env vars for the engine.
#
# Idempotent, and user_data is not ForceNew: re-rendering (knob changes) never
# destroys existing servers. On a fresh image it re-provisions everything; on
# an existing VM an operator can re-assert with
#   sudo bash /opt/first-boot.sh        (or the repo bootstrap, see README).
set -euo pipefail

__log() { echo "[$(date -Iseconds)] [first-boot] $1"; }

# Fetch one module file at the pinned ref into $2 and verify its sha256 ($3).
# Retries the download; any mismatch or failure aborts first boot loudly.
# shellcheck disable=SC2154
MODULE_RAW="https://raw.githubusercontent.com/DarojaAI/terraform-hcloud-linux-vm/${module_ref}"
__fetch() {
    local rel="$1" dst="$2" want="$3"
    mkdir -p "$(dirname "$dst")"
    curl -fsSL --retry 6 --retry-delay 5 --retry-all-errors --max-time 120 -o "$dst.tmp" "$MODULE_RAW/$rel" \
        || { __log "FATAL cannot download $rel at ${module_ref}"; exit 1; }
    echo "$want  $dst.tmp" | sha256sum -c --status \
        || { __log "FATAL sha256 mismatch for $rel at ${module_ref} (want $want)"; rm -f "$dst.tmp"; exit 1; }
    mv -f "$dst.tmp" "$dst"
}

# ── 1. git pin — fetched engine (single source: scripts/git-pin.sh) ──
GIT_PIN=/opt/git-pin.sh
# shellcheck disable=SC2154
__fetch scripts/git-pin.sh "$GIT_PIN" "${git_pin_sha256}"
chmod 0755 "$GIT_PIN"
__log "running git pin engine ($GIT_PIN)"
bash "$GIT_PIN" || __log "WARN git pin step failed — see output above (continuing)"

# ── 2. host hygiene — fetched engine (single source: scripts/host-hygiene.sh) ──
HYGIENE_ENGINE=/opt/host-hygiene.sh
# shellcheck disable=SC2154
__fetch scripts/host-hygiene.sh "$HYGIENE_ENGINE" "${hygiene_sha256}"
chmod 0755 "$HYGIENE_ENGINE"

# Module variables -> engine env. Values are rendered by Terraform below;
# hygiene_* are templatefile placeholders, not shell variables.
# shellcheck disable=SC2154
export HYGIENE_JOURNALD_MAX_USE="${hygiene_journald_max_use}"
# shellcheck disable=SC2154
export HYGIENE_SWAP_SIZE_GB="${hygiene_swap_size_gb}"
# shellcheck disable=SC2154
export HYGIENE_DOCKER_PRUNE="${hygiene_docker_prune}"
# shellcheck disable=SC2154
export HYGIENE_DOCKER_PRUNE_UNTIL="${hygiene_docker_prune_until}"
# shellcheck disable=SC2154
export HYGIENE_PACKAGES="${hygiene_packages}"
# shellcheck disable=SC2154
export HYGIENE_UNATTENDED_UPGRADES="${hygiene_unattended_upgrades}"
# shellcheck disable=SC2154
export HYGIENE_DISK_ALERT_PCT="${hygiene_disk_alert_pct}"
# shellcheck disable=SC2154
export HYGIENE_DISK_WEBHOOK_URL="${hygiene_disk_webhook_url}"
# shellcheck disable=SC2154
export HYGIENE_SSHD_MAX_STARTUPS="${hygiene_sshd_max_startups}"
# shellcheck disable=SC2154
export HYGIENE_SSHD_MAX_SESSIONS="${hygiene_sshd_max_sessions}"
# shellcheck disable=SC2154
export HYGIENE_SSHD_KEEPALIVE_INTERVAL="${hygiene_sshd_keepalive_interval}"
# shellcheck disable=SC2154
export HYGIENE_SSHD_KEEPALIVE_COUNT="${hygiene_sshd_keepalive_count}"
# shellcheck disable=SC2154
export HYGIENE_SSHD_PERSOURCE_PENALTIES="${hygiene_sshd_persource_penalties}"

# shellcheck disable=SC2154
export HYGIENE_FAIL2BAN_IGNOREIP="${hygiene_fail2ban_ignoreip}"
# shellcheck disable=SC2154
export HYGIENE_FAIL2BAN_REFRESH="${hygiene_fail2ban_refresh}"
# shellcheck disable=SC2154
export HYGIENE_SYSCTL_FORWARDING="${hygiene_sysctl_forwarding}"

# ── 2b. fail2ban ignoreip static fallback data (GitHub Actions ranges, fetched) ──
# Data only. host-hygiene.sh section 6 reads this when the live
# api.github.com/meta fetch is unreachable at install/refresh time, so a
# network fault can never strip the sshd jail of its exemptions.
F2B_FALLBACK=/opt/github-actions-cidrs.txt
# shellcheck disable=SC2154
__fetch etc/fail2ban/github-actions-cidrs.txt "$F2B_FALLBACK" "${fail2ban_cidrs_sha256}"
chmod 0644 "$F2B_FALLBACK"
__log "deployed fail2ban ignoreip static fallback data ($F2B_FALLBACK)"

__log "running host-hygiene engine (13 knobs from module variables)"
bash "$HYGIENE_ENGINE"

# ── 3. caller's own first-boot steps (var.first_boot_extra_script) ──
# Runs last, as root, only when the caller supplied a script. Not shell-expanded
# on the way in (quoted heredoc), so the caller's script arrives verbatim.
# shellcheck disable=SC2154
if [ -n "${first_boot_extra_script_present}" ]; then
    EXTRA=/opt/first-boot-extra.sh
    cat > "$EXTRA.tmp" <<'FIRST_BOOT_EXTRA_EMBEDDED_EOF'
${first_boot_extra_script}
FIRST_BOOT_EXTRA_EMBEDDED_EOF
    chmod 0700 "$EXTRA.tmp"
    mv -f "$EXTRA.tmp" "$EXTRA"
    __log "running caller first-boot script ($EXTRA)"
    bash "$EXTRA"
    # Converge hygiene again: the caller may have installed what an item
    # gates on (docker for the docker-prune timer). Same exported knobs.
    __log "re-running host-hygiene engine after the caller's steps"
    bash "$HYGIENE_ENGINE"
fi
