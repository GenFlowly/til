"""Tests for translate_catalog.py against a stub LibreTranslate. Run: python3 -m unittest discover scripts"""
import contextlib
import copy
import io
import json
import os
import pathlib
import sys
import tempfile
import threading
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

sys.path.insert(0, os.path.dirname(__file__))
import translate_catalog as tc  # noqa: E402


class Stub:
    """A LibreTranslate that answers with a function of the text, and records what it was sent. `drops` requests are
    cut off without an answer first, as when the server is killed mid-request."""

    def __init__(self, answer, languages=("es", "de", "ja", "pb"), drops=0):
        self.answer = answer
        self.languages = list(languages)
        self.sent = []
        self.drops = drops
        stub = self

        class Handler(BaseHTTPRequestHandler):
            def log_message(self, *args):
                pass

            def _reply(self, body):
                data = json.dumps(body).encode()
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)

            def do_GET(self):
                self._reply([{"code": c, "name": c} for c in ["en"] + stub.languages])

            def do_POST(self):
                body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
                if stub.drops:
                    stub.drops -= 1
                    self.close_connection = True
                    return
                stub.sent.append(body)
                self._reply({"translatedText": [stub.answer(q, body["target"]) for q in body["q"]]})

        self.server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.url = f"http://127.0.0.1:{self.server.server_port}"

    def texts(self):
        return [q for body in self.sent for q in body["q"]]

    def close(self):
        self.server.shutdown()
        self.server.server_close()


def catalog(strings):
    return {"sourceLanguage": "en", "strings": strings, "version": "1.0"}


def plural(one, other, state="translated"):
    return {"variations": {"plural": {"one": {"stringUnit": {"state": state, "value": one}},
                                      "other": {"stringUnit": {"state": state, "value": other}}}}}


FIXTURE = catalog({
    "": {"shouldTranslate": False},
    "Settings": {},
    "Old copy": {"extractionState": "stale"},
    "Reviewed": {"localizations": {"es": {"stringUnit": {"state": "translated", "value": "Revisado a mano"}}}},
    "If %@, I will %@.": {"localizations": {"en": {"stringUnit": {"state": "new", "value": "If %1$@, I will %2$@."}}}},
    "%@ of %@": {},
    "%lld days restored from iCloud": {"localizations": {"en": plural("%lld day restored from iCloud", "%lld days restored from iCloud")}},
    "%lld %@ minutes": {"localizations": {"en": {
        "stringUnit": {"state": "translated", "value": "%#@minutes@"},
        "substitutions": {"minutes": {"argNum": 1, "formatSpecifier": "lld",
                                      **plural("%2$@ minute", "%2$@ minutes")}}}}},
    "Half done": {"localizations": {"es": {"stringUnit": {"state": "new", "value": ""}}}},
})


def spanish(text, target):
    """Swaps the first two tokens and tags every word, the way a real model reorders a sentence."""
    words = text.replace("XQ0Z", "@@A").replace("XQ1Z", "XQ0Z").replace("@@A", "XQ1Z")
    return f"{target}: {words}"


class Run:
    def __init__(self, strings=FIXTURE, answer=spanish, **stub):
        self.stub = Stub(answer, **stub)
        self.dir = tempfile.TemporaryDirectory()
        self.path = os.path.join(self.dir.name, "Localizable.xcstrings")
        self.github = os.path.join(self.dir.name, "github_output")
        with open(self.path, "w", encoding="utf-8") as f:
            f.write(tc.dump(copy.deepcopy(strings)))

    def __call__(self, *args, glossary=None):
        out = io.StringIO()
        os.environ["GITHUB_OUTPUT"] = self.github
        path = ""
        if glossary is not None:
            path = os.path.join(self.dir.name, "glossary.json")
            with open(path, "w", encoding="utf-8") as f:
                json.dump(glossary, f)
        with contextlib.redirect_stdout(out):
            code = tc.main([self.path, "--url", self.stub.url, "--glossary", path, *args])
        self.printed = out.getvalue()
        return code

    @property
    def strings(self):
        return tc.load(self.path)["strings"]

    @property
    def outputs(self):
        with open(self.github) as f:
            return dict(line.strip().split("=", 1) for line in f if "=" in line)

    def close(self):
        self.stub.close()
        self.dir.cleanup()
        os.environ.pop("GITHUB_OUTPUT", None)


