# Known issues

Last updated 24 December 2026. The full list of limitations is in `docs/STATUS.md` under "Known limitations". The ones that matter most:

1. **No person has used the app, and it has never run on a real iPhone.** Speed, heat, memory, the microphone on real hardware, 4K and long exports are unknown. It cannot be installed on a phone until there is an Apple Developer account (`docs/INSTALL_ON_IPHONE.md`).
2. Photos and Files import, gestures with two fingers, the green-screen, filter and transition controls, and the Sound menu have only ever been compiled, not operated. Import itself is tested with files the tests make.
3. Every test video is a flat colour or a tone made by the tests. No real camera footage, no HDR, no rotated phone video and no variable-frame-rate screen recording has ever gone through the app.
4. Captions cannot be tried in a simulator. Whether Marathi or Hindi is offered depends on the iPhone.
5. Playing a clip backwards writes an 8-bit H.264 copy. HDR footage will lose range in that clip; video wider than 4096 pixels will fail. Up to ten minutes at a time.
6. A change of speed is made of 40 short steps. A clip cut from one keeps its part of the change but its five sliders are replaced by a note.
7. Cutting, deleting or holding a frame in the main video does not move titles, photos or added sound along with it.
8. Pan & Zoom: the owner installed build 1.0.0 (5) from TestFlight on 23 December 2026 and reported that Pan & Zoom works on their iPhone. That is one person's report on one phone; no measurements (speed, heat, memory, export match) were taken. Before that it had only run in the simulator. Two-finger pinching there is synthetic; how it feels, and what it costs, on a real iPhone is unknown. It is for the main video row only.
9. Apple's automated accessibility check lists 141 remarks (138 after the grey labels were darkened; three more with the new Settings rows) (143 before, with the editor in light mode; 104 when it was always dark), mostly text contrast on secondary labels and text that stops growing at the largest sizes. None stops the app being used; none has been fixed in this round.
9. At the largest text sizes parts of the editor are cramped and some labels are cut short. On its side at those sizes the phone shows the older two-column layout, not the workspace.
10. In the simulator the app is shown slightly enlarged on the newest iPhone (the build tool is Xcode 16.4, older than that phone). Layout tests pass; how it looks on the real phone is unknown.
11. Export timing in the simulator varied fivefold between runs (5 s to 25 s for the same 5.5 s video); no speed claim can be made.
12. The export uses calls Apple marked as outdated in iOS 18 (seven compiler warnings). They work; they should be replaced.
13. The preview may flash when an edit changes the clip structure.
14. The app icon is a placeholder drawing.
15. On run 51323484528 the Pan & Zoom layout test failed once on the iPhone 17 Pro Max simulator in landscape: a tap on "More" did not open the extra controls. The same code passed on the next full run and on the other phone sizes. Not explained; whether a tap there can be missed on a real phone is unknown.
16. Light editor: the owner installed build 1.0.0 (6) from TestFlight and reported on 24 December 2026 that the editor is now light on their iPhone. That is one report on one phone; readability outdoors and of the smaller grey labels was not checked. The dark editor was not re-checked after the change.
17. **Edit Doctor's limits were set by arithmetic, not by trying real footage.** "Dark" and "may be out of focus" are notes, not verdicts, and how often they are wrong on real camera video is unknown. It looks at three frames of each clip, at most two minutes of each clip's sound, and the first 24 clips; it says so when clips were left unmeasured. It checks where the middle of a title is, not the title's edges, so a long title can still run past the safe area. It does not check added music or voice-over tracks for distortion.
18. **MultiPublish does not find the subject.** "Fill the frame" is a centred crop; a person standing to one side of a wide video is cut off until the clip is moved with Pan/Zoom. Each version copies the project's videos, so five versions of a project use about six times its storage. Later changes to the original do not reach the versions.
19. The export check compares size, length (within half a second), frame rate (within one frame a second) and whether there is sound. It does not watch the video or listen to it.
20. The owner installed build 1.0.0 (8) from TestFlight and reported on 24 December 2026 that Edit Doctor works on their iPhone. That is one report on one phone, with no detail yet on which checks were tried, what footage was used, how long it took, or whether any "dark" or "out of focus" note was wrong. MultiPublish, Private Studio, the in-app privacy policy and the export check have not been reported on.
21. The privacy policy and terms are drafts not checked by a lawyer, and the policy is not yet published at a web address, which the App Store requires.
22. The interface is in English only. Titles typed in Marathi or Hindi are drawn correctly, but menus and messages are not translated.
