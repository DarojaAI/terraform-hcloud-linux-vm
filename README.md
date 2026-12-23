# terraform-hcloud-linux-vm

Terraform module for provisioning a hardened Linux server on Hetzner Cloud: the server, an optional firewall, and first-boot host hygiene, for any workload.

**Status:** Production-ready. Tested with Hetzner Cloud, Terraform 1.x, hetznercloud/hcloud provider >= 1.47.

---

## Table of Contents

- [What Problem Does This Solve?](#what-problem-does-this-solve)
- [Disclaimer](#disclaimer)
- [Tested On](#tested-on)
- [Getting Started](#getting-started)
  - [Prerequisites](#prerequisites)
  - [Quick Start](#quick-start)
  - [Connecting After Provisioning](#connecting-after-provisioning)
- [Module Reference](#module-reference)
  - [Requirements](#requirements)
  - [Inputs](#inputs)
  - [Outputs](#outputs)
  - [Configuration](#configuration)
- [Security Considerations](#security-considerations)
- [Host Hygiene](#host-hygiene)
- [Performance & Limitations](#performance--limitations)
- [Troubleshooting](#troubleshooting)
- [Documentation](#documentation)
- [Contributing & License](#contributing--license)

---

## What Problem Does This Solve?

Provision a hardened Linux server on Hetzner Cloud in a single `terraform apply`, with no manual cloud console work. What runs on it afterwards is up to you: deploy containers over SSH, run your own first-boot script (`first_boot_extra_script`), or hand over to a configuration tool.

**Example workflow** ([linux-desktop-seed](https://github.com/DarojaAI/linux-desktop-seed), a remote Linux desktop):

```
terraform apply (this module) → creates VM with public IP
        ↓
linux-desktop-seed/deploy-desktop.sh → installs desktop environment
        ↓
Connect via RDP → full Linux desktop
```

---

## Disclaimer

**Use at your own risk.** This module provisions real infrastructure that costs money. Review variable values before applying.

- No guarantees of stability, security, or fitness for any particular purpose
- Always `terraform plan` before `terraform apply`
- The [MIT license](LICENSE) applies: this software is provided "as is", without warranty of any kind

---

## Tested On

Validated against:

| Component | Version |
|---|---|
| Terraform | 1.7+ |
| Provider | hetznercloud/hcloud >= 1.47 |
| Location | fsn1, nbg1, hel1 |
| Image | ubuntu-22.04, ubuntu-24.04 |
| Server types | cx22, cpx21, cpx41, cpx51, cax41 |

---

## Getting Started

### Prerequisites

Before you can use this module, you need:

1. **A Hetzner Cloud project** — create one at [console.hetzner.cloud](https://console.hetzner.cloud/)
2. **An API token** — generate one in the Hetzner console under Access → API Tokens
3. **An SSH key** — create one in Hetzner under Access → SSH Keys (or use an existing key name)
4. **Terraform >= 1.0** installed locally

### Quick Start

**Step 1 — Create the Terraform configuration**

Create a file called `main.tf` in your project directory:

```hcl
module "vm" {
  source = "git::https://github.com/DarojaAI/terraform-hcloud-linux-vm.git?ref=v1.3.0"

  module_ref   = "v1.3.0" # same ref as ?ref= above (required)
  hcloud_token = var.hcloud_token
  server_name  = "my-server"
  location     = "fsn1"
  server_type  = "cpx22"
  image        = "ubuntu-24.04"

  hetzner_ssh_key_name = "my-ssh-key"

  create_firewall = false # linux-desktop-seed's Paperclip test firewall
  enable_firewall = true
  ssh_source_ips  = ["203.0.113.0/24"] # who may SSH in

  labels = {
    project    = "my-project"
    managed_by = "terraform"
  }
}

output "connection_info" {
  value     = module.vm.connection_info
  sensitive = true
}

output "ipv4_address" {
  value = module.vm.ipv4_address
}
```

**Step 2 — Initialize and apply**

```bash
terraform init
terraform plan
terraform apply
```

You'll be prompted to confirm. Type `yes` when ready.

**Step 3 — Verify the server**

After `terraform apply` completes, run:

```bash
terraform output connection_info
```

This gives you the SSH command to connect. Verify the server is up:

```bash
ssh -o StrictHostKeyChecking=no root@<ipv4_address>
```

**Step 4 — Install the desktop environment**

Once the VM is up, run the linux-desktop-seed deployment scripts:

```bash
ssh root@<ipv4_address>
git clone https://github.com/DarojaAI/linux-desktop-seed.git
cd linux-desktop-seed
sudo bash deploy-desktop.sh
```

This installs GNOME, xrdp, VS Code, Claude Code, and everything else. Takes 5–15 minutes.

### Connecting After Provisioning

After the VM is provisioned and desktop environment is installed, connect via RDP:

**From Windows:**
- Open **Remote Desktop Connection** (search in Start menu)
- Server: `<ipv4_address>` (port 3389 is used automatically)
- Username: `desktopuser`
- Password: your Ubuntu password

**From Android:**
- Install **Microsoft Remote Desktop** from the Google Play Store
- Add a new PC with your server IP
- GNOME is touch-friendly

---

## Module Reference

### Requirements

| Resource | Version |
|---|---|
| Terraform | >= 1.0 |
| hetznercloud/hcloud provider | >= 1.47 |

Provider is configured automatically by this module. You only need to pass `hcloud_token`.

### Inputs

| Name | Description | Type | Default | Required |
|---|---|---|---|---|
| `hcloud_token` | Hetzner API token. Create one at [console.hetzner.cloud](https://console.hetzner.cloud/) under Access → API Tokens | `string` | — | Yes |
| `module_ref` | Git ref (40-char commit sha or `vX.Y.Z` tag) this module is pinned at; set it to the same value as the caller's `?ref=`. First boot downloads `host-hygiene.sh`, `git-pin.sh` and the fail2ban fallback list from that ref and verifies each against the sha256 of the module's own copy | `string` | `""` | Yes |
| `server_name` | Server name. Must be unique in your Hetzner project. Used as the hostname and visible in the Hetzner console | `string` | — | Yes |
| `server_type` | Hetzner server type. See [hetzner.com/cloud/pricing](https://www.hetzner.com/cloud/pricing) | `string` | `"cpx41"` | No |
| `location` | Datacenter location. Options: `fsn1`, `nbg1`, `hel1`, `ash` | `string` | `"fsn1"` | No |
| `image` | OS image name or ID. Use slug (e.g., `ubuntu-22.04`) or numeric ID | `string` | `"ubuntu-22.04"` | No |
| `ssh_keys` | List of SSH key names or IDs to attach. Leave empty if using `hetzner_ssh_key_name` | `list(string)` | `[]` | No |
| `hetzner_ssh_key_name` | Name of a single SSH key in Hetzner. Alternative to `ssh_keys` for simpler setups | `string` | `""` | No |
| `ssh_public_key` | SSH public key content to inject at boot for passwordless access | `string` | `""` | No |
| `labels` | Key-value pairs to apply as labels to the server. Useful for organization and cost tracking | `map(string)` | `{}` | No |
| `journald_max_use` | journald `SystemMaxUse` cap (journald size syntax, e.g. `500M`, `1G`) — bounds the journal so it can never fill the root disk | `string` | `"1G"` | No |
| `swap_size_gb` | Managed `/swapfile2` size in GB (zswap enabled alongside); empty = a quarter of RAM, clamped 2-8G and capped at 5% of the free disk | `string` | `""` | No |
| `enable_docker_prune` | Install & enable the weekly docker-prune timer (`docker system prune -f --filter until=…`; never `-a`, never volumes). Ignored on VMs without docker | `bool` | `true` | No |
| `docker_prune_until` | Age filter for docker-prune (`--filter until=…`), e.g. `24h`, `168h` | `string` | `"168h"` | No |
| `enable_unattended_upgrades` | Ensure `unattended-upgrades` runs SECURITY-ONLY auto-upgrades (no auto-reboot) | `bool` | `true` | No |
| `disk_alert_pct` | Root-filesystem used-% threshold for the weekly disk-watch alarm; `0` disables the alarm | `number` | `85` | No |
| `disk_alert_webhook_url` | Optional webhook URL for disk-watch alarm JSON POSTs; empty = off (journald marker always fires) | `string` | `""` | No |
| `sshd_max_startups` | MaxStartups triple for the sshd drop-in `09-sshd-limits.conf`; `"0"` stops managing sshd bounds | `string` | `"40:30:100"` | No |
| `sshd_persource_penalties` | `PerSourcePenalties` keyword overrides for the same drop-in (issue #11); default `"noauth:0"` disables the pre-auth-connection priming term, other keywords keep distro defaults; `""` leaves the distro policy untouched | `string` | `"noauth:0"` | No |
| `fail2ban_ignoreip` | Extra CIDRs appended to the fail2ban sshd jail's `ignoreip` (`10-lds-ignoreip.conf`), on top of loopback + GitHub Actions runner ranges resolved from `api.github.com/meta` | `string` | `""` | No |
| `fail2ban_refresh` | Install the weekly `fail2ban-ignoreip-refresh` timer (re-resolves GitHub ranges, reloads only on change) | `bool` | `true` | No |
| `enable_firewall` | Create and attach the general firewall. When on, inbound traffic is limited to SSH from `ssh_source_ips`, ICMP (if `allow_icmp`) and `firewall_extra_rules`. Off by default in 1.x | `bool` | `false` | No |
| `ssh_source_ips` | CIDRs allowed to reach SSH when the firewall is on. Required with `enable_firewall`; `0.0.0.0/0` and `::/0` are refused | `list(string)` | `[]` | With `enable_firewall` |
| `allow_icmp` | Allow inbound ICMP (ping) when the firewall is on | `bool` | `true` | No |
| `firewall_extra_rules` | Extra inbound rules: list of `{ protocol = "tcp"\|"udp", port, source_ips, description }`; `port` may be a range | `list(object)` | `[]` | No |
| `first_boot_extra_script` | Bash script run as root at the end of first boot, after host hygiene; if it fails, first boot exits non-zero. New servers only (`user_data` is ignored after creation). Must be idempotent: re-running `/opt/first-boot.sh` re-runs it. Never inline secrets: `user_data` is stored in plain text in Terraform state, readable through the Hetzner API and the metadata service, and left on disk; have the script fetch them | `string` | `""` | No |
| `create_firewall`, `firewall_target_env` | Linux-desktop-seed's Paperclip test firewall (TCP 80/443 from anywhere, only when `firewall_target_env = "test"`). Set `create_firewall = false` unless you want it; it will move out of this module in the next major release | `bool`, `string` | `true`, `"test"` | No |
| `sysctl_forwarding` | Write the forwarding drop-in `90-host-hygiene-forwarding.conf` (`net.ipv4.ip_forward=1`, `net.ipv6.conf.all.forwarding=1`), apply it, and assert the effective values from `/proc/sys`; `false` stops managing forwarding | `bool` | `true` | No |
| `swap_size_gb` | `""` | Swap file size in GB (2-8); empty derives it from RAM and free disk |
| `enable_backups` | Turn on Hetzner's automatic daily server backups (paid add-on). See [Backups and protection](#backups-and-protection) | `bool` | `false` | No |
| `enable_protection` | Turn on delete and rebuild protection for the server. See [Backups and protection](#backups-and-protection) | `bool` | `false` | No |
| `keep_disk` | When `true`, a server_type change keeps the disk size so the server can be resized down later. When `false`, the provider upgrades the disk with the new type and that cannot be undone | `bool` | `false` | No |

#### Server Type Reference

| Type | vCPUs | RAM | Storage | Max Price |
|---|---|---|---|---|
| `cx22` | 2 | 4 GB | 40 GB | ~$4.89/mo |
| `cx32` | 2 | 8 GB | 80 GB | ~$6.89/mo |
| `cpx31` | 3 | 6 GB | 80 GB | ~$8.89/mo |
| `cpx41` | 4 | 8 GB | 160 GB | ~$12.59/mo |
| `cpx51` | 8 | 16 GB | 240 GB | ~$21.49/mo |
| `cax41` | 4 | 16 GB | 80 GB | ~$18.89/mo |

*Prices are approximate. Check [hetzner.com/cloud/pricing](https://www.hetzner.com/cloud/pricing) for current rates.*

#### First-boot fetch and the user_data limit

Hetzner limits server `user_data` to 32768 bytes, so large files are not embedded. First boot downloads them from `https://raw.githubusercontent.com/DarojaAI/terraform-hcloud-linux-vm/<module_ref>/...` and aborts if a file does not match the sha256 of the module's own copy. The VM therefore needs **outbound HTTPS to raw.githubusercontent.com** at first boot. Plan fails if `module_ref` is empty or the rendered `user_data` exceeds 32768 bytes.

### Outputs

| Name | Description |
|---|---|
| `server_id` | Hetzner server ID (useful for import) |
| `server_name` | Server name as specified |
| `ipv4_address` | Public IPv4 address. Use this to connect via SSH or RDP |
| `ipv6_address` | Public IPv6 address |
| `connection_info` | Ready-to-use SSH command. Example: `ssh -o StrictHostKeyChecking=no root@123.456.78.90` |
| `server_status` | Current server status: `running`, `off`, `creating`, `deleting` |
| `general_firewall_id` | ID of the general firewall, or `null` when `enable_firewall` is false |
| `firewall_id`, `firewall_name` | ID and name of the Paperclip test firewall, or `null` when it is not created |

### Configuration

#### Backend (state storage)

This module does **not** include a `backend` block. State management is the consumer's responsibility. Recommended setup:

```hcl
terraform {
  backend "s3" {
    endpoints = {
      s3 = "https://s3.fra1.cloudprovider.de"
    }
    bucket         = "your-terraform-state-bucket"
    key            = "linux-desktop/terraform.tfstate"
    region         = "fra1"
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    force_path_style            = true
  }
}
```

This separates state from the module. State files contain sensitive data — use encryption and access controls.

---

## Security Considerations

### API Token
`hcloud_token` is marked as `sensitive = true` in Terraform state. Protect your state file:
- Use remote backend with encryption (S3, Terraform Cloud)
- Never commit `.tfstate` files to version control
- Rotate tokens periodically via Hetzner console

### Backups and protection

Both options are off by default.

**`enable_backups`** turns on Hetzner's automatic server backups: a daily copy of the server's disk, with seven slots per server, where a new backup replaces the oldest once all seven are used. Attached volumes are not included.

- It's a paid add-on, priced per server. Check the current price on Hetzner's [cloud pricing page](https://www.hetzner.com/cloud) before you turn it on.
- The disk is copied while the server runs, so treat a backup as crash-consistent. Databases recover the way they would after a power cut.
- Backups live in the same Hetzner project as the server, so anyone holding that project's API token can reach them. This is a stopgap against losing a disk, not a replacement for an off-site backup in a separate account or project.

**`enable_protection`** turns on delete protection and rebuild protection together, because the Hetzner API requires them to match. While it's on, any attempt to delete or rebuild the server fails, in Terraform and through the API.

To replace or remove a protected server on purpose, first set `enable_protection = false` and apply, then make the change. The module also sets `prevent_destroy`, which stops Terraform destroying the server whatever this option says. Protection adds the same guard for changes made outside Terraform, such as the console or another API client.

```hcl
module "linux_desktop" {
  # ...
  enable_backups    = true
  enable_protection = true
}
```

### SSH Access
- Prefer `hetzner_ssh_key_name` or `ssh_keys` over `ssh_public_key` where possible
- If using `ssh_public_key`, ensure the private key is stored securely

### Firewall
Hetzner drops all inbound traffic that an attached firewall does not allow. Without a firewall, every port the server listens on is reachable from the internet. Turn on the general firewall and list who needs SSH:

```hcl
module "vm" {
  source = "git::https://github.com/DarojaAI/terraform-hcloud-linux-vm.git?ref=v1.3.0"

  hcloud_token    = var.hcloud_token
  server_name     = "app-1"
  create_firewall = false # the Paperclip test firewall; leave off unless you need it

  enable_firewall = true
  ssh_source_ips  = ["203.0.113.0/24"] # your VPN, bastion or CI ranges
  firewall_extra_rules = [
    { protocol = "tcp", port = "443", source_ips = ["0.0.0.0/0", "::/0"], description = "https" },
  ]
}
```

Outbound traffic is not restricted. You can attach further firewalls of your own; Hetzner allows the union of their rules. The general firewall is off by default in 1.x so upgrading changes nothing; the next major release turns it on by default.

---

## Git Pinning (issue #2323)

This module owns the **git pin**: it builds git `2.56.0` from the canonical
[kernel.org tarball](https://www.kernel.org/pub/software/scm/git/git-2.56.0.tar.gz)
into `/opt/git-2.56.0` and ships the pinned binary on PATH. Previously this
lived only in the retiring L2 repo (`linux-desktop-seed`) and its installer was
`/tmp`-ephemeral, so a `/tmp` clean or image refresh lost the ability to repair
the pin and a guard script once overwrote the compiled binary (breaking
`git --version`). That is all corrected here.

### How it ships & survives image rebuilds

- `scripts/git-pin.sh` is the single source of truth. It is wired in as
  `hcloud_server.user_data` (cloud-init), so **every VM this module creates
  provisions the pin on first boot** — a fresh image rebuild therefore
  re-provisions it automatically.
- The script **self-copies to `/opt/git-pin.sh`**, so an operator can always
  repair/rebuild the pin later with `sudo bash /opt/git-pin.sh` — it no longer
  lives only in ephemeral `/tmp`.
- Setting `user_data` is **not** `ForceNew`, so reconfiguring existing servers
  never destroys them.

### Guard / wrapper layout contract (never overwrite binaries)

- `/opt/git-2.56.0/bin/git` — the **real compiled ELF binary**. It must never
  be a guard or a script at this path. This is what was clobbered before.
- `/usr/local/bin/git` — a **wrapper script** that `exec`s the pinned binary.
  Any guard/shim logic belongs here, at its own path, preserving the binary.
- To guard git, place the guard logic **in the wrapper** (or another shim path)
  and have it `exec /opt/git-2.56.0/bin/git` — never write a guard over the
  binary itself.

### Clobber detection

The script is idempotent, but its short-circuit is **sanity-checked**: it skips
only when `/opt/git-2.56.0/bin/git` exists **and** is a real ELF binary. If a
guard script (or any text) was ever written over the binary path, the file is
not ELF, so the script **rebuilds/repairs** the pin instead of blindly skipping.

---

## Host Hygiene

Every VM this module creates is born **bounded**: `scripts/first-boot.sh`
(user_data) runs the generic host-hygiene engine `scripts/host-hygiene.sh`,
which installs eight workload-agnostic bounds:

1. **journald cap** — `/etc/systemd/journald.conf.d/90-host-hygiene.conf` sets
   `SystemMaxUse` (default `1G`), so the journal can never fill the root disk.
2. **docker-prune timer** — weekly systemd timer running
   `docker system prune -f --filter "until=<…>"` (default `168h`). Prunes
   dangling images only: never `-a`, never volumes (volume prune is
   destructive and workload-specific). Skips cleanly on VMs without docker.
3. **unattended security upgrades** — `unattended-upgrades` is verified (and
   installed if absent) and configured for **security-only** origins
   (`${distro_id}:${distro_codename}-security`) with **no automatic reboot**.
4. **disk-watch alarm** — weekly timer checks root-filesystem usage against a
   threshold (default `85%`). On alarm it emits a loud journald
   `user.warning` marker and, if a webhook URL is configured, POSTs a JSON
   alert. `disk_alert_pct = 0` disables the alarm.
5. **sshd connection bounds** — `/etc/ssh/sshd_config.d/09-sshd-limits.conf`
   sets `MaxStartups` (default `40:30:100`), `MaxSessions` (`20`) and
   keepalives (`ClientAliveInterval` `60`s, `ClientAliveCountMax` `3`). The
   `09-` prefix sorts before (and shadows — sshd `Include` sits at the top of
   `sshd_config` and keeps the **first** value it reads) the retired L2 repo's
   `10-l2.conf`, whose `MaxStartups 3:50:10` dropped 50% of unauthenticated
   connections at random from the 3rd scanner in — 54 `drop connection …
   Maxstartups` events in 6 h on the test VM and CI runners failing with
   `kex_exchange_identification: read: Connection reset by peer`.
   OpenSSH 10.2's per-source penalties (enabled by default) produce the
   **same** client error through the **same** `drop_connection()` path — the
   `noauth:1` term makes a deploy's short-lived pre-auth connections from one
   runner IP accrue a refusal (up to `max:600`), so when you see
   `kex_exchange_identification: read: Connection reset by peer` again, check
   `sshd -T | grep -i persourcepenalties` too, not just `MaxStartups`. This
   module renders `PerSourcePenalties noauth:0` by default
   (`sshd_persource_penalties`) — a partial override that stops benign
   pre-auth bursts from being the trigger while crash/authfail/
   grace-exceeded/refuseconnection protections stay at distro defaults; set
   `sshd_persource_penalties = ""` to leave the distro policy untouched.
   `sshd_max_startups = "0"` disables sshd management entirely.
6. **fail2ban sshd ignoreip** — `/etc/fail2ban/jail.d/10-lds-ignoreip.conf`
   exempts the GitHub Actions runner egress ranges from the sshd jail. The
   ranges are resolved live from `https://api.github.com/meta` → `actions`
   at install time (only `actions` — the `hooks` ranges are GitHub→VM
   webhook deliveries that never SSH in and would needlessly widen the
   jail's blind spot), plus loopback and any `fail2ban_ignoreip` extras. On
   a network-fetch failure the engine falls back to the static data file
   `etc/fail2ban/github-actions-cidrs.txt` (a dated snapshot of the range
   list — data only, deployed on VMs to `/opt/github-actions-cidrs.txt`,
   path overridable via `HYGIENE_FAIL2BAN_FALLBACK_FILE`); if that is
   unavailable too, the run fails loudly rather than write an empty/partial
   exemption. Issue #10: the
   deploy's `ssh-copy-id` probe and runner SSH land as `Connection closed
   by authenticating user …` auth failures that the jail counted, so a
   runner IP was banned mid-deploy (prod showed 13 bans, incl. Azure
   `4.182.219.135`, `209.99.190.215`) and the deploy burned its `rc=255`
   retry budget. The *resolved* list is persisted by every apply into a
   cache (`/var/lib/host-hygiene/fail2ban-cidrs.txt`) and the drop-in is
   rendered from that cache — the deterministic input `--check` compares
   against (check mode never fetches or writes; a missing cache is reported
   as `CANNOT-EVALUATE`, never silently passed). A weekly
   `fail2ban-ignoreip-refresh` timer (`Persistent=false`,
   `fail2ban_refresh = true`) re-resolves the ranges into the cache and
   reloads fail2ban only when the rendered file changed;
   `fail2ban-client -t` validates before every reload.
7. **sysctl forwarding** — `/etc/sysctl.d/90-host-hygiene-forwarding.conf`
   enables IPv4 + IPv6 packet forwarding (`net.ipv4.ip_forward=1`,
   `net.ipv6.conf.all.forwarding=1`), applied with `sysctl --system` and then
   asserted from `/proc/sys` (fail loud on mismatch). Closes the writer gap
   for the `linux-desktop-seed` `verify-vm-state.sh` check 6, which asserts
   exactly these two keys — before this drop-in nothing in either repo wrote
   them, so the check passed only because something outside both repos set
   them. `sysctl_forwarding = false` disables management entirely.
8. **swap + zswap** — a managed `/swapfile2` (size `swap_size_gb`, else a
   quarter of RAM clamped 2-8G and capped at 5% of the free disk) activated
   by a native `swapfile2-swap.swap` unit, plus `zswap-enable.service`
   (`enabled=1`, `max_pool_percent=25`): compressed swap in RAM cuts the
   disk-IO cost of swapping on a memory-pressured box. The host's legacy
   `/swapfile` is never touched; `HYGIENE_SWAP=false` disables management.
   The engine's `--check` compares both units like every other artifact.

### What runs when

| Item | Installed by | Schedule | Fires | Scope |
|---|---|---|---|---|
| journald cap | first boot (`user_data`) + bootstrap | one-time config, reapplied on every re-run | immediately (`systemd-journald` restart) | every VM |
| docker-prune timer | first boot + bootstrap | weekly (`OnCalendar=weekly`, `Persistent=true`) | `docker-prune.timer` | only VMs with docker installed |
| unattended security upgrades | first boot + bootstrap | daily (`apt-daily-upgrade.timer`) | apt `APT::Periodic::Unattended-Upgrade` | every VM, security origins only |
| disk-watch alarm | first boot + bootstrap | weekly (`Persistent=true`) | `disk-watch.timer` → `/usr/local/bin/host-hygiene-disk-watch.sh` | every VM (threshold var; `0` = off) |
| sshd connection bounds | first boot + bootstrap | immediate (`sshd -t` + reload + effective-value assert) | `sshd` daemon (drop-in `09-sshd-limits.conf`) | every VM (`sshd_max_startups = "0"` = off) |
| fail2ban sshd ignoreip | first boot + bootstrap | install: immediate; ranges re-resolved weekly (`Persistent=false`) | `fail2ban-ignoreip-refresh.timer` → reloads fail2ban only on change | every VM with fail2ban (drop-in `10-lds-ignoreip.conf`) |
| sysctl forwarding | first boot + bootstrap | immediate (`sysctl --system` + `/proc/sys` effective-value assert) | kernel (drop-in `90-host-hygiene-forwarding.conf`) | every VM (`sysctl_forwarding = "false"` = off) |
| swap + zswap | first boot + bootstrap | one-time (`swapon` + `systemctl enable --now`) | `swapfile2-swap.swap`, `zswap-enable.service` | every VM (`HYGIENE_SWAP=false` = off) |

### Knobs

All knobs are module variables (see the [Inputs](#inputs) table), flow into
`user_data` as `HYGIENE_*` env vars, and have sane defaults:

| Variable | Default | Meaning |
|---|---|---|
| `journald_max_use` | `"1G"` | journald `SystemMaxUse` cap |
| `enable_docker_prune` | `true` | install/enable the weekly docker-prune timer |
| `docker_prune_until` | `"168h"` | age filter for `docker system prune --filter until=…` |
| `enable_unattended_upgrades` | `true` | security-only auto-upgrades, no auto-reboot |
| `disk_alert_pct` | `85` | root-used % alarm threshold (`0` disables) |
| `disk_alert_webhook_url` | `""` | webhook for alarm POSTs (empty = off; journald marker always fires) |
| `sshd_max_startups` | `"40:30:100"` | sshd `MaxStartups` triple (09- drop-in); `"0"`/empty = don't manage sshd |
| `sshd_persource_penalties` | `"noauth:0"` | sshd `PerSourcePenalties` keyword overrides (09- drop-in); `""` = leave distro default |
| `sshd_max_sessions` | `20` | sshd `MaxSessions` |
| `sshd_keepalive_interval` | `60` | sshd `ClientAliveInterval` seconds |
| `sshd_keepalive_count` | `3` | sshd `ClientAliveCountMax` |
| `fail2ban_ignoreip` | `""` | extra CIDRs appended to the sshd jail's `ignoreip` (besides loopback + GitHub ranges) |
| `fail2ban_refresh` | `true` | weekly `fail2ban-ignoreip-refresh` timer (re-resolves GitHub ranges, reloads only on change) |
| `sysctl_forwarding` | `true` | IPv4/IPv6 forwarding drop-in + effective-value assert |

### Existing VMs (bootstrap)

Already-provisioned VMs get the same bounds in ~2 minutes with the idempotent
bootstrapper (dry-run by default; installs only, never deletes anything):

```bash
# On the target VM, from this checkout:
sudo bash scripts/bootstrap-hygiene.sh            # dry run — prints what would change
sudo bash scripts/bootstrap-hygiene.sh --apply    # apply (idempotent — re-run anytime)
bash scripts/bootstrap-hygiene.sh --check        # read-only drift report (no root)
```

Per-run overrides use `HYGIENE_*` env vars matching the module defaults, e.g.:

```bash
sudo HYGIENE_DISK_ALERT_PCT=90 bash scripts/bootstrap-hygiene.sh --apply
```

The engine also self-copies to `/opt/host-hygiene.sh`, so a re-run is just
`sudo bash /opt/host-hygiene.sh` (no checkout needed).

### Detecting drift (`--check`)

`--check` answers, read-only and without root: *"does this host still match
what this engine would write?"* It renders every managed artifact into a temp
dir and compares it byte-for-byte with the live file — nothing is mutated,
nothing is reloaded, and no `systemctl`/`sshd`/`apt`/`sysctl` is ever
invoked:

```bash
bash scripts/bootstrap-hygiene.sh --check      # or: bash /opt/host-hygiene.sh --check
```

One line per artifact (path included, so the report pastes straight into an
issue), plus a summary count. The fail2ban drop-in renders from the
resolved-list cache (`/var/lib/host-hygiene/fail2ban-cidrs.txt`) — check
mode never fetches GitHub ranges and never writes; an absent/unusable cache
therefore reports `CANNOT-EVALUATE` (exit 2) instead of silently passing or
guessing. Exit codes:

| Code | Meaning |
|---|---|
| `0` | clean — every managed artifact matches |
| `1` | drift — artifact missing or content differs (first differing line shown) |
| `2` | cannot evaluate — a live file is not readable or a render failed |

This is the drift input to the deploy gate: the `linux-desktop-seed`
`verify-vm-state` check (and the future L2 executor) calls `--check` and
refuses to proceed on non-zero, so a host that drifted from provisioning is
re-asserted with `--apply` instead of silently deploying on stale state.

### Layering

L1 ships **generic bounds only** — safe for any workload. Workload-specific
retention (capture/tool-output pruners, disk-warden, growth reports) is
deliberately out of scope here and lives at user scope in
[linux-desktop-seed](https://github.com/DarojaAI/linux-desktop-seed), where
per-workload retention policies belong.

---

## Performance & Limitations

| Metric | Value |
|---|---|
| Provision time | 1–3 minutes (Hetzner usually fast, can take longer under load) |
| First-boot git build | +2–5 min on the first boot of a fresh VM (only when the pin is absent; idempotent afterwards) |
| First-boot host hygiene | seconds — journald drop-in, three timers, apt fragments, fail2ban drop-in + weekly range fetch (unattended-upgrades package only when missing) |
| Server status check | Immediate via `hcloud_server.main.status` output |
| Idle cost |取决于 server_type — see pricing table above |

**Known limitations:**

- **First boot builds git from source** — every new VM this module creates
  compiles git 2.56.0 (via cloud-init `user_data`) to provision the pin. It is
  idempotent and skipped when `/opt/git-2.56.0/bin/git` is already a real
  binary, but a fresh image incurs a one-time build.
- **In-place OS upgrades (same instance, `ignore_changes = [image]`) do not
  re-run `user_data`.** The pin survives because `/opt` is untouched; to
  re-assert after drift, run `sudo bash /opt/git-pin.sh`.
- **Firewall is opt-in** — set `enable_firewall` (see [Firewall](#firewall)); without one, every listening port is public
- **No multi-region** — this module creates a single server in one location
- **No high availability** — single VM, single AZ
- **No automatic backups** — configure via Hetzner backup schedule manually
- **State not managed** — consumer must configure backend to avoid state loss

---

## Troubleshooting

### Server stays in `creating` state
Wait 1–2 minutes. Hetzner provisioning can take time for custom images or under high load.

### `Error: Invalid SSH key`
Ensure the SSH key name in `hetzner_ssh_key_name` exactly matches a key in your Hetzner project. SSH keys are project-scoped, not account-scoped.

### `Error: Image not found`
Use the exact image slug from Hetzner's available images. Check [docs.hetzner.cloud](https://docs.hetzner.cloud/servers#available-images) for the current list.

### `terraform apply` fails with 401
Your `hcloud_token` is invalid or expired. Generate a new one at [console.hetzner.cloud](https://console.hetzner.cloud/) → Access → API Tokens.

### How to import an existing server
If you have a server already running and want to manage it with Terraform:

```bash
terraform import hcloud_server.main <SERVER_ID>
```

Then run `terraform plan` to verify the imported state matches your configuration.

### SSH refused — banned by fail2ban, or dropped by MaxStartups?

Both a fail2ban ban and an sshd `MaxStartups` drop present identically to the
client (`ssh`/`ssh-copy-id` hangs or closes immediately), so check the
server's logs to tell them apart:

```bash
# fail2ban ban?                     → unban the IP and find who it belonged to
journalctl -u fail2ban | grep -iE 'ban' | tail -20

# OR sshd MaxStartups drop (this repo bounds it: 09-sshd-limits.conf)?
journalctl -u ssh | grep -iE 'maxstartups' | tail -20
```

If fail2ban banned the IP (e.g. a GitHub Actions runner IP that was banned
mid-deploy before the `10-lds-ignoreip.conf` exemption landed — issue #10),
unban it immediately; this module's `fail2ban_ignoreip`/`fail2ban_refresh`
knobs prevent recurrences:

```bash
sudo fail2ban-client set sshd unbanip <ip>       # e.g. 4.182.219.135
sudo fail2ban-client status sshd                   # verify the ban list
```

---

## Documentation

| Guide | Who It's For | What It Covers |
|---|---|---|
| [linux-desktop-seed](https://github.com/DarojaAI/linux-desktop-seed) | Everyone | Full desktop setup scripts (RDP, GNOME, VS Code, etc.) |
| [Hetzner Cloud Docs](https://docs.hetzner.cloud/) | Operators | Hetzner API reference, server options, networking |
| [Terraform Registry](https://registry.terraform.io/providers/hetznercloud/hcloud/latest) | Developers | Hetzner provider documentation |

---

## Contributing & License

### Module Structure

```
terraform-hcloud-linux-vm/
├── main.tf         ← hcloud_server resource (first-boot user_data template), Paperclip test firewall
├── firewall.tf     ← general firewall (opt-in: enable_firewall)
├── scripts/        ← provisioner scripts shipped to the VM
│   ├── first-boot.sh        ← user_data umbrella: embeds the two engines below
│   ├── git-pin.sh           ← builds/pins git 2.56.0 at /opt/git-2.56.0 (issue #2323)
│   ├── host-hygiene.sh      ← generic hygiene engine (journald, docker-prune, upgrades, disk-watch, sshd bounds, fail2ban sshd ignoreip, sysctl forwarding)
│   └── bootstrap-hygiene.sh ← idempotent bootstrap for already-provisioned VMs
├── etc/fail2ban/   ← static fallback data: github-actions-cidrs.txt (GitHub Actions runner ranges)
├── variables.tf    ← all configurable inputs (incl. host-hygiene knobs)
├── tests/          ← hermetic self-tests (*.bats for the provisioning scripts; firewall.tftest.hcl runs `terraform test` against a mocked provider)
├── outputs.tf      ← server connection info
├── versions.tf     ← terraform and provider version constraints
├── README.md       ← this file
└── LICENSE         ← MIT
```

### Contributing

When updating this module:

- Run `terraform fmt` and `terraform validate` before committing
- Update inputs/outputs tables in this README if variables change
- Test against a real Hetzner project (use a throwaway project for testing)
- State is consumer-managed — do not include `backend` blocks in this module
- Idempotency: `terraform apply` should be safe to run multiple times

---

## License

MIT — see [LICENSE](LICENSE) for the full text.