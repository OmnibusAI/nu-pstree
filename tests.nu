# Run with: nu tests.nu
use std/assert
use pstree

# kernel_task-style self-parented root, a branching subtree, and an orphan.
const procs = [
    [pid ppid name];
    [0 0 k] [1 0 init] [2 1 a] [3 1 b] [4 2 c] [5 2 d] [6 4 e] [9 99 orphan]
]

def "test flat order and guides" [] {
    let t = $procs | pstree
    assert equal $t.pid [0 1 2 4 6 5 3 9]
    assert equal $t.depth [0 1 2 3 4 3 2 0]
    assert equal $t.name [
        "k" "└─ init" "   ├─ a" "   │  ├─ c" "   │  │  └─ e" "   │  └─ d" "   └─ b" "orphan"
    ]
}

def "test pattern keeps ancestors" [] {
    assert equal ($procs | pstree "^c$").pid [0 1 2 4]
    assert equal ($procs | pstree {|p| $p.pid in [3 9] }).pid [0 1 3 9]
}

def "test no match is empty" [] {
    assert equal ($procs | pstree nope) []
}

def "test root and depth" [] {
    let t = $procs | pstree --root 2 --depth 1
    assert equal $t.pid [2 4 5]
    assert equal $t.name ["a" "├─ c" "└─ d"]
}

def "test root with pattern outside subtree" [] {
    assert equal ($procs | pstree --root 2 "^b$") []
}

def "test unknown root errors" [] {
    assert error { $procs | pstree --root 42 }
}

def "test nested" [] {
    let t = $procs | pstree --nested
    assert equal $t.pid [0 9]
    let init = $t.0.children.0
    assert equal $init.pid 1
    assert equal $init.children.pid [2 3]
    assert equal $init.children.0.children.pid [4 5]
    assert equal $init.children.0.children.0.children.0.pid 6
    assert equal ($t.1.children) []
}

def "test nested respects pattern and depth" [] {
    let t = $procs | pstree --nested --depth 1 "^a$"
    assert equal $t.0.children.0.pid 1
    assert equal $t.0.children.0.children []
}

def "test live ps has a single tree root on macOS" [] {
    if $nu.os-info.name != "macos" { return }
    let roots = pstree | where depth == 0
    assert equal $roots.pid [0]
}

def main [] {
    let tests = [
        { name: "flat order and guides", run: {|| test flat order and guides } }
        { name: "pattern keeps ancestors", run: {|| test pattern keeps ancestors } }
        { name: "no match is empty", run: {|| test no match is empty } }
        { name: "root and depth", run: {|| test root and depth } }
        { name: "root with pattern outside subtree", run: {|| test root with pattern outside subtree } }
        { name: "unknown root errors", run: {|| test unknown root errors } }
        { name: "nested", run: {|| test nested } }
        { name: "nested respects pattern and depth", run: {|| test nested respects pattern and depth } }
        { name: "live ps has a single tree root on macOS", run: {|| test live ps has a single tree root on macOS } }
    ]
    let failures = $tests | each {|t|
        try { do $t.run; print $"ok   ($t.name)"; null } catch {|e| print $"FAIL ($t.name)\n($e.msg)"; $t.name }
    } | compact
    if ($failures | is-not-empty) { exit 1 }
}
