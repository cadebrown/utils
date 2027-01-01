//! Account checks run only on request. Sign-in runs on the original terminal.
use super::{Action, Row};
use crossterm::{
    cursor::{Hide, Show},
    event::{
        self, DisableBracketedPaste, EnableBracketedPaste, Event, KeyCode, KeyEvent, KeyEventKind,
        KeyModifiers,
    },
    execute,
    terminal::{EnterAlternateScreen, LeaveAlternateScreen, disable_raw_mode, enable_raw_mode},
};
use ratatui::{
    Frame, Terminal,
    backend::CrosstermBackend,
    layout::{Constraint, Layout, Rect},
    style::{Color, Style, Stylize},
    text::{Line, Span},
    widgets::{Block, BorderType, Cell, Paragraph, Row as TableRow, Table, Wrap},
};
use std::{
    io::{self, IsTerminal},
    time::Duration,
};

const BLUE: Color = Color::Rgb(136, 185, 255);
const MUTED: Color = Color::Rgb(161, 175, 201);
const MINT: Color = Color::Rgb(95, 222, 184);
const AMBER: Color = Color::Rgb(255, 195, 115);
const INK: Color = Color::Rgb(24, 33, 54);
const GROUPS: [&str; 7] = ["All", "CLI", "Device", "Harness", "MCP", "Vault", "Bot"];

fn state(row: &Row) -> (&'static str, Color) {
    match row.check {
        "passed" => ("Passed", MINT),
        "failed" => ("Failed", Color::LightRed),
        "blocked" => ("Blocked", AMBER),
        "unavailable" => ("Unavailable", AMBER),
        "unknown" => ("Unknown", AMBER),
        _ if row.installed == Some(false) => ("Missing", AMBER),
        _ => ("Untested", MUTED),
    }
}

fn presence(value: Option<bool>) -> &'static str {
    match value {
        Some(true) => "yes",
        Some(false) => "no",
        None => "?",
    }
}

#[derive(Clone, Copy)]
enum Request {
    One(Action, usize),
    Batch,
}

#[derive(Default)]
struct View {
    index: usize,
    group: usize,
    query: String,
    editing: bool,
    help: bool,
    pending: Option<Request>,
    message: String,
}

enum Step {
    Draw,
    Quit,
    Run(Request),
}

impl View {
    fn visible(&self, items: &[Row]) -> Vec<usize> {
        let group = GROUPS[self.group];
        let query = self.query.to_lowercase();
        items
            .iter()
            .enumerate()
            .filter(|(_, r)| {
                (self.group == 0 || r.category() == group)
                    && (r.id.to_lowercase().contains(&query)
                        || r.name.to_lowercase().contains(&query))
            })
            .map(|(i, _)| i)
            .collect()
    }

    // Batch scope is exactly the visible CLIs. Never include vault items, MCPs or bots.
    fn batch(&self, items: &[Row]) -> Vec<usize> {
        self.visible(items)
            .into_iter()
            .filter(|i| items[*i].category() == "CLI" && items[*i].installed == Some(true))
            .collect()
    }

    fn input(&mut self, key: KeyEvent, items: &[Row], height: usize) -> Step {
        use KeyCode::*;
        if key.code == Char('c') && key.modifiers.contains(KeyModifiers::CONTROL) {
            return Step::Quit;
        }
        if key
            .modifiers
            .intersects(KeyModifiers::CONTROL | KeyModifiers::ALT)
        {
            return Step::Draw;
        }
        if self.help {
            self.help = false;
            return Step::Draw;
        }
        if let Some(request) = self.pending.take() {
            return if key.code == Char('y') && key.kind == KeyEventKind::Press {
                Step::Run(request)
            } else {
                self.message = "Cancelled".into();
                Step::Draw
            };
        }
        self.message.clear();
        if self.editing {
            match key.code {
                Esc => {
                    self.query.clear();
                    self.editing = false;
                }
                Enter => self.editing = false,
                Backspace => {
                    self.query.pop();
                }
                Char(c) if !c.is_control() && self.query.len() < 64 => self.query.push(c),
                _ => {}
            }
            self.index = 0;
            return Step::Draw;
        }
        let visible = self.visible(items);
        let max = visible.len().saturating_sub(1);
        let selected = visible.get(self.index).copied();
        match key.code {
            Esc if self.group != 0 || !self.query.is_empty() => *self = Self::default(),
            Esc | Char('q') => return Step::Quit,
            Char('?') => self.help = true,
            Char('/') => self.editing = true,
            Home | Char('g') => self.index = 0,
            End | Char('G') => self.index = max,
            Up | Char('k') => self.index = self.index.saturating_sub(1),
            Down | Char('j') => self.index = (self.index + 1).min(max),
            PageUp => self.index = self.index.saturating_sub(height),
            PageDown => self.index = (self.index + height).min(max),
            Tab | BackTab => {
                let direction = if key.code == Tab { 1 } else { GROUPS.len() - 1 };
                loop {
                    self.group = (self.group + direction) % GROUPS.len();
                    if self.group == 0 || items.iter().any(|r| r.category() == GROUPS[self.group]) {
                        break;
                    }
                }
                self.index = 0;
            }
            Char('V') if self.batch(items).is_empty() => {
                self.message = "No installed CLIs in this view".into()
            }
            Char('V') => self.pending = Some(Request::Batch),
            Enter | Char('v' | 'l' | 'r') => {
                let Some(i) = selected else { return Step::Draw };
                let row = &items[i];
                match key.code {
                    Char('v') => self.pending = Some(Request::One(Action::Verify, i)),
                    Char('r') if row.can_refresh() => {
                        self.pending = Some(Request::One(Action::Refresh, i))
                    }
                    Enter | Char('l') if row.can_login() => {
                        self.pending = Some(Request::One(Action::Login, i))
                    }
                    _ => self.message = "Unavailable here · see next step".into(),
                }
            }
            _ => {}
        }
        Step::Draw
    }

