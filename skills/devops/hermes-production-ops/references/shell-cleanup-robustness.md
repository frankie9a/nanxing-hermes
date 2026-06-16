# Shell Cleanup Robustness — Patterns for Idempotent, Cron-Safe Cleanup

## Core Principle: Exit Code ≠ Outcome

A script exiting `0` does not guarantee files were deleted. A script exiting `1` does not mean something broke — it may mean "nothing needed deleting". Always verify *impact*.

## Recommended Idiom

```bash
# SAFE: always exits 0 unless rm fails
find /path -name "*.log" -mtime +30 -print0 | xargs -0 -r rm -f

# SAFE: count before/after to verify impact
before=$(find /path -name "*.log" | wc -l)
find /path -name "*.log" -mtime +30 -print0 | xargs -0 -r rm -f
after=$(find /path -name "*.log" | wc -l)
echo "Deleted $((before - after)) files"
```

## Pitfalls to Avoid

1. **`find ... -delete` under `set -e`** — returns exit 1 when no files match, aborting the script on clean systems. Use `xargs -r rm -f` instead.
2. **Assuming `find ... | wc -l` is safe** — breaks on filenames with spaces. Use `-print0`.
3. **Relying solely on exit code** — ignores silent partial failures (permission denied on some files).
4. **`-mtime +N` means "older than N days"** — not "at least N days old". Off-by-one errors in policy enforcement.
5. **No concurrent execution safety** — use `flock` or PID files for temp-file cleanup.
6. **Logging only to stdout/stderr** — cron captures these, but robust scripts need timestamped, append-only log files.

## Verification Steps
- Run with `sh -x` to trace
- Before/after file counts
- `df -h` before/after on critical paths
- Log file contains timestamped entries and summary line
