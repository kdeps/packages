"""The harness of autoresearch-agent: everything that must not depend on a model.

It reads the experiment from autoresearch.json, runs the measurement, applies one
change to the target file, and keeps the change only when the score is better.
The model proposes changes; it never runs a command and never writes a file.

Operations (first argument): start, brief, try, finish, restore, log.
Each prints one JSON object. Only the Python standard library is used.
"""

import difflib
import hashlib
import json
import os
import re
import signal
import statistics
import subprocess
import sys
import time
import uuid

PACKAGE = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))
# The folder where kdeps runs. The evals set AUTORESEARCH_SELFTEST: their
# experiment is in example/ of this package, from wherever you start them.
WORKSPACE = PACKAGE if os.environ.get("AUTORESEARCH_SELFTEST") else os.path.realpath(os.getcwd())
CONFIG_NAME = os.environ.get("AUTORESEARCH_CONFIG") or "autoresearch.json"
STATE_DIR = os.path.join(WORKSPACE, ".autoresearch")
STATE_FILE = os.path.join(STATE_DIR, "state.json")
LOCK_FILE = os.path.join(STATE_DIR, "lock")
LOG_FILE = os.path.join(STATE_DIR, "log.jsonl")
PROMPT_FILE = os.path.join(STATE_DIR, "prompt.md")

MAX_TARGET_BYTES = 24_000      # the whole file goes into the prompt of each attempt
MAX_ATTEMPTS = 50              # the most that one run may ask for
STALE_LOCK_SECONDS = 30 * 60   # a lock that nobody touched for this long is a stopped run
NUMBER = re.compile(r"[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?")


class Stop(Exception):
    """An error for the caller: a message and an HTTP status."""

    def __init__(self, message, code=400):
        super().__init__(message)
        self.code = code


def out(value):
    print(json.dumps(value))


def read_text(path):
    with open(path, "r", encoding="utf-8", newline="") as handle:
        return handle.read()


def write_text(path, text):
    """Replace a file in one step, and keep its permissions."""
    temp = path + ".autoresearch-tmp"
    mode = os.stat(path).st_mode if os.path.exists(path) else None
    with open(temp, "w", encoding="utf-8", newline="") as handle:
        handle.write(text)
    if mode is not None:
        os.chmod(temp, mode)
    os.replace(temp, path)


def digest(text):
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def inside_workspace(relative, what):
    """The real path of a file of the workspace, or a Stop."""
    if not isinstance(relative, str) or not relative.strip():
        raise Stop(f"{CONFIG_NAME}: '{what}' must be the path of a file")
    if os.path.isabs(relative):
        raise Stop(f"{CONFIG_NAME}: '{what}' must be a path inside this folder, not an absolute path")
    path = os.path.realpath(os.path.join(WORKSPACE, relative))
    if path != WORKSPACE and not path.startswith(WORKSPACE + os.sep):
        raise Stop(f"{CONFIG_NAME}: '{what}' is outside this folder")
    return path


