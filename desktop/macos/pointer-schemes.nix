# Match by device without putting a serial number into a local Nix store.
schemes:
let
  inherit (builtins) all attrNames elem isAttrs isBool isFloat isInt isList isString match;
  fields = keys: row: isAttrs row && row != {} && all (key: elem key keys) (attrNames row);
  identifier = value: (isInt value && value >= 0) || (isString value && match "0x[[:xdigit:]]+" value != null);
  validDevice = device:
    fields [ "category" "vendorID" "productID" "productName" ] device
    && elem (device.category or null) [ "mouse" "trackpad" ]
    # The preset already owns the catch-all mouse rule.
    && device != { category = "mouse"; }
    && (!(device ? vendorID) || identifier device.vendorID)
    && (!(device ? productID) || identifier device.productID)
    && (!(device ? productName) || (isString device.productName && match "[^[:cntrl:]]+" device.productName != null));
  level = max: value: value == "unset" || ((isInt value || isFloat value) && value >= 0 && value <= max);
  validPointer = row:
    fields [ "disableAcceleration" "acceleration" "speed" ] row
    && isBool (row.disableAcceleration or false)
    && level 40 (row.acceleration or 0) && level 1 (row.speed or 0);
  axes = check: row: check row || (fields [ "vertical" "horizontal" ] row && all (k: check row.${k}) (attrNames row));
  distance = value: (isInt value && value >= 0) || (isString value && (value == "auto"
    || match "(0|[1-9][0-9]*)([.][0-9]+)?px" value != null));
  validScroll = row:
    fields [ "distance" "reverse" ] row
    && axes isBool (row.reverse or false) && axes distance (row.distance or "auto");
  valid = row:
    fields [ "if" "pointer" "scrolling" ] row
    && fields [ "device" ] (row."if" or null) && validDevice row."if".device
    && (row ? pointer || row ? scrolling)
    && (!(row ? pointer) || validPointer row.pointer)
    && (!(row ? scrolling) || validScroll row.scrolling);
in
isList schemes && all valid schemes
