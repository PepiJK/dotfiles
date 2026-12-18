#!/usr/bin/env python3
"""pr-wait.py: watch one GitHub or Azure DevOps pull request and print one line per real event.

  python pr-wait.py <pr> [--repo owner/name] [--org ORG_URL] [--provider auto|github|azdo]
                         [--until ready|green|any-change] [--interval 20] [--wait-for-bot NAME]

<pr> is a PR number or PR URL (GitHub or Azure DevOps). Without --repo/--org,
the provider and target are inferred from the URL or the current git checkout.
Stdout carries only events, one line each. Progress and non-fatal errors go to stderr.

--until
  green       required checks/build policies passed on the current head (every CI check when
              the base branch requires none)
  ready       green, any active gating review bots finished on the current head,
              no review thread is unresolved, no negative reviewer votes, and branch is not
              BEHIND/DIRTY (default)
  any-change  stop after the first poll that prints an event

Exit codes
  0  the --until condition is met, or the PR merged/completed
  1  action needed: a required check/policy failed, branch conflicts with base, PR closed/abandoned,
     `ready` is blocked by unresolved threads, negative votes, or a BEHIND branch, or host stayed unreachable
  2  bad arguments, unknown PR, or another pr-wait already watches this PR
"""

from __future__ import annotations

import argparse
import hashlib
import html
import json
import os
import re
import shutil
import subprocess
import sys
import time
from collections.abc import Sequence
from pathlib import Path
from typing import Any, NoReturn
from urllib.parse import unquote

if os.name == "nt":
    import msvcrt
else:
    import fcntl

REVIEW_BOTS = ("copilot",)
# CI bots report through checks. Their PR comments are status reports.
STATUS_BOTS = ("github-actions",)
STATE_DIR = Path(os.environ.get("XDG_STATE_HOME") or (Path.home() / ".local" / "state")) / "pr-wait"
# A state file older than this describes an old session. Start a fresh baseline
# instead of replaying hours of comments as new events.
STALE_STATE_SECONDS = 6 * 3600
MAX_FAILED_POLLS = 10
TRANSIENT = re.compile(
    r"HTTP (5\d\d|429)|rate limit|timed? ?out|connection (reset|refused)|EOF|"
    r"temporar|could not resolve host|TLS handshake|Something went wrong",
    re.IGNORECASE,
)
FAILED = ("fail", "cancel")
# gh pr checks buckets, worst first. Duplicate names collapse to the worst bucket.
RANK = {"fail": 4, "cancel": 3, "pending": 2, "pass": 1, "skipping": 0}

QUERY = """
query($owner: String!, $name: String!, $number: Int!) {
  viewer { login }
  repository(owner: $owner, name: $name) {
    pullRequest(number: $number) {
      url state headRefOid baseRefName mergeStateStatus
      author { login }
      baseRef { target { oid } }
      comments(last: 100) { nodes { id url body author { login __typename } } }
      reviews(last: 100) {
        nodes { id url state body commit { oid } author { login __typename } }
      }
      reviewThreads(last: 100) {
        nodes {
          isResolved path line
          comments(first: 100) { nodes { id url body author { login __typename } } }
        }
      }
    }
  }
}
"""

Json = dict[str, Any]


class CliError(Exception):
    def __init__(self, message: str, transient: bool) -> None:
        super().__init__(message)
        self.transient = transient


GhError = CliError


def log(message: str) -> None:
    print(f"pr-wait: {message}", file=sys.stderr, flush=True)


def fail(message: str, code: int = 2) -> NoReturn:
    # Fatal messages go to stdout so the caller sees why the watcher stopped.
    print(f"pr-wait: {message}", flush=True)
    sys.exit(code)


