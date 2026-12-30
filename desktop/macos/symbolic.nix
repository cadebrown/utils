# Release only explicitly selected system shortcuts to other applications.
# The standard key equivalent stays in the record so it can be re-enabled.
groups:
let
  bind = number: key: code: flags: {
    name = toString number;
    value = {
      enabled = false;
      value = { type = "standard"; parameters = [ key code flags ]; };
    };
  };
  shift = 131072;
  control = 262144;
  function = 8388608;
  pair = number: shifted: code: modifiers: [
    (bind number 65535 code modifiers)
    (bind shifted 65535 code (modifiers + shift))
  ];
  choices = {
    spotlight = [ (bind 64 32 49 1048576) ];
    inputSources = [ (bind 60 32 49 control) (bind 61 32 49 (control + 524288)) ];
    spaces = (pair 79 80 123 (function + control)) ++ (pair 81 82 124 (function + control));
    missionControl = (pair 32 34 126 (function + control)) ++ (pair 33 35 125 (function + control));
    showDesktop = pair 36 37 103 function;
  };
in
builtins.listToAttrs (builtins.concatMap (g: choices.${g}
  or (throw "Unknown system shortcut group: ${g}")) groups)
