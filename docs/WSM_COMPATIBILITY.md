# WSM (Windows Subsystem for macOS) on this PC

Checked 21 December 2026. Nothing was installed or changed.

## Verdict

**Not usable on this laptop, and not recommended for this project even on a stronger PC.** Use GitHub's hosted Macs to build and test, and a real or rented Mac when it is time to put the app on an iPhone.

## This PC (read directly from Windows)

| Item | Found | WSM's own stated need for iOS Simulator |
|---|---|---|
| Windows | 11 Pro, 64-bit | Windows 10 21H2 or 11, x64: met |
| CPU | Intel Core i3-1305U, 5 cores / 6 threads | "6 or more vCPUs recommended": not met once Windows keeps any for itself |
| RAM | 7.7 GB | 16 GB, with at least 8 GB given to macOS: **not met** |
| Graphics | Intel UHD (integrated), driver 32.0.101.7082 | Vulkan 1.3 driver; the project names Intel UHD drivers as lacking needed features, falling back to no GPU acceleration: **not met** |
| Free storage | C: 51 GB, D: 68 GB, G: 48 GB (one NVMe SSD) | About 20 GB for the runtime plus Xcode (tens of GB) and simulator: tight |
| Hypervisor | Running (Virtual Machine Platform on, WSL service running). Windows Hypervisor Platform feature is **off** | Needs Windows Hypervisor Platform on |
| Vulkan loader | Present | — |

With a hypervisor already running, Windows reports "virtualization enabled in firmware: false"; that reading is an artefact, not a fault.

## The project (read from its GitHub pages, not tested)

- Repository exists: github.com/mxhm11cr/WSM, about 8.1k stars, Apache-2.0 for its own code.
- Latest release 0.2.9, dated 20 December.
- Built on QEMU with OpenCore, accelerated through Windows Hypervisor Platform.
- States that Xcode and the iOS Simulator are supported, adding that app and hardware compatibility can still vary. GPU workflow "fully tested on one NVIDIA-equipped PC".
- States that its installer and programs are not code-signed, so SmartScreen and antivirus flag them.
- Downloads macOS from Apple's servers during setup.
- Says nothing about Apple's licence terms.

All of the above are the developer's claims. None was verified by running it.

## Not verified by anyone here

Whether Claude Code's simulator pane, MobileBuildMCP, AVFoundation export, Metal, Core Image, VideoToolbox, or H.264/HEVC encoding behave correctly inside it. For a video editor these are the parts that matter, and a virtual GPU without acceleration would make preview and export results meaningless.

## Why not, beyond hardware

- **Licence:** Apple's macOS licence allows macOS only on Apple-branded hardware. Running it on this PC would break those terms, and the app is meant to be sold.
- **Security:** an unsigned installer that needs security warnings dismissed is a poor place for an Apple ID or App Store signing keys.
- **Trust in results:** a pass in an unofficial virtual Mac would still have to be repeated on real Apple hardware.

## What to use instead

| Need | Option | Cost |
|---|---|---|
| Compile and run all tests | GitHub Actions hosted Mac (workflow already in `.github/workflows/ci.yml`) | Free for public repositories; a monthly allowance of minutes for private ones |
| See and tap the app in a simulator | Rented cloud Mac by the hour or month (for example MacinCloud, AWS EC2 Mac, Scaleway Mac mini) | Paid; check current prices |
| Install on your iPhone, publish | A Mac with Xcode (a used Apple Silicon Mac mini is the cheapest long-term route) plus the Apple Developer Program | Developer Program is 99 USD a year |
