# Changelog

## Unreleased

- Synchronize the virtual device's nominal sample rate with its stream physical and
  virtual formats, and advertise the supported 44.1, 48, 88.2, and 96 kHz stream formats.
- Configure the AUHAL client format at the physical output rate and keep AudioConverter
  input storage separate from the converter's source-ring storage. Size the converter
  prefetch from the input/output rate ratio and stop prefetch when the ring makes no
  progress, avoiding a render-thread spin during starvation.
- Move shared-memory inode checks and remapping out of the render callback; serialize
  output-device changes and report stream formats, ring occupancy, underruns, and DSP
  processed/lock-bypassed blocks.
- Avoid blocking on the software-volume lock in the render callback and clear buffered
  source frames before starting a reconfigured output unit.
- Correct the virtual driver's initial timestamp period and remove unused PLL state that
  did not perform clock-drift correction.
- Add a macOS audio diagnostics collector and a release-artifact target that generates a
  SHA-256 checksum alongside the installer.

Playback pitch, continuity, effects, and Tahoe compatibility still require validation on
physical Intel Macs. This changelog does not claim that those behaviors have been verified.
