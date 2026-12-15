#!/usr/bin/env python3
"""Fill in missing translations in an Xcode String Catalog with LibreTranslate.

Only what is missing is sent: a key a language has no translation for, or one Xcode marked `new`. Every translation
that exists, reviewed or not, is left exactly as it is, so a run after a copy change translates that change and
nothing else. Results are marked `needs_review`, which Xcode shows as unreviewed.

    scripts/translate_catalog.py TIL/Localizable.xcstrings --dry-run      # count what is missing, no server needed
    scripts/translate_catalog.py TIL/Localizable.xcstrings                # translate it (LIBRETRANSLATE_URL)
    scripts/translate_catalog.py --lt-codes                               # LT_LOAD_ONLY for the server

Reviewed translations in scripts/glossary.json go in first, as `translated`, over any machine translation (never over
one a person corrected in the catalog), so a short word the model gets wrong is fixed once for every run.

Placeholders (%@, %lld, %1$@), brand names and line breaks are swapped for tokens before a string is sent and put
back after. Models keep different tokens best in different languages, so each string goes through a cascade of
encodings and the first answer that keeps every token exactly once, isn't still English and isn't runaway output
wins. When none does, the English is written, marked `needs_review`, and reported, so the app shows English for that
one string (as it would anyway) and the next run doesn't retry it.
"""
from __future__ import annotations

import argparse
import http.client
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request

# App Store languages an app bundle tells apart, as the catalog names them, with LibreTranslate's code for each.
# en-GB/AU/CA, fr-CA and es-MX fall back to en, fr and es. Croatian is on the App Store list but LibreTranslate has
# no model for it.
LANGUAGES = {
    "ar": "ar", "ca": "ca", "cs": "cs", "da": "da", "de": "de", "el": "el", "es": "es", "fi": "fi", "fr": "fr",
    "he": "he", "hi": "hi", "hu": "hu", "id": "id", "it": "it", "ja": "ja", "ko": "ko", "ms": "ms", "nb": "nb",
    "nl": "nl", "pl": "pl", "pt-BR": "pb", "pt-PT": "pt", "ro": "ro", "ru": "ru", "sk": "sk", "sv": "sv",
    "th": "th", "tr": "tr", "uk": "uk", "vi": "vi", "zh-Hans": "zh", "zh-Hant": "zt",
}
SOURCE = "en"
REVIEW = "needs_review"

SPECIFIER = re.compile(r"%(?:(\d+)\$)?(#@[A-Za-z0-9_]+@|lld|ld|lu|llu|d|i|u|@|f|\.\d+f|%)")
BRANDS = ("iCloud", "iPhone", "TIL")
PROTECTED = re.compile("|".join([SPECIFIER.pattern, r"\*\*", r"\n"] + [rf"\b{b}\b" for b in BRANDS]))
NUMBERS = ("7", "23", "41", "58", "96")
# Waits between attempts when the server drops a request. LibreTranslate keeps every language it has used in memory,
# so with many languages a small machine kills it partway; with a restart policy it is back within a minute, empty.
RETRY_WAITS = (5, 10, 20, 30, 30, 30, 30)


class TranslationError(RuntimeError):
    pass


# ---- What a key needs ------------------------------------------------------------------------------------------

def source_localization(key: str, entry: dict) -> dict:
    """The English localization, or a plain one made from the key when the catalog stores none."""
    english = entry.get("localizations", {}).get(SOURCE)
    if english:
        return english
    return {"stringUnit": {"state": "translated", "value": key}}


def translatable(key: str, entry: dict) -> bool:
    return bool(key.strip()) and entry.get("shouldTranslate", True) and entry.get("extractionState") != "stale"


def units(node):
    """Every stringUnit in a localization, variations and substitutions included."""
    if isinstance(node, dict):
        if "stringUnit" in node:
            yield node["stringUnit"]
        for name in ("variations", "substitutions"):
            for child in node.get(name, {}).values():
                yield from units(child)
        if not {"stringUnit", "variations", "substitutions"} & node.keys():
            for child in node.values():
                yield from units(child)


def missing(entry: dict, language: str) -> bool:
    target = entry.get("localizations", {}).get(language)
    if not target:
        return True
    found = list(units(target))
    return not found or any(u.get("state") == "new" or not u.get("value") for u in found)


def plan(catalog: dict, languages: list[str]) -> dict[str, list[str]]:
    """Keys that need a translation, per language."""
    todo = {}
    for language in languages:
        keys = [k for k, e in sorted(catalog["strings"].items()) if translatable(k, e) and missing(e, language)]
        if keys:
            todo[language] = keys
    return todo


# ---- Glossary ----------------------------------------------------------------------------------------------------

