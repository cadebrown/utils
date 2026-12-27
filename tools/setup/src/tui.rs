use crate::{display, state::Status};
use crossterm::event::{self, Event, KeyCode, KeyEventKind, KeyModifiers};
use ratatui::{
    Frame,
    layout::{Constraint, Layout},
    style::{Color, Stylize},
    text::Line,
    widgets::{Block, Paragraph, Sparkline},
};
use std::{
    io::{self, IsTerminal},
    time::{Duration, Instant},
};
use sysinfo::System;

#[derive(Default)]
struct View {
    tools: bool,
    offset: usize,
    samples: Vec<u64>,
}

impl View {
    fn render(&mut self, frame: &mut Frame, s: &Status) {
        let area = frame.area();
        let [header, content, footer] = Layout::vertical([
            Constraint::Length(1),
            Constraint::Min(0),
            Constraint::Length(1),
        ])
        .areas(area);
        let heading = if self.tools {
            " SELECTED TOOLS "
        } else {
            " SYSTEM "
        };
        frame.render_widget(
            Line::from(vec![
                heading.bold().black().on_cyan(),
                format!(
                    "  {}  ·  setup {}",
                    s.hostname.as_deref().unwrap_or("unknown"),
                    s.version
                )
                .bold(),
            ]),
            header,
        );
        let hint = if self.tools {
            "Tab system   ↑↓ scroll   q quit"
        } else {
            "Tab tools   q quit"
        };
        frame.render_widget(Line::from(hint).cyan(), footer);
        if self.tools {
            let Some(inv) = &s.inventory else {
                frame.render_widget(
                    Paragraph::new(s.inventory_error.as_deref().unwrap_or("No inventory")).yellow(),
                    content,
                );
                return;
            };
            let height = usize::from(content.height);
            self.offset = self.offset.min(inv.tools.len().saturating_sub(height));
            let entries: Vec<_> = inv
                .tools
                .iter()
                .enumerate()
                .skip(self.offset)
                .take(height)
                .map(|(i, name)| {
                    let version = inv.versions.get(name).map_or("", String::as_str);
                    Line::from(vec![
                        format!("{:>4}  ", i + 1).cyan(),
                        name.as_str().into(),
                        format!("  {version}").green(),
                    ])
                })
                .collect();
            if entries.is_empty() {
                frame.render_widget("No selected tools", content);
            } else {
                frame.render_widget(Paragraph::new(entries), content);
            }
        } else {
            let compact = content.height < 13;
            let rows: Vec<_> = display::rows(s, usize::from(area.width), compact)
                .into_iter()
                .map(|(label, value)| {
                    Line::from(vec![format!("{label:<8}  ").cyan(), value.into()])
                })
                .collect();
            let [details, graph] =
                Layout::vertical([Constraint::Length(rows.len() as u16), Constraint::Min(0)])
                    .areas(content);
            frame.render_widget(Paragraph::new(rows), details);
            let title = match self.samples.last() {
                Some(p) => format!("CPU {p}%  ·  one sample per second"),
                None => "CPU  ·  sampling…".into(),
            };
            let start = self.samples.len().saturating_sub(graph.width.into());
            let chart = Sparkline::default()
                .block(Block::bordered().title(title))
                .data(&self.samples[start..])
                .max(100)
                .style(Color::Green);
            frame.render_widget(chart, graph);
        }
    }
}

pub fn run() -> io::Result<()> {
    if !io::stdin().is_terminal() || !io::stdout().is_terminal() {
        return Err(io::Error::other(
            "tui needs an interactive terminal; use setup status instead",
        ));
    }
    let result = ratatui::try_init().and_then(|mut terminal| {
        let mut sys = System::new();
        let mut status = Status::collect(&mut sys);
        let mut view = View::default();
        let mut tick = Instant::now() + Duration::from_secs(1);
        loop {
            terminal.draw(|frame| view.render(frame, &status))?;
            if event::poll(tick.saturating_duration_since(Instant::now()))?
                && let Event::Key(key) = event::read()?
                && key.kind != KeyEventKind::Release
            {
                match key.code {
                    KeyCode::Esc | KeyCode::Char('q') => break Ok(()),
                    KeyCode::Char('c') if key.modifiers.contains(KeyModifiers::CONTROL) => {
                        break Ok(());
                    }
                    KeyCode::Tab | KeyCode::BackTab => view.tools = !view.tools,
                    KeyCode::Down | KeyCode::Char('j') => {
                        view.offset = view.offset.saturating_add(1)
                    }
                    KeyCode::Up | KeyCode::Char('k') => view.offset = view.offset.saturating_sub(1),
                    KeyCode::Home => view.offset = 0,
                    KeyCode::End => view.offset = usize::MAX,
                    _ => {}
                }
            }
            if Instant::now() >= tick {
                status = Status::collect(&mut sys);
                if view.samples.len() == 120 {
                    view.samples.remove(0);
                }
                view.samples.push(sys.global_cpu_usage().round() as u64);
                tick = Instant::now() + Duration::from_secs(1);
            }
        }
    });
    result.and(ratatui::try_restore())
}
