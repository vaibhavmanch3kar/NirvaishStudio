# Data retention and deletion

Checked against the code on 24 December 2026.

| What | Where | Kept until | How it is removed |
|---|---|---|---|
| Projects (`project.json`), a backup made before a repair (`project.backup.json`), preview picture | App's Application Support folder, `Projects/<id>/` | The user deletes the project | Home screen, hold a project, Delete. Removes the whole folder |
| Copies of videos, photos and sound added to a project | `Projects/<id>/Media/` | The project is deleted, or the item is removed from the timeline and the editor is closed | Deleting the project; unused copies are also removed when the editor closes |
| Projects that cannot be read | `Projects/<id>/` | The user removes them | Settings, "Remove unreadable projects" (asks first) |
| Finished exports | App's temporary folder, `Exports/` | The user deletes them, or iOS clears temporary files when short of space | Settings, "Delete exported files" |
| Working files (recordings in progress, files being imported) | App's temporary folder | The task ends | Deleted when the task ends; leftovers are swept when the app next starts |
| Theme choice | App preferences | The app is deleted | Deleting the app |
| Everything above | – | – | Deleting the app removes all of it |

## What the publisher holds

Nothing. No server, no account system and no analytics exist, so there is no retention period to set and no deletion request that could apply to data held by the publisher. Support emails, if any are received, are the only personal data the publisher handles; they should be deleted once the matter is closed.

## Backups

The app's projects are included in the user's own iPhone backup (iCloud or computer), as Apple's default. This was a finding of the security review (F4). The choice made was to say so plainly in the app and the policy, and to keep projects in backups so that restoring a phone restores the user's work. Excluding them from backups would be the alternative, at the cost of losing projects on a restore.
