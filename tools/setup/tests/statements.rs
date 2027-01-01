use serde_json::{Value, json};
use std::{fs, process::Command};

fn run(data: &[u8], args: &[&str], exit: i32) -> String {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("PRIVATE export.csv");
    fs::write(&path, data).unwrap();
    let output = Command::new(env!("CARGO_BIN_EXE_setup"))
        .env_clear()
        .env("HOME", dir.path())
        .current_dir(dir.path())
        .arg("statements")
        .arg(&path)
        .args(args)
        .output()
        .unwrap();
    assert_eq!(fs::read(path).unwrap(), data);
    assert_eq!(fs::read_dir(dir.path()).unwrap().count(), 1);
    assert_eq!(output.status.code(), Some(exit), "{output:?}");
    let stdout = String::from_utf8(output.stdout).unwrap();
    let stderr = String::from_utf8(output.stderr).unwrap();
    for s in [&stdout, &stderr] {
        assert!(!s.contains("PRIVATE"), "{s}");
    }
    if exit < 2 {
        assert!(stderr.is_empty());
        stdout
    } else {
        assert!(stdout.is_empty());
        stderr
    }
}
fn report(data: &str, args: &[&str], exit: i32) -> Value {
    let mut options = args.to_vec();
    options.push("--json");
    serde_json::from_str(&run(data.as_bytes(), &options, exit)).unwrap()
}

#[test]
fn redacted_by_default_on_a_clean_home() {
    let data = "\u{feff}Date,Amount,Account,ID,Description\r\n2024-02-29,-45.67,PRIVATE,PRIVATE,\"PRIVATE, café\"\r\n";
    let text = run(data.as_bytes(), &["--currency", "USD"], 0);
    assert!(text.contains("1 negative"));
    for raw in ["45.67", "café", "2024-02-29"] {
        assert!(!text.contains(raw));
    }
    let result = report(data, &["--currency", "usd"], 0);
    assert_eq!(result["schemaVersion"], 1);
    assert_eq!(result["currencies"]["USD"]["negative"], 1);
    assert!(result["currencies"]["USD"].get("totals").is_none());
}

#[test]
fn split_card_export_requires_an_explicit_choice_of_date() {
    let data = "Transaction Date,Posted Date,Card No.,Description,Debit,Credit\n02/29/2024,03/01/2024,PRIVATE,PRIVATE,10.50,\n03/02/2024,03/04/2024,PRIVATE,PRIVATE,,2\n";
    assert!(run(data.as_bytes(), &["--currency", "USD"], 3).contains("--date-column"));
    let r = report(
        data,
        &[
            "--currency",
            "USD",
            "--date-column",
            "Transaction Date",
            "--totals",
        ],
        0,
    );
    let usd = &r["currencies"]["USD"];
    assert_eq!(usd["firstMonth"], "2024-02");
    assert_eq!(usd["lastMonth"], "2024-03");
    assert_eq!(usd["totals"]["net"], "-8.50");
    assert_eq!(usd["totals"]["debits"], "10.50");
}

#[test]
fn signed_export_handles_grouping_parentheses_and_zero_exactly() {
    let data = "Date,Amount,Currency\n2026-03-01,\"($1,234.50)\",USD\n2026-02-04,+ $0.10,usd\n2026-02-10,0.2,USD\n2026-02-12,-0.3,USD\n2026-02-11,0,USD\n2026-02-10,0.00,EUR\n";
    let r = report(data, &["--totals"], 0);
    assert_eq!(r["currencies"]["USD"]["totals"]["net"], "-1234.50");
    assert_eq!(r["currencies"]["EUR"]["totals"]["net"], "0.00");
    assert_eq!(r["currencies"]["USD"]["positive"], 2);
    assert_eq!(r["currencies"]["USD"]["negative"], 2);
    assert!(run(data.as_bytes(), &["--currency", "USD"], 3).contains("record 7"));
}

#[test]
fn provider_fee_can_be_included_or_signed() {
    let data =
        "Date,Currency,Gross,Fee,Net\n1/1/2026,USD,10.00,-0.37,9.63\n1/1/2026,USD,1.10,,1.10\n";
    assert!(run(data.as_bytes(), &[], 3).contains("--amount-column"));
    assert!(run(data.as_bytes(), &["--amount-column", "Net"], 3).contains("--fee-mode"));
    for (col, mode, adj) in [("Net", "included", "0.00"), ("Gross", "signed", "-0.37")] {
        let r = report(
            data,
            &["--amount-column", col, "--fee-mode", mode, "--totals"],
            0,
        );
        let t = &r["currencies"]["USD"]["totals"];
        assert_eq!(t["net"], "10.73");
        assert_eq!(t["reportedFees"], "-0.37");
        assert_eq!(t["feeAdjustment"], adj);
    }
    assert!(
        run(
            data.as_bytes(),
            &["--amount-column", "Gross", "--fee-mode", "charge"],
            3
        )
        .contains("Negative fee")
    );
}

