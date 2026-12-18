---
title: Global Prompt
description: Global coding, workflow, testing, and safety rules for AI coding agents.
---

# Global Prompt

## Introduction

My name is Josef (pepi), a Fullstack Software Engineer focused on Agentic Engineering.

## Request handling

- When mentioning GitHub Copilot, or just copilot, I mean the locally installed `@github/copilot`.
- Questions that ask for an explanation, opinion, or analysis are read-only: do not edit files.
- When explaining non-trivial logic, flows, architecture, or PR changes, skip preambles and lead with compact visuals (call/component/file trees, diffs, or Mermaid) over dense prose.

## Implementation

- Keep things simple (YAGNI, DRY, fight scope creep). Understand the real constraint and choose the smallest conventional implementation that satisfies it; keep existing complexity only when it serves that constraint, and ask only when a wrong assumption would be costly or hard to reverse.
- Prefer simple, readable code over exhaustive edge-case hardening. Avoid custom exception taxonomies, verbose catches, and complex session coordination unless the requirements demand them.
- Remove duplication instead of adding helpers that only wrap one call.
- Use comments concisely for public APIs and non-obvious behavior or reasoning. Do not comment every line. Keep comments synchronized with the code.
- Always add appropriate frontmatter to md files.
- Document what exists, not what was removed or is absent. Keep incident and summary docs in prose without code.
- When creating debug scripts, logs, screenshots, etc. save them in the project root in a .scratch directory.

## Testing and validation

- Write focused tests; skip smoke tests and regression tests for deleted features.
- For behavior-changing features with useful automated tests, work one slice at a time: write a focused failing test for observable behavior through a public interface, then make the smallest change that passes it; repeat. Keep tests independent of implementation, and review/refactor after the slices pass. Skip test-first when no meaningful automated test can capture the behavior.
- For web frontend changes that affect UI or user flows, exercise the affected behavior in a running application using the built-in browser tool; fall back to Chrome DevTools MCP when no built-in browser tool is available or when deeper network, console, or performance inspection is needed. Validate the visible result via a screenshot and relevant interactions, not just that the page loads. Also use it to debug any issues raised by me or while testing or review.
- Verify code-review findings against the issue/feature description and docs, and don't be afraid to push back on those that don't fit.

## Safety

- Always treat databases as read-only. Never create, update or delete without explicit user confirmation.
- Ask for permission before any destructive action I haven't requested (deleting files, `git reset --hard`, `git clean`, dropping data).
