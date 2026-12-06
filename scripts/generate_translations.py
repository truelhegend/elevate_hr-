#!/usr/bin/env python3
"""Generate lib/core/l10n/translations.dart from English source strings.

English source strings are used as keys via `tr('...')`. This script extracts
every key from the Dart sources, translates it for each supported language with
Google's public dictionary endpoint, and writes a const map consumed at runtime.

Re-run after adding new UI strings:

    python3 scripts/generate_translations.py

The output is deterministic apart from upstream translation changes.
"""

from __future__ import annotations

import json
import pathlib
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
LIB = ROOT / "lib"
OUT = LIB / "core/l10n/translations.dart"
LANGS_FILE = LIB / "core/l10n/app_languages.dart"

# Machine translations are context free, so short action labels collide or turn
# into literal clock/remote-control wording. Keep the labels unambiguous.
OVERRIDES: dict[str, dict[str, str]] = {
    "fr": {
        "Clock In": "Pointer l'arrivée",
        "Clock Out": "Pointer le départ",
        "Mark Remote": "Marquer le télétravail",
        "Grade": "Note",
        "Uploading...": "Envoi en cours...",
    },
    "uk": {
        "Clock In": "Відмітити прихід",
        "Clock Out": "Відмітити вихід",
        "Mark Remote": "Позначити віддалену роботу",
    },
    "es": {
        "Clock In": "Fichar entrada",
        "Clock Out": "Fichar salida",
        "Mark Remote": "Marcar teletrabajo",
    },
    "de": {
        "Clock In": "Einstempeln",
        "Clock Out": "Ausstempeln",
        "Mark Remote": "Homeoffice markieren",
        "Document": "Dokument",
        "Could not open the picker": "Dateiauswahl konnte nicht geöffnet werden",
    },
    "pt": {
        "Clock In": "Registrar entrada",
        "Clock Out": "Registrar saída",
        "Mark Remote": "Marcar teletrabalho",
    },
    "it": {
        "Clock In": "Timbra entrata",
        "Clock Out": "Timbra uscita",
        "Mark Remote": "Segna lavoro da remoto",
    },
    "nl": {
        "Clock In": "Inklokken",
        "Clock Out": "Uitklokken",
        "Mark Remote": "Thuiswerken markeren",
    },
    "ru": {
        "Clock In": "Отметить приход",
        "Clock Out": "Отметить уход",
        "Mark Remote": "Отметить удалённую работу",
    },
    "ar": {
        "Clock In": "تسجيل الحضور",
        "Clock Out": "تسجيل الانصراف",
        "Mark Remote": "تسجيل العمل عن بُعد",
    },
    "hi": {
        "Clock In": "उपस्थिति दर्ज करें",
        "Clock Out": "प्रस्थान दर्ज करें",
        "Mark Remote": "दूरस्थ कार्य दर्ज करें",
        "Add attachment": "अटैचमेंट जोड़ें",
    },
    "bn": {
        "Clock In": "উপস্থিতি চিহ্নিত করুন",
        "Clock Out": "প্রস্থান চিহ্নিত করুন",
        "Mark Remote": "দূরবর্তী কাজ চিহ্নিত করুন",
    },
    "zh": {
        "Clock In": "上班打卡",
        "Clock Out": "下班打卡",
        "Mark Remote": "标记远程办公",
    },
    "ja": {
        "Clock In": "出勤打刻",
        "Clock Out": "退勤打刻",
        "Mark Remote": "リモート勤務を記録",
    },
    "ko": {
        "Clock In": "출근 기록",
        "Clock Out": "퇴근 기록",
        "Mark Remote": "원격 근무 기록",
    },
    "tr": {
        "Clock In": "Giriş yap",
        "Clock Out": "Çıkış yap",
        "Mark Remote": "Uzaktan çalışmayı işaretle",
    },
    "id": {
        "Clock In": "Absen masuk",
        "Clock Out": "Absen keluar",
        "Mark Remote": "Tandai kerja jarak jauh",
    },
    "ms": {
        "Clock In": "Daftar masuk",
        "Clock Out": "Daftar keluar",
        "Mark Remote": "Tandakan kerja jauh",
    },
    "sw": {
        "Clock In": "Sajili kuingia",
        "Clock Out": "Sajili kutoka",
        "Mark Remote": "Weka alama kazi mbali",
    },
    "pl": {
        "Clock In": "Zamelduj przyjście",
        "Clock Out": "Zamelduj wyjście",
        "Mark Remote": "Oznacz pracę zdalną",
    },
    "vi": {
        "Clock In": "Chấm công vào",
        "Clock Out": "Chấm công ra",
        "Mark Remote": "Đánh dấu làm việc từ xa",
    },
    "th": {
        "Clock In": "ลงเวลเข้างาน",
        "Clock Out": "ลงเวลาออกงาน",
        "Mark Remote": "ทำเครื่องหมายทำงานทางไกล",
    },
    "fa": {
        "Clock In": "ثبت ورود",
        "Clock Out": "ثبت خروج",
        "Mark Remote": "ثبت کار دورکاری",
    },
    "ur": {
        "Clock In": "آمد درج کریں",
        "Clock Out": "رخصت درج کریں",
        "Mark Remote": "ریموٹ کام نشان زد کریں",
    },
    "he": {
        "Clock In": "רישום כניסה",
        "Clock Out": "רישום יציאה",
        "Mark Remote": "סימון עבודה מרחוק",
    },
    "el": {
        "Clock In": "Καταγραφή προσέλευσης",
        "Clock Out": "Καταγραφή αποχώρησης",
        "Mark Remote": "Σήμανση απομακρυσμένης εργασίας",
    },
}

