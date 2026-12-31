"""Compare a Keychron Launcher export with local USB keyboard identities. Never write to HID."""
import json
from pathlib import Path
import plistlib
import subprocess
import sys


def mac_keyboards(records):
    for record in records:
        if (record.get("Transport") == "USB" and record.get("PrimaryUsagePage") == 1
                and record.get("PrimaryUsage") == 6):
            yield record.get("VendorID"), record.get("ProductID")


def check(source, devices):
    number = source["id"]
    if type(number) is not int or not 0 < number <= 0xFFFFFFFF:
        raise ValueError("Invalid keyboard identifier")
    vendor, product = divmod(number, 65536)
    selected = [p for v, p in devices if v == vendor and type(p) is int and 0 <= p <= 65535]
    print(f"Backup {vendor:04x}:{product:04x}")
    for current in selected:
        print(f"USB keyboard {vendor:04x}:{current:04x}")
    if selected != [product]:
        print("No unambiguous match. Stop before import.")
        return 1
    print("USB model matches. Verify the physical layout and save a fresh export before import.")
    return 0


def main():
    if sys.platform != "darwin" or len(sys.argv) > 2:
        print("On macOS run python3 check.py [backup.json]. Elsewhere confirm USB IDs manually.")
        return 2
    source = Path(sys.argv[1]) if len(sys.argv) == 2 else Path(__file__).with_name("q12-max-southpaw.json")
    try:
        records = plistlib.loads(subprocess.check_output(
            ["/usr/sbin/ioreg", "-a", "-r", "-c", "IOHIDDevice"], timeout=10))
        return check(json.loads(source.read_bytes()), mac_keyboards(records))
    except (OSError, ValueError, TypeError, KeyError, subprocess.SubprocessError, plistlib.InvalidFileException):
        print("Unable to verify the keyboard and export. Stop before import.", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
