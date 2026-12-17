"""Publish one signed Cleanroom bundle to internal testing only."""
import hashlib
import json
import os
from pathlib import Path
from urllib.error import HTTPError
from urllib.request import Request, urlopen

PACKAGE = "com.github.timgrote.attentionmonger"
API = f"/androidpublisher/v3/applications/{PACKAGE}/edits"
HOST = "https://androidpublisher.googleapis.com"


def request(method, path, body=None):
    kind = "application/json"
    if isinstance(body, bytes):
        kind = "application/octet-stream"
    elif body is not None:
        body = json.dumps(body).encode()
    headers = {"Authorization": "Bearer " + os.environ["PLAY_TOKEN"], "Content-Type": kind}
    req = Request(HOST + path, data=body, headers=headers, method=method)
    try:
        with urlopen(req, timeout=300) as response:
            return json.loads(response.read() or b"{}")
    except HTTPError as error:
        detail = json.loads(error.read()).get("error", {}).get("message", "Request failed")
        raise RuntimeError(f"Google Play returned {error.code}: {detail}") from None


def release(bundle, version, validate_only):
    edit = API + "/" + request("POST", API, {})["id"]
    committed = False
    try:
        tracks = request("GET", edit + "/tracks").get("tracks", [])
        codes = [int(code) for track in tracks for item in track.get("releases", [])
                 for code in item.get("versionCodes", [])]
        if codes and max(codes) >= version:
            raise RuntimeError("Version already used or superseded. Start a new workflow run.")
        data = bundle.read_bytes()
        result = request("POST", "/upload" + edit + "/bundles?uploadType=media", data)
        if int(result["versionCode"]) != version or result["sha256"] != hashlib.sha256(data).hexdigest():
            raise RuntimeError("Play bundle version or SHA-256 does not match the signed file")
        track = {"track": "internal", "releases": [{
            "name": f"Cleanroom {version}", "status": "completed", "versionCodes": [str(version)]
        }]}
        request("PUT", edit + "/tracks/internal", track)
        request("POST", edit + ":validate", {})
        if not validate_only:
            request("POST", edit + ":commit", {})
            committed = True
    finally:
        if not committed:
            try:
                request("DELETE", edit)
            except Exception:
                print("::warning::Could not discard the temporary edit. Check Play Console.")
    result = "Published to internal testing" if committed else "Validated without publishing"
    message = f"{result} — Cleanroom {version}"
    print(message)
    if os.getenv("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as summary:
            print(message, file=summary)


if __name__ == "__main__":
    mode = os.environ["VALIDATE_ONLY"]
    if mode not in ("true", "false"):
        raise ValueError("Explicit validation mode required")
    release(Path("bundle/app-release.aab"), int(os.environ["VERSION_CODE"]), mode == "true")
