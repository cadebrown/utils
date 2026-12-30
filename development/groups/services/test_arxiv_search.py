"""Exercise the CLI without sending queries to arXiv."""

import io
import json
import unittest
from contextlib import redirect_stderr, redirect_stdout
from unittest.mock import patch
from urllib.parse import parse_qs, urlsplit

import arxiv_search


def feed(entry):
    return f'<feed xmlns="http://www.w3.org/2005/Atom">{entry}</feed>'.encode()


class SearchTests(unittest.TestCase):
    def run_search(self, data, *args):
        output = io.StringIO()
        with (
            patch("sys.argv", ["arxiv-search", *args]),
            patch("arxiv_search.urlopen", return_value=io.BytesIO(data)) as request,
            redirect_stdout(output),
        ):
            arxiv_search.main()
        request.assert_called_once()
        url = urlsplit(request.call_args.args[0].full_url)
        self.assertEqual(
            (url.scheme, url.netloc, url.path),
            ("https", "export.arxiv.org", "/api/query"),
        )
        return parse_qs(url.query), json.loads(output.getvalue())

    def test_query(self):
        query = 'ti:"cats & dogs" AND cat:cs.LO'
        data = feed("""<entry><id>https://arxiv.org/abs/0000.00000v1</id>
            <title>Cats\n  &amp; dogs</title><author><name>Example Author</name></author>
            <published>2020-01-01</published><summary>A sample.</summary></entry>""")
        params, rows = self.run_search(data, query, "--limit", "1")
        self.assertEqual(params, {"search_query": [query], "max_results": ["1"]})
        self.assertEqual(rows[0]["title"], "Cats & dogs")
        self.assertEqual(rows[0]["authors"], ["Example Author"])

    def test_id_and_empty_result(self):
        params, rows = self.run_search(feed(""), "--id", "0000.00000v1")
        self.assertEqual(params["id_list"], ["0000.00000v1"])
        self.assertEqual(rows, [])

    def test_bad_response(self):
        error = feed(
            "<entry><id>https://arxiv.org/api/errors#bad</id><summary>Bad ID</summary></entry>"
        )
        for data in [error, b"<html/>", b"<feed", feed("<entry/>")]:
            with self.subTest(data=data), self.assertRaises(SystemExit):
                self.run_search(data, "example")

    def test_invalid_input_never_connects(self):
        for args in [(" ",), ("query", "--limit", "0"), ("query", "--limit", "21")]:
            with (
                patch("arxiv_search.urlopen") as request,
                patch("sys.argv", ["arxiv-search", *args]),
                redirect_stderr(io.StringIO()),
                self.assertRaises(SystemExit) as error,
            ):
                arxiv_search.main()
            self.assertEqual(error.exception.code, 2)
            request.assert_not_called()


if __name__ == "__main__":
    unittest.main()
