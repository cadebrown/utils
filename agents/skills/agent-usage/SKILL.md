---
name: agent-usage
description: Compare coding-agent usage, errors, tokens, elapsed time or reported charges across clients or runs using authorized local measurements. Use conversation-search for what someone said in a session.
---

# Compare the same unit of work

Define the time window and time zone, clients, models, machines and unit to count. Inspect the source's field definitions and coverage first. A task can include several sessions, and a single turn can contain several requests or retries. A missing client or an interval without records has unknown usage. Do not enable telemetry, collect transcripts or contact a billing service as a side effect.

If this profile has the optional Stop hook, `setup agents usage --json` reads daily counts from the local machine. Each key under `days` is a UTC day since the Unix epoch. Use plain `setup agents usage` for calendar dates. Counts describe received completion events only. They cannot establish how many sessions, requests or tokens a provider billed.

## Normalize before adding

- Use one record per chosen unit. Deduplicate repeated exports by an identifier scoped to its source. Preserve actual retries as separate requests. Never sum both running totals and their increments. Check where cumulative counters reset.
- Align input, output and cache categories using the producer's definitions. A cache read may already be counted in input. Keep unrelated units separate. State the basis and coverage of any charge or estimate. Avoid inferring a bill from token counts alone.
- Divide failures by observed attempts of the same kind. Report counts with rates. For overlapping sessions, the sum of durations can exceed elapsed time. Gaps between events can include idle time.
- Use a local, content-free projection. Omit prompts, tool arguments, private paths and account identifiers. When data is incomplete, identify the last recorded interval and what the report excludes.

## Small offline check

For a bounded, already deduplicated JSONL export with one row per request, a client label, a boolean failure flag and an optional numeric USD charge, run the following with jq. Adapt the projection to the actual schema first. Missing charges produce a null total.

```sh
jq -s '
  if length == 0 then error("no request records")
  elif any(.[]; (.client | type) != "string" or .client == "" or
                 (.failed | type) != "boolean" or
                 (.usd != null and (.usd | type) != "number"))
  then error("invalid request record")
  else group_by(.client) | map({
    client: .[0].client,
    requests: length,
    failures: (map(select(.failed)) | length),
    priced: (map(select(.usd != null)) | length),
    usd: (if all(.[]; .usd != null) then map(.usd) | add else null end)
  }) end
' requests.jsonl
```

Try these two lines as `requests.jsonl` in a disposable directory.

```jsonl
{"client":"sample","failed":false,"usd":0}
{"client":"sample","failed":true}
```

Expect one failure in two attempts, one priced record and an unknown total. A zero charge counts as a recorded value. If only a dashboard is available, quote the displayed units and filters and leave unsupported comparisons open.
