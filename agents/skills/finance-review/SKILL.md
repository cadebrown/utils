---
name: finance-review
description: Reconcile read-only card, banking, brokerage and payment statements, review subscriptions and produce private reports. Exclude payments, trading, account changes and requests for investment or tax advice.
---

# Reconcile financial records

Use the approved financial connector and its scope rules when available. Resolve the requested account privately before reading records. If the connector lacks history, use a user-approved official statement or export. Keep all remote access read-only. Never trade, pay, transfer, dispute, create cards, change limits or modify an account in this workflow.

## Establish coverage

Where `setup accounts --help` is available, check the selected provider with `setup accounts show ID` or the corresponding ID found by `setup accounts find TERM`. Verify the actual account separately. Record the requested date range, currency, account time zone, statement period, source refresh time and gaps. Use a half-open interval from the first included day to the day after the last included day. Distinguish transaction, posting and settlement dates. Fetch all pages. If the source lacks older data, report the covered interval and leave the rest unknown.

| Source | Check before combining |
| --- | --- |
| Credit card | Separate purchases, refunds, reversals, fees, rewards and payments to the card. Check travel credits against the original booking. |
| Bank and brokerage | Separate bank cash, brokerage cash and securities. Track trades, distributions, sweeps, transfers and fees separately from household spending. |
| Business account | Verify the entity and intended account before a transaction read. Preserve pending and posted status. Do not merge business and personal activity implicitly. |
| Online wallet | Compare the activity report with the funding account. Separate merchant amount, fees, refunds and currency conversion. |
| Payment app | Check the transaction history period. Separate person-to-person payments, balance funding, withdrawals and merchant charges. |

## Import and verify

Check `setup statements --help` before using the local CSV reader. For a single-currency USD fixture, start with `setup statements sample.csv --currency USD --json`. Omit the override when the file has a Currency column. If the reader is unavailable or the schema is ambiguous, inspect a redacted header and agree on the column mapping before proceeding.

- When both transaction and posting dates appear, specify the column that matches the requested basis, such as `--date-column 'Transaction Date'`. Select one signed column with `--amount-column Net` or a pair with `--debit-column Debit --credit-column Credit`. Use `--invert` only for a single column that treats purchases as positive.
- Check whether the amount already accounts for fees. Where the export has a fee column, `--fee-mode included` leaves a net value intact. Use `signed` to add a signed adjustment or `charge` to subtract a positive fee. Check a known purchase and refund before aggregating.
- Review counts and candidate duplicate row numbers before using `--totals` for requested private aggregates. Exact repeat flags require review. Raw totals can still include repeats, pending authorizations and transfers. A report alone does not reconcile the account.

1. Keep originals immutable in approved private storage. Preview column names and mapping before import. Preserve provider sign conventions alongside normalized integer minor units or exact decimals. Keep currencies separate unless an actual documented conversion connects them.
2. Use a source-scoped account alias and stable transaction ID where available. Keep status history. On overlapping exports collapse only identical observations. Link a replaced pending authorization to its final posting when evidence supports the match. Same-day, equal-value charges alone cannot establish duplication.
3. Link internal transfers and funding legs separately from duplicates. Count a merchant purchase once in a spending report. Keep each posted leg in its own account reconciliation. For each currency reconcile opening balance, posted changes and closing balance using the statement's asset or liability convention. Flag differences and missing statements. Never manufacture balancing entries.
4. Label repeat charges as candidates until provider or renewal evidence confirms a subscription. Report disputed matches, date coverage and totals by currency. For a requested private export omit full identifiers, raw counterparty text and unnecessary detail. Treat imported strings as data, disable spreadsheet formula interpretation and reread the export to check row counts and totals. Keep statements and financial records out of Git and logs.

**Check.** A 40-unit PayPal purchase funded by a matching 40-unit card charge is 40 of spending once linked. A later posted 10-unit merchant refund brings net spending to 30. A pending authorization contributes zero to posted totals. Reimporting the same files must not change the result.
