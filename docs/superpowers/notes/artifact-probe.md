# Artifact probe (phase 1, task 1)

Probe build: https://claude.ai/artifact/PKWa7goboRFyPwrfVi9Nkd (version 1, probe panel always on).
The probe reports WebGL2, a localStorage round-trip, focus after click and pointer-lock grant/deny.

Results: **unverified**. The panel runs in the owner's browser, and the build machine can't read it.
Headless Chromium here (served locally, not in the Artifact iframe): WebGL2 yes, localStorage ok.

Consequence for the build: the camera detects at runtime. It requests pointer lock on click and falls back to
click-drag look when lock is denied (`pointerlockerror` or a rejected promise). Save warns when storage throws.
So both outcomes work without knowing the answer in advance.