    fn render(&self, frame: &mut Frame, items: &[Row]) -> usize {
        let area = frame.area();
        if too_small(area) {
            frame.render_widget(
                Paragraph::new("Resize to 36×14 · q quit")
                    .yellow()
                    .wrap(Wrap { trim: true }),
                area,
            );
            return 1;
        }
        let wide = area.width >= 92;
        let visible = self.visible(items);
        let selected = visible.get(self.index).map(|&i| &items[i]);
        let [top, filter, content, notice, footer] = Layout::vertical([
            Constraint::Length(1),
            Constraint::Length(1),
            Constraint::Min(1),
            Constraint::Length(1),
            Constraint::Length(1),
        ])
        .areas(area);
        let passed = items.iter().filter(|r| r.check == "passed").count();
        let mut title = vec![
            " SETUP ".black().on_blue().bold(),
            " Accounts ".bold(),
            format!(" {passed}/{} passed", items.len()).fg(MINT),
        ];
        if area.width >= 66 {
            let review = items
                .iter()
                .filter(|r| matches!(r.check, "failed" | "blocked" | "unavailable" | "unknown"))
                .count();
            title.push(format!("   {review} to review   ").fg(AMBER));
            // One mark per route in catalog order, including filtered routes.
            if title.iter().map(Span::width).sum::<usize>() + items.len() <= usize::from(area.width)
            {
                title.extend(items.iter().map(|r| "━".fg(state(r).1)));
            }
        }
        frame.render_widget(Line::from(title), top);
        let count = visible.len();
        let pos = if count == 0 { 0 } else { self.index + 1 };
        let mut search = vec![format!(" {pos}/{count}  ").fg(MUTED)];
        if area.width < 72 || self.editing || !self.query.is_empty() {
            search.push(format!("{}  ", GROUPS[self.group]).fg(BLUE).bold());
        }
        if self.editing || !self.query.is_empty() {
            search.push(format!("/{}{}", self.query, if self.editing { "▏" } else { "" }).fg(BLUE));
        } else if area.width >= 72 {
            for group in GROUPS {
                if group != "All" && !items.iter().any(|r| r.category() == group) {
                    continue;
                }
                search.push(if group == GROUPS[self.group] {
                    format!(" {group} ").bg(BLUE).black().bold()
                } else {
                    format!(" {group} ").fg(MUTED)
                });
            }
        }
        frame.render_widget(Line::from(search), filter);
        let [list, details] = if wide {
            Layout::horizontal([Constraint::Percentage(56), Constraint::Percentage(44)])
                .areas(content)
        } else {
            Layout::vertical([
                Constraint::Min(4),
                Constraint::Length(if area.height < 19 { 5 } else { 7 }),
            ])
            .areas(content)
        };
        let height = usize::from(list.height.saturating_sub(3)).max(1);
        if self.help || self.pending.is_some() {
            self.overlay(frame, content, items);
        } else {
            let start = self
                .index
                .saturating_sub(height / 2)
                .min(count.saturating_sub(height));
            let rows = visible
                .iter()
                .enumerate()
                .skip(start)
                .take(height)
                .map(|(n, &idx)| {
                    let row = &items[idx];
                    let (status, color) = state(row);
                    let mut cells = vec![
                        Cell::from(if n == self.index { "▶" } else { " " }).fg(BLUE),
                        Cell::from(row.name.as_str()),
                    ];
                    if list.width >= 48 {
                        cells.push(Cell::from(row.category()).fg(MUTED));
                    }
                    cells.push(Cell::from(status).fg(color));
                    let style = if n == self.index {
                        Style::new().bg(INK).bold()
                    } else {
                        Style::new()
                    };
                    TableRow::new(cells).style(style)
                });
            let mut headers = vec!["", "Account"];
            let mut cols = vec![Constraint::Length(1), Constraint::Min(10)];
            if list.width >= 48 {
                cols.push(Constraint::Length(8));
                headers.push("Route");
            }
            cols.push(Constraint::Length(11));
            headers.push("Check");
            let table = Table::new(rows, cols)
                .header(TableRow::new(headers).fg(BLUE).bold())
                .block(border(" Access ", BLUE));
            frame.render_widget(table, list);
            let lines = if let Some(r) = selected {
                let mut lines = vec![
                    Line::from(vec![
                        r.id.as_str().bold(),
                        format!(" · {}", r.category()).fg(MUTED),
                    ]),
                    Line::from(vec![
                        r.identity.fg(BLUE),
                        " · ".fg(MUTED),
                        r.auth.fg(state(r).1),
                    ]),
                ];
                if details.height >= 7 {
                    lines.push(
                        Line::from(format!(
                            "Tool {}   Config {}",
                            presence(r.installed),
                            presence(r.configured)
                        ))
                        .fg(MUTED),
                    );
                }
                if wide {
                    lines.push(Line::default());
                    lines.push(Line::from("Next step").bold());
                }
                lines.push(Line::from(r.next.as_str()).fg(BLUE));
                if wide {
                    lines.push(Line::default());
                    let note = match r.category() {
                        "MCP" => "A registered connector can still require account consent.",
                        "Vault" => {
                            "Approve this reference in 1Password. No secret value appears here."
                        }
                        "Bot" => "The app identity is independent of personal sign-in.",
                        "Harness" => "A client setting alone cannot confirm a session.",
                        _ => "A successful check applies only to the operation tested.",
                    };
                    lines.push(Line::from(note).fg(MUTED));
                }
                lines
            } else {
                vec![Line::from("No matches · Esc resets filters").fg(AMBER)]
            };
            frame.render_widget(
                Paragraph::new(lines)
                    .wrap(Wrap { trim: true })
                    .block(border(" Details ", MUTED)),
                details,
            );
        }
        let msg = if self.pending.is_some() {
            "y confirm   any other key cancels"
        } else if self.help {
            "Any key returns to accounts"
        } else if self.editing {
            "Enter accept   Esc clear"
        } else if self.message.is_empty() {
            "↑↓ move   Tab group   / search"
        } else {
            &self.message
        };
        frame.render_widget(Line::from(msg).fg(AMBER), notice);
        if !self.editing && self.pending.is_none() && !self.help {
            let compact = footer.width < 60;
            let mut keys = vec![if compact {
                "v check"
            } else {
                "v check   V CLIs"
            }];
            if selected.is_some_and(Row::can_login) {
                keys.push(if compact { "↵ login" } else { "Enter login" });
            }
            if selected.is_some_and(Row::can_refresh) {
                keys.push(if compact { "r renew" } else { "r refresh" });
            }
            keys.push(if compact { "? q" } else { "? help   q quit" });
            frame.render_widget(Line::from(keys.join("  ")).fg(BLUE), footer);
        }
        height
    }

