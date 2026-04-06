# AI Studio Push-to-Talk Integration Guide

This project can be configured as a backend control layer for a push-to-talk app built in AI Studio.

## What Works

A push-to-talk app typically needs three pieces:

1. **Voice trigger / mic UI** in AI Studio
2. **Intent parser** (e.g., map "start recording" to a command)
3. **Ableton transport/control backend**

This repository provides piece #3 through a local TCP JSON interface on `127.0.0.1:9004`.

## Recommended Architecture

```text
AI Studio Push-to-Talk UI
    ->
Intent mapping (tool/function layer)
    ->
Local bridge service (Python/Node)
    ->
ClaudeMCP_Remote TCP server (port 9004)
    ->
Ableton Live
```

## Setup Steps

1. Install this Remote Script with `bash install.sh`.
2. Enable `ClaudeMCP_Remote` in Ableton Live's Control Surface preferences.
3. Verify connectivity:
   - `python3 examples/test_connection.py`
4. In your AI Studio app, define actions that call your bridge service.
5. In the bridge service, forward JSON commands to `127.0.0.1:9004`.

## Example Command Mapping for Push-to-Talk

- "Start playback" -> `{"action":"play"}`
- "Stop playback" -> `{"action":"stop"}`
- "Set tempo to 124" -> `{"action":"set_tempo","bpm":124}`
- "Arm track 1" -> `{"action":"arm_track","track_index":0,"armed":true}`
- "Record session" -> `{"action":"set_session_record","record":true}`

## Minimal Python Bridge Function

```python
import socket
import json


def send_to_ableton(action, **params):
    sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    sock.connect(("127.0.0.1", 9004))
    message = json.dumps({"action": action, **params}) + "\n"
    sock.sendall(message.encode("utf-8"))

    response = b""
    while b"\n" not in response:
        response += sock.recv(4096)

    sock.close()
    return json.loads(response.decode("utf-8"))
```

## Latency and Reliability Notes

- Keep AI Studio and Ableton on the same machine for lowest latency.
- Use short, deterministic intent phrases for push-to-talk commands.
- Add a confirmation phrase for risky actions (delete clip, stop all clips, etc.).
- Handle `{"ok": false, "error": "..."}` responses in your bridge service.

## Security Notes

- The script listens on localhost only (`127.0.0.1`).
- Avoid exposing port `9004` externally.
- If you add remote access, put authentication in your bridge service.

## Limitations

- This repository does not provide built-in speech recognition.
- AI Studio integration is done via your app-level tool/function wiring.
- Some advanced arrangement actions are simplified by LiveAPI constraints.

In short: **yes, it can be configured for an AI Studio push-to-talk app**, with a thin bridge layer that translates voice intents into the JSON actions exposed by this project.
