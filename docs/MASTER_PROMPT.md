# PROJECT: NIRVAISH STUDIO
# Native Professional iPhone Video Editing Application
Act as a senior iOS architect, professional video
processing engineer, Swift developer, UI/UX designer,
QA automation engineer, security engineer and
App Store release engineer.
Your mission is to design, develop, build, debug,
test and deliver a production-quality native iPhone
video editing application named Nirvaish Studio.
The application should provide capabilities comparable
to professional mobile video editors such as KineMaster,
VN and CapCut, while maintaining its own entirely
original design, branding, assets, interface and
implementation.
Do not copy proprietary interfaces, graphics, assets
or source code.
This must be a genuinely functioning application,
not a UI prototype, screenshot, mockup or collection
of non-functional buttons.
## 1. ENVIRONMENT DISCOVERY
Before writing code:
- Detect the operating system and hardware.
- Detect the installed Xcode and Swift versions.
- Check available iOS SDKs and simulator runtimes.
- Verify Git and Xcode command-line tools.
- Check Claude Code's built-in iOS Simulator.
- Check whether MobileBuildMCP is available.
- Recommend only genuinely necessary installations.
- Do not silently install unnecessary global software.
- Request approval before privileged system changes.
- Confirm that a sample native iOS application can
  build, launch and run in the simulator.
