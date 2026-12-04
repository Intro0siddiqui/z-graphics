# z-graphics

Cross-platform Render Hardware Interface (RHI) and windowing/compositor layer written in Zig, built as the graphics backend for [Zawra Browser](https://github.com/Intro0siddiqui/zawra-browser).

## Backends & Platform Support

- **Linux:** Vulkan + Wayland (`vulkan.zig`, `platform/`), including DMA-BUF texture import for zero-copy WPE WebKit frame presentation and Wayland subsurface/input handling.
- **macOS:** Metal (`macos_metal.zig`) with `IOSurface` integration.
- **Windows:** Direct3D 12 (`windows_d3d12.zig`).

## Repository Layout

- `src/lib.zig` — Public entry points and C-ABI exports (`ZG_*`)
- `src/renderer.zig` — Core renderer abstraction
- `src/vulkan.zig`, `src/macos_metal.zig`, `src/windows_d3d12.zig` — Platform graphics backends
- `src/platform/` — OS windowing and input integration
- `src/smoke_test.zig` — Smoke tests
- `shaders/` — Graphics shaders

## Building

Requires a compatible Zig toolchain (see `build.zig`):

```sh
zig build
zig build test
```
