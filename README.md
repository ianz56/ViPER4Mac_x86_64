# ViPER4Mac x86_64

System-wide audio effects processor for macOS, ported from ViPER4Android.

ViPER4Mac brings the legendary ViPER audio processing engine to macOS. It captures all
system audio, applies ViPER effects in real-time, and routes the result to the output device.

This repository targets Intel Macs and uses a CoreAudio HAL virtual-output driver. It is
not a system extension. Audio playback and device compatibility must be validated on the
target Mac; builds and source inspection alone cannot establish real-time audio quality.

## Features

- FIR Equalizer with 10, 15, 25, or 31 bands
- ViPER Bass enhancement (Natural, Pure Bass, Subwoofer modes)
- ViPER Clarity (Natural, OZone, XHiFi modes)
- Tube Simulator and AnalogX warmth processing
- Spectrum Extension
- Field Surround with stereo widening, mid image, and depth control
- Differential Surround
- Headphone Surround+ (VHE) for virtual surround on headphones
- Reverberation with full room modeling
- FET Compressor
- Playback Gain Control (AGC)
- Auditory System Protection (CURe crossfeed)
- Speaker Optimization (speaker mode)
- ViPER-DDC device correction (.vdc profiles)
- Convolver with WAV/IRS impulse responses
- Dynamic System headphone compensation

## Support and requirements

- **Architecture:** Intel Mac (`x86_64`) only (not an Apple Silicon universal binary).
- **Minimum OS:** The app target is configured for macOS 15.6, and both the driver target
  and installer manifest (`installer/Distribution.xml`) enforce **macOS 15.7 or later**.
- **Tested configuration:**
  - Realme Book Prime Hackintosh (Intel Core i5-11320H, `x86_64`, SMBIOS `MacBookPro16,2`)
    running **macOS Tahoe 26.7.3 (`25G342`)**.
  - Physical outputs on tested machine: **Built-in Output** (Built-in, 2 ch, 44.1 kHz) and
    **G435 Wireless Gaming Headset** (Logitech USB, 2 ch, 48 kHz).
  - Physical listening confirmed substantially reduced kick-induced pumping with Dynamic
    System enabled while preserving Dynamic System bass character. Brief broadband gain
    reduction can still occur during strong kick transients when peaks exceed `0 dBFS`.
  - macOS Sequoia 15.7.4 was reported as tested by the original upstream fork.
- **Known hardware and distribution limitations:**
  - Other Intel Mac models, non-stereo/multi-channel outputs, and macOS versions earlier
    than 15.7 have not been independently validated.
  - Binaries and the `.pkg` installer use **ad-hoc code signing only** and are **not**
    Developer ID signed or notarized; macOS Gatekeeper may block installation until approved.
- **Build prerequisites:** Xcode and Xcode command-line tools (plus CMake for `libASPL`).
  The virtual driver is an `AudioServerPlugIn` installed in `/Library/Audio/Plug-Ins/HAL`.

The virtual driver advertises 44.1, 48, 88.2, and 96 kHz. ViPER4Mac attempts to synchronize
the virtual stream with the selected physical output; when the stream formats remain at
different rates, the app uses CoreAudio sample-rate conversion. The physical output does
not need to be forced to a single system-wide rate.

## Installation

### Package Installer

