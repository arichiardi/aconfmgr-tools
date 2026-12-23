#!/usr/bin/env bash
#
# Tests for aconfmgr-prune (trim dead path directives).

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PRUNE="$ROOT/aconfmgr-prune"

set_up() {
  FX="$(mktemp -d)"
  printf "IgnorePath '/opt/*'\n" > "$FX/05-ignores.sh"
}
tear_down() {
  rm -rf "$FX"
}

# write_config BODY -> sets 99-unsorted.sh to BODY
write_config() {
  printf '%s\n' "$1" > "$FX/99-unsorted.sh"
}
# run_prune -> prints surviving directives (comments stripped)
run_prune() {
  "$PRUNE" -o "$FX/out" "$FX" >/dev/null 2>&1
  cat "$FX/out/99-unsorted.sh" "$FX/out/05-ignores.sh" 2>/dev/null | grep -v '^#'
}

function test_create_directives_not_superseded_removed() {
  write_config 'CopyFile /etc/app/a.conf 644
CopyFile /etc/app/a.conf 600'
  local out; out="$(run_prune)"
  local n; n="$(grep -cF 'CopyFile /etc/app/a.conf' <<< "$out")"
  assert_equals "2" "$n"
}

function test_copyfile_before_removefile_keeps_both() {
  write_config 'CopyFile /etc/app/a.conf 644
RemoveFile /etc/app/a.conf'
  local out; out="$(run_prune)"
  assert_contains "CopyFile /etc/app/a.conf" "$out"
  assert_contains "RemoveFile /etc/app/a.conf" "$out"
}

function test_removefile_before_create_is_orphaned_and_dropped() {
  write_config 'RemoveFile /etc/app/a.conf
CopyFile /etc/app/a.conf 644'
  local out; out="$(run_prune)"
  assert_not_contains "RemoveFile /etc/app/a.conf" "$out"
  assert_contains "CopyFile /etc/app/a.conf" "$out"
}

function test_setfileproperty_superseded_keeps_last() {
  write_config 'CopyFile /etc/app/a.conf 644
SetFileProperty /etc/app/a.conf owner root
SetFileProperty /etc/app/a.conf owner www
SetFileProperty /etc/app/a.conf mode 600'
  local out; out="$(run_prune)"
  local n; n="$(grep -cF 'owner' <<< "$out")"
  assert_equals "1" "$n"
  assert_contains "owner www" "$out"
  assert_contains "mode 600" "$out"
}

function test_props_on_removefile_path_dropped() {
  write_config 'CopyFile /etc/app/a.conf 644
RemoveFile /etc/app/a.conf
SetFileProperty /etc/app/a.conf owner root'
  local out; out="$(run_prune)"
  assert_not_contains "SetFileProperty /etc/app/a.conf" "$out"
}

function test_ignored_create_and_prop_dropped() {
  write_config 'CopyFile /opt/tool 755
SetFileProperty /opt/tool mode 755'
  local out; out="$(run_prune)"
  assert_not_contains "/opt/tool" "$out"
}

function test_prop_on_absent_path_kept() {
  write_config 'SetFileProperty /usr/bin/ls mode 755'
  local out; out="$(run_prune)"
  assert_contains "SetFileProperty /usr/bin/ls" "$out"
}

function test_package_lines_kept_verbatim() {
  write_config 'AddPackage foo
AddPackage foo
RemovePackage foo'
  local out; out="$(run_prune)"
  local n; n="$(grep -cF 'Package foo' <<< "$out")"
  assert_equals "3" "$n"
}

function test_code_block_preserved() {
  write_config 'function myfilter() { sed -r s/x/y; }
AddFileContentFilter /etc/app/a.conf myfilter
CopyFile /etc/app/a.conf 644'
  local out; out="$(run_prune)"
  assert_contains "function myfilter" "$out"
  assert_contains "AddFileContentFilter" "$out"
}

function test_createlink_before_removefile_keeps_both() {
  write_config 'CreateLink /etc/link /etc/target
RemoveFile /etc/link'
  local out; out="$(run_prune)"
  assert_contains "CreateLink /etc/link" "$out"
  assert_contains "RemoveFile /etc/link" "$out"
}

function test_ignored_child_orphans_parent_removefile() {
  write_config 'CopyFile /opt/app/file 644
RemoveFile /opt/app'
  local out; out="$(run_prune)"
  assert_not_contains "CopyFile /opt/app/file" "$out"
  assert_not_contains "RemoveFile /opt/app" "$out"
}
