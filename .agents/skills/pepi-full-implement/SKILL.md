---
name: pepi-full-implement
description: Trigger when the user says "full implement". Completes the task end-to-end until the PR is ready for the user to merge on GitHub or Azure DevOps, without ever merging it.
---

# Full Implement

Complete the task end-to-end until the PR is ready for the user to merge. Never merge it.

Supports both **GitHub** (`gh`) and **Azure DevOps** (`az` with `azure-devops` extension). Detect the host from `git remote get-url origin` (`github.com` vs. `dev.azure.com` / `visualstudio.com`).

## Permissions and guardrails

- You may commit, push, rebase, and `--force-with-lease` on this task's branch.
- You may run direct proof and tests without asking first (browser, device, app, dev server, repo checks), overriding ask-first test rules.
- **Never merge/complete**, enable auto-merge/auto-complete, enter a merge queue, bypass policies, push to the default branch, or delegate merging.
- Disable existing auto-merge / auto-complete and remove the PR from any merge queue before starting and before each push:
	- **GitHub:** `gh pr merge --disable-auto` (if enabled).
	- **Azure DevOps:** `az repos pr update --id <id> --auto-complete false` (if `autoCompleteSetBy` is set).

## Steps

Before coding in GitHub Copilot, use `rubber-duck` only for consequential architectural decisions that would be costly to reverse. Give it the proposed approach and constraints, ask it to challenge assumptions and suggest simpler alternatives, then evaluate its feedback before implementing. Skip this for routine changes.

1. **Finish the change:** Create a branch if on the default branch (follow repo branch conventions if documented). Make the smallest change that solves the goal.
2. **Prove it:** Verify every change directly (repro before/after, repo checks, or running the app for UI/runtime work). Delete temporary repro tests unless they clear the repo's testing bar.
3. **Review loop:** Run `pepi-review-loop` against the base branch and resolve any real findings before opening or pushing the PR. If a subsequent rebase, conflict resolution, CI fix or review response changes behavior, prove the change and get targeted follow-up approval before pushing.
4. **Open the PR:** Rebase onto the latest default branch and open a real PR (not a draft). Follow the repository's PR template if one exists (`.github/pull_request_template.md`, `.github/PULL_REQUEST_TEMPLATE/`, `.azuredevops/pull_request_template.md`, `docs/pull_request_template.md`, or a documented workflow template); otherwise write a short problem/fix summary and a Verification note (`Tests kept: none` is fine). Attach screenshots when they help and you have a way to upload them. Do not add model or harness attribution blurbs.
	- **GitHub:** `gh pr create --title ... --body ...`
	- **Azure DevOps:** `az repos pr create --title ... --description ... --source-branch <branch> --target-branch <base> --auto-complete false` (link work items with `--work-items <id>` when applicable).
5. **Babysit to ready:** Once the PR is filed, use `pepi-babysit-pr` to monitor CI checks/policies and review comments. Prove any fixes before pushing.
6. **Stop at the gate:** Confirm on live GitHub or Azure DevOps that the PR is open/active, up to date with the base branch, mergeable (no conflicts), not draft/`WIP:`, auto-merge/auto-complete is off, required CI checks/build policies are green, and review threads/negative votes/human change requests are resolved. Stop watching and hand off.

## WIP on pushback

If the PR is open and the user pushes back in any way (disagrees, asks for changes, or questions the diff), mark it WIP immediately before investigating or editing:

1. Convert to draft and prefix the title with `WIP:`:
	- **GitHub:** `gh pr ready --undo` and `gh pr edit --title "WIP: <title>"`.
	- **Azure DevOps:** `az repos pr update --id <id> --draft true --auto-complete false --title "WIP: <title>"`.
2. Confirm auto-merge/auto-complete is off and not in a merge queue. (If already merged/completed or closed/abandoned, stop and report immediately.)
3. Keep draft + `WIP:` while iterating or if handing back unresolved. Once resolved and pushed, remove `WIP:` and publish the PR (`gh pr ready` on GitHub; `az repos pr update --id <id> --draft false --title "<title>"` on Azure DevOps) so CI and reviewers run before stopping at the gate.

## Handoff and blockers

Report: PR link, head SHA, readiness state (ready / waiting on human approval / blocked), proof, review outcome, risks, and explicit confirmation that the PR is open, unmerged, and whether it is draft/WIP.

If blocked (cannot prove, ambiguous goal, obsolete PR, or out-of-scope action), stop watching and ask the user (using `ask_user` in GitHub Copilot / VS Code Agent Mode, or a direct question in Antigravity) with the PR link, blocker, and options (recommendation first).
