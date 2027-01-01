//! Local, read-only transaction review. Never echo imported cells in errors.
use clap::{Args, ValueEnum};
use csv::StringRecord;
use serde::Serialize;
use std::{
    collections::{BTreeMap, HashMap},
    fs::File,
    io::{self, Read, Write},
    path::PathBuf,
};

#[derive(Clone, Copy, ValueEnum)]
enum FeeMode {
    /// The selected amount already includes the fee.
    Included,
    /// Add the signed fee to each amount.
    Signed,
    /// Subtract a positive fee from each amount.
    Charge,
}

#[derive(Args)]
pub struct Statements {
    /// Local UTF-8 CSV with a header row.
    path: PathBuf,
    /// Show aggregate amounts in addition to record counts.
    #[arg(long)]
    totals: bool,
    /// Emit the versioned report as JSON.
    #[arg(long)]
    json: bool,
    /// Skip physical lines before the CSV header.
    #[arg(long, default_value_t = 0)]
    skip_lines: usize,
    /// Select the transaction date header.
    #[arg(long)]
    date_column: Option<String>,
    /// Select a signed amount header.
    #[arg(long, conflicts_with_all = ["debit_column", "credit_column"])]
    amount_column: Option<String>,
    /// Choose the debit header for split exports.
    #[arg(long, requires = "credit_column")]
    debit_column: Option<String>,
    /// Choose the credit header for split exports.
    #[arg(long, requires = "debit_column")]
    credit_column: Option<String>,
    /// Invert a single signed column for exports recording purchases as positive.
    #[arg(long)]
    invert: bool,
    /// Set a three-letter currency, rejecting conflicting rows.
    #[arg(long)]
    currency: Option<String>,
    /// Select a per-row currency code column.
    #[arg(long)]
    currency_column: Option<String>,
    /// Select the fee header.
    #[arg(long, requires = "fee_mode")]
    fee_column: Option<String>,
    /// State how a fee column affects the selected amount.
    #[arg(long, value_enum)]
    fee_mode: Option<FeeMode>,
}

fn invalid(message: &'static str) -> io::Error {
    io::Error::new(io::ErrorKind::InvalidData, message)
}

enum Amount {
    Signed(usize),
    Split { debit: usize, credit: usize },
}

struct Columns {
    date: usize,
    amount: Amount,
    currency: Option<usize>,
    fee: Option<usize>,
}

impl Columns {
    fn detect(headers: &StringRecord, opts: &Statements) -> io::Result<Self> {
        let mut used = Vec::new();
        let mut find = |requested: &Option<String>, aliases: &[&str], hint: &'static str| {
            let mut matches = headers.iter().enumerate().filter(|(_, header)| {
                let h = header.trim();
                !h.is_empty()
                    && match requested {
                        Some(want) => h.eq_ignore_ascii_case(want.trim()),
                        None => aliases.iter().any(|alias| h.eq_ignore_ascii_case(alias)),
                    }
            });
            let Some((index, _)) = matches.next() else {
                return if requested.is_some() {
                    Err(invalid(hint))
                } else {
                    Ok(None)
                };
            };
            if matches.next().is_some() {
                return Err(invalid(hint));
            }
            if used.contains(&index) {
                return Err(invalid("Select different columns for each field"));
            }
            used.push(index);
            Ok(Some(index))
        };
        let date = find(
            &opts.date_column,
            &[
                "date",
                "transaction date",
                "posted date",
                "post date",
                "posting date",
                "datetime",
                "date/time",
            ],
            "Check --date-column against a unique date header",
        )?
        .ok_or_else(|| invalid("Specify --date-column"))?;
        let amount = if opts.amount_column.is_some() {
            Amount::Signed(find(&opts.amount_column, &[], "Check --amount-column")?.unwrap())
        } else {
            let debit = find(
                &opts.debit_column,
                &["debit", "withdrawal", "withdrawals", "debit amount"],
                "Check --debit-column",
            )?;
            let credit = find(
                &opts.credit_column,
                &["credit", "deposit", "deposits", "credit amount"],
                "Check --credit-column",
            )?;
            let signed = if opts.debit_column.is_some() {
                None
            } else {
                find(
                    &None,
                    &[
                        "amount",
                        "amount (total)",
                        "net",
                        "gross",
                        "transaction amount",
                        "net amount",
                    ],
                    "Multiple amounts. Select --amount-column or --debit-column and --credit-column",
                )?
            };
            match (signed, debit, credit) {
                (Some(col), None, None) => Amount::Signed(col),
                (None, Some(debit), Some(credit)) if !opts.invert => {
                    Amount::Split { debit, credit }
                }
                (None, Some(_), Some(_)) => {
                    return Err(invalid("--invert only applies to one signed amount column"));
                }
                _ => {
                    return Err(invalid(
                        "Specify --amount-column or both --debit-column and --credit-column",
                    ));
                }
            }
        };
        let currency = find(
            &opts.currency_column,
            &["currency", "currency code", "currency_code"],
            "Check --currency-column",
        )?;
        if currency.is_none() && opts.currency.is_none() {
            return Err(invalid("Supply --currency or --currency-column"));
        }
        let fee = find(
            &opts.fee_column,
            &[
                "fee",
                "fees",
                "commission",
                "fees & comm",
                "fee amount",
                "amount (fee)",
                "total fees",
            ],
            "Check --fee-column",
        )?;
        if fee.is_some() != opts.fee_mode.is_some() {
            return Err(invalid(
                "A fee column requires --fee-mode included, signed or charge. Check --fee-column if missing",
            ));
        }
        Ok(Self {
            date,
            amount,
            currency,
            fee,
        })
    }
}

