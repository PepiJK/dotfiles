---
name: pepi-babysit-pr
description: Monitor a GitHub or Azure DevOps pull request through CI checks, policies, and review comments until ready or action is needed. Use when the user asks to monitor, watch, or babysit a PR.
---

# Babysit PR

Monitor a GitHub (`gh`) or Azure DevOps (`az` with `azure-devops` extension) pull request through CI checks/policies and review feedback, fixing real issues until the PR is ready.

## Waiting

Never write your own polling or `sleep` loop. Use one watcher per PR via `scripts/pr-wait.py` from this skill's directory. It auto-detects GitHub vs. Azure DevOps from the PR URL or `git remote get-url origin`:

- **Linux:** `python3 <skill-dir>/scripts/pr-wait.py <pr-or-url> [--repo owner/name | --org https://dev.azure.com/<org>] [--until ready|green|any-change]`
- **Windows:** `python <skill-dir>\scripts\pr-wait.py <pr-or-url> [--repo owner/name | --org https://dev.azure.com/<org>] [--until ready|green|any-change]`

Exit codes:
- `0` — the `--until` condition is met (`ready`, `green`, or `any-change`), or the PR merged/completed.
- `1` — action needed (failed required check/policy, merge conflict, unresolved review threads, negative reviewer vote, `BEHIND` base branch, closed/abandoned PR, or host unreachable).
- `2` — bad arguments, unknown PR, or another watcher is already running for this PR.

In GitHub Copilot CLI / VS Code Agent Mode, you can run `pr-wait.py` with `powershell` `mode: "async"` (attached, not detached) or a long `initial_wait` and read its output when notified. Never post "still waiting" updates when a wake requires no action.

### Provider-specific fallbacks

- **GitHub:** If watching fails on rate limits, check `gh api rate_limit --jq .resources.graphql` and fall back to REST endpoints (`gh api repos/<owner>/<repo>/pulls/<n>` and `.../commits/<sha>/check-runs`) when GraphQL quota is low.
- **Azure DevOps:** Inspect PR details with `az repos pr show --id <id> --only-show-errors -o json`, policies with `az repos pr policy list --id <id> --only-show-errors -o json`, and review threads with `az devops invoke --area git --resource pullRequestThreads --route-parameters project=<project> repositoryId=<repo-id> pullRequestId=<id> --api-version 7.1`. Human-gated policies (e.g. *Minimum number of reviewers*) do not block `ready` — report them as `waiting on human approval` once CI policies are green and threads are resolved.

## Reviews and CI

- Act only on checks, policies, and comments newer than the latest push. Verify every bot or human finding against the code before changing anything, and separate real breaks from CI flakes.
- Dismiss false positives or low-value asks with a direct, concise technical reply (lead with the conclusion, cite the relevant file/line/check, no filler) and resolve the thread (`fixed`/`wontFix` on Azure DevOps) only after the reply is posted. Do not add model or bot attribution headers.
- Keep the PR small: prove each fix, keep a permanent test only if it clears the repo's testing bar, and prefer deleting or narrowing code. If review fixes start growing the PR meaningfully, stop immediately and check with the user.
- Before pushing a behavioral change to a previously approved diff (including CI fixes, review feedback, rebases and conflict resolutions), prove it and get targeted follow-up approval via `pepi-review-loop`. Skip this for history-only rebases and non-behavioral edits.

## Base branch and merge

- Run `git fetch` and check the base branch before calling the PR ready. Rebase if `BEHIND`, `DIRTY`/`conflicts`, or if new base commits touch this PR's files.
- If another PR makes this one obsolete, stop watching, report it, and ask before closing/abandoning unless closure was authorized.
- Merge/complete only if explicitly requested; otherwise stop watching and report that the PR is ready.
