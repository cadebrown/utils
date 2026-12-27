// Synthetic 64 × 18 frame for tui.png. In a disposable copy of this workspace,
// mkdir -p tools/setup/examples && cp docs/review/tui.rs tools/setup/examples/
// env -u NO_COLOR cargo run --locked --quiet -p setup --example tui > frame.ansi
// Replay frame.ansi in a fresh 64 × 18 terminal. The screenshot uses xterm.js 6
// with WebGL, Menlo 28 px and a dark palette. No system probes run.

#[path = "../src/display.rs"]
pub mod display;
#[path = "../src/state.rs"]
pub mod state;
pub mod tui {
    include!("../src/tui.rs");

    pub fn example(status: &Status) -> io::Result<()> {
        use ratatui::{
            Terminal, TerminalOptions, Viewport, backend::CrosstermBackend, layout::Rect,
        };
        let mut terminal = Terminal::with_options(
            CrosstermBackend::new(io::stdout()),
            TerminalOptions {
                viewport: Viewport::Fixed(Rect::new(0, 0, 64, 18)),
            },
        )?;
        let mut view = View {
            samples: vec![
                12, 16, 19, 18, 23, 25, 22, 18, 19, 27, 35, 52, 65, 63, 74, 68, 50, 43, 28, 26, 18,
                16, 14, 12, 16, 21, 22, 20, 31, 37, 42, 41, 45, 38, 30, 28, 19, 23, 16, 12, 17, 20,
                28, 55, 71, 82, 88, 79, 68, 51, 43, 45, 36, 27, 24, 22, 19, 25, 34, 39, 34, 28,
            ],
            ..View::default()
        };
        terminal.draw(|frame| view.render(frame, status))?;
        Ok(())
    }
}

fn main() -> std::io::Result<()> {
    use state::{Inventory, SCHEMA, Space, Status, VERSION};
    let gib = 1 << 30;
    tui::example(&Status {
        schema_version: SCHEMA,
        version: VERSION,
        hostname: Some("sample".into()),
        os: Some("Linux".into()),
        architecture: "x86_64",
        cpu: Some("Example CPU".into()),
        logical_cpus: 8,
        uptime_seconds: 185400,
        load: [1.24, 0.97, 0.81],
        memory: Space {
            used_bytes: 12 * gib,
            total_bytes: 32 * gib,
        },
        disk: Some(Space {
            used_bytes: 308 * gib,
            total_bytes: 512 * gib,
        }),
        generation: Some(42),
        running_matches_profile: Some(true),
        source_age_seconds: Some(7980),
        inventory: Some(Inventory {
            host: "sample".into(),
            revision: "a1b2c3d".into(),
            source_timestamp: Some(1_700_000_000),
            tools: ["git", "jq", "tmux", "rg", "fd", "fzf", "bat", "zsh"]
                .map(String::from)
                .into(),
            capabilities: vec!["development".into(), "remote".into()],
            versions: Default::default(),
            external: vec![],
        }),
        inventory_error: None,
    })
}
