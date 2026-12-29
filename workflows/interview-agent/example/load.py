#!/usr/bin/env python3
"""Send the example interviews to a running interview-agent, one by one.

    export KDEPS_API_AUTH_TOKEN=dev-token
    python3 load.py                      # http://127.0.0.1:17250
    python3 load.py http://host:port     # another address
    python3 load.py my-interviews.json   # your own file with the same fields

It needs only Python 3. Each interview takes about a minute on a laptop CPU.
"""
import json
import os
import sys
import urllib.request

SOURCE = "https://raw.githubusercontent.com/kdeps/packages/main/workflows/interview-agent/example/interviews.json"

url = "http://127.0.0.1:17250"
path = None
for arg in sys.argv[1:]:
    if arg.startswith("http://") or arg.startswith("https://"):
        url = arg.rstrip("/")
    else:
        path = arg

if path is None and "__file__" in globals():
    local = os.path.join(os.path.dirname(os.path.abspath(__file__)), "interviews.json")
    if os.path.exists(local):
        path = local

if path:
    with open(path, encoding="utf-8") as handle:
        interviews = json.load(handle)
else:
    with urllib.request.urlopen(SOURCE, timeout=30) as response:
        interviews = json.load(response)

token = os.environ.get("KDEPS_API_AUTH_TOKEN", "")
# A local address is called directly, also when the shell has a proxy.
opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))

for number, interview in enumerate(interviews, 1):
    print("%d of %d: %s ..." % (number, len(interviews), interview.get("customer", "unknown")), flush=True)
    request = urllib.request.Request(
        url + "/api/v1/interviews",
        data=json.dumps(interview).encode("utf-8"),
        headers={"Content-Type": "application/json", "Authorization": "Bearer " + token},
    )
    try:
        with opener.open(request, timeout=900) as response:
            data = json.load(response)["data"]
    except Exception as error:  # the next interview may still work
        print("   failed: %s" % error)
        continue
    for problem in data["problems"]:
        print("   [%s] %s" % (problem["theme"], problem["statement"]))

print("Done. Now: GET %s/api/v1/themes" % url)