GLOSSARY = os.path.join(os.path.dirname(os.path.abspath(__file__)), "glossary.json")


def load_glossary(path: str | None) -> dict[str, dict[str, str]]:
    if not path or not os.path.exists(path):
        return {}
    with open(path, encoding="utf-8") as f:
        return {k: v for k, v in json.load(f).items() if not k.startswith("_")}


def machine_made(entry: dict, language: str) -> bool:
    """True when nobody has reviewed this language's translation: missing, new, empty or needs_review."""
    target = entry.get("localizations", {}).get(language)
    if not target:
        return True
    return all(u.get("state") in ("new", "needs_review") or not u.get("value") for u in units(target))


def glossary_pending(catalog: dict, glossary: dict, languages: list[str]) -> list[tuple[str, str]]:
    """(key, language) pairs the glossary would change."""
    pending = []
    for key, translations in sorted(glossary.items()):
        entry = catalog["strings"].get(key)
        if entry is None or not translatable(key, entry) or "variations" in source_localization(key, entry):
            continue
        for language, value in sorted(translations.items()):
            if language not in languages or not machine_made(entry, language):
                continue
            current = entry.get("localizations", {}).get(language, {}).get("stringUnit", {})
            if current != {"state": "translated", "value": value}:
                pending.append((key, language))
    return pending


def apply_glossary(catalog: dict, glossary: dict, languages: list[str]) -> int:
    pending = glossary_pending(catalog, glossary, languages)
    for key, language in pending:
        catalog["strings"][key].setdefault("localizations", {})[language] = {
            "stringUnit": {"state": "translated", "value": glossary[key][language]}}
    return len(pending)


# ---- Placeholders ------------------------------------------------------------------------------------------------

def positional(text: str) -> str:
    """"%@ of %@" → "%1$@ of %2$@", so a translation may reorder them. A lone or already numbered one stays."""
    found = [m for m in SPECIFIER.finditer(text) if m.group(2) != "%" and not m.group(2).startswith("#@")]
    if len(found) < 2 or any(m.group(1) for m in found):
        return text
    out, last = [], 0
    for index, m in enumerate(found, start=1):
        out += [text[last:m.start()], f"%{index}${m.group(2)}"]
        last = m.end()
    return "".join(out + [text[last:]])


def protected(text: str) -> list[str]:
    return [m.group(0) for m in PROTECTED.finditer(text)]


def token_for(style: str, index: int, original: str) -> str:
    if style == "numbers":
        is_count = SPECIFIER.fullmatch(original) and SPECIFIER.fullmatch(original).group(2) in ("lld", "ld", "d", "i", "lu", "llu", "u")
        return NUMBERS[index % len(NUMBERS)] if is_count and index < len(NUMBERS) else f"XQ{index}Z"
    return {"brackets": f"[{index}]", "letters": f"XQ{index}Z", "hashes": f"#{index + 1}#"}[style]


STYLES = ("numbers", "brackets", "letters", "hashes", "raw")


def encode(text: str, style: str) -> tuple[str, list[tuple[str, str]]]:
    """The text with each protected piece swapped for a token, and the (token, original) pairs to put back."""
    if style == "raw":
        return text, [(p, p) for p in protected(text)]
    pairs, out, last = [], [], 0
    for index, m in enumerate(PROTECTED.finditer(text)):
        token = token_for(style, index, m.group(0))
        if token in text:  # a number the text already holds can't stand in for a placeholder
            token = f"XQ{index}Z"
        pairs.append((token, m.group(0)))
        # A line break as a word of its own, or the model reads "XQ3ZNext" as one word.
        out += [text[last:m.start()], f" {token} " if m.group(0) == "\n" else token]
        last = m.end()
    return "".join(out + [text[last:]]), pairs


def decode(translated: str, pairs: list[tuple[str, str]], source: str) -> str | None:
    """The translation with the originals put back, or None when it lost, doubled or garbled a token, or came back
    as something other than a translation."""
    if not translated or not translated.strip():
        return None
    if len(translated) > 3 * len(source) + 24 or re.search(r"(.)\1{9,}", translated):
        return None
    for token, _ in pairs:
        if translated.count(token) != 1:
            return None
    out = translated
    for token, original in pairs:
        if original == "\n" and token != original:
            out = re.sub(rf"[ \t]*{re.escape(token)}[ \t]*", "\n", out, count=1)
        elif token != original:
            out = out.replace(token, original, 1)
    # Brackets the English hasn't: a model's note to itself, such as "(中文(简体) )".
    if any(b in out and b not in source for b in "()（）[]{}"):
        return None
    # Words in, words out: "Saved · %@" must not come back as "%@".
    if re.search(r"\w", strip_protected(source)) and not re.search(r"\w", strip_protected(out)):
        return None
    if source == source.strip():
        out = out.strip()
    if out.endswith(".") and not source.endswith(".") and not source.endswith("…"):
        out = out[:-1]
    return out


