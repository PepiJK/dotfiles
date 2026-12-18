---
name: pepi-review-loop
description: Use when the user says "review loop" or asks for an iterative second-model code review loop before or after opening a PR.
---

# Review Loop

Have a second model review your code in a loop before (or after) opening a PR.

Make the smallest possible changes to satisfy the reviewer. Push back on scope creep. If the PR size starts to grow meaningfully from review changes, stop immediately and check with the user.

## Reviewer

- **GitHub Copilot CLI / VS Code Agent Mode:** Delegate a read-only review task to the `code-review` subagent (uses your configured reviewer model, e.g. GPT Sol, without overriding the model unless the user explicitly names one).
- **Google Antigravity:** If a separate read-only review subagent or second model is available, delegate to it with the same brief. Otherwise run a distinct adversarial review pass against the base diff using the same brief and severity rules.
- One reviewer at a time; it must not edit files, commit, push, comment on PRs, or start subagents.

## Budget

- Up to 3 rounds (up to 5 for security, auth, permissions, data loss, or concurrency, or if the user asks).
- Stop early if a round only has nits, or if your edits are only docs, comments, formatting, or deleting redundant tests.

## 1. Scope

Check `git status --short` and keep unrelated changes out of scope (stop and ask if they overlap). Find the base commit (`git merge-base HEAD origin/<base-branch>` after `git fetch origin`, or `HEAD` for uncommitted work only). Run the relevant checks before sending for review.

## 2. Review brief

Send this brief in round 1:

```text
Review only. Do not edit, commit, push, comment on PRs, or start subagents.
Repo: <abs path>
Base: <sha> (diff with `git diff <base> [-- <paths>]`, plus untracked files in `git status --short`)
Intent: <1-2 sentences>
Out of scope: <scope>
Checks: <results; note missing or pre-failing>

Read surrounding code. Find real bugs, broken callers, or mismatches with intent.
Skip style unless it hides a bug. Favor the smallest change.
Flag unneeded code, guards, or low-value tests (say whether to delete, trim, or fold).
Do not ask for tests on rare edge cases, UI polish, or nits. Only ask for a test if you name the realistic regression and why existing checks miss it.

Severity: blocker (intent is broken), should (real bug callers will hit), nit (everything else).
For every blocker or should, show a realistic trigger and reachable code path, expected vs. actual behavior, and the concrete consequence. Omit speculative issues. APPROVE with no findings is a valid outcome.
Reply format:
VERDICT: APPROVE or CHANGES
S1 [blocker|should|nit] <file>:<line> <issue>. Fix: <suggestion>
```

## 3. Handle findings

Verify each finding and its severity yourself. Rare edge cases, unrelated paths, or bare "add a test" asks are nits no matter how they are labeled.

- **Agree:** Make the smallest fix (prefer deleting or narrowing code over adding helpers, caches, or options) and prove it works. Keep a permanent test only if it clears the repo's testing bar.
- **Disagree:** Reply with concrete evidence (`file:line`, test, or output).
- **Nit or out of scope:** Decline in one line and note it as a follow-up.

Re-run checks and `git diff --shortstat <base>`. If the PR grew meaningfully from review changes, stop immediately and check with the user before doing more.

## 4. Follow-up rounds

Run another round only if a `blocker` or `should` is still open, or if behavior changed after the last review. For post-approval fixes, review only the changes since approval and their interactions. After a rebase, compare the old and new PR patches (e.g. `git range-diff <old-base>..<old-head> <new-base>..<new-head>`) and check affected behavior against the new base. Skip unrelated upstream changes.

Send a fresh review task (or follow up the existing review subagent) with the original brief, what you fixed or disputed (with evidence), and the diff since the last round. Ask the reviewer to check only open findings and changed code, and mark each old ID as `resolved` or `still open: <reason>`.

## 5. Finish

- **Approved:** No open `blocker` or `should` items on the current diff.
- **Stuck or out of rounds:** Summarize both sides in 2-3 lines each and let the user decide. Hitting the round limit is not approval.

Do not push during the loop. Push after approval only if asked (or as part of `pepi-full-implement`). Do not add model or review-loop attribution lines to PR descriptions.

Summarize: rounds, reviewer used, diff size before/after, what changed, declined findings, and whether you pushed.