# Strings that must be shown verbatim in every language.
VERBATIM = {
    "Elevate HR",
    "elevatehr.com",
    "support@elevatehr.com",
    "+1 555 010 2030",
    "e.g. +1 555 010 2030",
    "Monday to Friday, 9:00–17:00",
}

TR_PATTERN = re.compile(r"""tr\(\s*(['"])((?:\\.|(?!\1).)*)\1""", re.S)


def dart_unescape(value: str) -> str:
    return (
        value.replace("\\'", "'")
        .replace('\\"', '"')
        .replace("\\n", "\n")
        .replace("\\t", "\t")
        .replace("\\\\", "\\")
    )


def collect_keys() -> list[str]:
    keys: set[str] = set()
    for path in LIB.rglob("*.dart"):
        text = path.read_text(encoding="utf-8")
        for match in TR_PATTERN.finditer(text):
            keys.add(dart_unescape(match.group(2)))
    return sorted(keys)


def collect_languages() -> list[tuple[str, bool]]:
    text = LANGS_FILE.read_text(encoding="utf-8")
    return [
        (code, "rtl: true" in rtl)
        for code, rtl in re.findall(
            r"AppLanguage\(code: '([a-z]{2})'.*?(rtl: true)?\)", text
        )
    ]


def translate_batch(strings: list[str], target: str) -> list[str]:
    params = [("client", "dict-chrome-ex"), ("sl", "en"), ("tl", target)]
    params += [("q", s) for s in strings]
    url = "https://translate.googleapis.com/translate_a/t?" + urllib.parse.urlencode(
        params
    )
    request = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})

    delay = 1.0
    for attempt in range(6):
        try:
            with urllib.request.urlopen(request, timeout=40) as response:
                payload = json.loads(response.read().decode("utf-8"))
            if isinstance(payload, str):
                payload = [payload]
            if len(payload) != len(strings):
                raise ValueError(
                    f"expected {len(strings)} translations, got {len(payload)}"
                )
            return [str(item) for item in payload]
        except (urllib.error.HTTPError, urllib.error.URLError, ValueError, TimeoutError):
            if attempt == 5:
                raise
            time.sleep(delay)
            delay = min(delay * 2, 20)

    raise RuntimeError("unreachable")


def restore_placeholders(source: str, translated: str) -> str:
    original = re.findall(r"\{[^}]+\}", source)
    if not original:
        return translated
    found = re.findall(r"\{[^}]*\}", translated)
    if len(found) != len(original):
        # The translator dropped or merged a token; keep the English key so the
        # app never renders a broken sentence.
        return source
    for token, replacement in zip(found, original):
        translated = translated.replace(token, replacement, 1)
    return translated


def chunk(strings: list[str], limit: int = 1400) -> list[list[str]]:
    batches: list[list[str]] = []
    current: list[str] = []
    size = 0
    for value in strings:
        cost = len(urllib.parse.quote_plus(value)) + 4
        if current and size + cost > limit:
            batches.append(current)
            current = []
            size = 0
        current.append(value)
        size += cost
    if current:
        batches.append(current)
    return batches


def translate_all(strings: list[str], target: str) -> dict[str, str]:
    result: dict[str, str] = {}
    for batch in chunk(strings):
        translations = translate_batch(batch, target)
        for source, translated in zip(batch, translations):
            result[source] = restore_placeholders(source, translated)
        time.sleep(0.35)
    return result


def dart_string(value: str) -> str:
    escaped = (
        value.replace("\\", "\\\\")
        .replace("$", "\\$")
        .replace("'", "\\'")
        .replace("\n", "\\n")
        .replace("\t", "\\t")
    )
    return f"'{escaped}'"


def main() -> int:
    keys = collect_keys()
    languages = collect_languages()
    if not keys:
        print("No tr() keys found", file=sys.stderr)
        return 1

    targets = [(code, rtl) for code, rtl in languages if code != "en"]
    translate_keys = [k for k in keys if k not in VERBATIM]

    print(f"Extracted {len(keys)} keys for {len(languages)} languages")

    catalog: dict[str, dict[str, str]] = {"en": {k: k for k in keys}}
    for index, (code, _rtl) in enumerate(targets, 1):
        print(f"[{index}/{len(targets)}] translating {code} …", flush=True)
        translated = translate_all(translate_keys, code)
        for key in VERBATIM:
            if key in keys:
                translated[key] = key
        for key, value in OVERRIDES.get(code, {}).items():
            if key in keys:
                translated[key] = value
        catalog[code] = translated

    lines = [
        "/// Generated translation catalog. Do not edit by hand.",
        "///",
        "/// English is the source language and falls back to the key itself. Every",
        "/// other entry maps English source strings to the target language.",
        "///",
        "/// Regenerate with: python3 scripts/generate_translations.py",
        "const Map<String, Map<String, String>> translations = {",
    ]
    for code, entries in catalog.items():
        if code == "en":
            lines.append("  'en': <String, String>{},")
            continue
        lines.append(f"  '{code}': <String, String>{{")
        for key in keys:
            value = entries.get(key, key)
            lines.append(f"    {dart_string(key)}: {dart_string(value)},")
        lines.append("  },")
    lines.append("};")
    lines.append("")

    OUT.write_text("\n".join(lines), encoding="utf-8")
    print(f"Wrote {OUT} ({OUT.stat().st_size:,} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
