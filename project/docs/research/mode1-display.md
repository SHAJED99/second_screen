---
updated: 2026-09-21
status: analysis
question: Q-01
---

# Mode 1 — how Android becomes a Windows display

Analysis only. No decision taken, nothing implemented.

The requirement (BRD §5) is that **Windows itself** reports an extra monitor —
not that we draw a picture of the desktop. That forces a display driver. The
rest of the chain follows from it.

```
Windows desktop ─► virtual monitor (driver) ─► frames ─► encode ─► transport ─► decode ─► Android surface
                          ▲                                                                    │
                          └──────────── resolution / EDID set from TabBridge ◄─────────────────┘
```

## Step 1 — creating the monitor

| # | approach | feasible | dependency | limitation |
|---|---|---|---|---|
| A1 | Own IddCx driver, from Microsoft's IndirectDisplay sample | yes | WDK, EV cert | we own driver maintenance across Windows builds |
| A2 | Adopt **VirtualDrivers/Virtual-Display-Driver** (MIT, IddCx 1.10) | yes | MIT notice | third-party release cadence; must track their fixes |
| A3 | Amyuni `usbmmidd` | yes | closed-source, redistribution terms | no source, no control, old model |
| A4 | Miracast — Android as Wireless Display sink | **no** | — | Android is a Miracast *source*; sink support is absent/vendor-specific |
| A5 | Desktop Duplication only, no driver | **no** | — | duplicates an existing display; cannot create one. Fails BRD §5 |
| A6 | Kernel-mode WDDM miniport | yes, unwise | WDK, WHQL | orders of magnitude harder; IddCx exists precisely to avoid this |

IddCx runs **user-mode in session 0**, so a driver crash does not take down the
machine. It covers 640×480 → 7680×4320 and arbitrary refresh rates, which
comfortably contains any tablet panel.

**A1 vs A2 is the real choice.** A2 is a working MIT-licensed IddCx 1.10 driver
that the Sunshine community already uses for exactly this purpose. A1 is the
same thing built from the Microsoft sample, which is where A2 itself started.

## Step 2 — signing (the part that bites)

| fact | consequence |
|---|---|
| Any driver needs a signed `.cat` to install on 64-bit Windows | test-signing mode is not shippable to users |
| Attestation signing requires an **EV code-signing certificate** | ~$200–500/yr, identity vetting, hardware token |
| Attestation-signed drivers can no longer be published to Windows Update for retail | ship it in our own installer instead — still permitted |
| VDD gets free signing via **SignPath Foundation** (OSS programme) | only if TabBridge is genuinely open-source |

This is a **business** constraint, not a technical one. If TabBridge ships
closed-source, budget an EV certificate and the attestation flow. Decide this
before writing driver code, because it changes A1/A2 economics.

## Step 3 — getting frames out

| # | approach | latency | note |
|---|---|---|---|
| F1 | IddCx swapchain — driver receives composed frames directly | lowest | `ReleaseAndAcquireBuffer`; no capture step at all |
| F2 | Desktop Duplication (DDA) against the virtual monitor | +1 copy | what Sunshine does; simpler, driver stays generic |

F1 is faster and is the reason to own the driver (A1). F2 lets the driver stay
an unmodified third-party component (A2). **This is the hidden coupling between
step 1 and step 3** — choosing A2 largely commits you to F2.

## Step 4 — encode / decode

| stage | options | note |
|---|---|---|
| encode | NVENC · AMD AMF · Intel QSV · Media Foundation fallback | vendor SDKs are lower latency than MF; three code paths |
| codec | H.264 (universal HW decode) · HEVC (better/bitrate, patchier decode) · AV1 (new HW only) | Q-05 |
| decode | Android `MediaCodec` → `SurfaceView` | 1–3 frames of decoder latency |

Desktop content is mostly static with sharp text — very different from game
streaming. Expect low average bitrate but high sensitivity to text blur, so
bitrate-per-frame matters less than keyframe/quality strategy.

## Step 5 — resolution and EDID (BRD §6)

| requirement | mechanism |
|---|---|
| detect native characteristics | ADB `wm size` / `wm density`, or the Android client reports its own metrics |
| aspect-ratio-locked dropdown | generate the list from the reported ratio; never expose free W/H |
| apply a resolution | driver advertises the chosen mode in its EDID/mode list; Windows adopts it |
| arrangement, orientation, extend/duplicate | untouched — Windows Display Settings (BRD §13) |

## Prior art worth copying or forking

| stack | what it proves | licence | mismatch |
|---|---|---|---|
| **Sunshine + VDD + Moonlight** | this exact use case works today on LAN | Sunshine GPL-3, Moonlight GPL-3, VDD MIT | GPL-3 is viral — blocks a closed-source TabBridge |
| spacedesk | commercial proof, own driver | closed | no seamless-input mode |
| Parsec / Duet | commercial proof | closed | — |

**The GPL-3 point is decisive and needs a human answer.** If TabBridge is to be
closed-source, Sunshine and Moonlight are reference material only, not code to
reuse. VDD (MIT) is reusable either way.

## Performance — what is known vs what must be measured

| figure | status |
|---|---|
| LAN 1080p60 desktop streaming is usable | reported widely for the Sunshine stack; **not measured by us** |
| USB (ADB tunnel) vs Wi-Fi bandwidth and jitter | must measure — Q-03 |
| end-to-end glass-to-glass latency | must measure — no credible number without our own pipeline |
| max usable resolution on a given tablet | bounded by its HW decoder — must measure per device |

No latency target should enter the SRS until these are measured on real
hardware.

## What this implies for Q-02

The driver is C/C++ WDK; the encoder is DirectX + vendor SDK; neither can live
in Dart. A Flutter Windows shell would be a thin UI over a large native core —
possible, but the Flutter part would own little of the product.
