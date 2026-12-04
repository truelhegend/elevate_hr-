#!/usr/bin/env python3
"""Render /tmp/opencode/phone-audit/report.json as a readable rundown."""
import html
import json
import os
import re

PATH = "/tmp/opencode/phone-audit/report.json"

with open(PATH) as f:
    report = json.load(f)


def clean(text):
    text = html.unescape(text)
    text = re.sub(r"\s+", " ", text).strip()
    return text


def first_lines(items, count=8):
    out = []
    for item in items:
        item = clean(item)
        if item and item not in out:
            out.append(item)
    return out[:count]


for r in report:
    print(f"\n## {r['name']} — {r['role']} <{r['email']}>")
    if r.get("error"):
        print(f"ERROR: {r['error']}")
        continue
    for screen, data in r["screens"].items():
        if not isinstance(data, dict) or "text" not in data:
            print(f"{screen}: {data}")
            continue
        print(f"{screen}: {' | '.join(first_lines(data['text']))}")
