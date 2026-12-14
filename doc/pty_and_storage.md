# PTY & Storage Bridges

`libadwaitter` provides two cross-platform system bridges used by its universal
views and available directly for custom applications:

- **`AdwPty`** — Interactive pseudoterminal (PTY) bridge for spawning and
  communicating with local shell sessions on desktop platforms (with a safe
  stub fallback on Web). Powers `AdwConsoleView`.
- **`AdwStorage`** — Storage volume and mount-point discovery bridge for
  inspecting disks, removable drives, and available space (with an in-memory
  fallback on Web). Powers `AdwFileView`.
