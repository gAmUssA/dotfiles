"""Compare one approved pair in both orders. Input is a JSON array of PNG data."""
import http.client
import json
import os
import sys

QUESTION = ("Do the two UI screenshots match? Ignore only timestamps and tiny shifts of a few pixels. "
            "A different page, changed status or numeric value, missing control, or overlapping "
            "content means they do not match.")


def probability(first, second, key):
    req = {"model": "jev-1.14.0", "state": {"reference": "ui-first", "candidate": "ui-second"},
           "assets": {name: {"type": "image", "format": "png", "data_base64": data}
                      for name, data in (("ui-first", first), ("ui-second", second))},
           "questions": {"match": {"type": "noul", "instructions": QUESTION}}}
    client = http.client.HTTPSConnection("api.typesafe.ai", timeout=10)
    try:
        client.request("POST", "/v1/systemone", json.dumps(req), headers={
            "Content-Type": "application/json", "Authorization": "Bearer " + key,
            "TypeSafe-Danger-Zone-Images": "true"})
        response = client.getresponse()
        if response.status != 200:
            raise ValueError
        body = response.read(65537)
        if len(body) > 65536:
            raise ValueError
        answer = json.loads(body)["answers"]["match"]
        score = answer["noul"]
        if answer["type"] != "noul" or type(score) not in (float, int) or not 0 <= score <= 1:
            raise ValueError
        return score
    finally:
        client.close()


def compare(images):
    key = os.environ.pop("TYPESAFE_API_KEY", "")
    if not key or not isinstance(images, list) or len(images) != 2:
        raise ValueError
    a, b = images
    scores = [probability(a, b, key), probability(b, a, key)]
    if min(scores) >= 0.8:
        return "match"
    if max(scores) <= 0.2:
        return "different"
    return "unclear"


if __name__ == "__main__":
    try:
        print(json.dumps({"provider": "jev", "advice": compare(json.load(sys.stdin))}))
    except (ValueError, KeyError, TypeError, RecursionError, http.client.HTTPException, OSError):
        sys.exit("Jev comparison unavailable. Check the UI manually. No automatic retry.")
