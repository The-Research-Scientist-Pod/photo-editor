# PhotoEffects

A Metal-accelerated photo effects editor for macOS. Real-time GPU processing with a comprehensive suite of film simulation, color grading, and stylization tools.

## Features

- Real-time preview at 60fps
- Non-destructive editing with before/after toggle
- Full-resolution export
- User preset system with import/export
- Drag-and-drop image loading

## Requirements

- macOS 13.0+
- Metal-capable GPU
- Xcode 15+ (to build)

## Installation

1. Clone the repository
2. Open the project in Xcode
3. Build and run (⌘R)

For distribution outside the App Store, disable App Sandbox in Signing & Capabilities or set User Selected File access to Read/Write.

## Effects

### Blur

| Effect | Description |
|--------|-------------|
| Gaussian | Standard soft blur with adjustable radius |
| Motion | Directional blur with angle control |
| Radial | Zoom blur emanating from adjustable center point |

### Bloom & Glow

| Parameter | Range | Description |
|-----------|-------|-------------|
| Intensity | 0-3 | Strength of the glow effect |
| Threshold | 0-1 | Brightness cutoff for bloom |
| Radius | 0.5-2 | Spread of the glow |
| Soft Knee | 0-1 | Smoothness of threshold transition |

### Halation

Film-like light bleed around bright areas with customizable tint color. Simulates the subsurface scattering effect found in analog film.

### Color Grading

| Parameter | Range | Description |
|-----------|-------|-------------|
| Exposure | -3 to +3 | Overall brightness in stops |
| Contrast | 0.5-2 | Tonal range expansion/compression |
| Saturation | 0-2 | Color intensity |
| Temperature | -1 to +1 | Cool (blue) to warm (orange) |
| Tint | -1 to +1 | Green to magenta shift |

### Color Wheels

Three-way color correction targeting shadows, midtones, and highlights independently. Each zone has RGB multipliers for precise color control.

### Tone Mapping

| Mode | Description |
|------|-------------|
| None | Linear output |
| Reinhard | Soft compression, natural appearance |
| ACES | Film industry standard, cinematic look |
| Filmic | High contrast with controlled rolloff |

### Film Simulation

**Grain Styles**
- Fine: High-frequency subtle noise
- Coarse: Lower frequency with visible clumping
- Ektachrome: Color-aware grain with channel variance
- T-Max: High contrast black and white structure

**Damage Effects**
- Dust: Random particle overlay
- Scratches: Vertical film scratches with temporal variation

### Light Leaks

Procedural light intrusion effects with four styles:
- Warm: Orange/red tones
- Cool: Cyan/blue tones
- Rainbow: Hue-shifting gradient
- Flare: Bright core with color fringe

Position, size, and intensity are fully adjustable.

### Echo / Ghost

Multi-layer image duplication for double-vision and motion trail effects.

| Parameter | Description |
|-----------|-------------|
| Copies | Number of ghost images (2-8) |
| Distance | Spacing between copies |
| Angle | Direction of the trail |
| Decay | Opacity falloff per layer |
| Color Shift | RGB separation between echoes |

### Vignette

Edge darkening with adjustable intensity, softness, and shape (circular to rectangular).

### Chromatic Aberration

Radial RGB channel separation simulating lens fringing.

### Channel Mixer

Full 3x3 matrix for RGB channel blending. Useful for cross-processing effects and black-and-white conversion with channel weighting.

## Presets

### Built-in Presets

| Preset | Character |
|--------|-----------|
| Cinematic | Subtle bloom, ACES tone mapping, slight teal/orange split |
| Vintage | Faded blacks, warm highlights, coarse grain |
| Dreamy | Heavy bloom, soft contrast, halation |
| Neon | High saturation, strong bloom, chromatic aberration |
| HDR | Enhanced local contrast, lifted shadows |
| Bleach Bypass | Desaturated, high contrast |
| Cross Process | Color channel shifts, lifted blacks |
| Psychedelic | Radial blur, rainbow leaks, heavy chromatic aberration |
| Lo-Fi | Heavy grain, dust, scratches, light leaks |

### User Presets

- Save current settings with a custom name
- Presets persist across sessions via UserDefaults
- Export presets to JSON for sharing or backup
- Import presets from JSON files

## Controls

| Action | Input |
|--------|-------|
| Toggle before/after | Spacebar |
| Load image | Drag-and-drop or File picker |
| Open controls | Click controls button (top-right) |

## Architecture

```
PhotoEffectsApp.swift    App entry, state management, presets
ImageRenderer.swift      Metal rendering pipeline, texture management
Shaders.metal            GPU compute and fragment shaders
ControlPanel.swift       SwiftUI controls interface
```

The rendering pipeline:
1. Source image loaded as RGBA8 texture
2. Blur pass (compute shader) outputs to working texture (RGBA16F)
3. Bloom pass generates multi-level mip chain with Gaussian blur
4. Halation pass creates tinted glow from bright areas
5. Composite pass (fragment shader) applies all remaining effects
6. Output to screen (preview) or file (export)

## Export

Exports full-resolution PNG to user-selected location. The export uses the same render pipeline as preview, ensuring WYSIWYG output.

## License

MIT License. See LICENSE file for details.
