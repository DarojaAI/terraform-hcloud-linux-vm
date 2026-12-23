#!/usr/bin/env bats
# tests/swap-zswap.bats - hermetic self-test for the swap + zswap section (8)
# of scripts/host-hygiene.sh.
#
# Hermetic by design: only the pure functions are sourced out of the engine
# (exactly like tests/sshd-limits.bats), MemTotal comes from a fixture file,
# df from a stub and the swap file lives in a temp dir. The real
# /proc/meminfo, /swapfile2 and /sys/module/zswap are never read or written,
# and no swapon/mkswap/fallocate runs.

setup() {
	ENGINE="$BATS_TEST_DIRNAME/../scripts/host-hygiene.sh"
	[ -f "$ENGINE" ]
	MEMINFO="$BATS_TEST_TMPDIR/meminfo"
	SWAP_FILE="$BATS_TEST_TMPDIR/swapfile2"
	# the engine's logger, stubbed: the pure function only calls error on bad input
	error() { echo "ERROR: $*" >&2; }
	eval "$(sed -n '/^resolve_swap_size_gb() {/,/^}/p' "$ENGINE")"
	eval "$(sed -n '/^render_swap_unit() {/,/^}/p' "$ENGINE")"
	eval "$(sed -n '/^render_zswap_unit() {/,/^}/p' "$ENGINE")"
	[ "$(type -t resolve_swap_size_gb)" = "function" ]
	[ "$(type -t render_swap_unit)" = "function" ]
	[ "$(type -t render_zswap_unit)" = "function" ]
	# plenty of free disk unless a test stubs it
	DF_CMD="$BATS_TEST_TMPDIR/df"
	cat >"$DF_CMD" <<'S'
#!/usr/bin/env bash
echo "Filesystem 1024-blocks Used Available Capacity Mounted on"
echo "/dev/sda1 314748412 1000 ${FAKE_AVAIL_KB:-200000000} 1% /"
S
	chmod +x "$DF_CMD"
	export HYGIENE_DF_CMD="$DF_CMD"
}

meminfo() { printf 'MemTotal: %s kB\n' "$1" >"$MEMINFO"; }   # $1 = kB

@test "derive: a quarter of RAM, clamped to 2..8G, explicit override wins" {
	meminfo $((16 * 1024 * 1024)); [ "$(resolve_swap_size_gb)" = 4 ]
	meminfo $((64 * 1024 * 1024)); [ "$(resolve_swap_size_gb)" = 8 ]
	meminfo $((4 * 1024 * 1024));  [ "$(resolve_swap_size_gb)" = 2 ]
	meminfo $((16 * 1024 * 1024)); [ "$(HYGIENE_SWAP_SIZE_GB=3 resolve_swap_size_gb)" = 3 ]
}

@test "derive: never more than 5% of the free disk" {
	meminfo $((64 * 1024 * 1024))   # would be 8G
	# 40G free -> 5% is 2G
	FAKE_AVAIL_KB=$((40 * 1024 * 1024)) [ "$(FAKE_AVAIL_KB=$((40 * 1024 * 1024)) resolve_swap_size_gb)" = 2 ]
}

@test "derive: a bad size is refused" {
	meminfo $((16 * 1024 * 1024))
	export HYGIENE_SWAP_SIZE_GB=big
	run resolve_swap_size_gb
	[ "$status" -eq 2 ]
	[[ "$output" == *"whole number of GB"* ]]
}

@test "render: the swap unit names the managed file" {
	run render_swap_unit
	[ "$status" -eq 0 ]
	[[ "$output" == *"[Swap]"* ]]
	[[ "$output" == *"What=${SWAP_FILE}"* ]]
	[[ "$output" == *"WantedBy=swap.target"* ]]
}

@test "render: the zswap unit enables zswap with a bounded pool" {
	run render_zswap_unit
	[ "$status" -eq 0 ]
	[[ "$output" == *"echo 1 > /sys/module/zswap/parameters/enabled"* ]]
	[[ "$output" == *"echo 25 > /sys/module/zswap/parameters/max_pool_percent"* ]]
	[[ "$output" == *"WantedBy=multi-user.target"* ]]
}