def load_config():
    path = inside_workspace(CONFIG_NAME, "AUTORESEARCH_CONFIG")
    if not os.path.isfile(path):
        raise Stop(
            f"No {CONFIG_NAME} in {WORKSPACE}. Write one with 'target', 'measure' and "
            "'direction' (see the README), and start kdeps in that folder.",
            404,
        )
    try:
        config = json.loads(read_text(path))
    except ValueError as error:
        raise Stop(f"{CONFIG_NAME} is not valid JSON: {error}")
    if not isinstance(config, dict):
        raise Stop(f"{CONFIG_NAME} must be a JSON object")

    target = inside_workspace(config.get("target"), "target")
    relative = os.path.relpath(target, WORKSPACE)
    parts = relative.split(os.sep)
    if parts[0] in (".autoresearch", ".git") or relative == CONFIG_NAME:
        raise Stop(f"{CONFIG_NAME}: 'target' cannot be {relative}")
    if not os.path.isfile(target):
        raise Stop(f"{CONFIG_NAME}: the target {relative} is not a file")
    if os.path.getsize(target) > MAX_TARGET_BYTES:
        raise Stop(
            f"{CONFIG_NAME}: the target {relative} is larger than {MAX_TARGET_BYTES} bytes. "
            "Move the part to improve into a smaller file."
        )

    measure = config.get("measure")
    if not isinstance(measure, str) or not measure.strip():
        raise Stop(f"{CONFIG_NAME}: 'measure' must be a command that prints the score")
    check = config.get("check") or ""
    if not isinstance(check, str):
        raise Stop(f"{CONFIG_NAME}: 'check' must be a command")
    direction = config.get("direction")
    if direction not in ("lower", "higher"):
        raise Stop(f"{CONFIG_NAME}: 'direction' must be \"lower\" or \"higher\"")

    def number(name, default, low, high):
        value = config.get(name, default)
        if isinstance(value, bool) or not isinstance(value, (int, float)) or not low <= value <= high:
            raise Stop(f"{CONFIG_NAME}: '{name}' must be a number from {low} to {high}")
        return value

    return {
        "target": relative,
        "targetPath": target,
        "measure": measure,
        "check": check,
        "direction": direction,
        "goal": str(config.get("goal") or "Improve the score."),
        "timeout": number("timeout", 120, 1, 3600),
        "repeats": int(number("repeats", 1, 1, 15)),
        "minGain": number("min_gain", 1, 0, 100),
    }


