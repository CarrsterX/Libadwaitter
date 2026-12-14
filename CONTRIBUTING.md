# Contributing to Libadwaitter

Thank you for your interest in contributing to the **Libadwaitter** ecosystem (`libadwaitter`, `adwaitter`, and `adwaitter_icons`)!

## Core Architectural Rules

1. **Zero `package:flutter/material.dart`**:
   - Never import `package:flutter/material.dart` or `package:flutter/cupertino.dart` in any package or in `example/`.
   - All components are built directly on `package:flutter/widgets.dart` and `package:flutter/rendering.dart`.
2. **Feature-Driven Design (FDD) & Atomicity**:
   - Reusable UI primitives (atoms) belong in `packages/adwaitter`.
   - Native platform bridges (`AdwPortal`, `AdwPty`, `AdwStorage`, `AdwMediaSession`, `AdwSystemTray`, `AdwDragAndDrop`) and pre-built Universal GNOME Views belong in `libadwaitter`.
   - Keep widgets modular, composable, and themed exclusively through `AdwTheme` / `AdwColorScheme` (no hardcoded colors).
3. **English-Only Repository Content**:
   - All source code, comments, `dartdoc` documentation, commit messages, and CLI output must be written in English.
4. **Branching**:
   - Target all pull requests to the `dev` branch.

## Before Opening a Pull Request

Run the following checks locally and ensure they pass with **0 errors and 0 warnings**:

```bash
# Static analysis
flutter analyze lib
cd packages/adwaitter && flutter analyze lib
cd ../adwaitter_icons && flutter analyze lib

# Unit & widget tests
flutter test
cd packages/adwaitter && flutter test
cd ../adwaitter_icons && flutter test

# Dartdoc link validation
dart doc --validate-links
cd packages/adwaitter && dart doc --validate-links
cd ../adwaitter_icons && dart doc --validate-links
```

## Reporting Issues

When filing a bug report, please include:
- Target platform (Linux Wayland/X11, Windows, Android, Web/WASM, macOS, iOS)
- Flutter version (`flutter --version`)
- Minimal reproducible example or steps to reproduce in `example/`
