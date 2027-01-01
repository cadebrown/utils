# Review statement exports

Run `setup statements` on one local, headered CSV at a time. Start with counts and check the column mapping against the export. The command makes no network requests and never changes the file. No login or configuration is required.

```sh
setup statements "card export.csv" --currency USD --date-column "Transaction Date"
setup statements "transactions.csv" --amount-column Net --fee-mode included --json
```

## Try a small example

Save these invented rows as `example.csv`.

```csv
Date,Description,Debit,Credit
2026-02-05,Stationery,4.50,
2026-02-06,Refund,,2.00
2026-02-06,Refund,,2.00
```

```sh
setup statements example.csv --currency USD
```

```text
Rows 3 · Possible repeats 1 · All rows retained
USD  2026-02 to 2026-02  3 rows  2 positive  1 negative
  Record 4 repeats record 3
```

Check records 3 and 4 in the source. Two identical refunds might both be legitimate. Every row remains in the report, including the repeated credit. The example exits with status 1.

## Choose a layout

Headers match case-insensitively after trimming spaces. Use exact column names to resolve ambiguity. The reader accepts UTF-8 comma-separated regular files up to 32 MiB. Pass the actual file directly. Symbolic links are rejected. Standard CSV quoting and embedded newlines are supported. Use `--skip-lines N` to skip physical lines before the header.

| Export shape | How to read it |
| --- | --- |
| Both transaction date and posted date | Select one using `--date-column "Posted Date"`. Dates start with `YYYY-MM-DD` or US `M/D/YYYY`. Time-of-day is ignored. |
| One signed amount | Positive means credit, negative means debit. For positive purchases use `--invert`. |
| Separate debit and credit | Choose both headers with `--debit-column Withdrawal --credit-column Deposit`. Each row needs one nonnegative amount. The other may be zero or blank. |
| Gross and net amounts | Choose `--amount-column Net` with `--fee-mode included` if the amount already includes the fee. |
| Separate fees | Use `--fee-mode signed` to add the fee as written, or `--fee-mode charge` to subtract a nonnegative fee. An empty fee is zero. Supply `--fee-column "Service fee"` for a custom header. |
| Multiple currencies | Use a `Currency` or `Currency Code` column, or select one with `--currency-column`. Reports group three-letter codes separately. An explicit `--currency USD` rejects any conflicting row. |
| No currency header | Supply the code with `--currency`. Verify the code against the statement. |

Use a period as the decimal separator and at most two decimal places. Quote grouped amounts such as `"1,250.00"`. Parentheses indicate a negative value. Check that the export contains only the intended transactions. The reader cannot infer which transfers cancel out, remove pending entries, deduplicate overlapping exports, convert currencies or distinguish a numeric balance row from a transaction.

## Output and privacy

`--json` emits schema version 1 with `records`, `currencies` and `duplicates`. Each currency reports its record count, positive and negative counts, and first and last transaction month. Zero amounts count only toward the record count. Duplicates are pairs of `original` and `repeat` record numbers. The header is record 1. Matching compares all parsed cells, including identifiers and descriptions, without printing them.

Use `--totals` only in a private session. The optional `totals` object contains decimal strings for `credits`, `debits` (positive magnitude), `net`, `reportedFees` (sum as written) and `feeAdjustment` (signed amount applied). A total can reveal a single transaction. Keep the exports and reports out of version control, shared logs and prompts.

| Exit | Meaning |
| --- | --- |
| 0 | Review complete with no repeated records. |
| 1 | Review complete with possible duplicates. |
| 2 | Command-line usage error. |
| 3 | Unreadable input, missing or ambiguous mapping, or invalid record. No partial summary is emitted for invalid input. |
