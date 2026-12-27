#ifndef RUNNER_MPV_HOT_RESTART_H_
#define RUNNER_MPV_HOT_RESTART_H_

// Debug only: deletes the temp files media_kit left from earlier runs. One
// with this process's id (Windows reuses ids) would make media_kit treat a
// stale address as players left by a hot restart and crash on startup.
// Call it first thing, before Flutter starts.
void DeleteStaleMpvReferenceFiles();

#endif  // RUNNER_MPV_HOT_RESTART_H_
