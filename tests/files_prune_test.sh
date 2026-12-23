#!/usr/bin/env bash
#
# Tests for aconfmgr-files-prune (delete unused files/ entries).

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FILESPRUNE="$ROOT/aconfmgr-files-prune"

set_up() {
  FX="$(mktemp -d)"
  mkdir -p "$FX/files"
}
tear_down() {
  rm -rf "$FX"
}

function test_referenced_kept_unreferenced_deleted() {
  mkdir -p "$FX/files/etc/app"
  printf 'a\n' > "$FX/files/etc/app/a.conf"
  printf 'b\n' > "$FX/files/etc/app/b.conf"
  printf '%s\n' 'CopyFile /etc/app/a.conf 644' > "$FX/99-unsorted.sh"
  "$FILESPRUNE" "$FX" >/dev/null 2>&1
  assert_file_exists "$FX/files/etc/app/a.conf"
  assert_file_not_exists "$FX/files/etc/app/b.conf"
}

function test_copyfileto_source_kept() {
  mkdir -p "$FX/files/etc/app"
  printf 's\n' > "$FX/files/etc/app/src.conf"
  printf '%s\n' 'CopyFileTo /etc/app/src.conf /etc/app/dst.conf 644' > "$FX/99-unsorted.sh"
  "$FILESPRUNE" "$FX" >/dev/null 2>&1
  assert_file_exists "$FX/files/etc/app/src.conf"
}

function test_escaped_space_in_path_kept() {
  mkdir -p "$FX/files/etc/app"
  printf 'x\n' > "$FX/files/etc/app/Denon AVR.xml"
  printf '%s\n' 'CopyFile /etc/app/Denon\ AVR.xml 644' > "$FX/99-unsorted.sh"
  "$FILESPRUNE" "$FX" >/dev/null 2>&1
  assert_file_exists "$FX/files/etc/app/Denon AVR.xml"
}

function test_dry_run_lists_unused_deletes_nothing() {
  mkdir -p "$FX/files/etc/app"
  printf 'a\n' > "$FX/files/etc/app/a.conf"
  printf 'b\n' > "$FX/files/etc/app/b.conf"
  printf '%s\n' 'CopyFile /etc/app/a.conf 644' > "$FX/99-unsorted.sh"
  local out; out="$("$FILESPRUNE" --dry-run "$FX" 2>&1)"
  assert_file_exists "$FX/files/etc/app/b.conf"
  assert_contains "$FX/files/etc/app/b.conf" "$out"
}

function test_missing_files_dir_exits_2() {
  local d; d="$(mktemp -d)"
  printf '%s\n' 'CopyFile /etc/app/a.conf 644' > "$d/99-unsorted.sh"
  "$FILESPRUNE" "$d" >/dev/null 2>&1
  assert_exit_code "2"
  rm -rf "$d"
}

function test_no_directives_exits_3_keeps_files() {
  mkdir -p "$FX/files/etc/app"
  printf 'b\n' > "$FX/files/etc/app/b.conf"
  printf '%s\n' 'AddPackage foo' > "$FX/99-unsorted.sh"
  "$FILESPRUNE" "$FX" >/dev/null 2>&1
  assert_exit_code "3"
  assert_file_exists "$FX/files/etc/app/b.conf"
}

function test_emptied_dirs_removed_kept_dir_stays() {
  mkdir -p "$FX/files/gone" "$FX/files/etc/keepdir"
  printf 'x\n' > "$FX/files/gone/x.conf"
  printf 'y\n' > "$FX/files/etc/keepdir/y.conf"
  printf '%s\n' 'CopyFile /etc/keepdir/y.conf 644' > "$FX/99-unsorted.sh"
  "$FILESPRUNE" "$FX" >/dev/null 2>&1
  assert_directory_not_exists "$FX/files/gone"
  assert_file_exists "$FX/files/etc/keepdir/y.conf"
}

function test_indented_copyfile_in_conditional_kept() {
  mkdir -p "$FX/files/etc/app"
  printf 'x\n' > "$FX/files/etc/app/cond.conf"
  printf '%s\n' 'if some_cond; then' '  CopyFile /etc/app/cond.conf 644' 'fi' > "$FX/99-unsorted.sh"
  "$FILESPRUNE" "$FX" >/dev/null 2>&1
  assert_file_exists "$FX/files/etc/app/cond.conf"
}

function test_missing_config_dir_exits_2() {
  "$FILESPRUNE" "$FX/does-not-exist" >/dev/null 2>&1
  assert_exit_code "2"
}

function test_all_referenced_nothing_to_delete() {
  mkdir -p "$FX/files/etc/app"
  printf 'a\n' > "$FX/files/etc/app/a.conf"
  printf '%s\n' 'CopyFile /etc/app/a.conf 644' > "$FX/99-unsorted.sh"
  local out; out="$("$FILESPRUNE" "$FX" 2>&1)"
  assert_file_exists "$FX/files/etc/app/a.conf"
  assert_contains "nothing to delete" "$out"
}