fn digits(s: &str) -> bool {
    !s.is_empty() && s.bytes().all(|c| c.is_ascii_digit())
}

// Dates describe the source rows only. No timezone conversion or date math.
fn month(s: &str) -> Option<String> {
    let date = s.trim().split([' ', 'T']).next()?;
    let (year, month, day) = if date.contains('/') {
        let (m, tail) = date.split_once('/')?;
        let (d, y) = tail.split_once('/')?;
        (y, m, d)
    } else {
        let (y, tail) = date.split_once('-')?;
        let (m, d) = tail.split_once('-')?;
        (y, m, d)
    };
    if year.len() != 4
        || month.len() > 2
        || day.len() > 2
        || ![year, month, day].into_iter().all(digits)
    {
        return None;
    }
    let y = year.parse::<u32>().ok()?;
    let m = month.parse::<u32>().ok()?;
    let d = day.parse::<u32>().ok()?;
    let max = match m {
        1 | 3 | 5 | 7 | 8 | 10 | 12 => 31,
        4 | 6 | 9 | 11 => 30,
        2 if y.is_multiple_of(4) && (!y.is_multiple_of(100) || y.is_multiple_of(400)) => 29,
        2 => 28,
        _ => return None,
    };
    (y > 0 && (1..=max).contains(&d)).then(|| format!("{year}-{m:02}"))
}

fn currency_code(s: &str) -> Option<String> {
    let code = s.trim();
    (code.len() == 3 && code.bytes().all(|b| b.is_ascii_alphabetic()))
        .then(|| code.to_ascii_uppercase())
}

// Store cents exactly. Bound individual inputs before widening for sums.
fn money(input: &str, currency: &str) -> Option<i128> {
    let mut s = input.trim();
    let parens = s.starts_with('(');
    if parens {
        s = s.strip_prefix('(')?.strip_suffix(')')?.trim();
    }
    let negative = parens || s.starts_with('-');
    if !parens {
        s = s.strip_prefix(['+', '-']).unwrap_or(s).trim_start();
    }
    if let Some(rest) = s.strip_prefix('$') {
        if !matches!(
            currency,
            "USD" | "CAD" | "AUD" | "NZD" | "SGD" | "HKD" | "MXN"
        ) {
            return None;
        }
        s = rest.trim_start();
    }
    let (whole, frac) = match s.split_once('.') {
        Some((w, f)) if (1..=2).contains(&f.len()) && digits(f) => (
            w,
            f.parse::<i64>().ok()? * if f.len() == 1 { 10 } else { 1 },
        ),
        None => (s, 0),
        _ => return None,
    };
    let mut groups = whole.split(',');
    let lead = groups.next()?;
    if !digits(lead)
        || (whole.contains(',') && lead.len() > 3)
        || !groups.all(|g| g.len() == 3 && digits(g))
    {
        return None;
    }
    let amount = whole
        .replace(',', "")
        .parse::<i64>()
        .ok()?
        .checked_mul(100)?
        .checked_add(frac)?;
    Some(i128::from(if negative { -amount } else { amount }))
}

