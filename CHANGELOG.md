# Changelog

## v1.0.0 - 2026-12-11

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
- Pin `ViPERDSP` to `ianz56/ViPERDSP` (`bb9ff3caa806b888a1f34ffebac0b6bb5bf96f9c`),
  which builds on `29226d78e8198e5c05623f10e9701ebb0794126f` with the backported
  256-sample lookahead `SoftwareLimiter` invariant, `80 ms` runtime sample-rate-aware
  release across `44.1/48/88.2/96 kHz`, `0.35 ms` lookahead attack ramp, and sample-rate
  propagation from `ViPER`.
- Add a pre-allocated buffer adapter in `ViPERBridge`, propagate sample-rate changes to
  effects on device changes, build `libASPL` in `Makefile` for clean CI builds, align
  `installer/Distribution.xml` to macOS `15.7`, align `ViPERState` Dynamic System defaults
  and atomic coefficient dispatch, and add offline Dynamic System / `SoftwareLimiter`
  regression tests.
- Add a macOS audio diagnostics collector and GitHub Actions `macos-15-intel` CI and
  release workflows with bundle architecture, minimum OS, payload, and SHA-256 checks.

### Hardware validation and known limitations

- Physically tested on a Realme Book Prime Hackintosh (Intel Core i5-11320H, `x86_64`,
  `MacBookPro16,2`) running macOS Tahoe `26.7.3` (`25G342`) with `Built-in Output`
  (44.1 kHz, 2 ch) and `G435 Wireless Gaming Headset` (USB, 48 kHz, 2 ch).
- Physical listening confirmed substantially reduced kick-induced pumping while
  preserving Dynamic System bass character; brief broadband gain reduction still occurs
  during strong kick transients when `Dynamic System` drives peaks above `0 dBFS`.
- Other Intel Mac hardware models, multi-channel output setups, and macOS versions earlier
  than 15.7 have not been independently tested. The installer and binaries are ad-hoc
  signed only (not Developer ID signed or notarized).