class TranslateCatalogTests(unittest.TestCase):
    def run_with(self, *args, **kwargs):
        run = Run(**kwargs)
        self.addCleanup(run.close)
        return run

    def value(self, strings, key, language):
        return strings[key]["localizations"][language]["stringUnit"]

    def test_only_missing_translations_are_sent_and_marked_for_review(self):
        run = self.run_with()
        self.assertEqual(run("--only", "es"), 0)
        sent = run.stub.texts()
        self.assertTrue(any("Settings" in q for q in sent))
        self.assertFalse(any("Reviewed" in q or "Old copy" in q for q in sent), "existing and stale keys are not sent")
        self.assertEqual(self.value(run.strings, "Settings", "es"), {"state": "needs_review", "value": "es: Settings"})
        self.assertEqual(self.value(run.strings, "Reviewed", "es"), {"state": "translated", "value": "Revisado a mano"})
        self.assertNotIn("localizations", run.strings["Old copy"])
        self.assertNotIn("localizations", run.strings[""])
        self.assertEqual(self.value(run.strings, "Half done", "es")["state"], "needs_review", "an empty or new one is filled")

    def test_placeholders_survive_a_model_that_reorders_them(self):
        run = self.run_with()
        run("--only", "es")
        self.assertEqual(self.value(run.strings, "If %@, I will %@.", "es")["value"], "es: If %2$@, I will %1$@.")
        self.assertEqual(self.value(run.strings, "%@ of %@", "es")["value"], "es: %2$@ of %1$@",
                         "two unnumbered placeholders are numbered, so the swap keeps their meaning")

    def test_plurals_and_substitutions_are_translated_form_by_form(self):
        run = self.run_with()
        run("--only", "de")
        forms = run.strings["%lld days restored from iCloud"]["localizations"]["de"]["variations"]["plural"]
        self.assertEqual(forms["one"]["stringUnit"]["value"], "de: %lld day restored from iCloud")
        self.assertEqual(forms["other"]["stringUnit"]["value"], "de: %lld days restored from iCloud")
        minutes = run.strings["%lld %@ minutes"]["localizations"]["de"]
        self.assertEqual(minutes["stringUnit"]["value"], "%#@minutes@", "the substitution token is copied, not sent")
        sub = minutes["substitutions"]["minutes"]
        self.assertEqual((sub["argNum"], sub["formatSpecifier"]), (1, "lld"))
        self.assertEqual(sub["variations"]["plural"]["one"]["stringUnit"]["value"], "de: %2$@ minute")
        self.assertFalse(any("#@minutes@" in q for q in run.stub.texts()))

    def test_a_lost_placeholder_moves_on_to_the_next_encoding(self):
        def drops_letters(text, target):
            return text.replace("XQ0Z", "") if "XQ0Z" in text else f"ok {text}"
        run = self.run_with(answer=drops_letters)
        run("--only", "es")
        self.assertEqual(self.value(run.strings, "If %@, I will %@.", "es")["value"], "ok If %1$@, I will %2$@.")

    def test_when_nothing_keeps_the_placeholders_the_english_stays_for_review(self):
        def loses_everything(text, target):
            return "Ninguno"
        run = self.run_with(answer=loses_everything)
        self.assertEqual(run("--only", "es"), 0, "one bad string doesn't stop the build")
        self.assertEqual(self.value(run.strings, "Saved" if "Saved" in run.strings else "If %@, I will %@.", "es"),
                         {"state": "needs_review", "value": "If %1$@, I will %2$@."})
        self.assertEqual(self.value(run.strings, "Settings", "es")["value"], "Ninguno", "a plain one still translates")
        self.assertIn("::warning::No safe translation", run.printed)
        self.assertIn("If %@, I will %@.", run.printed)

    def test_answers_that_are_not_translations_are_refused(self):
        bad = {"(中文(简体) )": lambda t: f"{t} (中文(简体) )", "words lost": lambda t: "XQ0Z" if "XQ0Z" in t else t,
               "runaway": lambda t: t + "_" * 300}
        for name, garble in bad.items():
            with self.subTest(name):
                source = "Saved · %@"
                encoded, pairs = tc.encode(source, "letters")
                self.assertIsNone(tc.decode(garble(encoded), pairs, source))
        encoded, pairs = tc.encode("Saved · %@", "letters")
        self.assertEqual(tc.decode("Guardado · XQ0Z", pairs, "Saved · %@"), "Guardado · %@")

    def test_brands_and_line_breaks_are_kept(self):
        source = "iCloud is off for TIL.\nTurn it on on this iPhone."
        encoded, pairs = tc.encode(source, "letters")
        self.assertNotIn("iCloud", encoded)
        self.assertEqual(tc.decode(encoded.replace("is off for", "está apagado para"), pairs, source),
                         "iCloud está apagado para TIL.\nTurn it on on this iPhone.")

    def test_only_touches_the_languages_named(self):
        run = self.run_with()
        run("--only", "es")
        self.assertNotIn("de", run.strings["Settings"]["localizations"])
        self.assertEqual({b["target"] for b in run.stub.sent}, {"es"})

    def test_a_language_the_server_lacks_is_skipped_with_a_warning(self):
        run = self.run_with(languages=("es",))
        self.assertEqual(run("--only", "es,fr"), 0)
        self.assertIn("no model for fr", run.printed)
        self.assertNotIn("fr", run.strings["Settings"]["localizations"])
        self.assertIn("es", run.strings["Settings"]["localizations"])

    def test_dry_run_counts_writes_nothing_and_tells_the_workflow(self):
        run = self.run_with()
        before = pathlib.Path(run.path).read_text()
        self.assertEqual(run("--only", "es,de", "--dry-run"), 0)
        self.assertEqual(pathlib.Path(run.path).read_text(), before)
        self.assertEqual(run.stub.sent, [])
        self.assertEqual(run.outputs["needed"], "true")
        self.assertEqual(run.outputs["missing"], str(2 * 7 - 1), "seven per language, less Reviewed in Spanish")

    def test_a_second_run_finds_nothing_to_do_and_changes_no_byte(self):
        run = self.run_with()
        run("--only", "es,de")
        after = pathlib.Path(run.path).read_text()
        run.stub.sent.clear()
        os.remove(run.github)
        run("--only", "es,de")
        self.assertEqual(pathlib.Path(run.path).read_text(), after)
        self.assertEqual(run.stub.sent, [])
        self.assertEqual(run.outputs["needed"], "false")

    def test_the_file_keeps_xcodes_layout(self):
        text = tc.dump(catalog({"b": {}, "a": {"comment": "x"}}))
        self.assertEqual(text, '{\n  "sourceLanguage" : "en",\n  "strings" : {\n    "a" : {\n      "comment" : "x"\n    },\n'
                               '    "b" : {\n\n    }\n  },\n  "version" : "1.0"\n}\n'.replace("{\n\n    }", "{}"))

    def test_a_dropped_request_is_tried_again_and_each_language_is_saved_as_it_finishes(self):
        waits = tc.RETRY_WAITS
        tc.RETRY_WAITS = (0, 0)
        self.addCleanup(setattr, tc, "RETRY_WAITS", waits)
        run = self.run_with(drops=2)
        self.assertEqual(run("--only", "es,de"), 0)
        self.assertIn("trying again", run.printed)
        self.assertIn("es", run.strings["Settings"]["localizations"])

        saved = []
        catalog = copy.deepcopy(FIXTURE)
        server = tc.LibreTranslate(run.stub.url)
        tc.fill(catalog, tc.plan(catalog, ["es", "de"]), server, log=lambda line: None,
                save=lambda c: saved.append(sorted(c["strings"]["Settings"].get("localizations", {}))))
        self.assertEqual(saved, [["es"], ["de", "es"]], "saved once per language, in the order given")

    def test_the_glossary_replaces_machine_translations_and_never_a_reviewed_one(self):
        glossary = {"_comment": "ignored", "Settings": {"es": "Ajustes", "de": "Einstellungen"},
                    "Reviewed": {"es": "No debe ganar"}, "%lld days restored from iCloud": {"es": "plural, not applied"}}
        run = self.run_with()
        run("--only", "es", glossary={})
        self.assertEqual(self.value(run.strings, "Settings", "es")["state"], "needs_review")

        self.assertEqual(run("--only", "es", "--dry-run", glossary=glossary), 0)
        self.assertIn("1 reviewed translations from the glossary to apply", run.printed)
        self.assertEqual(run.outputs["needed"], "true", "a pending glossary entry starts the translate job")
        self.assertEqual(self.value(run.strings, "Settings", "es")["state"], "needs_review", "a dry run writes nothing")

        run.stub.sent.clear()
        run("--only", "es", glossary=glossary)
        self.assertEqual(self.value(run.strings, "Settings", "es"), {"state": "translated", "value": "Ajustes"})
        self.assertEqual(self.value(run.strings, "Reviewed", "es"), {"state": "translated", "value": "Revisado a mano"},
                         "a translation a person corrected in the catalog wins over the glossary")
        self.assertNotIn("de", run.strings["Settings"]["localizations"], "--only still holds")
        self.assertEqual(run.stub.sent, [], "nothing left for LibreTranslate")

        os.remove(run.github)
        run("--only", "es", "--dry-run", glossary=glossary)
        self.assertEqual(run.outputs["needed"], "false", "applied once, then nothing to do")

    def test_a_new_language_takes_the_glossary_before_the_model(self):
        run = self.run_with()
        run("--only", "de", glossary={"Settings": {"de": "Einstellungen"}})
        self.assertEqual(self.value(run.strings, "Settings", "de"), {"state": "translated", "value": "Einstellungen"})
        self.assertFalse(any(q.endswith("Settings") for q in run.stub.texts()), "never sent to the model")

    def test_the_shipped_glossary_covers_only_catalog_languages(self):
        glossary = tc.load_glossary(tc.GLOSSARY)
        self.assertGreater(len(glossary), 20)
        for key, translations in glossary.items():
            self.assertTrue(set(translations) <= set(tc.LANGUAGES), key)
            self.assertTrue(all(v.strip() for v in translations.values()), key)

    def test_every_language_has_a_code_libretranslate_knows(self):
        self.assertEqual(len(tc.LANGUAGES), 32)
        self.assertEqual(tc.LANGUAGES["pt-BR"], "pb")
        self.assertEqual(tc.LANGUAGES["zh-Hant"], "zt")


if __name__ == "__main__":
    unittest.main()
