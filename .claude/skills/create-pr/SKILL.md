---
name: create-pr
description: Open a pull request in this repo with the standard title and description format. Use whenever you are about to push a branch and open a PR, or the user asks to create, open or raise a PR.
---

# Create a PR

## 1. Check the branch

- Run `git status -sb`. Never open a PR from `main`; if on `main`, stop and ask.
- Every change is committed in atomic Conventional Commits (see `AGENTS.md` → Conventions). Nothing unrelated is staged or left uncommitted that belongs to this change.
- Rebase onto the latest `origin/main` if it has moved (`git fetch origin && git rebase origin/main`); branch protection requires PRs to be up to date.

## 2. Run the checks for what changed

- `api/`: `bin/rspec`, `bin/rubocop`, `bin/brakeman -q --no-pager`. If an endpoint changed, `RAILS_ENV=test bin/rails rswag:specs:swaggerize` and commit `openapi.yaml`.
- `web/`: `pnpm lint`, `pnpm typecheck`, `pnpm test`, `pnpm format:check`. If `openapi.yaml` changed, `pnpm gen:api` and commit `schema.d.ts`.
- `infra/`: `pnpm typecheck`, `pnpm format:check`.
- `.claude/hooks/`: `node --test ".claude/hooks/*.test.mjs"`.

Note the results (with test counts) and any failures or existing warnings for the Testing section. Don't open the PR with failing checks unless the user says to; say which failed.

## 3. Title

Conventional Commits, as the squash commit and release-please use it: `type(scope): summary`.

- Types: `feat`, `fix`, `perf`, `refactor`, `docs`, `test`, `ci`, `chore`. Scope `api`, `web` or `infra` when the change is in one of them; none when it spans several.
- Lowercase, imperative, no trailing period, under about 70 characters. Describe the outcome for the user, not the code (`fix(web): let users request another reset link after sending one`).

## 4. Description

Use exactly this structure. Required sections are always present and in this order; optional ones only when they apply, after Testing.

```markdown
## Summary

<1–3 sentences: why. The problem or bug found, or the build step and task (`Build step 4.6, task 14`), and links to related PRs (#63).>

## Changes

- <What changed, one bullet per change, as the reader sees it. Bold a lead word when there are many areas (**API:**, **Web:**).>
- <Spec docs, `openapi.yaml` / `schema.d.ts` regenerated, when they were.>

## Testing

- <New or changed tests, briefly.>
- <Each check run, with counts: `bin/rspec` (799), `pnpm test` (221). Name existing warnings that predate the PR.>
- <What wasn't tried: "Not tried in a browser." / "Not tried on staging yet.">

## Behaviour changes

- <Optional: what users or operators will notice differently after deploy.>

## Not included

- <Optional: what was deliberately left out, and why.>

## Follow-up

- <Optional: what comes next (staging checkpoint, next task).>

🤖 Generated with [Claude Code](https://claude.com/claude-code)
```

Style: plain, specific, short sentences. Code names in backticks. No filler ("This PR…"), no restating the title, no file-by-file list. End with the attribution line your agent is told to use (the one above for Claude Code), or none if it has none.

## 5. Open it

```bash
git push -u origin HEAD
gh pr create --base main --title "<title>" --body-file <file>
```

Write the body to a file in your scratch/temp directory and pass `--body-file`, so markdown and backticks survive the shell. Don't push to `main` or merge; `main` is protected and the hooks block it.

Reply with the PR URL. When the PR changes a spec decision, the spec update belongs in the same PR (`AGENTS.md`).
