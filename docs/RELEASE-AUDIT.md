# Release audit: gaps to close before a public macOS launch

Audited from the source at v0.2.0 (3.4k lines of Swift and C). Items are ranked by how likely they are to hurt a real user.

## Fixed during this audit

| # | Issue | Impact |
|---|---|---|
| F1 | `gs_memory` required `host_statistics64` to return exactly the SDK's `HOST_VM_INFO64_COUNT` (104 words). This Mac's kernel returns 62. | **RAM showed as unavailable** (menu bar, dashboard, widgets) whenever the build SDK is newer than the OS the user runs. CI builds on macOS 26, so any user on macOS 14 or 15 was affected. It also made `systemProviderMeasuresTheHost` fail. Now it requires only the fields it reads. All 10 tests pass. |

## P0: blocks a public release

1. **No Developer ID signing or notarization.**
   - Builds are ad-hoc signed, so every download hits Gatekeeper's "can't be opened" dialog, and on current macOS the user must go through System Settings → Privacy & Security.
   - Most people will quit there. Buy the Apple Developer membership ($99/yr) and wire `notarytool` into CI; `docs/RELEASING.md` already describes the manual flow.
   - Ship a notarized `.dmg`, not a bare `.zip`.
2. **Widgets silently don't work in anything but a team-signed build.**
   - They need an App Group tied to a Team ID, and the default `bundle_id` is the placeholder `org.glassstats.app`.
   - Choose a real bundle ID you own (e.g. `app.glassstats.mac`), set it before release, and never change it afterwards: it controls Login Items, saved window frames and the App Group.
   - Until the widgets are verified on a notarized build, don't advertise them.
3. **Support matrix is unverified.**
   - `LSMinimumSystemVersion` is 14, but CI only runs on macOS 26 runners and building needs the macOS 26 SDK. F1 shows this already broke the app on older systems.
   - Either test on real macOS 14 and 15 machines (Apple Silicon and Intel), or raise the minimum to what you've tested.
4. **No auto-update path.**
   - Users cannot learn about fixes. Add Sparkle 2 (EdDSA-signed appcast on GitHub Pages) or at minimum a Homebrew cask. It is also a trust and security issue for an app that can send SIGTERM.
5. **Dead UI: Fans and Temperature.**
   - The Fans card and "Temperature sensor: Unavailable" are in the UI. Dead cards look broken in the first minute of use and invite comparison with iStat Menus and Stats.
   - Either hide them until a provider exists, or label thermal as "Thermal pressure". Don't market temperatures.

## P1: where competitors are ahead

6. **Docker discovery covers only Docker Desktop and `/var/run/docker.sock`.**
   - Missing: **OrbStack** (`~/.orbstack/run/docker.sock`), **Colima** (`~/.colima/default/docker.sock`), Rancher Desktop, Podman, and `$DOCKER_HOST` / `docker context`.
   - OrbStack and Colima are very common among Mac developers, and the closest rival (Wisp) supports several runtimes. This is the cheapest high-value fix: add the paths and read the active context.
7. **Docker ports can't be stopped from the port inspector.**
   - Docker-published ports are owned by a process inside an `.app` bundle, and the stop policy excludes anything with `.app/` in its path, so those rows can never be stopped.
   - There is also no container action. Add "Stop container" through the Engine API (`POST /containers/{id}/stop`), which needs a write call and its own confirmation.
8. **No project attribution.**
   - PortKiller and Wisp show *which project* owns a port. GlassStats shows a process name such as `node`.
   - Add the process working directory (`proc_pidinfo` with `PROC_PIDVNODEPATHINFO`), then the nearest `.git` root, then the project name. This is the biggest differentiator for the developer audience.
9. **SIGTERM only, with no outcome.**
   - After the signal the app doesn't check whether the process exited, offer "Force stop (SIGKILL)" after a timeout, or say "stopped / still running".
   - `PortStopResult.requested` counts signals sent, not ports freed, so the UI can claim success while the port is still bound.
10. **No battery panel.** Laptop users expect battery % and health. IOKit `IOPSCopyPowerSourcesInfo` is public API and sandbox-safe.
11. **GPU is capability only** (name and memory). No utilization, and no per-process network or disk I/O. Be explicit about this in the marketing.
12. **Only the primary network interface** is counted. VPN or Thunderbolt-bridge traffic is invisible.
13. **Fixed global shortcut (⌃⌥⌘G).** It can't be rebound and a registration failure is silent (`RegisterEventHotKey`'s result is ignored). Add a recorder and surface conflicts.

## P2: polish and trust

14. **Port-stop allowlist** (`/Users`, `/usr/local`, `/opt`, `/private/tmp`, `/private/var/folders`) is a good safety design but is undocumented in the UI. When a row can't be stopped, say why ("system process", "inside an app", "owned by another user") instead of hiding the action.
15. **Port scan is limited to your own processes.** The inventory reports an `inaccessible` count, so show it ("12 processes can't be inspected") rather than letting users assume the list is complete. Root-owned listeners are invisible without elevation, by design.
16. **UDP rows include unconnected sockets** and can be noisy. Default the filter to TCP listening.
17. **No crash or diagnostics path.** Add "Copy diagnostics" in Settings (OS version, arch, sampler states, Docker socket found), because users can't attach `--smoke-test` output.
18. **English only and thin accessibility.** There are accessible titles on the status item; audit VoiceOver on the dashboard and add `Reduce Transparency` and `Increase Contrast` fallbacks. Clear glass over busy wallpapers can fail contrast, and this is a likely App Store-style complaint.
19. **No Homebrew cask, no website, no release notes page.** The landing page in `site/` covers the site; the cask follows after notarization.
20. **Privacy claim needs to be provable.** The code has no network calls beyond the local Docker socket and no analytics, which is a strong selling point. Keep it that way, state it on the site, and add a test or CI grep that fails if a non-local URL or `URLSession` appears.
21. **Name and trademark.** "GlassStats" is generic. Run a USPTO/EUIPO search and check for App Store name collisions before spending on branding.
22. **Copyright line** says "GlassStats contributors". Put your name or legal entity before selling or accepting donations.

## Positioning (from the competitor table)

GlassStats isn't the broadest monitor (iStat Menus and Stats win on sensors) and isn't the only ports tool. What no one listed combines is **a glass dashboard that stays visible + port owner preview + graceful, confirmed stop + Docker, with no telemetry**. The honest one-line pitch is:

> *Your Mac's vitals, ports and containers, on glass beside your editor. Know what's holding port 3000, and stop it safely.*

The competitor claims in the pasted table are unverified by this audit; re-check them before using them publicly. The landing page deliberately doesn't name competitors.

## Suggested order

1. Done: F1 memory fix.
2. Notarized signed `.dmg` + real bundle ID + support matrix testing (P0 1–3).
3. Docker runtime discovery (6), then project attribution (8), then stop outcome and force-stop (9).
4. Hide dead cards (5), then Sparkle or a cask (4).
5. Battery (10), configurable hotkey (13), polish (14–18).
