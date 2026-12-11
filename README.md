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

- Intel Mac (`x86_64`)
- The app target is configured for macOS 15.6 and the driver for macOS 15.7; the effective
  minimum is therefore macOS 15.7.
- The current installer manifest still allows macOS 15.0, although the driver target
  requires 15.7. Do not install on macOS earlier than 15.7; the release workflow blocks
  publication until the installer manifest is aligned.
- macOS Sequoia 15.7.4 has been reported as tested by the project. macOS Tahoe 26 and
  playback quality on specific hardware have not been independently validated.
- Xcode and the Xcode command-line tools are required to build. The virtual driver is an
  AudioServerPlugIn installed in `/Library/Audio/Plug-Ins/HAL`.

The virtual driver advertises 44.1, 48, 88.2, and 96 kHz. ViPER4Mac attempts to synchronize
the virtual stream with the selected physical output; when the stream formats remain at
different rates, the app uses CoreAudio sample-rate conversion. The physical output does
not need to be forced to a single system-wide rate.

## Installation

### Package Installer

Download the `ViPER4Mac.pkg` installer from the
[releases page](https://github.com/ianz56/ViPER4Mac_x86_64/releases), double-click it, and
follow the prompts. The driver uses ad-hoc code signing; the installer is not Developer ID
signed or notarized, so macOS Gatekeeper may block it.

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
submodule gitlinks, and build/package artifacts; tag builds are prepared as hardware-
validation prereleases only after the workflow checks pass. A clean checkout also depends
on the ViPERDSP submodule revision recorded by Git; if that pinned revision cannot be
fetched, dependency recovery is required before a reproducible build. Packages are not
notarized unless a release process signs and notarizes them separately.

## Credits

- **ViPER4Android** by Zhuhang and ViPER520
- **ViPERDSP** reverse engineering by Martmists, Iscel, and likelikeslike ([ViPERDSP](https://github.com/likelikeslike/ViPERDSP))
- **libASPL** by [gavv](https://github.com/gavv/libASPL)
- **TPCircularBuffer** by [Michael Tyson](https://github.com/michaeltyson/TPCircularBuffer)