def run_cli(tool: str, args: list[str], allow: tuple[int, ...] = (0,)) -> subprocess.CompletedProcess[str]:
    """Run gh or az. Resolves .cmd/.exe shims on Windows and retries transient failures."""
    exe = shutil.which(tool)
    if not exe:
        raise CliError(f"'{tool}' not found in PATH", False)
    delay = 2
    for attempt in range(5):
        proc = subprocess.run(
            [exe, *args],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        transient = proc.returncode != 0 and bool(TRANSIENT.search(proc.stderr))
        if not transient and proc.returncode in allow:
            return proc
        lines = [line for line in proc.stderr.strip().splitlines() if line.strip()]
        message = lines[-1] if lines else f"{tool} exited {proc.returncode}"
        if not transient or attempt == 4:
            raise CliError(message, transient)
        log(f"{tool} {' '.join(args[:2])}: {message}; retry in {delay}s")
        time.sleep(delay)
        delay *= 2
    raise AssertionError("unreachable")


def gh(args: list[str], allow: tuple[int, ...] = (0,)) -> subprocess.CompletedProcess[str]:
    return run_cli("gh", args, allow=allow)


def az(args: list[str], org: str | None = None) -> Any:
    cmd = [*args, "--only-show-errors", "-o", "json"]
    if org:
        cmd.extend(["--org", org])
    proc = run_cli("az", cmd)
    text = proc.stdout.strip()
    if not text:
        return None
    try:
        return json.loads(text)
    except ValueError as error:
        raise CliError(f"invalid JSON from az {' '.join(args[:3])}: {error}", False) from error


def gh_lines(args: list[str]) -> list[str]:
    return [line for line in gh(args).stdout.splitlines() if line]


def bot_name(text: str | None) -> str | None:
    """Which review bot a login or check name belongs to, if any."""
    lowered = (text or "").lower()
    return next((bot for bot in REVIEW_BOTS if bot in lowered), None)


def who(node: Json) -> tuple[str, bool]:
    author = node.get("author") or {}
    return author.get("login") or "ghost", author.get("__typename") == "Bot"


def plain(body: str) -> str:
    body = re.sub(r"<!--.*?-->", " ", body or "", flags=re.DOTALL)
    return html.unescape(re.sub(r"<[^>]+>", " ", body))


def snippet(body: str, limit: int = 100) -> str:
    text = re.sub(r"\s+", " ", plain(body)).strip()
    return text if len(text) <= limit else text[: limit - 3] + "..."


def verdict(body: str) -> str:
    """The verdict line of a review bot summary, if it has one."""
    for line in plain(body).splitlines():
        if re.search(r"verdict|confidence score", line, re.IGNORECASE):
            return snippet(line.replace("*", ""), 80)
    return ""


def digest(body: str) -> str:
    return hashlib.sha1(re.sub(r"\s+", " ", plain(body)).encode()).hexdigest()[:12]


def git_origin_url() -> str:
    try:
        proc = subprocess.run(
            ["git", "remote", "get-url", "origin"],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        return proc.stdout.strip() if proc.returncode == 0 else ""
    except OSError:
        return ""


def parse_azdo_remote(url: str) -> tuple[str | None, str | None, str | None]:
    """Extract (org_url, project, repo) from an Azure DevOps HTTPS or SSH remote URL."""
    patterns = (
        r"https?://(?:[^@\s]+@)?dev\.azure\.com/([^/\s]+)/([^/\s]+)/_git/([^/\s?#.]+)",
        r"https?://(?:[^@\s]+@)?([^/.\s]+\.visualstudio\.com)/(?:DefaultCollection/)?([^/\s]+)/_git/([^/\s?#.]+)",
        r"(?:ssh://)?git@ssh\.dev\.azure\.com:v3/([^/\s]+)/([^/\s]+)/([^/\s?#.]+)",
        r"(?:ssh://)?[^@\s]+@vs-ssh\.visualstudio\.com:v3/([^/\s]+)/([^/\s]+)/([^/\s?#.]+)",
    )
    for index, pattern in enumerate(patterns):
        match = re.match(pattern, url.strip(), re.IGNORECASE)
        if match:
            org_part, project, repo = (unquote(g) for g in match.groups())
            org_url = f"https://{org_part}" if index == 1 else f"https://dev.azure.com/{org_part}"
            return org_url, project, repo
    return None, None, None


def parse_target(
    raw: str | None,
    repo: str | None,
    org: str | None,
    provider: str,
) -> tuple[str, str, int]:
    """Return (provider, target_id_or_org, pr_number).

    For github: target is 'owner/name'.
    For azdo: target is the org URL (or '' to let az auto-detect).
    """
    if raw is None or not raw.strip():
        fail("missing PR number. Usage: pr-wait.py <pr> [--repo owner/name] [--org ORG_URL]")
    text = raw.strip()
    gh_url = re.fullmatch(r"https?://github\.com/([^/\s]+/[^/\s]+)/pull/(\d+)(?:[/?#]\S*)?", text)
    az_dev_url = re.fullmatch(
        r"https?://dev\.azure\.com/([^/\s]+)/([^/\s]+)/_git/([^/\s]+)/pullrequest/(\d+)(?:[/?#]\S*)?",
        text,
        re.IGNORECASE,
    )
    az_vs_url = re.fullmatch(
        r"https?://([^/.\s]+\.visualstudio\.com)/(?:DefaultCollection/)?([^/\s]+)/_git/([^/\s]+)/pullrequest/(\d+)(?:[/?#]\S*)?",
        text,
        re.IGNORECASE,
    )
    number = re.fullmatch(r"#?(\d+)", text)

    detected_provider = provider
    if gh_url:
        detected_provider = "github"
        repo = repo or gh_url.group(1)
        pr = int(gh_url.group(2))
    elif az_dev_url:
        detected_provider = "azdo"
        org = org or f"https://dev.azure.com/{unquote(az_dev_url.group(1))}"
        pr = int(az_dev_url.group(4))
    elif az_vs_url:
        detected_provider = "azdo"
        org = org or f"https://{unquote(az_vs_url.group(1))}"
        pr = int(az_vs_url.group(4))
    elif number:
        pr = int(number.group(1))
    else:
        fail(f"'{raw}' is not a PR number or GitHub/Azure DevOps PR URL")

    if pr <= 0:
        fail(f"'{raw}' is not a valid PR number")

    if detected_provider == "auto":
        if org:
            detected_provider = "azdo"
        elif repo:
            detected_provider = "github"
        else:
            origin = git_origin_url()
            remote_org, _, _ = parse_azdo_remote(origin)
            if remote_org:
                detected_provider = "azdo"
                org = remote_org
            else:
                detected_provider = "github"

    if detected_provider == "azdo":
        if not org:
            remote_org, _, _ = parse_azdo_remote(git_origin_url())
            org = remote_org or ""
        try:
            az(["repos", "pr", "show", "--id", str(pr)], org=org or None)
        except CliError as error:
            if not error.transient:
                fail(f"cannot read Azure DevOps PR #{pr}: {error}")
        return "azdo", org, pr

    if not repo:
        try:
            repo = gh(["repo", "view", "--json", "nameWithOwner", "--jq", ".nameWithOwner"]).stdout.strip()
        except CliError as error:
            fail(f"no --repo given and the current directory has no GitHub repo ({error})")
    if not re.fullmatch(r"[\w.-]+/[\w.-]+", repo):
        fail(f"'{repo}' is not owner/name")
    try:
        gh(["pr", "view", str(pr), "-R", repo, "--json", "number"])
    except CliError as error:
        if not error.transient:
            fail(f"cannot read {repo}#{pr}: {error}")
    return "github", repo, pr


def state_key(provider: str, target: str, pr: int) -> str:
    safe = re.sub(r"[^A-Za-z0-9._-]+", "__", target).strip("_") or "default"
    return f"{provider}__{safe}__{pr}"


def lock(key: str, label: str) -> Any:
    """Hold a per-PR lock for the life of the process. The OS drops it on exit."""
    STATE_DIR.mkdir(parents=True, exist_ok=True)
    lock_path = STATE_DIR / f"{key}.lock"
    handle = open(lock_path, "a+", encoding="utf-8")
    try:
        if os.name == "nt":
            handle.seek(0)
            if not handle.read(1):
                handle.write(" ")
                handle.flush()
            handle.seek(0)
            msvcrt.locking(handle.fileno(), msvcrt.LK_NBLCK, 1)
        else:
            fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        try:
            handle.seek(1 if os.name == "nt" else 0)
            pid = handle.read().strip() or "unknown"
        except OSError:
            pid = "unknown"
        stop_cmd = f"Stop-Process -Id {pid}" if os.name == "nt" else f"kill {pid}"
        fail(
            f"pid {pid} already watches {label}, so this watcher exits to avoid "
            f"duplicate events. If no events reach you from it, run `{stop_cmd}` and start again."
        )
    handle.seek(0)
    handle.truncate()
    prefix = " " if os.name == "nt" else ""
    handle.write(f"{prefix}{os.getpid()}")
    handle.flush()
    return handle


def required_checks(repo: str, base: str) -> set[str]:
    """Required check names for the base branch, from rulesets and classic branch protection."""
    sources = (
        (
            f"repos/{repo}/rules/branches/{base}",
            '.[] | select(.type == "required_status_checks") | .parameters.required_status_checks[].context',
        ),
        (
            f"repos/{repo}/branches/{base}/protection/required_status_checks",
            ".contexts[]?, .checks[]?.context",
        ),
    )
    names: set[str] = set()
    for path, jq in sources:
        try:
            names.update(gh_lines(["api", path, "--jq", jq]))
        except GhError as error:
            if "HTTP 404" not in str(error):
                log(f"could not read required checks from {path}: {error}")
    return names


class BaseWatcher:
    def __init__(self, key: str, label: str, pr: int, until: str, interval: int) -> None:
        self.label, self.pr, self.until, self.interval = label, pr, until, interval
        self.path = STATE_DIR / f"{key}.json"
        state = self.load()
        # First run for this PR: record what exists and report nothing.
        self.baseline = state is None
        self.state: Json = state or {"reported": [], "summaries": {}, "base_oid": None, "merge_state": None}
        self.reported: set[str] = set(self.state["reported"])
        self.printed: set[str] = set()
        self.events = 0
        self.prev_snapshot: list[tuple[str, str]] | None = None

    def load(self) -> Json | None:
        try:
            if time.time() - self.path.stat().st_mtime > STALE_STATE_SECONDS:
                return None
            return json.loads(self.path.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            return None

    def save(self) -> None:
        self.path.parent.mkdir(parents=True, exist_ok=True)
        self.state["reported"] = sorted(self.reported)
        tmp = self.path.with_suffix(".tmp")
        tmp.write_text(json.dumps(self.state), encoding="utf-8")
        tmp.replace(self.path)

    def say(self, line: str) -> None:
        if line not in self.printed:
            self.printed.add(line)
            print(f"#{self.pr} {line}", flush=True)

    def emit(self, key: str, line: str) -> None:
        """Print an event once per PR, across restarts."""
        if key in self.reported:
            return
        self.reported.add(key)
        if not self.baseline:
            self.events += 1
            self.say(line)

    def finish(self, code: int, lines: Sequence[str] = ()) -> NoReturn:
        for line in lines:
            self.say(line)
        self.save()
        sys.exit(code)

    def poll(self) -> None:
        raise NotImplementedError

    def run(self) -> NoReturn:
        failures = 0
        while True:
            try:
                self.poll()
                failures = 0
            except CliError as error:
                if not error.transient:
                    self.finish(1, [f"pr-wait stopped: {error}"])
                failures += 1
                log(f"poll failed ({failures}/{MAX_FAILED_POLLS}): {error}")
                if failures >= MAX_FAILED_POLLS:
                    self.finish(1, [f"pr-wait stopped: host unreachable for {failures} polls: {error}"])
            else:
                self.save()
                if self.baseline:
                    log(f"baseline recorded for {self.label}; reporting only new events")
                self.baseline = False
            time.sleep(self.interval)


class Watcher(BaseWatcher):
    def __init__(self, repo: str, pr: int, until: str, interval: int, wait_for_bots: Sequence[str] = ()) -> None:
        super().__init__(state_key("github", repo, pr), f"{repo}#{pr}", pr, until, interval)
        self.repo = repo
        self.wait_for_bots = {b.lower() for b in wait_for_bots}
        self.owner, self.name = repo.split("/")
        self.required: set[str] | None = None
        self.pr_files: dict[str, set[str]] = {}

    def fetch_pr(self) -> Json:
        proc = gh([
            "api", "graphql", "-f", f"query={QUERY}",
            "-f", f"owner={self.owner}", "-f", f"name={self.name}", "-F", f"number={self.pr}",
        ])
        data = json.loads(proc.stdout)["data"]
        pr = data["repository"]["pullRequest"]
        pr["viewer"] = data["viewer"]["login"]
        return pr

    def fetch_checks(self) -> dict[str, Json]:
        # gh pr checks exits 8 while checks are pending and 1 when one failed.
        proc = gh(["pr", "checks", str(self.pr), "-R", self.repo, "--json", "name,bucket,link,description"], allow=(0, 1, 8))
        if not proc.stdout.strip():
            if "no checks reported" in proc.stderr:
                return {}
            raise GhError(proc.stderr.strip() or f"gh pr checks exited {proc.returncode}", False)
        checks: dict[str, Json] = {}
        for row in json.loads(proc.stdout):
            current = checks.get(row["name"])
            if current is None or RANK.get(row["bucket"], 2) > RANK.get(current["bucket"], 2):
                checks[row["name"]] = row
        return checks

    def base_overlap(self, head: str, old: str, new: str) -> list[str]:
        """Files this PR touches that the new base commits also touch."""
        try:
            if head not in self.pr_files:
                self.pr_files[head] = set(gh_lines(["pr", "diff", str(self.pr), "-R", self.repo, "--name-only"]))
            moved = gh_lines(["api", f"repos/{self.repo}/compare/{old}...{new}", "--jq", ".files[].filename"])
        except GhError as error:
            log(f"could not compare base commits: {error}")
            return []
        return sorted(self.pr_files[head].intersection(moved))

    def behind(self, base: str, base_oid: str | None, head: str) -> str:
        """How far the head is behind its base, for the green and ready lines."""
        if not base_oid:
            return ""
        try:
            count = gh(["api", f"repos/{self.repo}/compare/{base_oid}...{head}", "--jq", ".behind_by"]).stdout.strip()
        except GhError:
            return ""
        return f"; {count} commit{'' if count == '1' else 's'} behind {base}"

    def poll(self) -> None:
        pr = self.fetch_pr()
        if pr["state"] == "MERGED":
            self.finish(0, [f"merged: {pr['url']}"])
        if pr["state"] == "CLOSED":
            self.finish(1, [f"closed without merging: {pr['url']}"])

        base = pr["baseRefName"]
        if self.required is None:
            self.required = required_checks(self.repo, base)
            gate_desc = ", ".join(sorted(self.required)) or "none set, so every CI check gates"
            log(f"watching {self.repo}#{self.pr} until {self.until}; required checks: {gate_desc}")
        checks = self.fetch_checks()
        head = pr["headRefOid"]
        short = head[:7]
        author = who(pr)[0]
        mine = {author, pr["viewer"]}
        comments = pr["comments"]["nodes"]
        reviews = pr["reviews"]["nodes"]
        threads = pr["reviewThreads"]["nodes"]
        self.events = 0

        # Required checks. With no required checks configured, every CI check
        # gates except the review bots' own checks.
        gate = self.required or {name for name in checks if not bot_name(name)}
        label = "required check" if self.required else "check"

        def bucket(name: str) -> str:
            return checks[name]["bucket"] if name in checks else "pending"

        fail_lines: list[str] = []
        for name in sorted(gate):
            if bucket(name) in FAILED:
                link = checks[name]["link"]
                fail_lines.append(f"{label} failed: {name} {link}")
                self.emit(f"fail:{head}:{name}:{link}", fail_lines[-1])
        watched = checks
        # Two identical polls in a row guard against calling a half-registered set of checks finished.
        snapshot = sorted((name, c["bucket"]) for name, c in watched.items())
        stable = snapshot == self.prev_snapshot
        self.prev_snapshot = snapshot
        gate_done = all(bucket(n) != "pending" for n in gate) if gate else stable
        all_done = gate_done and all(c["bucket"] != "pending" for c in watched.values())
        green = gate_done and stable and not fail_lines

        # People and bots talking. Edits are never events.
        for comment in comments:
            login, is_bot = who(comment)
            if login in mine or bot_name(login) or (is_bot and any(b in login for b in STATUS_BOTS)):
                continue
            self.emit(f"c:{comment['id']}", f"comment from {login}: {snippet(comment['body'])} {comment['url']}")
        changes_requested: dict[str, str] = {}
        for review in reviews:
            login, is_bot = who(review)
            if login != author:
                if review["state"] == "CHANGES_REQUESTED":
                    changes_requested[login] = review["url"]
                elif review["state"] == "APPROVED":
                    changes_requested.pop(login, None)
            if login in mine or is_bot:
                continue
            if review["state"] in ("APPROVED", "CHANGES_REQUESTED") or review["body"].strip():
                state = review["state"].lower().replace("_", " ")
                self.emit(f"c:{review['id']}", f"review from {login} ({state}): {snippet(review['body'])} {review['url']}")

        unresolved: list[str] = []
        for thread in threads:
            nodes = thread["comments"]["nodes"]
            if not thread["isResolved"] and nodes:
                unresolved.append(nodes[0]["url"])
            where = f"{thread['path']}:{thread['line']}" if thread["line"] else thread["path"]
            for index, comment in enumerate(nodes):
                login, _ = who(comment)
                if login in mine:
                    continue
                kind = "new thread" if index == 0 else "thread reply"
                self.emit(f"c:{comment['id']}", f"{kind} from {login} on {where}: {snippet(comment['body'])} {comment['url']}")

        # Review bots on the current head. Only bots seen on this PR (or requested via --wait-for-bot) gate ready.
        bot_status: dict[str, str] = {}
        seen_bots: set[str] = set()
        reviewed: set[str] = set()
        for bot in REVIEW_BOTS:
            own_checks = {name: c for name, c in checks.items() if bot_name(name) == bot}
            summaries = [c for c in comments if bot_name(who(c)[0]) == bot]
            own_reviews = [r for r in reviews if bot_name(who(r)[0]) == bot]
            on_head = any((r.get("commit") or {}).get("oid") == head for r in own_reviews)
            if own_checks:
                done = all(c["bucket"] != "pending" for c in own_checks.values())
            else:
                done = on_head or any(short in s["body"] for s in summaries)
            seen = bool(own_checks or summaries or own_reviews)
            if seen:
                seen_bots.add(bot)
                bot_status[bot] = f"{bot} {'done' if done else 'pending'}"
            key = f"bot:{bot}:{head}"
            was_done = key in self.reported
            if done:
                reviewed.add(bot)
                failed = [name for name, c in own_checks.items() if c["bucket"] in FAILED]
                detail = "; ".join(filter(None, [
                    next((v for v in map(verdict, (s["body"] for s in summaries)) if v), ""),
                    f"failed: {', '.join(failed)}" if failed else "",
                ]))
                self.emit(key, f"{bot} finished on {short}{': ' + detail if detail else ''}")
            for s in summaries:
                new, old = digest(s["body"]), self.state["summaries"].get(s["id"])
                self.state["summaries"][s["id"]] = new
                if was_done and old and old != new:
                    text = verdict(s["body"]) or snippet(s["body"])
                    self.emit(f"summary:{s['id']}:{new}", f"{bot} summary changed on {short}: {text} {s['url']}")

        required_bots = seen_bots | self.wait_for_bots
        bots_ready = required_bots.issubset(reviewed)

        # Base branch and merge state.
        base_oid = ((pr.get("baseRef") or {}).get("target") or {}).get("oid")
        old_base = self.state["base_oid"]
        if base_oid and old_base and base_oid != old_base and not self.baseline:
            touched = self.base_overlap(head, old_base, base_oid)
            if touched:
                more = f" and {len(touched) - 5} more" if len(touched) > 5 else ""
                self.emit(
                    f"base:{base_oid}",
                    f"{base} moved to {base_oid[:7]} and touches files in this PR: {', '.join(touched[:5])}{more}",
                )
        if base_oid:
            self.state["base_oid"] = base_oid
        merge_state = pr["mergeStateStatus"]
        dirty_line = f"merge state is DIRTY: the branch conflicts with {base}, rebase it"
        behind_line = f"merge state is BEHIND: update the branch from {base} before merging"
        if merge_state != "UNKNOWN":
            if merge_state in ("BEHIND", "DIRTY") and self.state["merge_state"] != merge_state:
                line = dirty_line if merge_state == "DIRTY" else behind_line
                self.emit(f"merge:{merge_state}:{head}:{base_oid}", line)
            self.state["merge_state"] = merge_state

        # One summary line per head once all checks finish.
        counts: dict[str, int] = {}
        for c in watched.values():
            counts[c["bucket"]] = counts.get(c["bucket"], 0) + 1
        failed_names = sorted(name for name, c in watched.items() if c["bucket"] in FAILED)
        parts = [
            (
                ", ".join(f"{n} {b}" for b, n in sorted(counts.items()))
                + (f" ({', '.join(failed_names)})" if failed_names else "")
            ) if counts else "no CI checks",
            f"required {sum(bucket(n) in ('pass', 'skipping') for n in self.required)}/{len(self.required)} green"
            if self.required
            else "",
            ", ".join(bot_status[b] for b in REVIEW_BOTS if b in bot_status),
            f"{len(changes_requested)} change requests" if changes_requested else "",
            f"{len(unresolved)} unresolved threads",
            f"merge state {merge_state}",
        ]
        summary = "; ".join(p for p in parts if p)
        checks_key = f"checks:{head}"

        if self.until != "any-change":
            if merge_state == "DIRTY":
                self.finish(1, [dirty_line])
            if fail_lines:
                self.finish(1, fail_lines)
            if green and self.until == "green":
                self.reported.add(checks_key)
                self.finish(0, [f"green on {short}: {summary}{self.behind(base, base_oid, head)}"])
            if green and bots_ready:
                if changes_requested:
                    details = ", ".join(f"{login} ({url})" for login, url in sorted(changes_requested.items()))
                    self.finish(1, [f"blocked by change requests on {short}: {details}"])
                if unresolved:
                    self.finish(1, [f"blocked by {len(unresolved)} unresolved threads on {short}: {' '.join(unresolved)}"])
                if merge_state == "BEHIND":
                    self.finish(1, [behind_line])
                self.reported.add(checks_key)
                self.finish(0, [f"ready on {short}: {summary}{self.behind(base, base_oid, head)}"])
        if all_done and (stable or self.baseline):
            self.emit(checks_key, f"checks finished on {short}: {summary}")
        if self.until == "any-change" and self.events:
            self.finish(0)

AZDO_HUMAN_POLICIES = (
    "minimum number of reviewers",
    "required reviewers",
    "comment requirements",
    "work item linking",
)
AZDO_VOTE_LABELS = {
    10: "approved",
    5: "approved with suggestions",
    0: "no vote",
    -5: "waiting for author",
    -10: "rejected",
}
AZDO_ACTIVE_THREAD_STATUSES = {"active", "pending", "1", "6"}
AZDO_PENDING_MERGE_STATUSES = {"queued", "notset", "unknown"}


class AzDoWatcher(BaseWatcher):
    def __init__(self, org: str, pr: int, until: str, interval: int) -> None:
        label = f"{org or 'azdo'}#{pr}"
        super().__init__(state_key("azdo", org or "default", pr), label, pr, until, interval)
        self.org = org or None
        self.logged_start = False

    def pr_web_url(self, pr: Json) -> str:
        repo = pr.get("repository") or {}
        web = repo.get("webUrl")
        if web:
            return f"{web.rstrip('/')}/pullrequest/{self.pr}"
        return pr.get("url") or f"PR #{self.pr}"

    def fetch_threads(self, project: str, repo_id: str) -> list[Json]:
        data = az(
            [
                "devops", "invoke",
                "--area", "git",
                "--resource", "pullRequestThreads",
                "--route-parameters",
                f"project={project}",
                f"repositoryId={repo_id}",
                f"pullRequestId={self.pr}",
                "--api-version", "7.1",
            ],
            org=self.org,
        )
        if isinstance(data, dict):
            return data.get("value") or []
        return data or []

    def poll(self) -> None:
        pr = az(["repos", "pr", "show", "--id", str(self.pr)], org=self.org)
        if not isinstance(pr, dict):
            raise CliError(f"unexpected response for PR #{self.pr}", False)

        pr_url = self.pr_web_url(pr)
        status = (pr.get("status") or "").lower()
        if status == "completed":
            self.finish(0, [f"merged: {pr_url}"])
        if status == "abandoned":
            self.finish(1, [f"abandoned without merging: {pr_url}"])

        base = (pr.get("targetRefName") or "").removeprefix("refs/heads/") or "target"
        head = (pr.get("lastMergeSourceCommit") or {}).get("commitId") or "unknown"
        short = head[:7]
        base_oid = (pr.get("lastMergeTargetCommit") or {}).get("commitId")
        merge_status = (pr.get("mergeStatus") or "unknown").lower()
        repo = pr.get("repository") or {}
        repo_id = repo.get("id") or ""
        project = (repo.get("project") or {}).get("name") or (repo.get("project") or {}).get("id") or ""
        author_id = (pr.get("createdBy") or {}).get("id")
        self.events = 0

        if not self.logged_start:
            log(f"watching Azure DevOps PR #{self.pr} ({pr_url}) until {self.until}")
            self.logged_start = True

        # Policies (CI builds, status checks, reviewer/comment gates).
        raw_policies = az(["repos", "pr", "policy", "list", "--id", str(self.pr)], org=self.org) or []
        ci_checks: dict[str, tuple[str, bool]] = {}
        human_pending: list[str] = []
        for entry in raw_policies:
            cfg = entry.get("configuration") or {}
            if not cfg.get("isEnabled", True) or cfg.get("isDeleted", False):
                continue
            p_status = (entry.get("status") or "").lower()
            if p_status == "notapplicable":
                continue
            type_name = ((cfg.get("type") or {}).get("displayName") or "policy").strip()
            settings = cfg.get("settings") or {}
            display = (
                settings.get("displayName")
                or settings.get("statusName")
                or settings.get("filenamePatterns")
                or type_name
            )
            if isinstance(display, list):
                display = type_name
            name = str(display)
            is_blocking = bool(cfg.get("isBlocking", False))
            if type_name.lower() in AZDO_HUMAN_POLICIES:
                if is_blocking and p_status not in ("approved",):
                    human_pending.append(f"{type_name} ({p_status})")
                continue
            bucket = (
                "pass" if p_status == "approved"
                else "fail" if p_status in ("rejected", "broken")
                else "pending"
            )
            prev = ci_checks.get(name)
            if prev is None or RANK.get(bucket, 2) > RANK.get(prev[0], 2):
                ci_checks[name] = (bucket, is_blocking)

        blocking_names = {n for n, (_, blk) in ci_checks.items() if blk}
        gate = blocking_names or set(ci_checks.keys())
        label = "required policy" if blocking_names else "policy"

        fail_lines: list[str] = []
        for name in sorted(gate):
            if ci_checks[name][0] == "fail":
                line = f"{label} failed: {name} {pr_url}"
                fail_lines.append(line)
                self.emit(f"fail:{head}:{name}", line)

        snapshot = sorted((name, b) for name, (b, _) in ci_checks.items())
        stable = snapshot == self.prev_snapshot
        self.prev_snapshot = snapshot
        gate_done = all(ci_checks[n][0] != "pending" for n in gate) if gate else stable
        all_done = gate_done and all(b != "pending" for b, _ in ci_checks.values())
        green = gate_done and stable and not fail_lines

        # Reviewer votes.
        negative_votes: list[str] = []
        for rev in pr.get("reviewers") or []:
            vote = int(rev.get("vote") or 0)
            if vote == 0:
                continue
            rev_id = rev.get("id") or rev.get("uniqueName") or rev.get("displayName") or "reviewer"
            who_name = rev.get("displayName") or rev.get("uniqueName") or "reviewer"
            vote_text = AZDO_VOTE_LABELS.get(vote, str(vote))
            if rev_id != author_id:
                self.emit(f"vote:{rev_id}:{vote}", f"review from {who_name} ({vote_text}) {pr_url}")
            if vote < 0:
                negative_votes.append(f"{who_name} ({vote_text})")

        # Review threads and comments.
        unresolved: list[str] = []
        threads = self.fetch_threads(project, repo_id) if (project and repo_id) else []
        for thread in threads:
            if thread.get("isDeleted"):
                continue
            comments = [
                c for c in (thread.get("comments") or [])
                if not c.get("isDeleted") and str(c.get("commentType") or "").lower() not in ("system", "2")
            ]
            if not comments:
                continue
            t_status = str(thread.get("status") or "").lower()
            ctx = thread.get("threadContext") or {}
            file_path = (ctx.get("filePath") or "").lstrip("/")
            line_num = (ctx.get("rightFileStart") or {}).get("line") or (ctx.get("leftFileStart") or {}).get("line")
            where = f"{file_path}:{line_num}" if (file_path and line_num) else (file_path or "PR")
            t_id = thread.get("id")
            if t_status in AZDO_ACTIVE_THREAD_STATUSES:
                unresolved.append(f"thread {t_id} ({where})")
            for idx, comment in enumerate(comments):
                c_author = comment.get("author") or {}
                if c_author.get("id") == author_id:
                    continue
                login = c_author.get("displayName") or c_author.get("uniqueName") or "reviewer"
                kind = "new thread" if idx == 0 else "thread reply"
                self.emit(
                    f"c:{t_id}:{comment.get('id')}",
                    f"{kind} from {login} on {where}: {snippet(comment.get('content') or '')} {pr_url}",
                )

        # Base branch and merge status.
        if base_oid:
            self.state["base_oid"] = base_oid
        dirty_line = f"merge status is conflicts: the branch conflicts with {base}, rebase it"
        merge_failed = merge_status not in ("succeeded", *AZDO_PENDING_MERGE_STATUSES)
        merge_fail_line = dirty_line if merge_status == "conflicts" else f"merge status is {merge_status}: mergeability check failed against {base}"
        if merge_failed and self.state["merge_state"] != merge_status:
            self.emit(f"merge:{merge_status}:{head}:{base_oid}", merge_fail_line)
        self.state["merge_state"] = merge_status

        counts: dict[str, int] = {}
        for b, _ in ci_checks.values():
            counts[b] = counts.get(b, 0) + 1
        failed_names = sorted(n for n, (b, _) in ci_checks.items() if b == "fail")
        parts = [
            (
                ", ".join(f"{n} {b}" for b, n in sorted(counts.items()))
                + (f" ({', '.join(failed_names)})" if failed_names else "")
            ) if counts else "no build/status policies",
            f"{len(unresolved)} active threads",
            f"waiting on human policies: {', '.join(human_pending)}" if human_pending else "",
            f"merge status {merge_status}",
        ]
        summary = "; ".join(p for p in parts if p)
        checks_key = f"checks:{head}"

        if self.until != "any-change":
            if merge_failed:
                self.finish(1, [merge_fail_line])
            if fail_lines:
                self.finish(1, fail_lines)
            if green and self.until == "green":
                self.reported.add(checks_key)
                self.finish(0, [f"green on {short}: {summary}"])
            if green and merge_status == "succeeded":
                if negative_votes:
                    self.finish(1, [f"blocked by reviewer votes on {short}: {', '.join(negative_votes)}"])
                if unresolved:
                    self.finish(1, [f"blocked by {len(unresolved)} active threads on {short}: {', '.join(unresolved)}"])
                self.reported.add(checks_key)
                self.finish(0, [f"ready on {short}: {summary}"])
        if all_done and (stable or self.baseline):
            self.emit(checks_key, f"policies finished on {short}: {summary}")
        if self.until == "any-change" and self.events:
            self.finish(0)


def main() -> None:
    parser = argparse.ArgumentParser(
        prog="pr-wait.py",
        description="Watch a GitHub or Azure DevOps PR and print one line per real event.",
    )
    parser.add_argument("pr", nargs="?", help="PR number or URL (GitHub or Azure DevOps)")
    parser.add_argument("--repo", help="GitHub owner/name (default: from URL or current checkout)")
    parser.add_argument("--org", help="Azure DevOps organization URL (e.g. https://dev.azure.com/MyOrg)")
    parser.add_argument("--provider", choices=("auto", "github", "azdo"), default="auto")
    parser.add_argument("--until", choices=("green", "ready", "any-change"), default="ready")
    parser.add_argument("--interval", type=int, default=20, help="seconds between polls (default 20, min 5)")
    parser.add_argument(
        "--wait-for-bot",
        action="append",
        default=[],
        help="GitHub review bot name to require before ready (repeatable, e.g. copilot)",
    )
    args = parser.parse_args()

    provider, target, pr = parse_target(args.pr, args.repo, args.org, args.provider)
    key = state_key(provider, target or "default", pr)
    label = f"{target}#{pr}" if target else f"{provider}#{pr}"
    _lock = lock(key, label)
    interval = max(args.interval, 5)
    if provider == "azdo":
        AzDoWatcher(target, pr, args.until, interval).run()
    Watcher(target, pr, args.until, interval, args.wait_for_bot).run()


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        sys.exit(130)
