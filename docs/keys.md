# Keybindings that travel

A shortcut should have a stable meaning when moving between a laptop, an external keyboard and a remote desktop. Start by naming the action. Pick its key only after identifying which layer receives the event.

## An action vocabulary

| Intent | Expected result | Question to resolve before picking a chord |
| --- | --- | --- |
| Focus left, down, up or right | Move focus only | What happens at the edge of a monitor or pane grid? |
| Move | Carry the focused item in a direction | Should focus follow the item? |
| Resize | Adjust the boundary in that direction | Is the change repeatable and reversible? |
| Select a workspace | Show a numbered workspace | Does a terminal or remote session need those digits? |
| Split | Add a pane without changing the outer window | Which layer owns the split? |
| Zoom | Temporarily isolate an item | Does the same chord restore the prior arrangement? |
| Open or dismiss a terminal | Show the terminal or return to the previous target | Where does the next keystroke land? |
| Close | Dismiss the smallest intended unit | Can this discard work or terminate a remote process? |
| Lock | Require authentication before resuming | Does the shortcut really lock the device or just blank the display? |

## A candidate worth testing

Keep direction consistent with arrows and, where useful, H J K L. Give the desktop, terminal multiplexer and editor separate contexts. Choose whether a modifier changes the verb or the layer. Reserve a way to type accents, symbols and ordinary application shortcuts. Publish the complete selected bindings and explanations here once tested.

For example, a global shortcut for workspace 2 can prevent an identical shortcut from selecting terminal tab 2. A remote host cannot receive a key the local desktop already consumed. A terminal prefix followed by 2 may resolve the conflict at the cost of another keystroke. Compare that with changing the desktop modifier in a real session.

## How to evaluate the map

Test an ordinary browser, an editor, local terminal, remote shell, nested multiplexer and a different physical keyboard. For each action record the device layer, OS binding, app binding, intended recipient and observed result. Include one case where the shortcut must be ignored. Check focus after closing a window and reconnecting a monitor.

A hardware layout needs the exact model, revision, firmware and a restore method. Publish a portable map only after testing the correct device. Keep the physical unit's identity in its owner's inventory. Avoid a generator until maintaining two working maps has demonstrated what actually needs to be shared.