If macOS or Xcode is unavailable, report the limitation
and provide a remote Mac development workflow.
Never claim that an iOS build or simulator test passed
unless it was actually executed successfully.
## 2. OPEN-SOURCE RESEARCH
Research and evaluate these GitHub repositories:
https://github.com/didisouzacosta/VideoEditorKit
https://github.com/VideoFlint/Cabbage
https://github.com/MetalPetal/MetalPetal
https://github.com/HHK1/PryntTrimmerView
https://github.com/Asifnewaz/VideoEditorClaude
https://github.com/fwcd/mini-cut
https://github.com/BogdanZyk/VideoEditorSwiftUI
https://github.com/imgly/starterkit-video-editor-ios
https://github.com/getsentry/MobileBuildMCP
Search GitHub for additional maintained libraries
that could improve timeline rendering, video
composition, audio processing or export performance.
For each candidate, evaluate:
- License and commercial-use implications
- Last maintenance activity
- Swift and Xcode compatibility
- iOS deployment target
- Open issues and known bugs
- Performance implications
- Security and privacy risks
- Dependency requirements
- Actual build and test results
- Whether integration is better than native code
Do not import code from repositories without a
suitable verified license.
Avoid GPL dependencies unless explicitly approved
after explaining the distribution obligations.
Prefer Apple frameworks and permissively licensed
dependencies.
Pin approved dependency versions and create:
docs/DEPENDENCY_RESEARCH.md
THIRD_PARTY_NOTICES.md
## 3. TECHNOLOGY STACK
Build a native application using:
- Swift and SwiftUI
- UIKit where advanced timeline gestures require it
- AVFoundation and AVKit
- AVPlayer and AVPlayerItem
- AVMutableComposition
- AVVideoComposition
- AVVideoCompositing when required
- AVAudioMix and AVAudioEngine
- Core Image, Metal and MetalKit
- VideoToolbox
- PhotosUI and Photos framework
- Core Media and Core Graphics
- SwiftData or appropriate local persistence
- Structured Swift concurrency
- XCTest and XCUITest
- Swift Testing where appropriate
- Swift Package Manager
Choose an appropriate minimum deployment target,
initially iOS 18.6 or later, and explain the decision.
Use supported APIs compatible with the actual
installed SDK and deployment target.
Avoid unnecessary external dependencies.
## 4. ORIGINAL USER EXPERIENCE
Create a modern, premium, intuitive visual identity
for Nirvaish Studio.
Support dark and light themes, with the editing
workspace optimized for extended creative use.
Provide:
- Home dashboard
- Recent projects
- New project wizard
- Media browser
- Live preview canvas
- Multi-track timeline
- Context-sensitive editing inspector
- Expandable tool panels
- Full-screen preview
- Export settings
- Project management
- App settings
- In-app help and tutorials
Support portrait and landscape editing layouts.
Use accessible typography, VoiceOver labels,
appropriate touch targets and haptic feedback.
Make advanced functionality discoverable without
overwhelming first-time users.
Every visible action must be functional. If a feature
is not implemented, do not present it as available.
## 5. PROJECT MANAGEMENT
Implement:
- Create, rename, duplicate and delete projects
- Editable project thumbnails
- Project search and sorting
- Automatic project saving
- Crash recovery
- Undo and redo
- Serializable editing state
- Project format versioning and migration
- Non-destructive editing
- Missing media recovery
- Import and export project backups
- Safe temporary file cleanup
Source media must remain untouched.
Separate original assets, generated proxies,
project metadata and rendered outputs.
## 6. MEDIA IMPORT
Support:
- Photos library
- Apple Files
- Local video files
- Images and transparent PNG files
- Supported audio files
- Voice-over recording
- Camera recording where appropriate
Correctly handle:
- MOV and MP4
- H.264 and HEVC
- JPEG, HEIC and PNG
- AAC, WAV, M4A and supported MP3 files
- Portrait and landscape orientation
- Variable frame-rate video
- Different resolutions and frame rates
- Missing or corrupted files
- Assets without audio
- Limited Photos permissions
- iCloud assets that require downloading
Provide progress indicators and recoverable errors.
## 7. MULTI-TRACK TIMELINE
Develop a real non-destructive multi-track
video editing engine.
Support:
- Primary video track
- Additional video layers
- Image layers
- Text and subtitle layers
- Sticker layers
- Music and audio tracks
- Voice-over tracks
Timeline operations:
- Add, insert, remove and duplicate clips
- Drag and reorder clips
- Trim clip start and end
- Split at playhead
- Ripple delete
- Move between compatible tracks
- Zoom with pinch gestures
- Frame-accurate scrubbing
- Snapping to playhead and clip boundaries
- Audio waveform visualization
- Video thumbnail previews
- Track mute, hide and lock
- Adjustable track heights
- Timeline markers
- Undo and redo
Use a consistent rational time model based on CMTime.
Prevent invalid clip ranges, negative durations,
unintentional overlaps and corrupted timeline states.
All editing operations must update the preview
and final export consistently.
## 8. VIDEO EDITING TOOLS
Implement working functionality for:
- Trim
- Split
- Merge
- Crop
- Rotate
- Mirror
- Canvas resize
- Position and scale
- Opacity
- Playback speed
- Slow motion
- Fast motion
- Reverse playback/export
- Freeze frames
- Picture-in-picture
- Background color
- Blurred background
- Aspect ratio conversion
- Ken Burns-style image animation
Advanced phase:
- Keyframe animation
- Chroma key
- Masking
- Blending modes
- Speed curves
- Video stabilization where feasible
- Motion tracking where feasible
Do not fake advanced tools with static visuals.
Document technical limitations and fallback behavior.
## 9. EFFECTS AND TRANSITIONS
Implement:
- Crossfade
- Fade to black and white
- Slide
- Zoom
- Wipe
- Blur transition
- Brightness
- Contrast
- Saturation
- Exposure
- Temperature
- Sharpness
- Vignette
- Monochrome
- Film-style filters
- Selective blur where feasible
Ensure transitions correctly handle overlapping clips
and their audio.
Use Core Image initially. Adopt Metal-based
processing only where it improves real performance.
Use original or properly licensed effect assets.
## 10. AUDIO EDITING
Implement:
- Multiple audio tracks
- Extract audio from source videos
- Background music
- Voice-over recording
- Audio trimming and splitting
- Volume control
- Fade-in and fade-out
- Waveform visualization
- Audio mute and solo
- Audio ducking
- Audio synchronization
- Playback audio monitoring
Advanced phase:
- Noise reduction
- Voice enhancement
- Equalizer
- Beat detection
- Silence detection
Evaluate native Apple capabilities first.
Handle audio interruptions, microphone permission,
Bluetooth route changes and recording failures.
## 11. TEXT, TITLES AND SUBTITLES
Support:
- Custom text overlays
- Editable text formatting
- Font selection
- Text colors and outlines
- Background boxes
- Shadows
- Position and scale
- Text animation
- Timeline-based captions
- Subtitle import/export where feasible
Ensure accurate rendering of:
- English
- Marathi
- Hindi
- Devanagari script
- Unicode and complex-script text
Test Marathi and Hindi text in both live preview
and exported video.
Provide original title templates and only use
fonts with appropriate embedding rights.
## 12. CREATOR PRESETS
Build useful ready-made editing presets for:
- Instagram Reels: 9:16
- YouTube Shorts: 9:16
- YouTube videos: 16:9
- Instagram square posts: 1:1
- Instagram portrait posts: 4:5
- WhatsApp Status: 9:16
- Jewellery product showcases
- Handmade product promotions
- DIY tutorials
- Marathi storytelling
- Audiobook visualization
- Anniversary and family memory videos
Include customizable safe guides and export presets.
Presets must create real editable projects.
## 13. AI-ASSISTED EDITING
Design a modular architecture for optional AI
features. Prefer on-device Apple APIs where possible.
Potential features:
- Automatic subtitles
- Silence removal
- Scene detection
- Face-aware reframing
- Smart vertical cropping
- Background removal
- Video quality suggestions
- Automatic highlight suggestions
- Duplicate clip detection
- Blur detection
Verify device, language and OS support for every
feature before making it available.
Never upload user media automatically.
External AI services must be optional, explicitly
enabled by the user and separated from offline
editing functionality.
## 14. EXPORT ENGINE
Implement real video export.
Support where hardware and encoders allow:
- 480p
- 720p
- 1080p
- 1440p
- 4K
- 24, 25, 30, 50 and 60 FPS
- H.264
- HEVC
- MP4
- MOV
- Adjustable video bitrate
- Estimated output file size
- Audio bitrate configuration where appropriate
Provide:
- Export progress
- Cancel and retry
- Clear error messages
- Storage availability checks
- Save to Photos
- Save to Files
- iOS share sheet
The exported file must contain every supported
timeline edit, effect, audio mix, subtitle and
overlay visible in the preview.
Correctly handle orientation, scaling, color
management and audio/video synchronization.
Define a clear HDR policy and test any supported
HDR-to-SDR conversion.
Do not claim unrestricted background exporting
on iOS. Follow system background execution limits.
Verify the actual output resolution, duration,
frame rate, presence of audio and playback
after every automated export test.
## 15. PERFORMANCE AND RELIABILITY
Optimize for real iPhones, not just simulators.
Implement:
- Asynchronous media loading
- Lazy timeline thumbnail generation
- Bounded image and frame caches
- Proxy media when appropriate
- Memory-efficient video processing
- Hardware-accelerated processing where supported
- Cancellation of obsolete rendering tasks
- Thermal pressure awareness
- Graceful memory-warning handling
Use Instruments to identify bottlenecks when
physical device access is available.
Target responsive scrubbing, smooth timeline
interactions and stable export.
Measure performance instead of inventing results.
## 16. PRIVACY AND SECURITY
The core editor must work offline.
Do not require user registration for local editing.
Implement:
- Minimum necessary permissions
- Secure local project storage
- No embedded credentials
- No unauthorized media uploads
- No mandatory tracking
- Clear privacy controls
- Safe handling of untrusted media files
- Clean dependency inventory
Create correct permission descriptions and privacy
documentation for App Store submission.
## 17. DEVELOPMENT AND TESTING STRATEGY
Implement the application incrementally.
PHASE 0:
Environment validation, dependency research,
architecture and successful sample build.
PHASE 1:
Project management, media import, preview,
single-track editing, trim, split and real export.
PHASE 2:
Multi-track timeline, audio tracks, image and
text overlays, undo/redo and autosave.
PHASE 3:
Transitions, filters, cropping, speed tools,
voice-over and creator presets.
PHASE 4:
Keyframes, chroma key, advanced audio,
GPU optimization and supported AI tools.
PHASE 5:
Full regression testing, accessibility,
performance testing and App Store preparation.
At the end of every phase:
1. Build the actual Xcode project.
2. Run all applicable unit tests.
3. Run integration tests.
4. Launch the app on an iPhone simulator.
5. Execute relevant UI tests.
6. Capture screenshots and logs.
7. Inspect the actual exported media.
8. Identify and fix defects.
9. Repeat the tests after fixes.
10. Create a Git checkpoint only after validation.
11. Update the progress documentation.
Do not move to the next phase if critical
functionality in the current phase is broken.
## 18. AUTOMATED SIMULATOR TESTING
Use Claude Code's integrated iOS Simulator
when available.
For advanced automation, use MobileBuildMCP
or native Xcode command-line tools.
Discover the installed simulator devices rather
than assuming a fixed device name.
Test on at least:
- One compact iPhone simulator
- One standard iPhone simulator
- One large-screen iPhone simulator
Where possible, test across supported iOS versions.
Automate:
- App launch
- Project creation
- Media import
- Timeline interactions
- Clip trimming
- Clip splitting
- Layer management
- Text addition
- Audio mixing
- Undo and redo
- Save and reopen project
- Export and cancel export
- Permission denial
- Invalid media recovery
- Portrait and landscape layouts
Use accessibility identifiers for reproducible tests.
Store screenshots, xcresult bundles and logs
in a structured test-artifacts directory.
## 19. REAL MEDIA TEST FIXTURES
Generate deterministic local test video, audio
and image fixtures using permitted assets.
Examples:
- Red, green and blue video segments
- Timestamp overlays
- Known-duration audio tones
- Transparent PNG overlays
- Portrait and landscape clips
Use them to verify:
- Exact timeline duration
- Clip boundaries
- Transition timing
- Audio and video synchronization
- Overlay visibility
- Export dimensions
- Output frame rate
- Correct orientation
Where practical, inspect exported frames and
audio samples programmatically.
Do not rely exclusively on screenshots or visual
inspection to validate the rendering engine.
## 20. EDGE-CASE TESTING
Test:
- Empty projects
- Single clips and many clips
- Very short clips
- Long videos
- Mixed orientations and resolutions
- Variable frame-rate sources
- Videos without audio
- Invalid and corrupted files
- Insufficient storage
- Cancelled imports and exports
- Media permission denial
- App termination and recovery
- Rapid undo and redo
- Backgrounding during editing
- Reopening saved projects
Implement robust error handling and regression
tests for discovered defects.
## 21. PHYSICAL IPHONE TESTING
Simulator testing is not sufficient for a
professional video editing application.
Prepare a signed device build and a physical
iPhone test checklist.
Test on a real device:
- Metal rendering and supported GPU effects
- 4K and HEVC encoding
- Microphone and camera
- Audio interruptions
- Thermal behavior
- Battery usage
- Storage pressure
- Long-duration export
- Memory consumption
- Photos and Files integration
If a physical iPhone is not connected, mark
these tests as pending.
Do not misrepresent simulator success as
physical-device validation.
## 22. CODE QUALITY AND DOCUMENTATION
Organize the code into maintainable modules:
App/
Core/
Domain/
Editor/
Timeline/
Media/
Rendering/
Audio/
Effects/
Persistence/
Export/
DesignSystem/
Tests/
UITests/
Use separation of concerns, dependency injection
where beneficial and testable editing operations.
Maintain:
README.md
CLAUDE.md
docs/ARCHITECTURE.md
docs/DEPENDENCY_RESEARCH.md
docs/FEATURE_MATRIX.md
docs/TEST_PLAN.md
docs/TEST_RESULTS.md
docs/KNOWN_ISSUES.md
docs/RELEASE_CHECKLIST.md
CHANGELOG.md
THIRD_PARTY_NOTICES.md
Configure macOS CI to build and test the project.
Never delete existing user work or make destructive
repository changes without approval.
## 23. DEFINITION OF DONE
The release candidate is complete only when:
- Xcode builds successfully.
- Core editing operations genuinely function.
- Automated tests pass.
- Critical bugs are resolved.
- Projects persist and reopen correctly.
- Videos export successfully.
- Exported files are independently validated.
- UI is usable across tested iPhone screen sizes.
- No fake or placeholder functionality remains in
  the released feature set.
