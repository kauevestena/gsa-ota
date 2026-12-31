# HIST-01 scratch directory publication proof (Linux)

This test-only experiment is not a replacement for the existing lifecycle
journal. It never opens a campaign, Scout, or custody store. Its two revisions
and four scratch slots are engineering bounds; both receipts are synthetic.
Use only a fresh, marked, trusted directory on one local Linux filesystem.

The proof checks the previous exact receipt, takes an exclusive scratch
directory, writes and verifies a bounded canonical receipt, then renames the
**nonempty directory**, not a file inside a precreated canonical revision.
Canonical directories are never created empty, emptied, removed, or repurposed
by cooperating writers. A loser verifies and reads the winning revision instead
of publishing elsewhere. Malformed, blocked or unsupported roots fail closed;
abandoned scratch directories remain non-authoritative and are not reclaimed.
A full scratch pool blocks further writes without hiding the verified prefix.

The checked-in headless witness exercises real rename/reopen, competing stale
intent, ignored staged bytes, invalid destinations and exhausted scratch slots.
Separate local Linux measurements on official Godot 4.7.2 aligned two actual
writer processes at the `rename(2)` syscall. Each competing pair had one winner
and one `ENOTEMPTY`; both intents were separately demonstrated as the winner.
A kill before the syscall preserved the old prefix and left ignored staging
bytes; a kill after the successful call reopened one exact committed receipt.
Neither timed interposition nor forced process kills are prerequisites for CI.

The [Godot 4.7.2 Unix wrapper](https://github.com/godotengine/godot/blob/4.7.2-stable/drivers/unix/dir_access_unix.cpp#L379-L406)
can fall back to copying on `EXDEV`; this experiment needs both paths under
one unchanged trusted local parent. On Linux an existing empty destination can
also be replaced, so the nonempty-canonical invariant is essential. The pinned
[Windows wrapper](https://github.com/godotengine/godot/blob/4.7.2-stable/drivers/windows/dir_access_windows.cpp#L288-L326)
was reviewed as source only, not verified at runtime, and the proof rejects
non-Linux platforms. This is not hostile-writer, mount-change, fsync, or
power-loss protection. No existing journal, renderer, in-game recovery, or
user-data path is wired to this experiment.
