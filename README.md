# aconfmgr-tools

Tooling for [aconfmgr](https://github.com/CyberShadow/aconfmgr), with thanks
to CyberShadow and the aconfmgr contributors.

Three scripts:

1. `aconfmgr-prune` — removes dead path directives across the whole config.
   Trim only; it does not move or reorganise anything.
2. `aconfmgr-reorganize` — moves the path directives in `99-unsorted.sh`
   (hard-coded target) into topic files.
3. `aconfmgr-files-prune` — deletes `files/` entries that no `CopyFile` /
   `CopyFileTo` directive references. Operates in place on the config dir.

Stages 1 and 2 run in sequence; the final config to apply is the output of
stage 2. Stage 3 is independent and prunes the `files/` tree.

## Stage 1: aconfmgr-prune (trim)

Processes every `*.sh` file. A path directive
(`CopyFile`, `CopyFileTo`, `CreateLink`, `CreateDir`, `CreateFile`,
`RemoveFile`, `SetFileProperty`) is dead when:

- its path matches an `IgnorePath` pattern (aconfmgr never manages it), e.g.
  the whole `/opt/*` tree and `/usr/local/bin/*`;
- it is superseded by a later directive for the same path (last one wins);
- it is a `SetFileProperty` whose path is ignored, whose path ends in
  `RemoveFile` (props moot), or whose `(path,property)` pair is superseded.

It keeps `SetFileProperty` on paths with no create directive (aconfmgr may
apply them to package-owned files). It does not touch packages, ignores, or
code. It strips aconfmgr save-artifact comments (`# <date> - New/Extra/...`)
as noise. Surviving directives stay in their original file.

Output: the same file names, dead directives removed.

## Stage 2: aconfmgr-reorganize (move)

Target is `99-unsorted.sh` (hard-coded). Its path directives are bucketed into
topic files; its non-path-directive lines (packages, filters) stay in
`99-unsorted.sh`. All other `*.sh` files are copied through verbatim.

Run it after prune, so only surviving directives are moved.

### Topic files

| file | contents |
|---|---|
| `10-network.sh` | , , , , ,  |
| `20-web.sh` |  |
| `30-containers.sh` | ,  |
| `40-media.sh` | , , ,  |
| `50-llm.sh` | , , , , ,  |
| `60-printing.sh` |  |
| `70-security.sh` |  |
| `90-misc.sh` | everything else |

aconfmgr sources `*.sh` in alphabetical order. Each path now has exactly one
effective directive, so ordering across the topic files does not change
behaviour.

## Stage 3: aconfmgr-files-prune (delete unused files/)

Deletes every `files/` entry whose path is not field 1 of a `CopyFile` or
`CopyFileTo` directive. `CopyFile` delegates to `CopyFileTo`, so only the
source path (field 1) counts. It runs in place on the config dir and removes
directories it empties. A directive inside a conditional still counts as used,
so conditionally-referenced files are kept. Exits 2 if `files/` is missing or
the dir is bad, and 3 if no `CopyFile`/`CopyFileTo` is found (refuses to
delete). Use `--dry-run` to list without deleting.

```
./aconfmgr-files-prune --dry-run <config-dir>
./aconfmgr-files-prune          <config-dir>
```

## Result on the live config

- Stage 1:  path directives in,  removed,  survive.
- Stage 2:  path directives moved from `99-unsorted.sh` into topics.
- Verified equivalent: the effective state per path (last create/remove plus
  last property) is identical before and after, except for the ignored
  `/opt/*` and `*` trees. Zero path directives were added.

## Run

```
cd <repo>
./aconfmgr-prune      -o pruned      <config-dir>
./aconfmgr-reorganize -o reorganized pruned
```

Use `--dry-run` on prune to see counts without writing. The directory to apply
is `reorganized/`.

## Tests

bashunit covers all three scripts in `tests/`. Prune/reorganize: superseded
CopyFile/CreateLink, CopyFile and RemoveFile in both orders, superseded
SetFileProperty, props on removed/ignored/absent paths, ignored subtrees,
verbatim package/code preservation, topic bucketing, residual content, and
copy-through. Files-prune: referenced vs unreferenced deletion, `CopyFileTo`
source, escaped space in a path, dry-run, missing `files/` (exit 2), no
directives (exit 3), empty-dir cleanup, conditional reference, missing config
dir (exit 2), and the all-referenced no-op. All 25 tests pass.

```
./lib/bashunit test tests/
```

## Prior art

aconfmgr has no built-in directive pruning. Its `check` action only warns
about unused files in the `files/` directory, not dead directives in the
config scripts. Upstream (CyberShadow/aconfmgr) has no prune feature or
request. The semantics relied on here come from the bundled docs:
`RemoveFile PATH` removes an earlier-added file, and later rules win over
earlier ones.

## Apply on <host>

The config lives on a read-only ZFS dataset. Replace all files with the stage
2 output.

```
 zfs set readonly=off <zfs-dataset>
cd <config-dir>
cp ~/tmp/aconfmgr-rework/reorganized/*.sh .
 zfs set readonly=on <zfs-dataset>
aconfmgr check
```

`cp` overwrites `05`/`07`/`09`/`99-unsorted` and adds the topic files. Review
`aconfmgr check` and `aconfmgr diff` before trusting it.