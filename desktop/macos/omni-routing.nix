# Ordered OmniWM custom grids. Leave routing absent in the portable preset.
arrangements:
let
  inherit (builtins) all attrNames concatStringsSep elem isAttrs isInt isList isString length match toJSON;
  fields = keys: row: isAttrs row && all (key: elem key keys) (attrNames row);
  uuid = value: isString value && match "[[:xdigit:]]{8}(-[[:xdigit:]]{4}){3}-[[:xdigit:]]{12}" value != null;
  normalize = builtins.replaceStrings [ "A" "B" "C" "D" "E" "F" ] [ "a" "b" "c" "d" "e" "f" ];
  distinct = keys: length keys == length (attrNames (builtins.listToAttrs
    (map (name: { inherit name; value = true; }) keys)));
  validMonitor = row:
    fields [ "monitorName" "monitorDisplayUUID" "monitorDisplayId" "gridColumn" "gridRow" ] row
    && isString (row.monitorName or null) && match "[^[:cntrl:]]+" row.monitorName != null
    && isInt (row.gridColumn or null) && isInt (row.gridRow or null)
    && (!(row ? monitorDisplayUUID) || uuid row.monitorDisplayUUID)
    && (!(row ? monitorDisplayId) || (isInt row.monitorDisplayId && row.monitorDisplayId >= 0));
  identity = row:
    if row ? monitorDisplayUUID then "uuid:" + normalize row.monitorDisplayUUID
    else if row ? monitorDisplayId then "id:" + toString row.monitorDisplayId
    else "name:" + row.monitorName;
  validGrid = grid:
    fields [ "id" "monitors" ] grid && uuid (grid.id or null)
    && isList (grid.monitors or null) && grid.monitors != [] && all validMonitor grid.monitors
    && distinct (map identity grid.monitors)
    && distinct (map (row: toJSON [ row.gridColumn row.gridRow ]) grid.monitors);
  monitor = row: "    { monitorName = ${toJSON row.monitorName}"
    + (if row ? monitorDisplayUUID then ", monitorDisplayUUID = ${toJSON row.monitorDisplayUUID}" else "")
    + (if row ? monitorDisplayId then ", monitorDisplayId = ${toString row.monitorDisplayId}" else "")
    + ", gridColumn = ${toString row.gridColumn}, gridRow = ${toString row.gridRow} },\n";
  grid = row: "  { id = ${toJSON row.id}, monitors = {\n"
    + concatStringsSep "" (map monitor row.monitors) + "  } },\n";
in
assert isList arrangements && all validGrid arrangements && distinct (map (g: normalize g.id) arrangements)
  || throw "OmniWM requires unique arrangement UUIDs, named displays and distinct integer grid positions";
if arrangements == [] then "" else
  "routing = { mode = \"custom\", arrangements = {\n" + concatStringsSep "" (map grid arrangements) + "} },\n"
