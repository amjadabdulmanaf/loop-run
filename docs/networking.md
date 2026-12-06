# Connecting the phone to the backend in WSL

The app reads the backend URL at build time:

```bash
flutter run --dart-define=API_BASE_URL=http://<host>:8080
```

## A. Android emulator (easiest, start here)
Use the default `http://10.0.2.2:8080`. The emulator maps `10.0.2.2` to Windows' localhost,
and Windows forwards localhost to WSL automatically. Nothing else to do.

## B. Real phone on the same Wi-Fi

WSL2 normally sits behind a private virtual network, so your phone can't see it.

1. **Turn on mirrored networking** (Windows 11 22H2+). Create/edit `%UserProfile%\.wslconfig`:

   ```ini
   [wsl2]
   networkingMode=mirrored
   ```

   Then in PowerShell: `wsl --shutdown`, reopen WSL, `docker compose up -d`.

2. **Allow port 8080 in the firewall** (PowerShell as Administrator):

   ```powershell
   New-NetFirewallRule -DisplayName "LoopRun API" -Direction Inbound -Protocol TCP -LocalPort 8080 -Action Allow
   New-NetFirewallHyperVRule -Name LoopRunApi -DisplayName "LoopRun API (WSL)" -Direction Inbound -VMCreatorId '{40E0AC32-46A5-438A-A0B2-2B479E8F2E90}' -Protocol TCP -LocalPorts 8080
   ```

3. Find your PC's Wi-Fi IP (`ipconfig`, e.g. `192.168.1.20`) and open
   `http://192.168.1.20:8080/health` in the phone's browser. If it shows `"status":"ok"`, run:

   ```bash
   flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8080
   ```

*Older alternative to mirrored mode:* `netsh interface portproxy add v4tov4 listenport=8080 listenaddress=0.0.0.0 connectport=8080 connectaddress=<WSL IP>` (WSL IP changes on restart).

## C. Outdoors on mobile data — Tailscale (free for personal use)

1. Install Tailscale on Windows and on your phone, sign in with the same account.
2. Note the PC's Tailscale IP (`100.x.y.z`) from the Tailscale tray icon.
3. With mirrored networking on, `http://100.x.y.z:8080/health` works from the phone anywhere.
   (Without mirrored mode, install Tailscale inside WSL instead and use that IP.)
4. Build the app with `--dart-define=API_BASE_URL=http://100.x.y.z:8080`.

Remember: the backend is only needed to **generate** routes. Once a loop is chosen the run
itself works without the server.