#[test]
fn payment_export_with_preamble_and_signed_dollars() {
    let data = "PRIVATE summary\nID,Datetime,Note,Amount (total),Amount (fee)\nPRIVATE,2026-02-04T17:27:31Z,\"PRIVATE\nPRIVATE\",- $12.55,$0.20\n";
    let r = report(
        data,
        &[
            "--skip-lines",
            "1",
            "--currency",
            "USD",
            "--totals",
            "--fee-mode",
            "charge",
        ],
        0,
    );
    assert_eq!(r["currencies"]["USD"]["totals"]["net"], "-12.75");
}

#[test]
fn repeats_require_all_fields_and_are_flagged_without_changing_totals() {
    let data = "Date,Amount,Description,ID\n1/1/2027,1,PRIVATE,PRIVATE-A\n1/1/2027,1,PRIVATE,PRIVATE-B\n1/1/2027,1,PRIVATE,PRIVATE-A\n";
    let r = report(data, &["--currency", "USD", "--totals", "--invert"], 1);
    assert_eq!(r["records"], 3);
    assert_eq!(r["currencies"]["USD"]["totals"]["net"], "-3.00");
    assert_eq!(r["duplicates"], json!([{"original":2,"repeat":4}]));
}

#[test]
fn custom_mapping_is_explicit_and_mutually_exclusive() {
    let data = "When,Out,In,Units,Cost,Amount\n2025-01-03,10,,usd,0.99,25\n";
    let args = [
        "--date-column",
        "when",
        "--debit-column",
        "Out",
        "--credit-column",
        "In",
        "--currency-column",
        "Units",
        "--fee-column",
        "Cost",
        "--fee-mode",
        "charge",
        "--totals",
    ];
    let r = report(data, &args, 0);
    assert_eq!(r["currencies"]["USD"]["totals"]["net"], "-10.99");
    let same = [
        "--date-column",
        "When",
        "--amount-column",
        "When",
        "--currency",
        "USD",
    ];
    assert!(run(data.as_bytes(), &same, 3).contains("different columns"));
    run(
        data.as_bytes(),
        &[
            "--amount-column",
            "Amount",
            "--debit-column",
            "Out",
            "--credit-column",
            "In",
        ],
        2,
    );
}

#[test]
fn invalid_amounts_and_dates_abort_without_partial_results() {
    for row in [
        "2023-02-29,1",
        "2025-04-31,1",
        "03/01/22,2",
        "2026-01-01,1.231",
        "2026-01-01,\"12,34\"",
        "2026-01-01,1e3",
        "2026-01-01,--2",
        "2026-01-01,(-1)",
        "2026-01-01,999999999999999999999999999",
        "2026-01-01,PRIVATE",
        "2026-01-01,1,PRIVATE",
        "2026-01-01,",
    ] {
        let data = format!("Date,Amount\n2024-01-01,1\n{row}\n");
        assert!(
            run(
                data.as_bytes(),
                &["--json", "--currency", "USD", "--totals"],
                3
            )
            .contains("record 3")
        );
    }
    run(b"Date,Amount\n1/1/2021,\xff\n", &["--currency", "USD"], 3);
}

#[test]
fn bad_splits_and_headers_are_rejected() {
    for pair in [",", "10,10", "0,-3", "-3,0"] {
        let data = format!("Date,Debit,Credit\n1/1/2027,{pair}\n");
        run(data.as_bytes(), &["--currency", "USD"], 3);
    }
    for csv in [
        "Date,Amount, amount\n1/1/2027,5,4",
        "Date,Amount\n",
        "Date,Withdrawal,Deposit,Amount\n1/1/2027,,5,4",
    ] {
        run(csv.as_bytes(), &["--currency", "USD"], 3);
    }
    run(b"Date,Amount\n1/1/2027,1\n", &[], 3);
    run(b"Date,Amount,Currency\n1/1/2027,$1,EUR\n", &[], 3);
}

#[test]
fn input_must_be_a_regular_file_and_diagnostics_hide_paths() {
    let dir = tempfile::tempdir().unwrap();
    let actual = dir.path().join("PRIVATE export.csv");
    fs::write(&actual, b"Date,Amount\n1/1/2027,1\n").unwrap();
    let link = dir.path().join("PRIVATE linked.csv");
    std::os::unix::fs::symlink(&actual, &link).unwrap();
    let large = dir.path().join("PRIVATE large.csv");
    fs::File::create(&large)
        .unwrap()
        .set_len(32 * 1024 * 1024 + 1)
        .unwrap();
    for path in [
        dir.path(),
        &link,
        &large,
        std::path::Path::new("/dev/null"),
        &dir.path().join("PRIVATE missing"),
    ] {
        let out = Command::new(env!("CARGO_BIN_EXE_setup"))
            .env_clear()
            .env("HOME", dir.path())
            .arg("statements")
            .arg(path)
            .args(["--currency", "USD"])
            .output()
            .unwrap();
        assert_eq!(out.status.code(), Some(3));
        assert!(out.stdout.is_empty());
        assert!(!String::from_utf8(out.stderr).unwrap().contains("PRIVATE"));
    }
}
