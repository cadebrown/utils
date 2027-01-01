---
name: personal-media
description: Use Spotify playback and playlists, inspect Steam installations and save sync, or organize YouTube playlists for the selected account. Use media-delivery for file conversion and studio workflows for production.
---

# Control the intended library

Identify the selected service, account or channel, destination device and exact operation. If `setup accounts --help` is available, use `setup accounts find spotify` or the target service name and check the returned profile. Inspect the available connector actions or installed client. An installed app, linked account and successful playback are independent facts. If a required feature is missing, offer a preview from authorized metadata or use the signed-in official app. Never reuse another client's session data.

| Selected route | Prerequisite to check |
| --- | --- |
| Connector | Find the exact action in this agent client and confirm the authorized account. A desktop app alone cannot establish connector access. |
| Browser | Confirm a usable browser session and the selected channel on the service page. A Workspace login alone does not verify access to a YouTube channel. |
| Native | Check for the app bundle on macOS or the launcher and a usable graphical session on Linux. A catalog entry or a shell on a remote host alone cannot establish this. |

## Spotify

- Check available devices and playback state before changing playback. Choose the requested player by its current name and identifier. If two speakers share a name or no player is available, resolve that before playback. Leave volume, shuffle, repeat, queue and other devices alone unless the task concerns them.
- Resolve the exact artist, track, recording or episode. Queue and immediate playback have different effects. After an action verify the selected device and current item or queue. Report when the provider cannot establish the result. Do not enqueue a second copy on an ambiguous timeout.
- Use the [Spotify device reference](https://developer.spotify.com/documentation/web-api/reference/get-a-users-available-devices) for an authorized API integration. Never fetch protected music files to complete a playback or catalog task.

## Spotify and YouTube playlists

Read the whole target list, following every page. For YouTube use the selected channel and [playlistItems.list](https://developers.google.com/youtube/data/reference/rest/v3/playlistItems/list) when available. Keep playlist entry IDs separate from media IDs. Preserve duplicates, unavailable entries, positions and visibility.

Calculate additions, removals and moves against the requested final order. Compare ordered entry IDs or use the occurrence and original position of each repeat if the interface exposes only media IDs. For a missing page or a hidden entry, stop before a replace or reorder. In a dry run show the proposed difference with no remote writes. Before an authorized change, reread the playlist and stop for concurrent edits. Verify the resulting order and visibility. Never silently publish, remove, comment, change privacy or modify shared libraries. Require explicit authorization for these operations.

## Steam

Check the selected library, game AppID, installed build, branch, compatibility settings, free space and save location. For a move, update or compatibility change, confirm the game is closed. Check the title's [Steam Cloud](https://partner.steamgames.com/doc/features/cloud) support, sync state and local save backup. If local and cloud saves disagree, preserve both and report their timestamps before choosing either. Use the client's supported controls. Verify the installed location and version afterward. Do not start a game or interrupt another session just to check its installation.

**Check.** A private playlist contains A, B, A. Moving the last entry to the front yields A, A, B. Rerunning against that order requires zero changes.
