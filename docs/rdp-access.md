# Connecting with RDP

1. Create the workspace in Coder and wait until the agent shows **Connected**.
2. The workspace page shows `rdp_username` and (click to reveal) `rdp_password`.
3. From your laptop (Coder CLI logged in):
   ```
   coder port-forward <workspace> --tcp 3399:3389
   mstsc /v:localhost:3399
   ```
4. Sign in with the shown username/password. The password is per-workspace and re-applied on every boot.

If you see a black/blank screen, confirm UDP transport is disabled in the image (`prepare-golden.ps1` does this).
