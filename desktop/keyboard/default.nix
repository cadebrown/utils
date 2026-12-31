# The exported keymap is opaque to Home Manager. Never write to a USB device.
{
  ".config/setup/keyboards/q12-max-southpaw.json" = builtins.readFile ./q12-max-southpaw.json;
  ".config/setup/keyboards/README.md" = builtins.readFile ./README.md;
  ".config/setup/keyboards/check.py" = builtins.readFile ./check.py;
}
