#!/usr/bin/env python3
"""Place named workspaces on active niri outputs after topology changes."""
import argparse
import json
import os
import socket
import sys


def request(message):
    with socket.socket(socket.AF_UNIX) as conn:
        conn.connect(os.environ["NIRI_SOCKET"])
        conn.sendall((json.dumps(message) + "\n").encode())
        with conn.makefile("r") as stream:
            line = stream.readline()
    if not line:
        raise RuntimeError("niri closed the IPC connection")
    reply = json.loads(line)
    if "Err" in reply:
        raise RuntimeError("niri: " + str(reply["Err"]))
    return reply["Ok"]


def active_outputs(outputs, ranking):
    active = {name: value for name, value in outputs.items() if value["logical"] is not None}
    rank = {name: i for i, name in enumerate(ranking)}
    return sorted(active, key=lambda n: (rank.get(n, len(rank)), active[n]["logical"]["x"], active[n]["logical"]["y"], n))


def plan(outputs, workspaces):
    if not outputs:
        return []
    named = {w["name"]: w for w in workspaces if w["name"] in {str(i) for i in range(1, 10)}}
    if len(named) != 9:
        raise RuntimeError("expected named workspaces 1 through 9 in niri configuration")
    moves = []
    for i in range(1, 10):
        target = outputs[min((i - 1) // 3, len(outputs) - 1, 2)]
        workspace = named[str(i)]
        if workspace["output"] != target:
            moves.append((workspace["id"], target))
    return moves


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", action="append", default=[], help="output name, in preferred rank order (repeatable)")
    args = parser.parse_args()
    if len(set(args.output)) != len(args.output):
        parser.error("output names must be unique")
    previous = None
    with socket.socket(socket.AF_UNIX) as events:
        events.connect(os.environ["NIRI_SOCKET"])
        events.sendall(b'"EventStream"\n')
        with events.makefile("r") as stream:
            reply = json.loads(stream.readline())
            if reply.get("Ok") != "Handled":
                raise RuntimeError(f"cannot subscribe to niri events: {reply}")
            for line in stream:
                event = json.loads(line)
                if "WorkspacesChanged" not in event:
                    continue
                outputs = active_outputs(request("Outputs")["Outputs"], args.output)
                topology = frozenset(outputs)
                if topology != previous:
                    # Events may already be queued while moving; read current state.
                    for workspace_id, output in plan(outputs, request("Workspaces")["Workspaces"]):
                        request({"Action": {"MoveWorkspaceToMonitor": {"output": output, "reference": {"Id": workspace_id}}}})
                    previous = topology
            raise RuntimeError("niri event stream closed")


if __name__ == "__main__":
    try:
        main()
    except (OSError, KeyError, ValueError, RuntimeError) as error:
        print(f"niri-displays: {error}", file=sys.stderr)
        sys.exit(1)