    fn overlay(&self, frame: &mut Frame, area: Rect, items: &[Row]) {
        let (title, body) = match self.pending {
            Some(Request::One(action, i)) => {
                let r = &items[i];
                let (title, note) = match action {
                    Action::Verify => (
                        " Verify account ",
                        "May contact the provider and ask for local approval.",
                    ),
                    Action::Login => (
                        " Sign in ",
                        "Continue in the provider's own flow. Check the account before granting access.",
                    ),
                    Action::Refresh => (
                        " Refresh access ",
                        "Renew this account through its provider. You may need to approve a new session.",
                    ),
                };
                (
                    title,
                    format!("{} · {}\n{}\n\n{note}", r.category(), r.identity, r.id),
                )
            }
            Some(Request::Batch) => {
                let ids = self
                    .batch(items)
                    .into_iter()
                    .map(|i| items[i].id.as_str())
                    .collect::<Vec<_>>();
                (
                    " Verify visible CLIs ",
                    format!(
                        "Check {} installed CLIs in order. You may be asked for approval. Esc stops after the current check.\n\n{}",
                        ids.len(),
                        ids.join(", ")
                    ),
                )
            }
            None => (
                " Help ",
                [
                    "↑↓ / j k    Select an account",
                    "Tab / ⇧Tab  Change group",
                    "/           Find by name or ID",
                    "Esc         Clear filters or quit",
                    "v / V       Check one / visible CLIs",
                    "Enter / r   Sign in / refresh",
                    "q           Quit",
                ]
                .join("\n"),
            ),
        };
        frame.render_widget(
            Paragraph::new(body)
                .wrap(Wrap { trim: true })
                .block(border(title, AMBER)),
            area,
        );
    }
}

