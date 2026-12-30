#!/usr/bin/env python3
"""Send the example activity to a running status-digest-agent and print the digest.

    python3 load.py                 # the example, from this folder or from GitHub
    python3 load.py my-team.json    # your own file with the same fields

Needs KDEPS_API_AUTH_TOKEN. STATUS_URL changes the address.
"""
import json, os, sys, urllib.request
from datetime import datetime, timedelta, timezone

RAW = "https://raw.githubusercontent.com/kdeps/packages/main/workflows/status-digest-agent/example/activity.json"
URL = os.environ.get("STATUS_URL", "http://127.0.0.1:17260") + "/api/v1/digest"


def load():
    if len(sys.argv) > 1:
        return json.load(open(sys.argv[1]))
    here = os.path.join(os.path.dirname(os.path.abspath(sys.argv[0])), "activity.json")
    if os.path.exists(here):
        return json.load(open(here))
    return json.load(urllib.request.urlopen(RAW))


def main():
    data, now = load(), datetime.now(timezone.utc)
    iso = lambda t: t.strftime("%Y-%m-%dT%H:%M:%SZ")
    for m in data.get("messages", []):
        if "hours_ago" in m:
            m["at"] = iso(now - timedelta(hours=m.pop("hours_ago")))
    for i in data.get("issues", []):
        if "days_ago" in i:
            i["updated"] = iso(now - timedelta(days=i.pop("days_ago"), hours=1))
        if "due_in_days" in i:
            i["due"] = (now + timedelta(days=i.pop("due_in_days"))).strftime("%Y-%m-%d")
    body = {"messages": data.get("messages", []), "issues": data.get("issues", []),
            "days": int(os.environ.get("STATUS_DAYS", "1"))}
    req = urllib.request.Request(URL, json.dumps(body).encode(), {
        "Content-Type": "application/json",
        "Authorization": "Bearer " + os.environ.get("KDEPS_API_AUTH_TOKEN", "")})
    print("Reading %d messages and %d issues. The model takes one to three minutes on a laptop CPU..."
          % (len(body["messages"]), len(body["issues"])), file=sys.stderr)
    reply = json.load(urllib.request.urlopen(req, timeout=1800))
    out = reply.get("data", reply)
    print(json.dumps(out, indent=2) if os.environ.get("STATUS_JSON") else out.get("text", out))


if __name__ == "__main__":
    main()
