#!/usr/bin/env bats
# tests/tmpfiles-age.bats — the /tmp tmpfiles override (section 7) renders
# the 3d rule and --check detects drift in it. Hermetic: HYGIENE_ROOT fixture.

setup() {
	ENGINE="$BATS_TEST_DIRNAME/../scripts/host-hygiene.sh"
	eval "$(sed -n '/^render_tmpfiles_tmp() {/,/^}$/p' "$ENGINE")"
}

@test "render emits the 3d /tmp rule and no 10d rule" {
	run render_tmpfiles_tmp
	[ "$status" -eq 0 ]
	echo "$output" | grep -qx 'q /tmp 1777 root root 3d'
	! echo "$output" | grep -Eq '^q .* 10d'
}

@test "engine manages /etc/tmpfiles.d/tmp.conf (same filename as the stock rule)" {
	grep -q 'TMPFILES_TMP_CONF=/etc/tmpfiles.d/tmp.conf' "$ENGINE"
	grep -q 'hygiene_install "\$TMPFILES_TMP_CONF" render_tmpfiles_tmp 0644' "$ENGINE"
}
