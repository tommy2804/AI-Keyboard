# Gate 1/2 physical-device run log

Use one row per attempt. Record only content-free fields. Do not write audio, transcripts, or Writing App text.

| Field | Value |
| --- | --- |
| Device model | |
| OS build | |
| Process state before start (`cold system-terminated` / `warm background` / `user force-quit`) | |
| Trigger surface (`Control Center` / `Action Button` / `Live Activity stop`) | |
| Writing App (`Notes` / `Messages` / third-party name) | |
| Start latency (control → Live Activity Starting) | |
| Time until Listening (capture active) | |
| Runtime before stop | |
| Frame count at stop | |
| Companion App UI appeared? (`no` required for pass) | |
| Foreground transitions observed | |
| Interruption exercised (`none` / lock / call / Siri / route / mic revoke / media reset / engine failure) | |
| Interruption outcome | |
| Cleanup outcome (engine stopped / session deactivated / Live Activity ended / no active recording) | |
| Gate result (`pass` / `fail`) | |
| Notes | |

## Expected OS boundary

User force-quit of the Companion App is an expected operating-system boundary. Record it separately from cold system-terminated launches; do not treat force-quit failure as an automatic Gate 1 failure unless cold system-terminated launch also fails.

## Stop rule

If cold system execution or sustained background microphone capture cannot be proven with public APIs on supported hardware, stop the initiative at issue 01 and document the failed gate here instead of implementing the transcript pipeline.
