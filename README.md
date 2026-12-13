# usage-rotate

Monthly token usage logs land in `~/.local/state/usage` as
`usage-YYYY-MM.log`. This rotates closed months into gzipped archives and
prunes the rest. Plain bash, nothing to install.

## What it does

- archives any `usage-YYYY-MM.log` older than the current UTC month
- writes `archive/usage-YYYY-MM.log.gz`, then deletes the open log
- keeps an existing archive for that month instead of clobbering it
- prunes archives older than `retention_months`
- config from `config/usage-rotate.toml`; `USAGE_*` env vars win

## Commands

```sh
./bin/usage-rotate rotate
./bin/usage-rotate list
./bin/usage-rotate prune
```

```
$ ./bin/usage-rotate rotate
archived 2 log(s)
$ ./bin/usage-rotate list
open      usage-2025-04.log
archive   usage-2025-03.log.gz
```

## Config

```toml
[rotate]
retention_months = 6
compress = "gzip"
```

Env overrides: `USAGE_LOG_DIR`, `USAGE_ARCHIVE_DIR`, `USAGE_RETENTION_MONTHS`,
`USAGE_COMPRESS`. Log dir defaults to `$HOME/.local/state/usage`.

## Caveats

- the month comes from the filename, not the file mtime
- the current month is never touched
- `compress` must accept `-c` and write to stdout (gzip, pigz)
- retention is whole months only, compared as YYYY-MM strings

## Tests

```sh
./tests/run-tests.sh
```
