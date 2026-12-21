# Feature matrix

The feature tables, with how each feature was checked, are in `docs/STATUS.md` under "Features". Summary against the brief:

| Area | State |
|---|---|
| Projects, import, single video track, trim, split, reorder, undo | Built; tested by unit and UI tests |
| Titles, photos, extra audio, voice-over | Built; tested by export and UI tests |
| Speed, framing, filters, colour, transitions | Built; rendering tested on exported files; controls partly driven by UI tests |
| Keyframes for titles and photos, slow move, green screen | Built; rendering tested; controls not operated except adding a keyframe |
| Ducking, separate sound, cut silences, on-device captions | Built; logic tested; captions never run on a device |
| Export to 4K, H.264 and HEVC, Photos and share | Built; 1080p and smaller tested in a simulator; 4K untested |
| Second video track, masks, blur, reverse, freeze frame, volume keyframes, templates, cloud or AI services | Not built |
