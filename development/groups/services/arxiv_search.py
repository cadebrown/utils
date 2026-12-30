"""Query the arXiv Atom API once and print a JSON array of paper metadata."""

import argparse
import json
import sys
import xml.etree.ElementTree as ET
from http.client import HTTPException
from urllib.parse import urlencode
from urllib.request import Request, urlopen

ATOM = "{http://www.w3.org/2005/Atom}"


def papers(data):
    feed = ET.fromstring(data)
    if feed.tag != ATOM + "feed":
        raise ValueError("expected an Atom feed")
    for entry in feed.findall(ATOM + "entry"):
        fields = {
            key: " ".join(entry.findtext(ATOM + key, "").split())
            for key in ("id", "title", "published", "summary")
        }
        # arXiv can return an error entry inside an HTTP 200 response.
        if "/api/errors" in fields["id"]:
            raise ValueError(fields["summary"] or "arXiv rejected the query")
        if not fields["id"] or not fields["title"]:
            raise ValueError("incomplete paper metadata")
        fields["authors"] = [
            author.findtext(ATOM + "name", "")
            for author in entry.findall(ATOM + "author")
        ]
        yield fields


def main():
    parser = argparse.ArgumentParser(
        prog="arxiv-search",
        description=__doc__,
        epilog="Use one connection at a time and wait three seconds between queries.",
    )
    parser.add_argument("query", help="arXiv expression, e.g. 'ti:proof AND cat:cs.LO'")
    parser.add_argument(
        "--limit", type=int, default=5, help="number of results, 1–20 (default 5)"
    )
    parser.add_argument(
        "--id", action="store_true", help="interpret query as an arXiv ID"
    )
    args = parser.parse_args()
    if not args.query.strip() or not 1 <= args.limit <= 20:
        parser.error("provide a nonempty query and a limit from 1 to 20")
    key = "id_list" if args.id else "search_query"
    params = urlencode({key: args.query, "max_results": args.limit})
    request = Request(
        "https://export.arxiv.org/api/query?" + params,
        headers={"User-Agent": "arxiv-search/1.0", "Accept": "application/atom+xml"},
    )
    try:
        with urlopen(request, timeout=30) as response:
            results = list(papers(response.read()))
    except (OSError, HTTPException, ET.ParseError, ValueError) as error:
        sys.exit(f"arxiv-search: {error}")
    print(json.dumps(results, ensure_ascii=False))


if __name__ == "__main__":
    main()
