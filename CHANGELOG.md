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
- Gate DSP enablement through an atomic flag so the render callback does not race a Swift
  UI Boolean, and report disabled blocks separately from lock-contention bypasses.
- If nominal rates already match but stream ASBDs do not, explicitly request physical
  and virtual stream-format synchronization and verify the resulting formats before
  starting the converter.
- Share the converter frame-demand calculation and lock-free shared-ring read/write
  accounting with portable regression tests for 44.1/48 kHz conversion, ring wrap,
  capacity, partial reads, and starvation.
- Correct the virtual driver's initial timestamp period and remove unused PLL state that
  did not perform clock-drift correction.
- Add a macOS audio diagnostics collector and a release-artifact target that generates a
  SHA-256 checksum alongside the installer. Add Intel macOS CI and tag-triggered
  hardware-validation prerelease workflows with bundle architecture and package-payload
  checks.
- Pin `ViPERDSP` to `ianz56/ViPERDSP` (`bb9ff3caa806b888a1f34ffebac0b6bb5bf96f9c`),
  which builds on `29226d78e8198e5c05623f10e9701ebb0794126f` with the backported
  256-sample lookahead `SoftwareLimiter` invariant, `80 ms` runtime sample-rate-aware
  release, `0.35 ms` lookahead attack ramp, and sample-rate propagation from `ViPER`.
- Add a pre-allocated buffer adapter in `ViPERBridge`, build `libASPL` in `Makefile` for
  clean CI builds, align `installer/Distribution.xml` to macOS 15.7, and align
  `ViPERState` Dynamic System defaults and atomic coefficient dispatch.

Playback pitch, continuity, effects, and Tahoe compatibility still require validation on
physical Intel Macs. This changelog does not claim that those behaviors have been verified.