def run_command(command, timeout):
    """Run one command of the experiment file in the workspace."""
    started = time.time()
    process = subprocess.Popen(
        ["sh", "-c", command],
        cwd=WORKSPACE,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        errors="replace",
        start_new_session=True,
    )
    try:
        stdout, stderr = process.communicate(timeout=timeout)
        timed_out = False
    except subprocess.TimeoutExpired:
        try:
            os.killpg(process.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        stdout, stderr = process.communicate()
        timed_out = True
    return {
        "exitCode": process.returncode,
        "timedOut": timed_out,
        "stdout": stdout,
        "stderr": stderr,
        "seconds": round(time.time() - started, 2),
    }


def tail(text, limit=400):
    text = text.strip()
    return text if len(text) <= limit else "..." + text[-limit:]


def measure_once(config):
    """One score, or the reason why there is none."""
    result = run_command(config["measure"], config["timeout"])
    if result["timedOut"]:
        return None, f"the measurement ran longer than {config['timeout']} s"
    if result["exitCode"] != 0:
        return None, f"the measurement failed (exit {result['exitCode']}): {tail(result['stderr'] or result['stdout'])}"
    lines = [line for line in result["stdout"].splitlines() if line.strip()]
    numbers = NUMBER.findall(lines[-1]) if lines else []
    if not numbers:
        return None, "the last line that the measurement printed has no number"
    return float(numbers[-1]), ""


def measure(config):
    """The median of the configured number of measurements."""
    scores = []
    for _ in range(config["repeats"]):
        score, problem = measure_once(config)
        if score is None:
            return None, problem
        scores.append(score)
    return statistics.median(scores), ""


def run_check(config):
    if not config["check"]:
        return ""
    result = run_command(config["check"], config["timeout"])
    if result["timedOut"]:
        return f"the check ran longer than {config['timeout']} s"
    if result["exitCode"] != 0:
        return f"the check failed (exit {result['exitCode']}): {tail(result['stderr'] or result['stdout'])}"
    return ""


def gain_percent(direction, old, new):
    """How much better new is than old, in percent of old. Negative: worse."""
    difference = (old - new) if direction == "lower" else (new - old)
    if old == 0:
        return 100.0 if difference > 0 else (0.0 if difference == 0 else -100.0)
    return difference / abs(old) * 100


def fmt(score):
    return f"{score:.6g}"


def load_state():
    if not os.path.isfile(STATE_FILE):
        return None
    try:
        return json.loads(read_text(STATE_FILE))
    except ValueError:
        return None


def save_state(state):
    write_text(STATE_FILE, json.dumps(state, indent=1))


def touch_lock(run):
    write_text(LOCK_FILE, run)


def active_state():
    """The state of the run that holds the lock, or a Stop."""
    state = load_state()
    if not state or not state.get("active") or not os.path.isfile(LOCK_FILE):
        raise Stop("No run is active. Start one with POST /api/v1/run.", 409)
    if read_text(LOCK_FILE).strip() != state["run"]:
        raise Stop("Another run took over this folder.", 409)
    return state


def log_entry(entry):
    with open(LOG_FILE, "a", encoding="utf-8") as handle:
        handle.write(json.dumps(entry) + "\n")


def write_prompt(config, state, content):
    """What the model reads for its next attempt. Built here, so that it is always current."""
    left = state["budget"] - len(state["attempts"])
    lines = [
        f"Goal: {config['goal']}",
        f"Score: {config['direction']} is better. Best score now: {fmt(state['best'])} "
        f"(at the start: {fmt(state['baseline'])}).",
        f"Attempts left: {left}.",
        "",
    ]
    if state["attempts"]:
        lines.append("Earlier attempts (do not repeat an idea that was reverted):")
        for attempt in state["attempts"]:
            lines.append(f"{attempt['n']}. {attempt['status']}: {attempt['hypothesis']} ({attempt['reason']})")
        lines.append("")
    lines += [
        f"The file {config['target']} as it is now (between the two marker lines):",
        "<<<FILE",
        content.rstrip("\n"),
        "FILE>>>",
        "",
        "Call try_change one time with one change to this file.",
    ]
    write_text(PROMPT_FILE, "\n".join(lines) + "\n")


def op_start():
    config = load_config()
    try:
        budget = int(float(os.environ.get("BUDGET") or 5))
    except ValueError:
        raise Stop("'budget' must be a whole number")
    if not 1 <= budget <= MAX_ATTEMPTS:
        raise Stop(f"'budget' must be from 1 to {MAX_ATTEMPTS}")

    os.makedirs(STATE_DIR, exist_ok=True)
    ignore = os.path.join(STATE_DIR, ".gitignore")
    if not os.path.exists(ignore):
        write_text(ignore, "*\n")

    recovered = False
    previous = load_state()
    if os.path.isfile(LOCK_FILE):
        age = time.time() - os.path.getmtime(LOCK_FILE)
        if age < STALE_LOCK_SECONDS:
            raise Stop(
                "A run is active in this folder. If kdeps was stopped in the middle of it, "
                f"wait {int((STALE_LOCK_SECONDS - age) // 60) + 1} min or delete .autoresearch/lock.",
                409,
            )
    if previous and previous.get("active") and previous.get("target") == config["target"]:
        # A run that did not finish can leave a change that was never measured.
        best_file = os.path.join(STATE_DIR, "best")
        if os.path.isfile(best_file) and digest(read_text(config["targetPath"])) != previous.get("bestDigest"):
            write_text(config["targetPath"], read_text(best_file))
            recovered = True

    run = time.strftime("%Y%m%d-%H%M%S") + "-" + uuid.uuid4().hex[:6]
    touch_lock(run)
    try:
        problem = run_check(config)
        if problem:
            raise Stop(f"Before any change, {problem}. Fix the check or the target first.", 422)
        baseline, problem = measure(config)
        if baseline is None:
            raise Stop(f"Before any change, {problem}. Fix 'measure' in {CONFIG_NAME} first.", 422)
    except Stop:
        os.remove(LOCK_FILE)
        raise

    content = read_text(config["targetPath"])
    write_text(os.path.join(STATE_DIR, "original"), content)
    write_text(os.path.join(STATE_DIR, "best"), content)
    state = {
        "run": run,
        "active": True,
        "target": config["target"],
        "direction": config["direction"],
        "budget": budget,
        "baseline": baseline,
        "best": baseline,
        "bestDigest": digest(content),
        "attempts": [],
        "misses": 0,
        "started": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
    }
    save_state(state)
    log_entry({"run": run, "event": "start", "target": config["target"], "baseline": baseline,
               "budget": budget, "time": state["started"]})
    write_prompt(config, state, content)
    out({"ok": True, "run": run, "baseline": baseline, "budget": budget, "recovered": recovered})


def find_once(content, old):
    """Where old is in content: (start, end), or a message for the model."""
    count = content.count(old)
    if count == 1:
        start = content.index(old)
        return (start, start + len(old)), ""
    if count > 1:
        return None, f"old_text is in the file {count} times. Add the line before or after it, so that it is there one time."
    # A model often gets the indentation or the line ends wrong: compare line by line without them.
    wanted = [line.strip() for line in old.strip("\n").splitlines()]
    lines = content.splitlines(keepends=True)
    if not any(wanted):
        return None, "old_text is empty. Copy the lines to replace from the file."
    hits = [
        index
        for index in range(len(lines) - len(wanted) + 1)
        if [line.strip() for line in lines[index:index + len(wanted)]] == wanted
    ]
    if len(hits) == 1:
        start = sum(len(line) for line in lines[:hits[0]])
        end = start + sum(len(line) for line in lines[hits[0]:hits[0] + len(wanted)])
        return (start, end), "lines"
    if len(hits) > 1:
        return None, f"old_text is in the file {len(hits)} times. Add the line before or after it, so that it is there one time."
    return None, "old_text is not in the file. Copy whole lines from the file, character by character."


def clean_file(text):
    """A whole file as a model gives it: without the marker lines and a code fence around it."""
    lines = text.strip("\n").splitlines()
    while lines and (lines[0].strip() in ("<<<FILE", "<<<", "FILE", "") or lines[0].strip().startswith("```")):
        lines.pop(0)
    while lines and (lines[-1].strip() in ("FILE>>>", ">>>", "FILE", "") or lines[-1].strip().startswith("```")):
        lines.pop()
    return "\n".join(lines) + "\n" if lines else ""


def reindent(new, replaced):
    """Give new the indentation of the lines it replaces, when the model left it out."""
    first_old = next((line for line in replaced.splitlines() if line.strip()), "")
    first_new = next((line for line in new.splitlines() if line.strip()), "")
    indent_old = first_old[:len(first_old) - len(first_old.lstrip())]
    indent_new = first_new[:len(first_new) - len(first_new.lstrip())]
    if indent_old == indent_new or not indent_old.startswith(indent_new):
        return new
    extra = indent_old[len(indent_new):]
    return "".join((extra + line) if line.strip() else line for line in new.splitlines(keepends=True))


def op_try():
    config = load_config()
    state = active_state()
    if state["target"] != config["target"]:
        raise Stop(f"{CONFIG_NAME} names another target than the one this run started with.", 409)
    touch_lock(state["run"])

    left = state["budget"] - len(state["attempts"])
    if left <= 0:
        out({"status": "budget_spent", "left": 0, "message": "The budget is spent. Do not call try_change again. Answer with one sentence."})
        return

    old = os.environ.get("OLD_TEXT", "")
    new = os.environ.get("NEW_TEXT", "")
    hypothesis = " ".join(os.environ.get("HYPOTHESIS", "").split())[:200] or "(no reason given)"

    best = read_text(os.path.join(STATE_DIR, "best"))
    current = read_text(config["targetPath"])
    if digest(current) != state["bestDigest"]:
        raise Stop(
            f"{config['target']} changed outside the run. The run stops, and the file stays as it is. "
            "The best measured version is in .autoresearch/best.",
            409,
        )

    def miss(message):
        state["misses"] += 1
        save_state(state)
        log_entry({"run": state["run"], "event": "not_applied", "hypothesis": hypothesis, "reason": message,
                   "oldText": old[:600], "time": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())})
        out({"status": "not_applied", "left": left, "message": message + " Nothing changed and no attempt was used."})

    span, note = (None, "") if not old.strip() else find_once(best, old)
    whole = not old.strip() or (
        span is None and difflib.SequenceMatcher(None, clean_file(old), best).ratio() > 0.6)
    if whole:
        # No old_text, or old_text is about the whole file: new_text is the whole new file.
        candidate = clean_file(new)
        if not candidate.strip():
            return miss("new_text is empty. Give the lines that replace old_text, or the complete new file.")
        if len(candidate) < len(best) * 0.3:
            return miss("new_text is much shorter than the file. With no old_text, new_text must be the complete new file.")
    elif span is None:
        return miss(note)
    else:
        replaced = best[span[0]:span[1]]
        if note == "lines":
            new = reindent(new.strip("\n"), replaced)
            if replaced.endswith("\n"):
                new += "\n"
        candidate = best[:span[0]] + new + best[span[1]:]
    if candidate == best:
        return miss("new_text is the same as old_text.")
    if len(candidate.encode("utf-8")) > MAX_TARGET_BYTES:
        return miss(f"The file would be larger than {MAX_TARGET_BYTES} bytes.")

    number = len(state["attempts"]) + 1
    started = time.time()
    state["pendingDigest"] = digest(candidate)
    save_state(state)
    write_text(config["targetPath"], candidate)
    score = None
    try:
        problem = run_check(config)
        status = "check_failed" if problem else ""
        if not problem:
            score, problem = measure(config)
            status = "crash" if score is None else ""
        if not status:
            gain = gain_percent(state["direction"], state["best"], score)
            if gain > 0 and gain >= config["minGain"]:
                status = "kept"
                reason = f"score {fmt(state['best'])} -> {fmt(score)}, {gain:.1f}% better"
            else:
                status = "reverted"
                reason = f"score {fmt(score)}, best is {fmt(state['best'])}" + (
                    f": {gain:.1f}% better is less than the {config['minGain']}% needed" if gain > 0 else ": not better")
        else:
            reason = problem
    except BaseException:
        write_text(config["targetPath"], best)
        raise

    if status == "kept":
        write_text(os.path.join(STATE_DIR, "best"), candidate)
        state["best"] = score
        state["bestDigest"] = digest(candidate)
        content = candidate
    else:
        write_text(config["targetPath"], best)
        content = best

    attempt = {"n": number, "status": status, "hypothesis": hypothesis, "score": score,
               "best": state["best"], "reason": reason, "seconds": round(time.time() - started, 1)}
    state["attempts"].append(attempt)
    save_state(state)
    log_entry({"run": state["run"], "event": "attempt", **attempt,
               "diff": unified(best, candidate, config["target"]),
               "time": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())})
    write_prompt(config, state, content)
    left -= 1
    verdict = {"kept": "Kept", "reverted": "Reverted", "check_failed": "Reverted", "crash": "Reverted"}[status]
    out({
        "status": status,
        "left": left,
        "message": f"{verdict}: {reason}. Attempts left: {left}. "
                   + ("Answer now with one sentence about this attempt." if left else "The budget is spent. Answer with one sentence."),
    })


