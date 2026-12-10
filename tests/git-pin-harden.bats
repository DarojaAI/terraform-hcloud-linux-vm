#!/usr/bin/env bats
# Issue #30: git-pin.sh must assert the pinned git tree is root-owned and not
# group/world-writable, on both the fast path and after a build.

@test "harden_prefix is defined and called on the already-provisioned path" {
  run awk '/is_elf "\$GIT_PREFIX\/bin\/git"/{f=1} f&&/harden_prefix/{print "ok";exit}' scripts/git-pin.sh
  [ "$output" = "ok" ]
}

@test "harden_prefix runs at the end of the script" {
  [ "$(tail -n1 scripts/git-pin.sh)" = "harden_prefix" ]
}

@test "harden_prefix chowns, strips go-w, and fails on leftovers" {
  grep -q 'chown -R root:root "\$GIT_PREFIX"' scripts/git-pin.sh
  grep -q 'chmod -R go-w "\$GIT_PREFIX"' scripts/git-pin.sh
  grep -q 'perm /022' scripts/git-pin.sh
}
