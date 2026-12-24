# Copyright 2026 Anthropic PBC
# SPDX-License-Identifier: Apache-2.0

"""antt's caches, kept from one build to the next, as with `--//bazel:kept_caches=~/.cache/rattle/kept`.

A build proves a crate afresh after any edit. With this flag, a theorem of the main repository begins with the cache
of its last accepted run, so antt skips most of what hasn't changed. Its result then also trusts that folder and
antt's reuse of it. The flag is part of the action, so a build without it never takes that result.

A sandbox that mounts the disk read-only needs `--sandbox_writable_path` too, with the whole path of a folder that is
there. `processwrapper-sandbox` needs neither. antt replaces a module's file at each edit, but the files of a module
or a crate that is gone stay in the folder.
"""

load(":checked.bzl", "checked_mode")

_KeptInfo = provider(doc = "Where the caches are kept.", fields = ["folder"])

def _kept_caches_impl(ctx):
    folder = ctx.build_setting_value
    if folder and not folder.startswith(("/", "~/")):
        fail("%s has to be an absolute path or one from `~/`, and not `%s`" % (ctx.label, folder))
    return _KeptInfo(folder = folder)

kept_caches = rule(
    doc = "With an empty value, each step begins with an empty cache.",
    implementation = _kept_caches_impl,
    build_setting = config.string(flag = True),
)

KEPT_ATTRIBUTES = {
    "_kept_caches": attr.label(default = "//bazel:kept_caches"),
}

# A step with an axiom refuses its own file of a module that the logic has now.
DROP_AFTER_NEW_LOGIC = """cmp -s "$hashes" "$state/logic" || { rm -rf "$kept"; cat "$hashes" > "$state/logic"; }"""

# Takes STATE HASHES CACHE COMMAND.. Builds may share a folder, so each copies and replaces under the lock, but doesn't
# hold it while it proves. The last accepted run's cache stays. A build that is killed here leaves the old one or none.
_COMMAND = """set -eu
state=$1 hashes=$2 cache=$3
shift 3
# An action has no HOME, so bash takes the user's folder from the system.
[ "$state" = "${state#"~/"}" ] || state=~/${state#"~/"}
kept=$state/cache
mkdir -p "$state"
exec 9> "$state/lock"

flock 9
%s
[ ! -d "$kept" ] || cp -r --reflink=auto "$kept/." "$cache"
flock -u 9

"$@" 9>&-

flock 9
%s
rm -rf "$state/new"
mv "$cache" "$state/new"
mkdir "$cache"
rm -rf "$kept"
mv "$state/new" "$kept"
""" % (DROP_AFTER_NEW_LOGIC, DROP_AFTER_NEW_LOGIC)

def kept_folder(ctx, step):
    """The folder of the build's kept caches, or an empty string if the step begins afresh.

    Another repository's crates don't change between builds, and a kept cache saves the other steps nearly nothing.
    What a release records never rests on one.
    """
    return "" if ctx.label.repo_name or step != "theorem" or checked_mode(ctx) != "off" else ctx.attr._kept_caches[_KeptInfo].folder

def run_with_kept(ctx, folder, output, cache, hashes, rattle, arguments, **action):
    """Runs a step whose `cache` begins as its last accepted run left it."""
    state = "/".join([folder, ctx.label.package, output.basename])
    ctx.actions.run_shell(
        command = _COMMAND,
        arguments = [state, hashes.path, cache.path, rattle.path] + arguments,
        tools = [rattle],
        **action
    )
