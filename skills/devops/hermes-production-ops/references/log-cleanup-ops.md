# Log Cleanup Operations

> Absorbed from the now-archived `log-cleanup` skill (2026-06-09 consolidation pass).

## Core Capabilities

- Clean logs based on age retention policies
- Compress oversized log files automatically
- Clean session records and cron output
- Handle edge cases gracefully (no matching files, permission issues)
- Generate detailed cleanup reports

## Key Features

- Configurable retention periods for different log types
- Automatic compression of logs >50MB
- Comprehensive error handling with graceful fallbacks
- Detailed logging of all cleanup operations
- Disk usage monitoring and reporting

## Pitfalls

- Original scripts using `set -e` will fail when `find` commands return no matches (exit code 1)
- Always check if directories exist before attempting operations
- Use `|| true` or explicit existence checks instead of relying on `set -e`
- Test retention periods against actual file modification times

## Verification Steps

- Check that cleanup script runs without errors
- Verify log file counts decrease appropriately
- Confirm disk usage statistics are accurate
- Ensure cleanup report is generated and readable

## Scripts

See `scripts/cleanup-logs.sh` for the production-ready cleanup script with robust error handling.

## References from original skill

- `references/diagnosis-fix.md` — Detailed problem analysis and fix methodology
- `references/shell-cleanup-robustness.md` — Shell scripting patterns for idempotent, cron-safe cleanup