def strip_protected(text: str) -> str:
    return PROTECTED.sub("", text)


def still_english(translated: str, source: str) -> bool:
    words = strip_protected(source)
    return translated == source and bool(re.search(r"[A-Za-z]{3,}", words))


# ---- LibreTranslate ----------------------------------------------------------------------------------------------

class LibreTranslate:
    def __init__(self, url: str, api_key: str | None = None, batch: int = 40):
        self.url = url.rstrip("/")
        self.api_key = api_key
        self.batch = batch
        self.requests = 0

    def _call(self, path: str, payload: dict | None = None):
        data = None
        if payload is not None:
            if self.api_key:
                payload = dict(payload, api_key=self.api_key)
            data = json.dumps(payload).encode()
        for attempt in range(len(RETRY_WAITS) + 1):
            try:
                request = urllib.request.Request(self.url + path, data=data, headers={"Content-Type": "application/json"})
                with urllib.request.urlopen(request, timeout=180) as response:
                    self.requests += 1
                    return json.load(response)
            except (urllib.error.URLError, http.client.HTTPException, OSError, ValueError) as error:
                if attempt == len(RETRY_WAITS):
                    raise TranslationError(f"LibreTranslate at {self.url} failed: {error}") from error
                print(f"  LibreTranslate didn't answer ({error.__class__.__name__}); trying again in {RETRY_WAITS[attempt]} s",
                      flush=True)
                time.sleep(RETRY_WAITS[attempt])

    def languages(self) -> set[str]:
        return {entry["code"] for entry in self._call("/languages")}

    def translate(self, texts: list[str], target: str) -> list[str]:
        out = []
        for start in range(0, len(texts), self.batch):
            chunk = texts[start:start + self.batch]
            reply = self._call("/translate", {"q": chunk, "source": SOURCE, "target": target, "format": "text"})
            translated = reply.get("translatedText")
            if not isinstance(translated, list) or len(translated) != len(chunk):
                raise TranslationError(f"LibreTranslate answered {len(chunk)} strings with {translated!r}")
            out += translated
        return out


def translate_all(texts: list[str], target: str, server: LibreTranslate) -> tuple[list[str], list[int]]:
    """Each text translated through the cascade. Returns the results and the indexes that kept their English."""
    results: list[str | None] = [None] * len(texts)
    pending = list(range(len(texts)))
    for style in STYLES:
        if not pending:
            break
        encoded = [encode(texts[i], style) for i in pending]
        replies = server.translate([e for e, _ in encoded], target)
        still = []
        for i, (_, pairs), reply in zip(pending, encoded, replies):
            decoded = decode(reply, pairs, texts[i])
            if decoded is None or (still_english(decoded, texts[i]) and style != STYLES[-1]):
                still.append(i)
            else:
                results[i] = decoded
        pending = still
    for i in pending:
        results[i] = texts[i]
    return results, pending


# ---- Building a translation ---------------------------------------------------------------------------------------

def sources(english: dict, top_level: bool = True) -> list[str]:
    """The English texts of a localization in walk order, made positional where that is safe."""
    found = []
    if "stringUnit" in english:
        value = english["stringUnit"]["value"]
        if not (top_level and "substitutions" in english):
            found.append(positional(value) if "substitutions" not in english else value)
    for kind in english.get("variations", {}).values():
        for form in kind.values():
            found += sources(form, False)
    for substitution in english.get("substitutions", {}).values():
        found += sources(substitution, False)
    return found


def rebuild(english: dict, texts: iter, top_level: bool = True) -> dict:
    """A copy of the English localization with every text replaced, in the order `sources` listed them."""
    target = {}
    if "stringUnit" in english:
        value = english["stringUnit"]["value"]
        if top_level and "substitutions" in english:
            target["stringUnit"] = {"state": REVIEW, "value": value}
        else:
            target["stringUnit"] = {"state": REVIEW, "value": next(texts)}
    if "variations" in english:
        target["variations"] = {kind: {name: rebuild(form, texts, False) for name, form in forms.items()}
                                for kind, forms in english["variations"].items()}
    if "substitutions" in english:
        target["substitutions"] = {}
        for name, substitution in english["substitutions"].items():
            built = rebuild(substitution, texts, False)
            for field in ("argNum", "formatSpecifier"):
                if field in substitution:
                    built[field] = substitution[field]
            target["substitutions"][name] = built
    return target