fn too_small(area: Rect) -> bool {
    area.width < 36 || area.height < 14
}
fn border(title: &str, color: Color) -> Block<'_> {
    Block::bordered()
        .border_type(BorderType::Rounded)
        .title(title)
        .border_style(Style::new().fg(color))
}

// Never leave a terminal in raw mode after an I/O failure or panic.
struct Screen(bool);
impl Screen {
    fn enter() -> io::Result<Self> {
        enable_raw_mode()?;
        let screen = Self(true);
        execute!(
            io::stdout(),
            EnterAlternateScreen,
            Hide,
            EnableBracketedPaste
        )?;
        Ok(screen)
    }
    fn restore(&mut self) -> io::Result<()> {
        if self.0 {
            disable_raw_mode()?;
            execute!(
                io::stdout(),
                DisableBracketedPaste,
                Show,
                LeaveAlternateScreen
            )?;
            self.0 = false;
        }
        Ok(())
    }
}
impl Drop for Screen {
    fn drop(&mut self) {
        let _ = self.restore();
    }
}

fn apply(row: &mut Row, result: io::Result<Row>) -> bool {
    match result {
        Ok(next) if next.id == row.id => *row = next,
        // Provider errors may include secrets. Never propagate their bytes into the TUI.
        _ => {
            row.auth = "unverified";
            row.check = "failed";
            row.next = "Check the provider in its own app, then verify again.".into();
        }
    }
    row.check == "passed"
}

pub(super) fn run(
    mut items: Vec<Row>,
    mut perform: impl FnMut(Action, &str) -> io::Result<Row>,
) -> io::Result<bool> {
    if !io::stdin().is_terminal() || !io::stdout().is_terminal() {
        return Err(io::Error::other(
            "Use an interactive terminal for setup auth tui or run setup auth status",
        ));
    }
    let mut view = View::default();
    let mut screen = Screen::enter()?;
    let mut terminal = Terminal::new(CrosstermBackend::new(io::stdout()))?;
    loop {
        let mut page = 1;
        terminal.draw(|frame| page = view.render(frame, &items))?;
        let Event::Key(key) = event::read()? else {
            continue;
        };
        if key.kind == KeyEventKind::Release {
            continue;
        }
        if too_small(terminal.size()?.into()) {
            view.pending = None;
            if matches!(key.code, KeyCode::Esc | KeyCode::Char('q' | 'c')) {
                break;
            }
            continue;
        }
        let request = match view.input(key, &items, page) {
            Step::Quit => break,
            Step::Draw => continue,
            Step::Run(request) => request,
        };
        match request {
            Request::One(action, i) => {
                let id = &items[i].id;
                let result = if matches!(action, Action::Verify) {
                    view.message = format!("Checking {id}…");
                    terminal.draw(|frame| {
                        view.render(frame, &items);
                    })?;
                    perform(action, id)
                } else {
                    // Hand the real terminal to the provider. No capture, echo or persistence here.
                    drop(terminal);
                    screen.restore()?;
                    let response = perform(action, id);
                    screen = Screen::enter()?;
                    // Recreate the viewport without requiring a cursor-position response over SSH.
                    terminal = Terminal::new(CrosstermBackend::new(io::stdout()))?;
                    response
                };
                apply(&mut items[i], result);
                view.message = format!("{} · {}", items[i].id, state(&items[i]).0);
            }
            Request::Batch => {
                let todo = view.batch(&items);
                let mut checked = 0;
                let mut passed = 0;
                'sequence: for &i in &todo {
                    while event::poll(Duration::ZERO)? {
                        if let Event::Key(k) = event::read()?
                            && k.kind != KeyEventKind::Release
                        {
                            if k.code == KeyCode::Char('c')
                                && k.modifiers.contains(KeyModifiers::CONTROL)
                            {
                                return Ok(true);
                            }
                            if matches!(k.code, KeyCode::Esc | KeyCode::Char('q')) {
                                break 'sequence;
                            }
                        }
                    }
                    view.message = format!(
                        "{}/{} · Esc stops · {}",
                        checked + 1,
                        todo.len(),
                        items[i].id
                    );
                    terminal.draw(|frame| {
                        view.render(frame, &items);
                    })?;
                    let result = perform(Action::Verify, &items[i].id);
                    passed += usize::from(apply(&mut items[i], result));
                    checked += 1;
                }
                view.message = format!("{checked}/{} checked · {passed} passed", todo.len());
            }
        }
    }
    screen.restore()?;
    Ok(true)
}

