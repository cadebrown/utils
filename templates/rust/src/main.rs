use std::io::{self, IsTerminal};
use std::process::ExitCode;

use ariadne::{Config, IndexType, Label, Report, ReportKind, Source};
use chumsky::prelude::*;
use ratatui::crossterm::event::{self, Event, KeyCode, KeyEventKind, KeyModifiers};
use ratatui::widgets::{Block, Paragraph, Wrap};

fn evaluate(input: &str) -> Result<u128, Vec<Rich<'_, char>>> {
    let number = text::int::<&str, extra::Err<Rich<'_, char>>>(10)
        .try_map(|digits: &str, span| {
            digits
                .parse::<u32>()
                .map(u128::from)
                .map_err(|_| Rich::custom(span, "integer exceeds 4294967295"))
        })
        .padded();
    // Even a string filling a 64-bit address space cannot overflow this accumulator.
    number
        .foldl(just('+').ignore_then(number).repeated(), |x, y| x + y)
        .parse(input)
        .into_result()
}

fn interactive() -> io::Result<()> {
    if !io::stdin().is_terminal() || !io::stdout().is_terminal() {
        return Err(io::Error::other("--tui requires an interactive terminal"));
    }
    let mut input = String::new();
    ratatui::run(|terminal| {
        loop {
            let result = if input.is_empty() {
                "Type a sum such as 2 + 3".into()
            } else {
                match evaluate(&input) {
                    Ok(sum) => format!("= {sum}"),
                    Err(errors) => errors[0].to_string(),
                }
            };
            terminal.draw(|frame| {
                let pad = Paragraph::new(format!("{input}\n\n{result}"))
                    .wrap(Wrap { trim: false })
                    .block(Block::bordered().title(" Sum pad · Esc to quit "));
                frame.render_widget(pad, frame.area());
            })?;
            if let Event::Key(key) = event::read()?
                && key.kind != KeyEventKind::Release
            {
                match key.code {
                    KeyCode::Esc => return Ok(()),
                    KeyCode::Char('c') if key.modifiers.contains(KeyModifiers::CONTROL) => {
                        return Ok(());
                    }
                    KeyCode::Backspace => {
                        input.pop();
                    }
                    KeyCode::Char(c) => input.push(c),
                    _ => {}
                }
            }
        }
    })
}

fn main() -> io::Result<ExitCode> {
    let mut args = std::env::args().skip(1);
    let (Some(input), None) = (args.next(), args.next()) else {
        eprintln!("usage: sum-pad '2 + 3' | sum-pad --tui");
        return Ok(ExitCode::from(2));
    };
    match input.as_str() {
        "--tui" => interactive()?,
        "--help" | "-h" => println!("usage: sum-pad '2 + 3' | sum-pad --tui"),
        _ => match evaluate(&input) {
            Ok(sum) => println!("{sum}"),
            Err(errors) => {
                for error in errors {
                    let span = error.span().into_range();
                    Report::build(ReportKind::Error, span.clone())
                        .with_config(
                            Config::default()
                                .with_index_type(IndexType::Byte)
                                .with_color(io::stderr().is_terminal()),
                        )
                        .with_message("invalid sum")
                        .with_label(Label::new(span).with_message(error.to_string()))
                        .finish()
                        .eprint(Source::from(input.as_str()))?;
                }
                return Ok(ExitCode::from(2));
            }
        },
    }
    Ok(ExitCode::SUCCESS)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn accepts_whitespace_and_widens_before_adding() {
        assert_eq!(evaluate(" 0 + 4294967295 + 1 ").unwrap(), 4294967296);
    }

    #[test]
    fn rejects_bad_or_incomplete_expressions() {
        for input in ["", "1 +", "2 + 3x", "4294967296", "1 ++ 2", "λ"] {
            assert!(evaluate(input).is_err(), "{input:?}");
        }
    }
}