def op_brief():
    """The text for the next attempt, as the last start or try wrote it."""
    state = active_state()
    touch_lock(state["run"])
    out({"prompt": read_text(PROMPT_FILE), "left": state["budget"] - len(state["attempts"])})


def unified(before, after, name):
    return "".join(difflib.unified_diff(
        before.splitlines(keepends=True), after.splitlines(keepends=True),
        fromfile=f"a/{name}", tofile=f"b/{name}"))


def summary(state, config_target):
    original = read_text(os.path.join(STATE_DIR, "original"))
    best = read_text(os.path.join(STATE_DIR, "best"))
    gain = gain_percent(state["direction"], state["baseline"], state["best"])
    kept = sum(1 for attempt in state["attempts"] if attempt["status"] == "kept")
    return {
        "run": state["run"],
        "target": config_target,
        "direction": state["direction"],
        "baseline": state["baseline"],
        "best": state["best"],
        "gainPercent": round(gain, 2),
        "budget": state["budget"],
        "attemptsUsed": len(state["attempts"]),
        "kept": kept,
        "attempts": state["attempts"],
        "diff": unified(original, best, config_target),
        "original": ".autoresearch/original",
        "log": ".autoresearch/log.jsonl",
    }


def op_finish():
    state = load_state()
    if not state:
        raise Stop("No run was started.", 409)
    result = summary(state, state["target"])
    if state.get("active"):
        # The target must hold the best measured version when the run ends.
        target = inside_workspace(state["target"], "target")
        best = read_text(os.path.join(STATE_DIR, "best"))
        # A try that was stopped in the middle leaves a change that was never measured.
        if os.path.isfile(target) and state.get("pendingDigest") and \
                digest(read_text(target)) == state["pendingDigest"] != state["bestDigest"]:
            write_text(target, best)
        state["active"] = False
        state["finished"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
        save_state(state)
        log_entry({"run": state["run"], "event": "finish", "baseline": state["baseline"], "best": state["best"],
                   "gainPercent": result["gainPercent"], "attempts": len(state["attempts"]),
                   "kept": result["kept"], "time": state["finished"]})
        if os.path.isfile(LOCK_FILE) and read_text(LOCK_FILE).strip() == state["run"]:
            os.remove(LOCK_FILE)
    result["ok"] = True
    out(result)


def op_restore():
    """Put the file back as it was before the last run."""
    state = load_state()
    if not state:
        raise Stop("No run was started in this folder.", 409)
    if state.get("active") and os.path.isfile(LOCK_FILE) and \
            time.time() - os.path.getmtime(LOCK_FILE) < STALE_LOCK_SECONDS:
        raise Stop("A run is active in this folder. Restore after it ends.", 409)
    target = inside_workspace(state["target"], "target")
    original = read_text(os.path.join(STATE_DIR, "original"))
    if digest(read_text(target)) != state["bestDigest"]:
        raise Stop(
            f"{state['target']} changed after the run, so it stays as it is. "
            "The version from before the run is in .autoresearch/original.",
            409,
        )
    write_text(target, original)
    state["bestDigest"] = digest(original)
    state["active"] = False
    save_state(state)
    write_text(os.path.join(STATE_DIR, "best"), original)
    log_entry({"run": state["run"], "event": "restore", "target": state["target"],
               "time": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())})
    out({"ok": True, "run": state["run"], "target": state["target"], "restored": True})


def op_log():
    entries = []
    if os.path.isfile(LOG_FILE):
        for line in read_text(LOG_FILE).splitlines():
            try:
                entries.append(json.loads(line))
            except ValueError:
                continue
    try:
        limit = max(1, min(500, int(float(os.environ.get("LIMIT") or 50))))
    except ValueError:
        limit = 50
    state = load_state() or {}
    out({"ok": True, "active": bool(state.get("active")), "run": state.get("run"), "entries": entries[-limit:]})


def main():
    operations = {"start": op_start, "try": op_try, "finish": op_finish, "log": op_log, "brief": op_brief, "restore": op_restore}
    name = sys.argv[1] if len(sys.argv) > 1 else ""
    if name not in operations:
        out({"ok": False, "code": 400, "error": f"unknown operation {name!r}"})
        return
    try:
        operations[name]()
    except Stop as stop:
        out({"ok": False, "code": stop.code, "error": str(stop), "status": "stopped", "message": str(stop)})


if __name__ == "__main__":
    main()
