# Finder stores the list's order in an array. Other views in the same
# dictionary remain owned by the user.
{ columns, textSize ? 13, iconSize ? 16, useRelativeDates ? true }:
let
  ids = map (c: c.identifier) columns;
  valid = c: builtins.isAttrs c
    && builtins.attrNames c == [ "ascending" "identifier" "visible" "width" ]
    && builtins.isString c.identifier && builtins.match "[a-zA-Z][a-zA-Z0-9]*" c.identifier != null
    && builtins.isBool c.ascending && builtins.isBool c.visible
    && builtins.isInt c.width && c.width > 0;
in
assert builtins.all valid columns;
assert builtins.length (builtins.attrNames (builtins.listToAttrs
  (map (name: { inherit name; value = true; }) ids))) == builtins.length ids;
assert builtins.any (c: c.identifier == "name" && c.visible) columns;
assert builtins.isInt textSize && textSize > 0 && builtins.isInt iconSize && iconSize > 0;
assert builtins.isBool useRelativeDates;
{
  SettingsType = "StandardViewSettings";
  ExtendedListViewSettingsV2 = {
    inherit columns textSize iconSize useRelativeDates;
    viewOptionsVersion = 1;
    sortColumn = "name";
    showIconPreview = true;
    calculateAllSizes = false;
  };
}
