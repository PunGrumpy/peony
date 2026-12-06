---
"@peony/macos": patch
---

Peony no longer waits forever on a Tailscale or NetBird whose service has stopped answering. After five seconds it moves on, so `peony` and the shortcuts work at launch and a Tailscale connect fails with a message instead of staying on Connecting.