def fill(catalog: dict, todo: dict[str, list[str]], server: LibreTranslate, log=print,
         save=lambda catalog: None) -> tuple[int, list[str]]:
    """Writes the translations into `catalog`, calling `save` after each language, so a run cut short keeps what it
    finished and the next one carries on. Returns how many key/language pairs were written and the ones that kept
    their English."""
    written, kept_english = 0, []
    for language, keys in todo.items():
        englishes = {k: source_localization(k, catalog["strings"][k]) for k in keys}
        texts, owners = [], []
        for key in keys:
            for text in sources(englishes[key]):
                texts.append(text)
                owners.append(key)
        results, failed = translate_all(texts, LANGUAGES[language], server)
        failed_keys = {owners[i] for i in failed}
        stream = iter(results)
        for key in keys:
            localization = rebuild(englishes[key], stream)
            catalog["strings"][key].setdefault("localizations", {})[language] = localization
            written += 1
        for key in sorted(failed_keys):
            kept_english.append(f"{language}: {key}")
        save(catalog)
        log(f"  {language}: {len(keys)} strings" + (f", {len(failed_keys)} kept in English" if failed_keys else ""))
    return written, kept_english


# ---- Files ---------------------------------------------------------------------------------------------------------

def load(path: str) -> dict:
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def dump(catalog: dict) -> str:
    """Xcode's own layout, so a run changes only the lines it means to."""
    return json.dumps(catalog, ensure_ascii=False, indent=2, sort_keys=True, separators=(",", " : ")) + "\n"


def output(name: str, value) -> None:
    path = os.environ.get("GITHUB_OUTPUT")
    if path:
        with open(path, "a", encoding="utf-8") as f:
            f.write(f"{name}={value}\n")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("catalog", nargs="?", default="TIL/Localizable.xcstrings")
    parser.add_argument("--dry-run", action="store_true", help="count what is missing; contact no server, write nothing")
    parser.add_argument("--only", help="comma-separated catalog codes, such as es,de")
    parser.add_argument("--url", default=os.environ.get("LIBRETRANSLATE_URL") or "http://localhost:5000")
    parser.add_argument("--api-key", default=os.environ.get("LIBRETRANSLATE_API_KEY") or None)
    parser.add_argument("--lt-codes", action="store_true", help="print LibreTranslate's codes for LT_LOAD_ONLY and stop")
    parser.add_argument("--glossary", default=GLOSSARY, help="reviewed translations to apply first; '' for none")
    args = parser.parse_args(argv)

    if args.lt_codes:
        print(",".join([SOURCE] + sorted(set(LANGUAGES.values()))))
        return 0

    languages = list(LANGUAGES)
    if args.only:
        wanted = [c.strip() for c in args.only.split(",") if c.strip()]
        unknown = [c for c in wanted if c not in LANGUAGES]
        if unknown:
            parser.error(f"not in the language list: {', '.join(unknown)}")
        languages = wanted

    catalog = load(args.catalog)
    glossary = load_glossary(args.glossary)
    if args.dry_run:
        reviewed = len(glossary_pending(catalog, glossary, languages))
    else:
        reviewed = apply_glossary(catalog, glossary, languages)
        if reviewed:
            with open(args.catalog, "w", encoding="utf-8") as f:
                f.write(dump(catalog))
    if reviewed:
        print(f"{reviewed} reviewed translations from the glossary" + (" to apply" if args.dry_run else " applied"))
    todo = plan(catalog, languages)
    pairs = sum(len(keys) for keys in todo.values())
    print(f"{pairs} missing translations in {len(todo)} languages" + (":" if todo else ""))
    for language, keys in todo.items():
        print(f"  {language}: {len(keys)}")
    output("needed", "true" if pairs or (reviewed and args.dry_run) else "false")
    output("missing", pairs)
    if args.dry_run or not pairs:
        output("translated", reviewed if not args.dry_run else 0)
        return 0

    server = LibreTranslate(args.url, args.api_key)
    available = server.languages()
    for language in [l for l in todo if LANGUAGES[l] not in available]:
        print(f"::warning::LibreTranslate at {args.url} has no model for {language} ({LANGUAGES[language]}); skipped")
        del todo[language]

    def save(catalog):
        with open(args.catalog, "w", encoding="utf-8") as f:
            f.write(dump(catalog))

    print("Translating:", flush=True)
    written, kept_english = fill(catalog, todo, server, log=lambda line: print(line, flush=True), save=save)
    for item in kept_english:
        print(f"::warning::No safe translation, kept in English for review — {item}")
    print(f"Wrote {written} translations, {len(kept_english)} kept in English, {server.requests} requests.")
    output("translated", written + reviewed)
    return 0


if __name__ == "__main__":
    sys.exit(main())
