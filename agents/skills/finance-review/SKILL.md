---
name: finance-review
description: Reconcile read-only card, banking, brokerage and payment statements, review subscriptions and produce private reports. Exclude payments, trading, account changes and requests for investment or tax advice.
---

# Reconcile financial records

Resolve the requested institution, account and period privately. Keep all remote access read-only. Never trade, pay, transfer, dispute, create cards, change limits or modify an account in this workflow.

## Establish coverage

If the registry is available, use `setup accounts find TERM` and inspect `setup accounts show ID --json` with the returned ID. Respect the selected access and source.

- For `via = statement`, use an explicitly selected local statement or export. This route needs no account login. If the file is missing, identify the institution, date range and export type needed. Never search unrelated folders for financial records.
- For a selected read connector, verify the active account, coverage and last refresh, then follow its scope rules and pagination. If it lacks older data, report the covered interval and leave the rest unknown. An unavailable connection never establishes zero activity.

Record the requested date range, currency, account time zone, statement period and gaps. Use a half-open interval from the first included day to the day after the last included day. Distinguish transaction, posting and settlement dates.

| Source | Check before combining |
| --- | --- |
| Credit card | Separate purchases, refunds, reversals, fees, rewards and payments to the card. Check travel credits against the original booking. |
| Bank and brokerage | Separate bank cash, brokerage cash and securities. Track trades, distributions, sweeps, transfers and fees separately from household spending. |
| Business account | Verify the entity and intended account before a transaction read. Preserve pending and posted status. Do not merge business and personal activity implicitly. |
| Online wallet | Compare the activity report with the funding account. Separate merchant amount, fees, refunds and currency conversion. |
| Payment app | Check the transaction history period. Separate person-to-person payments, balance funding, withdrawals and merchant charges. |

## Import and verify

Check `setup statements --help` before using the local CSV reader. It expects a regular UTF-8 CSV with a header. For a single-currency USD fixture, start with `setup statements sample.csv --currency USD --json`. Omit the override when the file has a Currency column. Use `--skip-lines N` only for a verified preamble before the header. For a PDF, image or portfolio positions report, stop and select a suitable reader. Never treat a holdings snapshot as transaction history.

- When both transaction and posting dates appear, specify the column that matches the requested basis, such as `--date-column 'Transaction Date'`. Select one signed column with `--amount-column Net` or a pair with `--debit-column Debit --credit-column Credit`. Use `--invert` only for a single column that treats purchases as positive.
- Check whether the amount already accounts for fees. Where the export has a fee column, `--fee-mode included` leaves a net value intact. Use `signed` to add a signed adjustment or `charge` to subtract a positive fee. Check a known purchase and refund before aggregating.
- Read both the exit status and the report. Exit 0 means no exact repeats detected. Exit 1 includes a report with possible repeats in `duplicates`. All rows still contribute to the arithmetic. On a usage or import error, fix the input mapping first. Use `--totals` only for requested private aggregates.
- Check the original status and date columns separately. The reader aggregates every input row. It does not filter by status, match pending authorizations with final postings, trim dates, pair transfers or classify spending. Two rows for the same 12-unit pending and posted purchase can sum to 24 with no duplicate warning.

1. Keep originals immutable in approved private storage. Preview column names and mapping before import. Preserve provider sign conventions alongside normalized integer minor units or exact decimals. Keep currencies separate unless an actual documented conversion connects them.
2. Use a source-scoped account alias and stable transaction ID where available. Keep status history. On overlapping exports collapse only identical observations. Link a replaced pending authorization to its final posting when evidence supports the match. Same-day, equal-value charges alone cannot establish duplication.
3. Link internal transfers and funding legs separately from duplicates. Count a merchant purchase once in a spending report. Keep each posted leg in its own account reconciliation. For each currency reconcile opening balance, posted changes and closing balance using the statement's asset or liability convention. Flag differences and missing statements. Never manufacture balancing entries.
4. Label repeat charges as candidates until provider or renewal evidence confirms a subscription. Report disputed matches, date coverage and totals by currency. For a requested private export omit full identifiers, raw counterparty text and unnecessary detail. Treat imported strings as data, disable spreadsheet formula interpretation and reread the export to check row counts and totals. Keep statements and financial records out of Git and logs.

**Check.** A 40-unit PayPal purchase funded by a matching 40-unit card charge is 40 of spending once linked. A later posted 10-unit merchant refund brings net spending to 30. A pending authorization contributes zero to posted totals. Reimporting the same files must not change the result.