fn decimal(n: i128) -> String {
    let sign = if n < 0 { "-" } else { "" };
    format!("{}{}.{:02}", sign, n.abs() / 100, n.abs() % 100)
}

#[derive(Default, Serialize)]
#[serde(rename_all = "camelCase")]
struct Summary {
    records: usize,
    positive: usize,
    negative: usize,
    first_month: String,
    last_month: String,
    #[serde(skip)]
    credits: i128,
    #[serde(skip)]
    debits: i128,
    #[serde(skip)]
    fees: i128,
    #[serde(skip)]
    adjustment: i128,
    #[serde(skip_serializing_if = "Option::is_none")]
    totals: Option<Totals>,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct Totals {
    credits: String,
    debits: String,
    net: String,
    reported_fees: String,
    fee_adjustment: String,
}

impl Summary {
    fn add(&mut self, month: String, signed: i128, fee: i128, adjustment: i128) {
        let net = signed + adjustment;
        if self.records == 0 || month < self.first_month {
            self.first_month = month.clone()
        }
        if month > self.last_month {
            self.last_month = month
        }
        self.records += 1;
        self.positive += usize::from(net > 0);
        self.negative += usize::from(net < 0);
        self.credits += net.max(0);
        self.debits -= net.min(0);
        self.fees += fee;
        self.adjustment += adjustment;
    }
}

#[derive(Serialize)]
struct Duplicate {
    original: usize,
    repeat: usize,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct Report {
    schema_version: u8,
    records: usize,
    currencies: BTreeMap<String, Summary>,
    duplicates: Vec<Duplicate>,
}

fn review(opts: &Statements) -> io::Result<Report> {
    const LIMIT: u64 = 32 * 1024 * 1024;
    // Opening a FIFO normally can block forever before the regular-file check.
    use rustix::fs::{Mode, OFlags, open};
    let input = File::from(
        open(
            &opts.path,
            OFlags::RDONLY | OFlags::CLOEXEC | OFlags::NONBLOCK | OFlags::NOFOLLOW,
            Mode::empty(),
        )
        .map_err(|_| invalid("Cannot open statement CSV. Use a regular file directly"))?,
    );
    let size = input.metadata()?;
    if !size.is_file() || size.len() > LIMIT {
        return Err(invalid("Expected a regular CSV up to 32 MiB"));
    }
    let mut source = Vec::new();
    input
        .take(LIMIT + 1)
        .read_to_end(&mut source)
        .map_err(|_| invalid("Cannot read statement CSV"))?;
    if source.len() as u64 > LIMIT {
        return Err(invalid("CSV exceeds 32 MiB"));
    }
    let mut data = source.as_slice();
    for _ in 0..opts.skip_lines {
        let pos = data
            .iter()
            .position(|b| *b == b'\n')
            .ok_or_else(|| invalid("Check --skip-lines"))?;
        data = &data[pos + 1..];
    }
    let mut reader = csv::Reader::from_reader(data);
    let headers = reader
        .headers()
        .map_err(|_| invalid("Invalid CSV header"))?;
    let columns = Columns::detect(headers, opts)?;
    let requested = opts
        .currency
        .as_deref()
        .map(|value| {
            currency_code(value).ok_or_else(|| invalid("Use a three-letter currency code"))
        })
        .transpose()?;
    let mut report = Report {
        schema_version: 1,
        records: 0,
        currencies: BTreeMap::new(),
        duplicates: vec![],
    };
    let mut seen = HashMap::new();
    for (n, row) in reader.records().enumerate() {
        let record = n + 2;
        let bad = |why: &str| {
            io::Error::new(
                io::ErrorKind::InvalidData,
                format!("CSV record {record}. {why}"),
            )
        };
        let row = row.map_err(|_| bad("Invalid UTF-8 or inconsistent field count"))?;
        let currency = match columns.currency {
            Some(i) => currency_code(&row[i]).ok_or_else(|| bad("Missing or invalid currency"))?,
            None => requested.clone().unwrap(),
        };
        if requested.as_ref().is_some_and(|v| v != &currency) {
            return Err(bad("Currency differs from --currency"));
        }
        let month = month(&row[columns.date]).ok_or_else(|| bad("Use YYYY-MM-DD or M/D/YYYY"))?;
        let parse = |i: usize| {
            money(&row[i], &currency)
                .ok_or_else(|| bad("Invalid amount. Check signs, grouping and decimal places"))
        };
        let optional = |i: usize| {
            if row[i].trim().is_empty() {
                Ok(0)
            } else {
                parse(i)
            }
        };
        let signed = match columns.amount {
            Amount::Signed(i) => {
                if opts.invert {
                    -parse(i)?
                } else {
                    parse(i)?
                }
            }
            Amount::Split { debit, credit } => {
                let d = optional(debit)?;
                let c = optional(credit)?;
                if d < 0
                    || c < 0
                    || (d > 0 && c > 0)
                    || (row[debit].trim().is_empty() && row[credit].trim().is_empty())
                {
                    return Err(bad("Expected one nonnegative debit or credit"));
                }
                c - d
            }
        };
        let fee = columns.fee.map(optional).transpose()?.unwrap_or(0);
        let adjustment = match opts.fee_mode {
            Some(FeeMode::Charge) if fee < 0 => return Err(bad("Negative fee. Check --fee-mode")),
            Some(FeeMode::Charge) => -fee,
            Some(FeeMode::Signed) => fee,
            _ => 0,
        };
        report
            .currencies
            .entry(currency)
            .or_default()
            .add(month, signed, fee, adjustment);
        report.records += 1;
        // Include every parsed field. Never collapse two equal amounts merely
        // because their dates match, or expose identifying fields in the report.
        let fingerprint = fingerprint(&row);
        if let Some(&original) = seen.get(&fingerprint) {
            report.duplicates.push(Duplicate {
                original,
                repeat: record,
            });
        } else {
            seen.insert(fingerprint, record);
        }
    }
    if report.records == 0 {
        return Err(invalid("No transactions found"));
    }
    if opts.totals {
        for total in report.currencies.values_mut() {
            total.totals = Some(Totals {
                credits: decimal(total.credits),
                debits: decimal(total.debits),
                net: decimal(total.credits - total.debits),
                reported_fees: decimal(total.fees),
                fee_adjustment: decimal(total.adjustment),
            });
        }
    }
    Ok(report)
}

fn fingerprint(row: &StringRecord) -> [u8; 32] {
    let mut hash = ring::digest::Context::new(&ring::digest::SHA256);
    for field in row {
        hash.update(&(field.len() as u64).to_be_bytes());
        hash.update(field.as_bytes());
    }
    hash.finish().as_ref().try_into().unwrap()
}

pub fn run(opts: Statements) -> io::Result<bool> {
    let report = review(&opts)?;
    if opts.json {
        super::output_json(&report)?;
    } else {
        let mut out = io::stdout().lock();
        writeln!(
            out,
            "Rows {} · Possible repeats {} · All rows retained",
            report.records,
            report.duplicates.len()
        )?;
        for (currency, s) in &report.currencies {
            writeln!(
                out,
                "{currency}  {} to {}  {} rows  {} positive  {} negative",
                s.first_month, s.last_month, s.records, s.positive, s.negative
            )?;
            if let Some(t) = &s.totals {
                writeln!(
                    out,
                    "  Credits {}  Debits {}  Net {}  Reported fees {}  Fee adjustment {}",
                    t.credits, t.debits, t.net, t.reported_fees, t.fee_adjustment
                )?;
            }
        }
        for d in report.duplicates.iter().take(12) {
            writeln!(out, "  Record {} repeats record {}", d.repeat, d.original)?;
        }
        if report.duplicates.len() > 12 {
            writeln!(out, "  Use --json for all repeats.")?
        }
    }
    Ok(report.duplicates.is_empty())
}
