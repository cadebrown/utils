# Compare only the settings a consumer selected. This expression never runs pmset.
{ ac ? {}, battery ? {} }:
let
  inherit (builtins) all any attrNames concatStringsSep elem elemAt filter foldl'
    fromJSON hasAttr head isAttrs isInt isString length mapAttrs match split;
  desired = { inherit ac battery; };
  timers = [ "sleep" "displaysleep" "disksleep" ];
  switches = [
    "powernap" "tcpkeepalive" "ttyskeepawake" "networkoversleep" "womp"
    "lowpowermode" "lidwake" "acwake" "proximitywake" "lessbright"
  ];
  valid = values: isAttrs values && all (key:
    let n = values.${key}; in isInt n &&
      (if elem key timers then n >= 0 else elem key switches && elem n [ 0 1 ])
  ) (attrNames values);
  sources = { "AC Power:" = "ac"; "Battery Power:" = "battery"; };
  tokens = separator: text:
    filter (part: isString part && part != "") (split separator text);

  readLine = state: line:
    let
      fields = tokens "[[:space:]]+" line;
      key = head fields;
      inherit (state) current seen;
      source = sources.${concatStringsSep " " fields} or null;
    in
    if fields == [] then state
    else if match "[[:space:]]*[^:]+:[[:space:]]*" line != null then
      # A UPS or an unrecognized heading must end the previous section.
      if source == null || desired.${source} == {} then state // { current = null; }
      else if hasAttr source seen then throw "Duplicate power source: ${source}"
      else { current = source; seen = seen // { ${source} = {}; }; }
    else if current == null || !(hasAttr key desired.${current}) then state
    else if hasAttr key seen.${current} then throw "Duplicate power setting: ${current}.${key}"
    else if length fields != 2 || match "(0|[1-9][0-9]*)" (elemAt fields 1) == null
      || !(isInt (fromJSON (elemAt fields 1)))
    then throw "Invalid power observation: ${current}.${key}"
    else state // { seen = seen // {
      ${current} = seen.${current} // { ${key} = fromJSON (elemAt fields 1); };
    }; };
in
assert valid ac && valid battery || throw "Expected power timers in minutes and switches set to 0 or 1";
{
  inherit desired;
  compare = text:
    let
      observed = (foldl' readLine { current = null; seen = {}; } (tokens "\n" text)).seen;
      checks = mapAttrs (source: mapAttrs (key: expected:
        let actual = observed.${source}.${key} or null; in {
          inherit actual expected;
          status = if actual == null then "missing" else if actual == expected then "match" else "drift";
        }
      )) desired;
      rows = builtins.attrValues checks.ac ++ builtins.attrValues checks.battery;
    in {
      inherit checks;
      status = if rows == [] then "unselected"
        else if any (row: row.status == "missing") rows then "incomplete"
        else if any (row: row.status == "drift") rows then "drift"
        else "match";
    };
}
