let
  power = import ./.;
  plan = {
    ac = { sleep = 40; displaysleep = 8; };
    battery = { sleep = 12; powernap = 0; };
  };
  fixture = ''
    Battery Power:
      powernap     0
      hibernatefile /example/ignored
      sleep        12
    AC Power:
      sleep        40
      displaysleep 8
    UPS Power:
      sleep        99
  '';
  compare = (power plan).compare;
  matched = compare fixture;
  changed = compare (builtins.replaceStrings ["sleep        40"] ["sleep        5"] fixture);
  partial = compare " AC  Power:\r\n\tsleep\t40\r\n   ";
  rejects = expr: !(builtins.tryEval (builtins.deepSeq expr true)).success;
in
assert (power {}).desired == { ac = {}; battery = {}; };
assert ((power {}).compare fixture).status == "unselected";
assert (power plan).desired == plan;
assert matched.status == "match" && compare fixture == matched;
assert builtins.attrNames matched.checks.battery == [ "powernap" "sleep" ];
assert changed.status == "drift";
assert changed.checks.ac.sleep == { actual = 5; expected = 40; status = "drift"; };
assert changed.checks.battery.sleep == matched.checks.battery.sleep;
assert partial.status == "incomplete" && partial.checks.ac.sleep.actual == 40;
assert partial.checks.ac.displaysleep.status == "missing";
assert partial.checks.battery.powernap == { actual = null; expected = 0; status = "missing"; };
assert (compare "").status == "incomplete";
assert (compare "AC Power:\nUPS Power:\n sleep 40").checks.ac.sleep.actual == null;
assert (compare "AC Power:\nOther:\n displaysleep 8").checks.ac.displaysleep.actual == null;
assert rejects (compare (fixture + "AC Power:\n"));
assert rejects (compare "Battery Power:\n powernap 0\n powernap 1");
assert rejects (compare "AC Power:\n sleep 10 minutes");
assert rejects (compare "AC Power:\n sleep never");
assert rejects (compare "Battery Power:\n powernap");
assert rejects (power { ac = []; });
assert rejects (power { battery.sleep = -1; });
assert rejects (power { battery.displaysleep = "never"; });
assert rejects (power { ac.slep = 2; });
assert rejects (power { battery.ttyskeepawake = 2; });
assert ((power { ac.networkoversleep = 0; }).compare "AC Power:\n networkoversleep 0").status == "match";
true
