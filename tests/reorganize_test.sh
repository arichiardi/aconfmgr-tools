#!/usr/bin/env bash
#
# Tests for aconfmgr-reorganize (move path directives into topic files via a
# bucket map file).

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REORG="$ROOT/aconfmgr-reorganize"

set_up() {
  FX="$(mktemp -d)"
  printf "IgnorePath '/opt/*'\n" > "$FX/05-ignores.sh"
  printf '20-web|Web|*web*|*http*\n90-misc|Misc|*\n' > "$FX/map"
}
tear_down() {
  rm -rf "$FX"
}

write_config() {
  printf '%s\n' "$1" > "$FX/99-unsorted.sh"
}
run_reorg() {
  "$REORG" -o "$FX/out" -m "$FX/map" "$FX" >/dev/null 2>&1
}
residual() {
  cat "$FX/out/99-unsorted.sh" 2>/dev/null | grep -v '^#'
}

function test_reorg_moves_mapped_directive_to_topic() {
  write_config 'CopyFile /etc/web/app.conf 644
SetFileProperty /etc/web/app.conf owner root'
  run_reorg
  assert_file_contains "$FX/out/20-web.sh" "CopyFile /etc/web/app.conf"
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
  write_config 'CopyFile /etc/other/a.conf 644
AddPackage foo'
  run_reorg
  local r; r="$(residual)"
  assert_not_contains "CopyFile" "$r"
}

function test_reorg_copies_other_files_through() {
  write_config 'CopyFile /etc/other/a.conf 644'
  printf 'IgnorePath /data/*\n' > "$FX/05-ignores.sh"
  run_reorg
  assert_file_contains "$FX/out/05-ignores.sh" "IgnorePath /data/*"
}

function test_reorg_default_map_missing_fails() {
  write_config 'CopyFile /etc/web/app.conf 644'
  "$REORG" -o "$FX/out" "$FX" >/dev/null 2>&1
  assert_exit_code "2"
}

function test_reorg_uses_default_map_in_config_dir() {
  printf '20-web|Web|*web*|*http*\n90-misc|Misc|*\n' > "$FX/reorganize.map"
  write_config 'CopyFile /etc/web/app.conf 644'
  "$REORG" -o "$FX/out" "$FX" >/dev/null 2>&1
  assert_file_contains "$FX/out/20-web.sh" "CopyFile /etc/web/app.conf"
}

function test_reorg_map_file_not_found() {
  write_config 'CopyFile /etc/web/app.conf 644'
  "$REORG" -o "$FX/out" -m "$FX/nope.map" "$FX" >/dev/null 2>&1
  assert_exit_code "2"
}

function test_reorg_custom_bucket_from_map() {
  printf 'games|Games|*games*\n' > "$FX/map2"
  write_config 'CopyFile /usr/local/games/x 644'
  "$REORG" -o "$FX/out" -m "$FX/map2" "$FX" >/dev/null 2>&1
  assert_file_contains "$FX/out/games.sh" "# Games"
  assert_file_contains "$FX/out/games.sh" "CopyFile /usr/local/games/x"
}

function test_reorg_catchall_receives_unmatched() {
  printf 'games|Games|*games*\n90-misc|Misc|*\n' > "$FX/map2"
  write_config 'CopyFile /etc/other/x 644'
  "$REORG" -o "$FX/out" -m "$FX/map2" "$FX" >/dev/null 2>&1
  assert_file_contains "$FX/out/90-misc.sh" "CopyFile /etc/other/x"
}

function test_reorg_unmatched_without_catchall_stays_in_residual() {
  printf 'games|Games|*games*\n' > "$FX/map2"
  write_config 'CopyFile /etc/other/x 644'
  "$REORG" -o "$FX/out" -m "$FX/map2" "$FX" >/dev/null 2>&1
  local r; r="$(residual)"
  assert_contains "CopyFile /etc/other/x" "$r"
}

function test_reorg_first_match_wins() {
  printf 'first|First|*app*\nsecond|Second|*app*\n' > "$FX/map2"
  write_config 'CopyFile /etc/app/x 644'
  "$REORG" -o "$FX/out" -m "$FX/map2" "$FX" >/dev/null 2>&1
  assert_file_contains "$FX/out/first.sh" "CopyFile /etc/app/x"
  assert_file_not_exists "$FX/out/second.sh"
}

function test_reorg_map_comments_and_blanks_ignored() {
  printf '# comment\n\ngames|Games|*games*\n' > "$FX/map2"
  write_config 'CopyFile /usr/local/games/x 644'
  "$REORG" -o "$FX/out" -m "$FX/map2" "$FX" >/dev/null 2>&1
  assert_file_contains "$FX/out/games.sh" "CopyFile /usr/local/games/x"
}