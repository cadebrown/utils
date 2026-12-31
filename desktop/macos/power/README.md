# Compare power settings by source

Use this read-only check when a Mac should have different timers on battery
and AC power. It works on a saved `pmset -g custom` report. It never probes a
machine, requests administrator access or changes a setting.

From the repository root, try a synthetic report.

```sh
capture=$(mktemp)
printf 'Battery Power:\n sleep 3\nAC Power:\n sleep 40\n' > "$capture"
nix-instantiate --eval --strict --json --argstr capture "$capture" --expr '
  { capture }:
  (import ./desktop/macos/power {
    ac.sleep = 40;
    battery.sleep = 12;
  }).compare (builtins.readFile capture)'
```

The result has `status = "drift"`. AC matches. Battery sleep is 3 minutes
instead of 12. Keep a real capture outside Git and the flake export. A private
consumer can select any subset of the keys in `default.nix` and pass its own
values. Reuse the one declaration in `.desired` if another module already
owns a setting.

- Timers use minutes. A zero disables the timer. Switches use 0 or 1.
- An empty plan reports `unselected`. A missing key or source reports
  `incomplete`. Inspect `checks.ac` and `checks.battery` for every selected
  key, including drift elsewhere in an incomplete report.
- Unknown observations are ignored. Duplicates and malformed values for
  selected keys fail evaluation. Comparing the same input twice is safe.

For a common sleep timer, prefer the native [nix-darwin sleep options](https://github.com/nix-darwin/nix-darwin/blob/2f904fcb274fc2a2e3b297779c995e099ec3375e/modules/power/sleep.nix).
They use `systemsetup` without a power-source selector. Avoid combining a global
timer with a separate writer for the same timer on AC power. Apple's
`pmset(1)` manual describes `networkoversleep` changes as unsupported. Its
value here is for observation only.

Run the independent fixtures with
`nix eval --offline --json --file ./desktop/macos/power/test.nix`.
