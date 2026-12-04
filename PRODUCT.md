# Product

<!-- impeccable:product-schema 1 -->

## Platform

macos

## Stack

Native macOS application: Swift 6, SwiftUI, AppKit (Menu Bar & Window integration), Core Audio (HAL Process Tap + custom Core Audio AudioServerPlugIn driver), AVFoundation / AudioToolbox, Accelerate (vDSP), and a lock-free C++17 real-time DSP kernel (`CSonoraDSP`), packaged as both a ready-to-open Xcode project (`SONORA.xcodeproj`) and a built `SONORA.app` bundle.

## Users

MacBook users (music listeners, movie watchers, headphone/speaker enthusiasts, and creators) who want direct, tactile, high-fidelity control over how their Mac sounds — deeper bass, clearer vocals, balanced volume, wider soundstage, and instant sound presets.

## Product Purpose

**SONORA — Audio Experience** is a native macOS audio enhancement studio that gives users real-time DSP control over system-wide Mac audio and local audio playback: making bass deeper and punchier, vocals clearer, volume consistent, and the soundstage wider and more immersive — wrapped in an aesthetic, responsive glassmorphic interface.

## Positioning

Unlike decorative mock equalizers or clunky legacy audio utilities, SONORA combines genuine lock-free real-time audio DSP (sub-harmonic bass engine, 10-band EQ, ISO-226 loudness compensation, multi-mode volume leveling, 7 effects, true-peak lookahead limiter, and 60 fps vDSP spectrum visualization) with three transparent routing modes: driverless macOS System Audio Tap, a native installable Core Audio HAL virtual driver (plus automatic BlackHole compatibility), and an instant driverless In-App Studio mode.

## Operating Context

- Runs on Apple Silicon MacBooks (macOS 14.2+, tested on macOS 26/27 SDK) with built-in speakers, Bluetooth headphones (e.g., 44.1 kHz), external DACs, and virtual audio devices (48 kHz).
- Lives both as a primary interactive desktop window (Sidebar + Stage layout) and a quick-access macOS menu bar popover, with optional Launch at Login.
- Full Russian-language user interface preserving standard audio units (Hz, dB, ms, EQ) and the brand lockup `SONORA — AUDIO EXPERIENCE`.

## Capabilities and Constraints

- **Routing Transparency**: Never fakes global system audio processing; explicitly supports and explains (1) macOS Core Audio System Audio Tap (no driver, requires System Audio Recording permission), (2) Virtual Audio Driver Bridge (`SonoraVirtualAudio.driver` HAL plug-in bundled + auto-detected `BlackHole 2ch`), and (3) Standalone In-App Studio (audio file player + live multi-track acoustic synthesizer + live input pass-through).
- **Audio Quality Constraints**: Zero audible clicks when toggling modules or presets (per-sample parameter smoothing + crossfaded bypass), zero audio-thread allocations, strict true-peak clipping protection, smooth sample-rate/drift handling across mismatched devices.
- **Full Feature Scope**: Master control, interactive real-time spectrum/bass visualization, 5-parameter Bass Boost section, 10-band EQ (31 Hz–16 kHz, ±12 dB, 11 presets + custom profiles), ISO-226 Loudness Compensation, Volume Leveling (Gentle/Balanced/Strong, intensity, attack, release, clip protection), 7 Effects (Stereo Width, Spatial Depth, Clarity, Treble Boost, Warmth, Exciter, Limiter), 8 Global Sound Modes + custom presets, Menu Bar control, Launch at Login, device selector, level meters, Reset All.

## Brand Commitments

- Brand: **SONORA — AUDIO EXPERIENCE**.
- Visual Palette (brief-pinned): Deep obsidian black (`#090A10`), graphite, rich violet, electric blue, turquoise, smooth luminous gradients, translucent liquid glass surfaces, soft ambient glow, reactive audio spectrum and bass waves.
- Layout: Translucent glass sidebar with live module status & metering + expansive main stage.
- Language: Fully Russian interface with standard technical units and mode cards matching the brief.

## Product Principles

1. **Real DSP First**: Every toggle, fader, mode, and meter maps directly to real-time audio signal processing — zero decorative or dead controls.
2. **Acoustic Craft & Tactile Luxury**: Inspired by premium hi-fi hardware, Apple Music, and modern liquid glass — deep dark contrast, purposeful light, fluid GPU motion that reacts to the actual music.
3. **Click-Free, Overload-Safe**: All parameter changes and mode switches interpolate smoothly with lookahead brickwall limiting to protect MacBook speakers and ears.
4. **Honest macOS Architecture**: System audio permissions and virtual driver installation are clearly explained, automated where possible, and complemented by an instant zero-setup In-App Studio mode.
