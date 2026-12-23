#!/usr/bin/env bash
#
# Tests for aconfmgr-reorganize (move path directives into topic files).

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REORG="$ROOT/aconfmgr-reorganize"

set_up() {
  FX="$(mktemp -d)"
  printf "IgnorePath '/opt/*'\n" > "$FX/05-ignores.sh"
}
tear_down() {
  rm -rf "$FX"
}

write_config() {
  printf '%s\n' "$1" > "$FX/99-unsorted.sh"
}
run_reorg() {
  "$REORG" -o "$FX/out" "$FX" >/dev/null 2>&1
}
residual() {
  cat "$FX/out/99-unsorted.sh" 2>/dev/null | grep -v '^#'
}

function test_reorg_moves__directive_to_20_web() {
  write_config 'CopyFile /etc//Caddyfile 644
SetFileProperty /etc//Caddyfile owner root'
  run_reorg
  assert_file_contains "$FX/out/20-web.sh" "CopyFile /etc//Caddyfile"
}

function test_reorg_keeps_packages_in_residual() {
  write_config 'AddPackage foo
RemovePackage bar'
  run_reorg
  local r; r="$(residual)"
  assert_contains "AddPackage foo" "$r"
  assert_contains "RemovePackage bar" "$r"
}

function test_reorg_leaves_no_path_directive_in_residual() {
  write_config 'CopyFile /etc/app/a.conf 644
AddPackage foo'
  run_reorg
  local r; r="$(residual)"
  assert_not_contains "CopyFile" "$r"
}

function test_reorg_copies_other_files_through() {
  write_config 'CopyFile /etc/app/a.conf 644'
  printf 'IgnorePath /data/*\n' > "$FX/05-ignores.sh"
  run_reorg
  assert_file_contains "$FX/out/05-ignores.sh" "IgnorePath /data/*"
}
