#!/usr/bin/env python3
"""Drive the installed Elevate HR app through every seeded account.

Logs in via the real UI, captures each bottom-nav screen as PNG + accessibility
text, logs out, and repeats. Outputs a JSON report plus screenshots.
"""
import json
import os
import re
import subprocess
import sys
import time

ADB = os.path.expanduser("~/Android/Sdk/platform-tools/adb")
OUT = "/tmp/opencode/phone-audit"
PASSWORD = "password123"
ACCOUNTS = [
    ("michael@elevatehr.com", "Michael Brown", "CEO"),
    ("sarah@elevatehr.com", "Sarah Johnson", "ADMIN"),
    ("james@elevatehr.com", "James Anderson", "SENIOR_MANAGER"),
    ("emily@elevatehr.com", "Emily Chen", "DEPARTMENT_MANAGER"),
    ("jessica@elevatehr.com", "Jessica Williams", "EMPLOYEE"),
    ("david@elevatehr.com", "David Martinez", "EMPLOYEE"),
    ("ashley@elevatehr.com", "Ashley Garcia", "EMPLOYEE"),
    ("robert@elevatehr.com", "Robert Taylor", "EMPLOYEE"),
    ("amanda@elevatehr.com", "Amanda Lee", "EMPLOYEE"),
    ("daniel@elevatehr.com", "Daniel Wilson", "EMPLOYEE"),
]
TABS = ["Dashboard", "Performance", "Team", "Chat", "Profile"]


def adb(*args, capture=True):
    return subprocess.run(
        [ADB, *args], capture_output=capture, text=True, check=False
    )


def shell(*args):
    return adb("shell", *args)


def dump_xml():
    shell("uiautomator", "dump", "/sdcard/ui.xml")
    return adb("exec-out", "cat", "/sdcard/ui.xml").stdout


def parse_nodes(xml):
    nodes = []
    for m in re.finditer(r"<node[^>]*?>", xml):
        tag = m.group(0)
        node = {}
        for key in ("text", "content-desc", "class", "bounds", "clickable", "focused"):
            r = re.search(key + r'="([^"]*)"', tag)
            node[key] = r.group(1) if r else ""
        b = re.search(r"bounds=\"\[(\d+),(\d+)\]\[(\d+),(\d+)\]\"", tag)
        if b:
            x1, y1, x2, y2 = map(int, b.groups())
            node["cx"] = (x1 + x2) // 2
            node["cy"] = (y1 + y2) // 2
            node["y1"] = y1
        nodes.append(node)
    return nodes


def node_label(n):
    return (n.get("text") or "") + " " + (n.get("content-desc") or "")


def find(nodes, needle, exact=False, clickable=None, min_y=None, max_y=None):
    for n in nodes:
        label = node_label(n)
        if exact:
            if needle not in (n.get("text"), n.get("content-desc")):
                continue
        elif needle.lower() not in label.lower():
            continue
        if clickable is not None and (n.get("clickable") == "true") != clickable:
            continue
        if min_y is not None and n["cy"] < min_y:
            continue
        if max_y is not None and n["cy"] > max_y:
            continue
        return n
    return None


def tap_node(n):
    shell("input", "tap", str(n["cx"]), str(n["cy"]))
    time.sleep(0.4)


def tap_xy(x, y):
    shell("input", "tap", str(x), str(y))
    time.sleep(0.4)


def clear_field(n):
    tap_node(n)
    shell("input", "keyevent", "123")  # MOVE_END
    codes = ["67"] * 45  # DEL
    shell("input", "keyevent", *codes)
    time.sleep(0.3)


def type_text(value):
    shell("input", "text", value)
    time.sleep(0.5)


def scroll_down():
    shell("input", "swipe", "540", "1850", "540", "850", "300")
    time.sleep(1)


def screenshot(path):
    with open(path, "wb") as f:
        subprocess.run([ADB, "exec-out", "screencap", "-p"], stdout=f, check=False)


def ocr(path):
    if not os.path.exists(path):
        return ""
    r = subprocess.run(["tesseract", path, "stdout"], capture_output=True, text=True)
    return "\n".join(line.strip() for line in r.stdout.splitlines() if line.strip())


def unique_lines(nodes):
    seen, out = set(), []
    for n in nodes:
        for raw in (n.get("text"), n.get("content-desc")):
            if not raw:
                continue
            for line in raw.split("\n"):
                line = line.strip()
                if line and line not in seen:
                    seen.add(line)
                    out.append(line)
    return out


def save_screen(folder, name, nodes, png_path):
    screenshot(png_path)
    return {
        "screen": name,
        "text": unique_lines(nodes),
        "ocr": ocr(png_path),
        "png": png_path,
    }