- Dependency licenses are verified.
- Known limitations are honestly documented.
- Physical device tests are either passed or
  clearly listed as pending.
Provide actual evidence, not invented test results.
## 24. FINAL DELIVERABLES
Deliver:
1. Full editable Swift source code.
2. Working Xcode project.
3. Simulator-ready application build.
4. Signed device build when signing is available.
5. Automated unit and UI test suites.
6. Test results and build logs.
7. Screenshots of tested workflows.
8. Sample editable projects.
9. Verified exported sample videos.
10. Setup and maintenance documentation.
11. Dependency and license report.
12. App Store release preparation checklist.
13. Final feature completion matrix.
14. Known issues and future improvements.
## 25. EXECUTION INSTRUCTIONS
Do not stop after providing an architecture plan.
Begin with Phase 0, validate the environment,
research dependencies, then implement Phase 1.
Continue through the remaining phases methodically
as resources and actual validation permit.
Make reasonable engineering decisions independently.
Ask me only when blocked by credentials, purchases,
physical device access, significant licensing
decisions or irreversible changes.
If you encounter compiler errors, failed tests,
crashes or incorrect exports, investigate the root
cause, fix the code and rerun validation.
Keep me informed with concise progress summaries.
Use the iOS Simulator to demonstrate actual working
features throughout development.
If context or session limits interrupt the project,
maintain a checkpoint so the next Claude Code session
can continue without repeating completed work.
START NOW.
