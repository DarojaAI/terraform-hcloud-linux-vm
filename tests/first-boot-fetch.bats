#!/usr/bin/env bats
# tests/first-boot-fetch.bats — first boot downloads its engines at the pinned
# ref and verifies their sha256 instead of embedding them (Hetzner caps
# user_data at 32768 bytes; the three files are ~225 KB).

setup() {
	MODULE="$BATS_TEST_DIRNAME/.."
	FB="$MODULE/scripts/first-boot.sh"
}

@test "nothing large is embedded in first-boot any more" {
	! grep -qE 'GIT_PIN_EMBEDDED_EOF|HYGIENE_EMBEDDED_EOF|F2B_FALLBACK_EMBEDDED_EOF' "$FB"
	! grep -qE '\$\{(git_pin_script|hygiene_script|fail2ban_cidrs_file)\}' "$FB"
}

@test "each engine is fetched at the pinned ref and checked against its sha256" {
	grep -q 'MODULE_RAW="https://raw.githubusercontent.com/DarojaAI/terraform-hcloud-linux-vm/${module_ref}"' "$FB"
	grep -q 'sha256sum -c --status' "$FB"
	grep -q '__fetch scripts/git-pin.sh "$GIT_PIN" "${git_pin_sha256}"' "$FB"
	grep -q '__fetch scripts/host-hygiene.sh "$HYGIENE_ENGINE" "${hygiene_sha256}"' "$FB"
	grep -q '__fetch etc/fail2ban/github-actions-cidrs.txt "$F2B_FALLBACK" "${fail2ban_cidrs_sha256}"' "$FB"
}

@test "main.tf passes the ref and the files' own sha256, and guards size and ref at plan" {
	grep -q 'git_pin_sha256 *= filesha256("${path.module}/scripts/git-pin.sh")' "$MODULE/main.tf"
	grep -q 'hygiene_sha256 *= filesha256("${path.module}/scripts/host-hygiene.sh")' "$MODULE/main.tf"
	grep -q 'fail2ban_cidrs_sha256 *= filesha256("${path.module}/etc/fail2ban/github-actions-cidrs.txt")' "$MODULE/main.tf"
	grep -q '<= 32768' "$MODULE/main.tf"
	grep -q 'var.module_ref != ""' "$MODULE/main.tf"
}

@test "__fetch aborts on a sha256 mismatch and leaves no partial file" {
	tmp="$(mktemp -d)"; bin="$tmp/bin"; mkdir -p "$bin"
	# curl stub: writes fixed content to the -o target
	cat > "$bin/curl" <<'SH'
#!/bin/bash
while [ $# -gt 0 ]; do [ "$1" = "-o" ] && { printf 'hello\n' > "$2"; shift; }; shift; done
SH
	chmod +x "$bin/curl"
	fn="$(sed -n '/^__log()/p; /^MODULE_RAW=/p; /^__fetch() {/,/^}/p' "$FB" | sed 's/${module_ref}/v9.9.9/g')"
	good="$(printf 'hello\n' | sha256sum | cut -d' ' -f1)"
	run env PATH="$bin:$PATH" bash -c "set -euo pipefail; ${fn}; __fetch x \"$tmp/out\" $good; cat \"$tmp/out\""
	[ "$status" -eq 0 ]; [ "$output" = "hello" ]
	run env PATH="$bin:$PATH" bash -c "set -euo pipefail; ${fn}; __fetch x \"$tmp/bad\" deadbeef"
	[ "$status" -ne 0 ]
	[[ "$output" == *"sha256 mismatch"* ]]
	[ ! -e "$tmp/bad" ] && [ ! -e "$tmp/bad.tmp" ]
	rm -rf "$tmp"
}
