# Hierarchical process listing built on Nushell's structured `ps` data.

# Show processes as a tree, using the `pid`/`ppid` links from `ps`.
#
# Reads `ps` (or `ps -l` with --long) unless a table with `pid`, `ppid` and
# `name` columns is piped in. With a pattern, shows matching processes plus
# their ancestors, so you can see what launched them.
#
# The flat output prefixes `name` with tree guides and adds a `depth` column.
# Re-sorting it scrambles the tree; filter with the pattern instead of `where`
# to keep ancestors.
@example "Whole process tree" { pstree }
@example "nvim processes and what launched them" { pstree nvim }
@example "Subtree under this shell, two levels deep" { pstree --root $nu.pid --depth 2 }
@example "Match on any column" { pstree -l {|p| ($p.cwd | default "") starts-with ~/repos } }
@example "Browse interactively" { pstree --nested | tui tree | tui run }
export def main [
    pattern?: any       # Regex matched against `name`, or a closure taking a process row and returning bool
    --root (-r): int    # Show only the subtree rooted at this pid
    --depth (-d): int   # Maximum depth below the root(s) to show
    --long (-l)         # Read `ps -l` instead of `ps`
    --nested (-n)       # Return nested records with a `children` column instead of a flat table
]: [nothing -> table, table -> table] {
    let input = $in
    let procs = if $input != null { $input } else if $long { ps -l } else { ps }

    let by_pid = $procs | group-by {|p| $p.pid | into string }
    # Self-parented processes (macOS kernel_task: pid 0, ppid 0) are roots, not their own children.
    let kids = $procs | where {|p| $p.pid != $p.ppid } | sort-by pid | group-by {|p| $p.ppid | into string }

    let keep = match-set $procs $by_pid $pattern
    let visible = {|p| $keep == null or ($keep | get -o ($p.pid | into string)) != null }

    let roots = if $root != null {
        let r = $procs | where pid == $root
        if ($r | is-empty) { error make { msg: $"no process with pid ($root)" } }
        $r
    } else {
        $procs
        | where {|p| $p.ppid == $p.pid or ($by_pid | get -o ($p.ppid | into string)) == null }
        | sort-by pid
    }
    | where $visible

    if ($roots | is-empty) { return [] }

    # Iterative depth-first walk: tree depth is unbounded, Nushell's recursion is not.
    # Each stack frame carries the guide string inherited from its ancestors.
    let initial = $roots | reverse | each {|r| { row: $r, level: 0, guide: "", last: true } }
    let nodes = generate {|stack|
        let top = $stack | last
        let children = if $depth != null and $top.level >= $depth { [] } else {
            $kids | get -o ($top.row.pid | into string) | default [] | where $visible
        }
        let branch = if $top.level == 0 { "" } else if $top.last { "└─ " } else { "├─ " }
        let child_guide = if $top.level == 0 { "" } else if $top.last { $top.guide + "   " } else { $top.guide + "│  " }
        let last_index = ($children | length) - 1
        let pushed = $children | enumerate | reverse | each {|c|
            { row: $c.item, level: ($top.level + 1), guide: $child_guide, last: ($c.index == $last_index) }
        }
        let next = $stack | drop | append $pushed
        let out = { row: $top.row, level: $top.level, tree: ($top.guide + $branch), kids: $children.pid }
        if ($next | is-empty) { { out: $out } } else { { out: $out, next: $next } }
    } $initial

    if $nested {
        nest $nodes $roots.pid
    } else {
        $nodes | each {|n| $n.row | update name { $n.tree + $in } | insert depth $n.level }
    }
}

# Pid keys of processes matching `pattern` plus all their ancestors, or null when unfiltered.
def match-set [procs: table, by_pid: record, pattern: any]: nothing -> any {
    let matcher = match ($pattern | describe) {
        "nothing" => { return null }
        "string" => {|p| $p.name =~ $pattern }
        "closure" => $pattern
        $t => { error make { msg: $"pattern must be a string or closure, got ($t)" } }
    }

    mut keep = {}
    for p in ($procs | where {|p| do $matcher $p }) {
        mut cur = $p
        loop {
            let k = $cur.pid | into string
            if ($keep | get -o $k) != null { break }
            $keep = $keep | insert $k true
            if $cur.ppid == $cur.pid { break }
            let parent = $by_pid | get -o ($cur.ppid | into string)
            if $parent == null { break }
            $cur = $parent | first
        }
    }
    $keep
}

# Assemble nested records from the pre-order walk. In reverse pre-order every
# node's descendants come before it, so children are always built first.
def nest [nodes: list, root_pids: list]: nothing -> list {
    mut built = {}
    for n in ($nodes | reverse) {
        let done = $built
        let kid_keys = $n.kids | each { into string }
        let node = $n.row | insert children ($kid_keys | each {|k| $done | get $k })
        $built = $done | reject -o ...$kid_keys | insert ($n.row.pid | into string) $node
    }
    let done = $built
    $root_pids | each {|k| $done | get ($k | into string) }
}