Download `ViPER4Mac.pkg` and `ViPER4Mac.pkg.sha256` from the
[releases page](https://github.com/ianz56/ViPER4Mac_x86_64/releases), verify the checksum
(`shasum -a 256 -c ViPER4Mac.pkg.sha256`), then open the installer and follow the
prompts. Because the app, driver, and `.pkg` installer use ad-hoc signing only and are not
Developer ID signed or notarized, macOS Gatekeeper may block the installer until allowed
in Privacy & Security.

### From source

- Xcode with command line tools required

```bash
git clone --recursive https://github.com/ianz56/ViPER4Mac_x86_64.git
cd ViPER4Mac_x86_64
make build
make release-artifacts
```

The installer package and SHA-256 checksum are written to `build/ViPER4Mac.pkg` and
`build/ViPER4Mac.pkg.sha256`. Installation requires administrator privileges. To install
from source, run `make install`; to remove the app and driver, run `make uninstall`.

## Usage

ViPER4Mac works by installing a virtual audio driver that captures system audio, applies effects in real time, and routes it to your device.

Click the "V" icon in the menu bar to open the control panel. Toggle effects on or off
globally, or expand individual sections to fine-tune parameters. The app automatically
detects whether you're using headphones or speakers and switches profiles accordingly.
You can also override this manually if you have multiple output devices.

Each mode (headphone/speaker) maintains its own independent settings.

### Presets and Profiles

User data lives in `~/Library/Application Support/ViPER4Mac/`. You can import and export:

- **Full presets** (JSON) capturing all effect settings at once
- **DDC profiles** (.vdc) for device-specific frequency correction
- **Convolver kernels** (WAV/IRS) for impulse response processing
- **EQ presets** and **Dynamic System presets** individually

The app supports Launch at Login and remembers all settings between sessions.

## Uninstall

```bash
make uninstall
```

`make uninstall` removes the installed app and driver and restarts CoreAudio. It does not
remove user presets or logs under `~/Library/Application Support/ViPER4Mac` and
`~/Library/Logs/ViPER4Mac`; remove those separately only if you intend to delete that data.

## Diagnostics and troubleshooting

After launching the app and reproducing an audio issue, run:

```bash
./tools/collect-audio-diagnostics.sh
```

The script creates a private report on the Desktop containing macOS/architecture details,
CoreAudio's device and nominal-format inventory, the shared-ring file status, recent
ViPER4Mac app/driver logs (including the runtime stream-format and DSP counters), and
relevant process status. Review the report for device names or other information you do
not want to share before attaching it to a support request.

If the virtual device is missing, verify that `ViPER4Mac.driver` is installed in
`/Library/Audio/Plug-Ins/HAL`, inspect `/Library/Logs/ViPER4Mac/driver.log`, and restart
CoreAudio (which interrupts audio for all apps). If playback is silent or unreliable,
collect diagnostics after reproducing the issue; do not assume that a successful build
proves that the driver loaded or that audio is being processed.

For local hardware validation, test both a 48 kHz physical output and a 44.1 kHz output.
Play a known-pitch reference, listen for dropouts, switch outputs while audio is active,
and verify effects with EQ, bass processing, and convolution separately. Confirm the
runtime logs report the selected physical/virtual stream formats, AUHAL client format,
buffer occupancy, underruns, and DSP processed/bypassed block counts. A report from one
Mac does not establish compatibility with another device or macOS release.

## Development and release

Build the Intel application and driver, then package them with:

```bash
make clean
make test
make build
make release-artifacts
```

Set `VERSION` and `DRIVER_VERSION` on the `make` command line when preparing a versioned
artifact. `make test` runs portable C tests for 44.1/48 kHz converter frame requirements,
invalid rates, shared-ring wraparound, full-buffer accounting, partial reads, and
starvation. These tests do not replace the macOS/CoreAudio build or hardware validation.
The GitHub Actions workflows target GitHub's Intel `macos-15-intel` runner, verify the
submodule gitlinks (including the `ianz56/ViPERDSP` `v1-limiter-opt` pin), run
`make test` (including the offline Dynamic System and `SoftwareLimiter` regression suite),
and build/validate `ViPER4Mac.pkg` and `ViPER4Mac.pkg.sha256`. Tagged `vX.Y.Z` builds
publish stable releases (`vX.Y.Z-*` tags publish prereleases) only after all checks pass.
Packages are ad-hoc signed only and are not Developer ID signed or notarized.

## Credits

- **ViPER4Android** by Zhuhang and ViPER520
- **ViPERDSP** reverse engineering by Martmists, Iscel, and likelikeslike ([upstream](https://github.com/likelikeslike/ViPERDSP), maintained `v1-limiter-opt` fork at [ianz56/ViPERDSP](https://github.com/ianz56/ViPERDSP))
- **libASPL** by [gavv](https://github.com/gavv/libASPL)
- **TPCircularBuffer** by [Michael Tyson](https://github.com/michaeltyson/TPCircularBuffer)