#[cfg(test)]
mod tests {
    use super::*;
    use ratatui::backend::TestBackend;

    fn rows() -> Vec<Row> {
        [
            ("github", "GitHub CLI", "personal"),
            ("mcp-sample", "Example connector", "Codex"),
            ("exa", "Exa", "1Password"),
            ("github-app", "GitHub App", "bot"),
            ("gitlab", "GitLab CLI", "personal"),
        ]
        .into_iter()
        .map(|(id, name, identity)| Row {
            id: id.into(),
            name: name.into(),
            identity,
            installed: Some(true),
            configured: Some(true),
            auth: "unknown",
            check: "untested",
            next: "Verify this account".into(),
        })
        .collect()
    }

    fn press(view: &mut View, rows: &[Row], key: KeyCode) -> Step {
        view.input(KeyEvent::new(key, KeyModifiers::NONE), rows, 6)
    }

    fn render(view: &View, rows: &[Row], width: u16, height: u16) -> String {
        let mut t = Terminal::new(TestBackend::new(width, height)).unwrap();
        t.draw(|f| {
            view.render(f, rows);
        })
        .unwrap();
        let b = t.backend().buffer();
        (0..height)
            .map(|y| (0..width).map(|x| b[(x, y)].symbol()).collect::<String>())
            .collect::<Vec<_>>()
            .join("\n")
    }

    #[test]
    fn displays_details_and_checks_in_wide_and_compact_terminals() {
        let mut data = rows();
        data[0].check = "passed";
        data[1].check = "blocked";
        let view = View::default();
        for (w, h) in [(114, 25), (68, 23), (36, 14)] {
            let s = render(&view, &data, w, h);
            assert!(
                s.contains("1/5 passed") && s.contains("GitHub CLI") && s.contains("Passed"),
                "{s}"
            );
            assert!(
                s.contains("Verify this account") && s.contains("Details"),
                "{s}"
            );
        }
        assert!(render(&view, &data, 120, 24).contains("Blocked"));
        assert!(render(&view, &data, 28, 7).contains("Resize"));
        assert!(render(&view, &[], 60, 20).contains("No matches"));
        render(&view, &data, 1, 1);
    }

    #[test]
    fn filtered_indices_and_confirmation_stay_bound_to_the_selected_route() {
        use KeyCode::*;
        let mut view = View::default();
        let mut data = rows();
        assert_eq!(view.batch(&data), [0, 4]);
        data[4].installed = Some(false);
        assert_eq!(view.batch(&data), [0]);
        press(&mut view, &data, Tab);
        assert_eq!(view.visible(&data), [0, 4]);
        for c in "/LAB".chars() {
            press(&mut view, &data, Char(c));
        }
        assert!(view.batch(&data).is_empty());
        press(&mut view, &data, Enter);
        assert!(view.pending.is_none());
        press(&mut view, &data, Char('v'));
        assert!(render(&view, &data, 36, 14).contains("gitlab"));
        press(&mut view, &data, Esc);
        assert!(matches!(press(&mut view, &data, Char('y')), Step::Draw));
        press(&mut view, &data, Char('v'));
        assert!(matches!(
            press(&mut view, &data, Char('y')),
            Step::Run(Request::One(Action::Verify, 4))
        ));
        press(&mut view, &data, Esc);
        assert_eq!(view.visible(&data).len(), 5);
        assert!(matches!(press(&mut view, &data, Esc), Step::Quit));
    }

    #[test]
    fn unsupported_operations_and_potentially_sensitive_errors_stay_local() {
        let mut view = View {
            index: 2,
            ..View::default()
        };
        let mut data = rows();
        press(&mut view, &data, KeyCode::Enter);
        assert!(view.pending.is_none());
        assert!(!apply(
            &mut data[2],
            Err(io::Error::other("fixture-private-text"))
        ));
        let screen = render(&view, &data, 108, 24);
        assert!(screen.contains("Failed"));
        assert!(!screen.contains("fixture-private-text"));
    }
}