def ensure_login():
    """Return nodes of the login screen, logging out first when needed."""
    xml = dump_xml()
    nodes = parse_nodes(xml)
    if find(nodes, "Welcome Back", exact=False) or find(nodes, "Sign In", exact=True):
        return nodes

    # Log out via the Profile tab.
    profile_tab = find(nodes, "Profile", clickable=True)
    if profile_tab:
        tap_node(profile_tab)
        time.sleep(2.5)
        nodes = parse_nodes(dump_xml())
    logout_row = find(nodes, "Logout", exact=True, clickable=True, min_y=900)
    for _ in range(4):
        if logout_row:
            break
        scroll_down()
        nodes = parse_nodes(dump_xml())
        logout_row = find(nodes, "Logout", exact=True, clickable=True, min_y=900)
    if not logout_row:
        logout_row = find(nodes, "Logout", exact=True, clickable=True)
    if not logout_row:
        raise RuntimeError("Could not find the Logout row")
    tap_node(logout_row)
    time.sleep(1.5)
    dialog = parse_nodes(dump_xml())
    confirm = find(dialog, "Logout", exact=True, clickable=True, max_y=1500)
    if not confirm:
        confirm = find(dialog, "Logout", exact=True)
    if not confirm:
        raise RuntimeError("Could not find the logout confirmation")
    tap_node(confirm)
    for _ in range(20):
        time.sleep(1)
        nodes = parse_nodes(dump_xml())
        if find(nodes, "Sign In", exact=True):
            return nodes
    raise RuntimeError("Did not return to the login screen after logout")


def login(nodes, email, password):
    fields = [n for n in nodes if n.get("class") == "android.widget.EditText"]
    if len(fields) < 2:
        raise RuntimeError(f"Expected 2 text fields, found {len(fields)}")
    fields.sort(key=lambda n: n["cy"])
    clear_field(fields[0])
    type_text(email)
    clear_field(fields[1])
    type_text(password)
    # The password field's onFieldSubmitted calls _handleLogin().
    shell("input", "keyevent", "66")


def wait_for_shell(timeout=20):
    deadline = time.time() + timeout
    while time.time() < deadline:
        time.sleep(1.5)
        nodes = parse_nodes(dump_xml())
        if find(nodes, "Dashboard", clickable=True):
            return nodes
    return None


def run_account(index, email, name, role):
    slug = f"{index + 1:02d}_{email.split('@')[0]}"
    folder = os.path.join(OUT, slug)
    os.makedirs(folder, exist_ok=True)

    result = {"email": email, "name": name, "role": role, "screens": {}, "error": None}
    try:
        nodes = ensure_login()
        login(nodes, email, PASSWORD)
        nodes = wait_for_shell()
        if nodes is None:
            png = os.path.join(folder, "login-failed.png")
            screenshot(png)
            raise RuntimeError(f"Login did not reach the app: {ocr(png)[-400:]}")

        for tab in TABS:
            tab_node = find(nodes, tab, clickable=True)
            if not tab_node:
                # Re-dump before giving up on a slow render.
                nodes = parse_nodes(dump_xml())
                tab_node = find(nodes, tab, clickable=True)
            if not tab_node:
                result["screens"][tab] = {"error": "tab not found"}
                continue
            tap_node(tab_node)
            time.sleep(3 if tab == "Dashboard" else 2.5)
            nodes = parse_nodes(dump_xml())
            png = os.path.join(folder, f"{tab.lower()}.png")
            result["screens"][tab] = save_screen(folder, tab, nodes, png)

        # Extra: notifications screen via the dashboard bell if reachable.
        dash = find(nodes, "Dashboard", clickable=True)
        if dash:
            tap_node(dash)
            time.sleep(2)
            nodes = parse_nodes(dump_xml())
            bell = None
            for n in nodes:
                if n.get("clickable") == "true" and n["y1"] < 320:
                    label = node_label(n)
                    if "notification" in label.lower() or "bell" in label.lower():
                        bell = n
                        break
            if bell:
                tap_node(bell)
                time.sleep(2)
                nodes2 = parse_nodes(dump_xml())
                png = os.path.join(folder, "notifications.png")
                result["screens"]["Notifications"] = save_screen(
                    folder, "Notifications", nodes2, png
                )
                shell("input", "keyevent", "4")
                time.sleep(1)
    except Exception as exc:  # noqa: BLE001 - report per-account failures
        result["error"] = str(exc)

    return result


def main():
    os.makedirs(OUT, exist_ok=True)
    report = []
    for i, (email, name, role) in enumerate(ACCOUNTS):
        print(f"\n=== {name} <{email}> — {role} ===", flush=True)
        r = run_account(i, email, name, role)
        report.append(r)
        if r["error"]:
            print(f"  ERROR: {r['error']}", flush=True)
        for screen in TABS:
            data = r["screens"].get(screen) or {}
            label = ", ".join(data.get("text", [])[:6])
            print(f"  {screen}: {label[:120]}", flush=True)

    with open(os.path.join(OUT, "report.json"), "w") as f:
        json.dump(report, f, indent=2)

    errors = [r for r in report if r["error"]]
    print(f"\n{len(report) - len(errors)}/{len(report)} accounts completed")
    if errors:
        for r in errors:
            print(f"  FAILED {r['email']}: {r['error']}")
        sys.exit(1)


if __name__ == "__main__":
    main()
