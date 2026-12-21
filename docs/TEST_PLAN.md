# Test plan

| Layer | Where | What it covers | Runs |
|---|---|---|---|
| Unit tests | `NirvaishStudioTests` | Time arithmetic, editing rules, undo, project files and upgrades, presets | Every push |
| Export tests | `NirvaishStudioTests` | Real files written; pixels and sound read back for placement, colour, speed, transitions, overlays, green screen, animation, audio mix | Every push |
| Edge cases and timings | `NirvaishStudioTests/Phase5Tests.swift` | Many short clips, mixed orientations, a damaged file, an unreadable project, large projects; prints `PERF` lines | Every push |
| UI tests | `NirvaishStudioUITests` | Launches the app with a generated demo project and uses it | Every push, standard iPhone |
| Layout tests | `NirvaishStudioUITests/LayoutTests` | Main screens in portrait, landscape, light theme and large text, with screenshots | Every push, small, standard and large iPhone |
| Accessibility audit | `NirvaishStudioUITests/AccessibilityAuditTests` | Apple's audit on eight screens; a report to read | Every push |
| Release build | CI step | Release configuration for a real iPhone compiles; manifest and plist checked | Every push |
| By hand on an iPhone | `docs/IPHONE_TEST_CHECKLIST.md` | Everything a simulator cannot show | **Not yet done** |

Simulators are chosen from whatever the build machine has, newest iOS first: one small, one standard, one large. Artifacts (logs, screenshots, `summary.txt`) are kept per run under `test-artifacts`.

Not automated, and why: the Photos and Files pickers and the share sheet belong to the system; pinch and rotate gestures are unreliable in UI tests; speech recognition has no languages in the simulator.
