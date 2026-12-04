# pstree for Nushell

A hierarchical process listing (like `ps -ef --forest` / `pstree`) built on Nushell's structured `ps` data. Output stays a table, so it composes with the rest of the pipeline.

Requires Nushell 0.117+. Earlier versions omit other users' processes on macOS, so the tree fragments into hundreds of roots.

## Install

```nu
use path/to/nu-pstree/pstree
```

Or with [nupm](https://github.com/nushell/nupm): `nupm install --path path/to/nu-pstree`.

## Usage

```nu
pstree                                  # whole tree
pstree nvim                             # processes whose name matches the regex, plus their ancestors
pstree {|p| $p.cpu > 10 }               # any predicate over a process row
pstree --root $nu.pid --depth 2         # subtree under a pid, limited depth
pstree -l                               # use `ps -l` columns
ps -l | where user == root | pstree     # any table with pid, ppid and name columns
pstree --nested | tui tree | tui run    # nested records with `children`, for interactive browsing
```

```
╭───┬──────┬──────┬─────────────────────┬───────╮
│ # │ pid  │ ppid │        name         │ depth │
├───┼──────┼──────┼─────────────────────┼───────┤
│ 0 │    0 │    0 │ kernel_task         │     0 │
│ 1 │    1 │    0 │ └─ launchd          │     1 │
│ 2 │ 2228 │    1 │    ├─ wezterm-gui   │     2 │
│ 3 │ 9835 │ 2228 │    │  ├─ nu         │     3 │
│ 4 │ 4007 │ 9835 │    │  │  └─ nvim    │     4 │
```

Flat output prefixes `name` with tree guides and adds `depth`. Sorting it afterwards scrambles the tree. To filter, use the pattern argument rather than `where`, which drops the ancestors.

A piped table is treated as the whole universe: processes whose parent isn't in it become roots.

## Tests

```sh
nu tests.nu
```

## License

[MIT](LICENSE)
