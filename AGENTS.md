## Agent skills

### Issue tracker

Issues and specs are tracked in GitHub Issues (`yet-an-other/ya-twf`) via `gh`. See `docs/agents/issue-tracker.md`.

### Triage labels

Default five-role vocabulary (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`). See `docs/agents/triage-labels.md`.

### Domain docs

Single-context layout (`GLOSSARY.md` and `docs/adr/` at the repo root). See `docs/agents/domain.md`.

## Versioning

On commit, bump `APP_VERSION_BASE` (`<major>.<minor>`) in `.github/workflows/release.yml` within the same commit when the change qualifies:

- **Major (`(M+1).0`)**: finishes a spec implementation (completing a parent `spec-defined` issue, e.g. `#13`). Reset minor to `0`.
- **Minor (`M.(N+1)`)**: lands a significant change (new feature, Tile, subsystem, or user-visible behavior change).

Leave `APP_VERSION_BASE` unchanged for small fixes, docs, tests, or chores. CI appends `GITHUB_RUN_NUMBER` as the patch and stamps `manifest.xml` and `resources/strings/strings.xml`; keep their committed dev placeholders intact.

Every push to `main` publishes a dev build tagged `vM.N.P-dev`. The manually run `production.yml` rebuilds that commit as `vM.N.P`, so it needs no bump of its own. See "Dev and production builds" in `docs/architecture.md`.
